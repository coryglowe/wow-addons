local addonName, ns = ...

---------------------------------------------------------------------------
-- Constants
---------------------------------------------------------------------------
local BAR_WIDTH = 140
local BAR_HEIGHT = 25
local CD_ICON_SIZE = 28
local FRAME_SPACING = 6
local CONTAINER_PADDING = 8
local CONTAINER_PADDING_FRAMELESS = 1
local MAX_VISIBLE_BARS = 3
local PERMANENT_BARS = 2
local ROLE_ICON_SIZE = 14
local CLASS_COLORS = RAID_CLASS_COLORS

-- Role icon texcoords from the LFG portrait roles atlas
local ROLE_TEXCOORDS = {
    DAMAGER = { 20/64, 39/64, 22/64, 41/64 },
    TANK    = {  0/64, 19/64, 22/64, 41/64 },
    HEALER  = { 20/64, 39/64,  1/64, 20/64 },
}

-- Returns effective container padding based on showFrame setting
local function GetContainerPadding()
    if ns.settings.showFrame == false then
        return CONTAINER_PADDING_FRAMELESS
    end
    return CONTAINER_PADDING
end

---------------------------------------------------------------------------
-- Forward declarations
---------------------------------------------------------------------------
local container
local cdTracker
local timerBars = {}
local framesInitialized = false

-- Glow alert state
local glowOverlay       -- red tint overlay texture
local glowFrame         -- glow OnUpdate driver
local glowActive = false
local glowIntensity = 0 -- 0=off, 1=one buff missing, 2=zero buffs
local glowAlpha = 0
local glowDirection = 1
local combatTickFrame   -- runs charge tracking + glow eval during combat
local lastAlertSoundTime = 0 -- throttle for alert sound playback

-- Register the spellcast event once during addon load. Runtime frame creation then
-- only attaches the handler callback, avoiding RegisterEvent from delayed paths.
local cdEventFrame = CreateFrame("Frame")
cdEventFrame:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
cdEventFrame:SetScript("OnEvent", function(_, event, unit, castGUID, spellID)
    if unit ~= "player" then return end
    if issecretvalue(spellID) or spellID ~= ns.PRESCIENCE_CAST_ID then return end

    if cdTracker and cdTracker.OnPrescienceCast then
        cdTracker.OnPrescienceCast()
    end
end)

---------------------------------------------------------------------------
-- Container
---------------------------------------------------------------------------
local CONTAINER_BACKDROP = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 16,
    insets = { left = 4, right = 4, top = 4, bottom = 4 },
}

local function CreateContainer()
    container = CreateFrame("Frame", "PTContainer", UIParent, "BackdropTemplate")
    container:SetPoint("LEFT", UIParent, "LEFT", 50, 100)
    container:SetSize(10, 10)
    container:SetFrameStrata("MEDIUM")
    container:SetMovable(true)
    container:SetClampedToScreen(true)
    container:SetBackdrop(CONTAINER_BACKDROP)
    container:SetBackdropColor(0, 0, 0, 0.3)
    container:SetBackdropBorderColor(0.5, 0.5, 0.5, 1)
    container:EnableMouse(true)
    container:RegisterForDrag("LeftButton")

    container:SetScript("OnDragStart", function(self)
        if not ns.settings.locked and not InCombatLockdown() then
            self:StartMoving()
        end
    end)

    container:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint()
        if PrescienceTimerDB then
            PrescienceTimerDB.containerPosition = {
                point = point, relPoint = relPoint, x = x, y = y,
            }
        end
    end)

    ns.container = container

    -- Red glow overlay for combat alert (covers container with faint red tint)
    glowOverlay = container:CreateTexture(nil, "OVERLAY", nil, 7)
    glowOverlay:SetAllPoints()
    glowOverlay:SetTexture("Interface\\BUTTONS\\WHITE8x8")
    glowOverlay:SetBlendMode("ADD")
    glowOverlay:SetVertexColor(0.6, 0, 0, 0)
    glowOverlay:Hide()

    -- Glow animation driver (OnUpdate for smooth pulsing)
    glowFrame = CreateFrame("Frame", nil, container)
    glowFrame:Hide()
    glowFrame:SetScript("OnUpdate", function(_, dt)
        if not glowActive then
            glowFrame:Hide()
            glowOverlay:Hide()
            container:SetBackdropBorderColor(0.5, 0.5, 0.5, 1)
            return
        end

        -- Pulse speed: faster and brighter for 0 buffs, slower for 1 buff
        local speed = (glowIntensity == 2) and 3.5 or 1.8
        local maxAlpha = (glowIntensity == 2) and 0.45 or 0.25
        local minAlpha = 0.05

        glowAlpha = glowAlpha + glowDirection * dt * speed
        if glowAlpha >= 1 then
            glowAlpha = 1
            glowDirection = -1
        elseif glowAlpha <= 0 then
            glowAlpha = 0
            glowDirection = 1
        end

        -- Border pulses red
        local borderAlpha = 0.4 + glowAlpha * 0.6
        container:SetBackdropBorderColor(1, 0.1, 0.1, borderAlpha)

        -- Overlay tint pulses
        local overlayAlpha = minAlpha + glowAlpha * (maxAlpha - minAlpha)
        glowOverlay:SetVertexColor(0.6, 0, 0, overlayAlpha)
        glowOverlay:Show()
    end)

    -- Combat tick frame — runs independently during combat to keep charge
    -- tracking and glow state updated even when cdTracker is hidden or
    -- the buff timer has stopped (no active buffs).
    combatTickFrame = CreateFrame("Frame", nil, UIParent)
    combatTickFrame:Hide()
    local combatTickElapsed = 0
    combatTickFrame:SetScript("OnUpdate", function(_, dt)
        combatTickElapsed = combatTickElapsed + dt
        if combatTickElapsed < 0.2 then return end
        combatTickElapsed = 0

        -- UpdateGlowState syncs charges internally before reading them
        -- (raid path), so no separate UpdateCharges call is needed here.
        ns:UpdateGlowState()
    end)
end

---------------------------------------------------------------------------
-- Create a single timer bar (non-secure, purely informational)
---------------------------------------------------------------------------
local function CreateTimerBar(index)
    local frame = CreateFrame("Frame", "PTTimerBar" .. index, container, "BackdropTemplate")
    frame:SetSize(BAR_WIDTH, BAR_HEIGHT)

    -- Bar backdrop
    frame:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 12,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    frame:SetBackdropColor(0.05, 0.05, 0.05, 0.9)
    frame:SetBackdropBorderColor(0.6, 0.2, 0.2, 1)

    -- Timer bar (status bar)
    local timerBar = CreateFrame("StatusBar", nil, frame)
    timerBar:SetPoint("TOPLEFT", 2, -2)
    timerBar:SetPoint("BOTTOMRIGHT", -2, 2)
    timerBar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    timerBar:SetMinMaxValues(0, 1)
    timerBar:SetValue(0)
    timerBar:SetStatusBarColor(0.1, 0.6, 0.1, 0.7)
    frame.timerBar = timerBar

    -- Spark
    local spark = timerBar:CreateTexture(nil, "OVERLAY")
    spark:SetSize(12, BAR_HEIGHT + 4)
    spark:SetPoint("CENTER", timerBar:GetStatusBarTexture(), "RIGHT", 0, 0)
    spark:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
    spark:SetBlendMode("ADD")
    spark:Hide()
    frame.spark = spark

    -- Role icon (tank/healer/DPS indicator)
    local roleIcon = timerBar:CreateTexture(nil, "OVERLAY")
    roleIcon:SetSize(ROLE_ICON_SIZE, ROLE_ICON_SIZE)
    roleIcon:SetPoint("LEFT", 3, 0)
    roleIcon:SetTexture("Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES")
    roleIcon:Hide()
    frame.roleIcon = roleIcon

    -- Name text (shifted right to leave room for role icon)
    local nameText = timerBar:CreateFontString(nil, "OVERLAY")
    nameText:SetFont("Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
    nameText:SetPoint("LEFT", 4, 0)
    nameText:SetPoint("RIGHT", -30, 0)
    nameText:SetJustifyH("LEFT")
    nameText:SetText("")
    frame.nameText = nameText

    -- Timer text
    local timerText = timerBar:CreateFontString(nil, "OVERLAY")
    timerText:SetFont("Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
    timerText:SetPoint("RIGHT", -4, 0)
    timerText:SetJustifyH("RIGHT")
    frame.timerText = timerText

    frame:Hide()
    return frame
end

---------------------------------------------------------------------------
-- Visibility check based on settings.visibility mode
---------------------------------------------------------------------------
local function ShouldShowContainer()
    -- Always show when settings panel is open for live preview
    if ns.settingsOpen then return true end

    local mode = ns.settings.visibility or "group"
    if mode == "always" then return true end
    if mode == "group" then return IsInGroup() or IsInRaid() end
    if mode == "combat" then return InCombatLockdown() end
    if mode == "groupcombat" then return (IsInGroup() or IsInRaid()) and InCombatLockdown() end
    return false
end

---------------------------------------------------------------------------
-- Color logic for timer bar fill
---------------------------------------------------------------------------
local function GetBarColor(pct, data)
    local mode = ns.settings.colorMode or "default"

    if mode == "class" then
        local color = data.class and CLASS_COLORS[data.class]
        if color then
            -- Dim toward dark as time runs out
            local brightness = 0.4 + (pct * 0.6)
            return color.r * brightness, color.g * brightness, color.b * brightness, 0.7
        end
    elseif mode == "custom" then
        local c = ns.settings.customColor or { r = 0.1, g = 0.7, b = 0.1 }
        local brightness = 0.4 + (pct * 0.6)
        return c.r * brightness, c.g * brightness, c.b * brightness, 0.7
    end

    -- Default: green > yellow > red
    if pct > 0.5 then
        return 0.1, 0.7, 0.1, 0.7
    elseif pct > 0.25 then
        return 0.8, 0.6, 0.0, 0.7
    else
        return 0.8, 0.1, 0.1, 0.7
    end
end

---------------------------------------------------------------------------
-- Role icon helper — shows/hides icon and adjusts name text position
---------------------------------------------------------------------------
local function UpdateBarRoleIcon(bar, role)
    local coords = role and ROLE_TEXCOORDS[role]
    if coords then
        bar.roleIcon:SetTexCoord(unpack(coords))
        bar.roleIcon:Show()
        -- Shift name text right to make room for icon
        bar.nameText:SetPoint("LEFT", ROLE_ICON_SIZE + 5, 0)
    else
        bar.roleIcon:Hide()
        -- Restore default name text position
        bar.nameText:SetPoint("LEFT", 4, 0)
    end
end

---------------------------------------------------------------------------
-- Update a timer bar with buff data (or clear it)
---------------------------------------------------------------------------
local function SetBarActive(bar, data)
    local displayName = data.name and data.name:match("^([^%-]+)") or "?"
    bar.nameText:SetText(displayName)

    -- Class color backdrop
    local color = data.class and CLASS_COLORS[data.class]
    if color then
        bar:SetBackdropColor(color.r * 0.15, color.g * 0.15, color.b * 0.15, 0.9)
    else
        bar:SetBackdropColor(0.05, 0.05, 0.05, 0.9)
    end

    -- Active border
    bar:SetBackdropBorderColor(0.2, 0.8, 0.2, 1)

    -- Timer fill
    local pct = data.remaining / math.max(data.duration, 0.01)
    bar.timerBar:SetValue(pct)
    bar.timerText:SetText(format("%.0f", data.remaining))

    -- Bar color based on mode
    local r, g, b, a = GetBarColor(pct, data)
    bar.timerBar:SetStatusBarColor(r, g, b, a)

    bar.spark:Show()
    UpdateBarRoleIcon(bar, data.role)
end

local function SetBarEmpty(bar)
    bar.nameText:SetText("|cff888888available|r")
    bar:SetBackdropColor(0.05, 0.05, 0.05, 0.9)
    bar:SetBackdropBorderColor(0.6, 0.2, 0.2, 1)
    bar.timerBar:SetValue(0)
    bar.timerBar:SetStatusBarColor(0.1, 0.6, 0.1, 0.7)
    bar.timerText:SetText("")
    bar.spark:Hide()
    UpdateBarRoleIcon(bar, nil)
end

local function SetBarAssigned(bar, data)
    -- Player is assigned in manual/auto-DPS mode but doesn't have the buff
    local displayName = data.name and data.name:match("^([^%-]+)") or "?"
    bar.nameText:SetText("|cff999999" .. displayName .. "|r")

    local color = data.class and CLASS_COLORS[data.class]
    if color then
        bar:SetBackdropColor(color.r * 0.08, color.g * 0.08, color.b * 0.08, 0.9)
    else
        bar:SetBackdropColor(0.05, 0.05, 0.05, 0.9)
    end

    bar:SetBackdropBorderColor(0.4, 0.4, 0.2, 1)
    bar.timerBar:SetValue(0)
    bar.timerBar:SetStatusBarColor(0.1, 0.6, 0.1, 0.7)
    bar.timerText:SetText("")
    bar.spark:Hide()
    UpdateBarRoleIcon(bar, data.role)
end

---------------------------------------------------------------------------
-- UpdateTimerBars — called by BuffTracker with display data
-- Entries can be: active buff data, nil (empty slot), or assigned-but-unbuffed
---------------------------------------------------------------------------
function ns:UpdateTimerBars(displayData)
    if not container then return end

    if not ShouldShowContainer() then
        container:Hide()
        return
    end

    -- Apply container frame style (backdrop on/off)
    if ns.settings.showFrame == false then
        container:SetBackdrop(nil)
    else
        container:SetBackdrop(CONTAINER_BACKDROP)
        if not glowActive then
            container:SetBackdropColor(0, 0, 0, 0.3)
            container:SetBackdropBorderColor(0.5, 0.5, 0.5, 1)
        end
    end

    local pad = GetContainerPadding()
    local numEntries = #displayData
    local permBars = IsInRaid() and MAX_VISIBLE_BARS or PERMANENT_BARS
    local numBars = math.max(permBars, math.min(numEntries, MAX_VISIBLE_BARS))
    local offset = 0

    for i = 1, numBars do
        local bar = timerBars[i]
        if not bar then break end

        local entry = displayData[i]
        if entry and entry.remaining and entry.remaining > 0 then
            SetBarActive(bar, entry)
        elseif entry and entry.assigned then
            SetBarAssigned(bar, entry)
        else
            SetBarEmpty(bar)
        end

        bar:ClearAllPoints()
        bar:SetPoint("TOPLEFT", container, "TOPLEFT",
            pad, -(pad + offset))
        bar:Show()
        offset = offset + BAR_HEIGHT + FRAME_SPACING
    end

    -- Hide bars beyond the current count
    for i = numBars + 1, MAX_VISIBLE_BARS do
        if timerBars[i] then
            timerBars[i]:Hide()
        end
    end

    -- CD tracker positioning
    if cdTracker then
        if ns.settings.showCDTracker then
            cdTracker:ClearAllPoints()
            cdTracker:SetPoint("TOP", container, "TOP",
                0, -(pad + offset))
            cdTracker:Show()
            offset = offset + CD_ICON_SIZE + FRAME_SPACING
        else
            cdTracker:Hide()
        end
    end

    -- Resize container
    offset = offset - FRAME_SPACING
    container:SetSize(BAR_WIDTH + pad * 2, pad * 2 + offset)
    container:Show()

    -- Re-evaluate glow/alert state whenever the display refreshes.
    -- UpdateGlowState computes its own fresh buff/charge count internally.
    ns:UpdateGlowState()
end

---------------------------------------------------------------------------
-- Prescience charge/cooldown tracker (carried forward from v1)
---------------------------------------------------------------------------
local function CreateCDTracker()
    local CAST_ID = ns.PRESCIENCE_CAST_ID

    cdTracker = CreateFrame("Frame", "PTCDTracker", container)
    cdTracker:SetSize(CD_ICON_SIZE, CD_ICON_SIZE)
    cdTracker:EnableMouse(false)

    -- Icon texture
    local icon = cdTracker:CreateTexture(nil, "BACKGROUND")
    icon:SetAllPoints()
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    -- Cooldown swipe overlay
    local cooldown = CreateFrame("Cooldown", nil, cdTracker, "CooldownFrameTemplate")
    cooldown:SetAllPoints()
    cooldown:SetDrawEdge(true)
    cooldown:SetDrawSwipe(true)
    cooldown:SetSwipeColor(0, 0, 0, 0.7)
    cdTracker.cooldown = cooldown

    -- Charge count (bottom right corner)
    local chargeText = cdTracker:CreateFontString(nil, "OVERLAY")
    chargeText:SetFont("Fonts\\FRIZQT__.TTF", 12, "OUTLINE")
    chargeText:SetPoint("BOTTOMRIGHT", -1, 1)
    cdTracker.chargeText = chargeText

    -- Border
    local border = cdTracker:CreateTexture(nil, "OVERLAY")
    border:SetPoint("TOPLEFT", -1, 1)
    border:SetPoint("BOTTOMRIGHT", 1, -1)
    border:SetTexture("Interface\\Buttons\\UI-Quickslot2")
    border:SetTexCoord(0.2, 0.8, 0.2, 0.8)

    -- Icon resolution
    local function TrySetIcon()
        local ok, tex
        ok, tex = pcall(C_Spell.GetSpellTexture, CAST_ID)
        if ok and not issecretvalue(tex) and tex then
            icon:SetTexture(tex)
            return true
        end
        if C_SpellBook and C_SpellBook.FindSpellBookSlotForSpell then
            ok, tex = pcall(function()
                local slot = C_SpellBook.FindSpellBookSlotForSpell(CAST_ID)
                if slot then
                    return C_SpellBook.GetSpellBookItemTexture(slot, Enum.SpellBookSpellBank.Player)
                end
            end)
            if ok and not issecretvalue(tex) and tex then
                icon:SetTexture(tex)
                return true
            end
        end
        if GetSpellTexture then
            ok, tex = pcall(GetSpellTexture, CAST_ID)
            if ok and not issecretvalue(tex) and tex then
                icon:SetTexture(tex)
                return true
            end
        end
        return false
    end
    local iconResolved = TrySetIcon()

    ---------------------------------------------------------------------------
    -- Timer-based charge tracking (works during encounters/M+)
    ---------------------------------------------------------------------------
    local trackedCharges = 2
    local trackedMaxCharges = 2
    local trackedRechargeDur = 12
    local rechargeStartTime = nil
    local lastCastTime = 0  -- suppresses stale API reads right after a cast

    local function TrySyncFromAPI()
        local ok, charges = pcall(C_Spell.GetSpellCharges, CAST_ID)
        if not ok or issecretvalue(charges) or charges == nil then return false end

        local cur = charges.currentCharges
        local maxC = charges.maxCharges
        local cdStart = charges.cooldownStartTime
        local cdDur = charges.cooldownDuration

        if issecretvalue(cur) or issecretvalue(maxC) then return false end
        if cur == nil or maxC == nil then return false end

        if not issecretvalue(cdDur) and cdDur ~= nil and cdDur > 0 then
            trackedRechargeDur = cdDur
        end

        trackedCharges = cur
        trackedMaxCharges = maxC

        if not issecretvalue(cdStart) and cdStart ~= nil and cdStart > 0
            and not issecretvalue(cdDur) and cdDur ~= nil and cdDur > 0
            and cur < maxC then
            rechargeStartTime = cdStart
            cooldown:SetCooldown(cdStart, cdDur)
        elseif cur >= maxC then
            rechargeStartTime = nil
            cooldown:Clear()
        end

        return true
    end

    local function OnPrescienceCast()
        trackedCharges = math.max(0, trackedCharges - 1)
        lastCastTime = GetTime()
        if trackedCharges == trackedMaxCharges - 1 then
            rechargeStartTime = GetTime()
            cooldown:SetCooldown(rechargeStartTime, trackedRechargeDur)
        end
    end

    cdTracker.OnPrescienceCast = OnPrescienceCast

    -- Expose charge state for glow logic (raid mode needs charge count)
    cdTracker.GetCharges = function()
        return trackedCharges, trackedMaxCharges
    end

    -- Backup cast detection: called by BuffTracker when a NEW Prescience
    -- buff is found on a GUID that wasn't previously tracked. This handles
    -- the case where UNIT_SPELLCAST_SUCCEEDED has a secret spellID during
    -- encounters, so OnPrescienceCast never fired from the cast event.
    -- The 1.0s dedup window prevents double-decrementing when both the
    -- cast event and the aura scan detect the same cast.
    cdTracker.NotifyBuffDetected = function()
        local sinceCast = GetTime() - lastCastTime
        if sinceCast < 1.0 then return end  -- cast event already handled it
        OnPrescienceCast()
    end

    -- Update charge state from API or timer fallback. Can be called
    -- externally (e.g. from combatTickFrame) even when cdTracker is hidden,
    -- so charge tracking stays live during encounters.
    cdTracker.UpdateCharges = function()
        -- After a cast, briefly suppress API sync so stale server data
        -- doesn't overwrite the optimistic charge decrement from OnPrescienceCast.
        local sinceCast = GetTime() - lastCastTime
        local apiWorked = false
        if sinceCast >= 0.5 then
            apiWorked = TrySyncFromAPI()
        end
        if not apiWorked then
            if rechargeStartTime then
                local elapsedTime = GetTime() - rechargeStartTime
                if elapsedTime >= trackedRechargeDur then
                    trackedCharges = math.min(trackedMaxCharges, trackedCharges + 1)
                    if trackedCharges < trackedMaxCharges then
                        rechargeStartTime = rechargeStartTime + trackedRechargeDur
                        cooldown:SetCooldown(rechargeStartTime, trackedRechargeDur)
                    else
                        rechargeStartTime = nil
                        cooldown:Clear()
                    end
                end
            end
        end
    end

    -- UNIT_SPELLCAST_SUCCEEDED is registered once at file load.
    -- This callback is assigned here after the cooldown tracker exists.

    local elapsed = 0
    cdTracker:SetScript("OnUpdate", function(self, dt)
        elapsed = elapsed + dt
        if elapsed < 0.1 then return end
        elapsed = 0

        if not iconResolved then
            iconResolved = TrySetIcon()
        end

        -- Update charge data (API sync + timer fallback)
        cdTracker.UpdateCharges()

        -- Visual updates (only matter when cdTracker is visible)
        if trackedMaxCharges > 1 then
            chargeText:SetText(trackedCharges)
        else
            chargeText:SetText("")
        end
    end)

    TrySyncFromAPI()

    cdTracker:Hide()
    return cdTracker
end

---------------------------------------------------------------------------
-- Minimap button (via LibDBIcon-1.0)
---------------------------------------------------------------------------
local function CreateMinimapButton()
    local ldbi = LibStub("LibDBIcon-1.0", true)
    if not ldbi then
        ns:Print("Warning: LibDBIcon not found. Minimap button disabled.")
        return
    end

    if not PTMinimapIconDB then
        PTMinimapIconDB = { minimapPos = 220, hide = false }
    end
    -- Sync with saved setting
    if ns.settings.showMinimapButton == false then
        PTMinimapIconDB.hide = true
    end

    local dataObj = LibStub("LibDataBroker-1.1"):NewDataObject("PrescienceTimer", {
        type = "launcher",
        icon = "Interface\\AddOns\\PrescienceTimer\\icon_64",
        OnClick = function(self, button)
            if button == "LeftButton" then
                if ns.OpenSettings then ns:OpenSettings() end
            elseif button == "RightButton" then
                ns:UpdateFrameVisibility()
            end
        end,
        OnTooltipShow = function(tooltip)
            tooltip:AddLine("Prescience Timer", 1, 0.82, 0)
            tooltip:AddLine("|cff00ff00Left-click:|r Settings", 0.8, 0.8, 0.8)
            tooltip:AddLine("|cff00ff00Right-click:|r Toggle display", 0.8, 0.8, 0.8)
            tooltip:AddLine("|cff00ff00Drag:|r Move button", 0.8, 0.8, 0.8)
        end,
    })

    ldbi:Register("PrescienceTimer", dataObj, PTMinimapIconDB)
end

---------------------------------------------------------------------------
-- Initialize
---------------------------------------------------------------------------
local function InitializeFrames()
    if framesInitialized then return end
    framesInitialized = true

    CreateContainer()

    if PrescienceTimerDB and PrescienceTimerDB.containerPosition then
        local pos = PrescienceTimerDB.containerPosition
        container:ClearAllPoints()
        container:SetPoint(pos.point, UIParent, pos.relPoint, pos.x, pos.y)
    end

    -- Create all possible timer bars up front
    for i = 1, MAX_VISIBLE_BARS do
        timerBars[i] = CreateTimerBar(i)
    end

    cdTracker = CreateCDTracker()
    ns.cdTracker = cdTracker

    CreateMinimapButton()

    ns:UpdateFrameScale()

    -- Show initial state: two empty bars
    ns:UpdateTimerBars({})
end

function ns:UpdateFrameScale()
    if container then
        container:SetScale(ns.settings.frameScale or 1.0)
    end
end

function ns:UpdateFrameVisibility()
    -- Trigger a refresh — UpdateTimerBars will check ShouldShowContainer
    if ns.BuffTracker then
        ns.BuffTracker:RefreshDisplay()
    else
        ns:UpdateTimerBars({})
    end
end

function ns:InitializeFrames()
    InitializeFrames()
end

---------------------------------------------------------------------------
-- Alert sound helper
---------------------------------------------------------------------------
local function PlayAlertSound(forceImmediate)
    if not ns.settings.alertSound then return end

    local now = GetTime()
    if not forceImmediate then
        local interval = ns.settings.alertSoundRepeat or 0
        -- If repeat is 0 (once), use a large cooldown so it only fires on
        -- forced calls (activation/escalation). Otherwise use the interval.
        local cooldown = interval > 0 and interval or 9999
        if now - lastAlertSoundTime < cooldown then return end
    end

    local choice = ns.settings.alertSoundChoice or "raid_warning"
    for _, snd in ipairs(ns.ALERT_SOUNDS) do
        if snd.value == choice then
            lastAlertSoundTime = now
            PlaySound(snd.soundID, "Master")
            return
        end
    end
end

---------------------------------------------------------------------------
-- Glow state management
-- Non-raid: glow when in combat with fewer than 2 Prescience buffs active.
--   Intensity 2 (fast bright pulse) = 0 buffs; intensity 1 (slow dim) = 1 buff.
-- Raid: glow when in combat with Prescience charges available (should cast on CD).
--   Intensity 2 (fast bright pulse) = 2 charges sitting; intensity 1 (slow dim) = 1.
---------------------------------------------------------------------------
function ns:UpdateGlowState()
    if not container or not glowFrame then return end

    local inCombat = InCombatLockdown()
    local shouldGlow = false
    local newIntensity = 0

    if ns.settings.glowAlert and inCombat then
        if IsInRaid() then
            -- Sync charges before reading so we never evaluate stale data.
            -- combatTickFrame previously did this separately, but the
            -- UpdateTimerBars → UpdateGlowState path did not.
            if cdTracker and cdTracker.UpdateCharges then
                cdTracker.UpdateCharges()
            end
            local charges = 0
            if cdTracker and cdTracker.GetCharges then
                charges = cdTracker.GetCharges()
            end
            if charges >= 1 then
                shouldGlow = true
                newIntensity = (charges >= 2) and 2 or 1
            end
        else
            -- Compute buff count directly from live tracker data so the
            -- glow always reflects the same state as the timer bars.
            local freshCount = 0
            if ns.BuffTracker and ns.BuffTracker.buffs then
                local now = GetTime()
                for _, entry in pairs(ns.BuffTracker.buffs) do
                    if entry.active and entry.expirationTime
                        and entry.expirationTime > now then
                        freshCount = freshCount + 1
                    end
                end
            end
            if freshCount < 2 then
                shouldGlow = true
                newIntensity = (freshCount == 0) and 2 or 1
            end
        end
    end

    if shouldGlow then
        -- Sound on activation or intensity increase (always immediate)
        if not glowActive or (glowIntensity < newIntensity) then
            PlayAlertSound(true)
        else
            -- Repeat sound while glow persists (throttled by interval)
            PlayAlertSound(false)
        end
        if not glowActive or glowIntensity ~= newIntensity then
            glowAlpha = 0
            glowDirection = 1
        end
        glowActive = true
        glowIntensity = newIntensity
        glowFrame:Show()
    else
        if glowActive then
            glowActive = false
            glowIntensity = 0
            -- Reset sound throttle so the next activation always plays
            -- immediately regardless of how recently the last sound fired.
            lastAlertSoundTime = 0
            glowFrame:Hide()
            glowOverlay:Hide()
            container:SetBackdropBorderColor(0.5, 0.5, 0.5, 1)
        end
    end
end

---------------------------------------------------------------------------
-- Combat tick — keeps charge tracking and glow evaluation running
-- independently of cdTracker visibility and buff timer state.
-- Started on PLAYER_REGEN_DISABLED, stopped on PLAYER_REGEN_ENABLED.
---------------------------------------------------------------------------
function ns:StartCombatTick()
    if combatTickFrame then
        combatTickFrame:Show()
    end
end

function ns:StopCombatTick()
    if combatTickFrame then
        combatTickFrame:Hide()
    end
    -- Ensure glow clears when leaving combat
    ns:UpdateGlowState()
end

---------------------------------------------------------------------------
-- Preview alert sound (called from settings panel)
---------------------------------------------------------------------------
function ns:PreviewAlertSound(choice)
    choice = choice or ns.settings.alertSoundChoice or "raid_warning"
    for _, snd in ipairs(ns.ALERT_SOUNDS) do
        if snd.value == choice then
            PlaySound(snd.soundID, "Master")
            return
        end
    end
end

---------------------------------------------------------------------------
-- Minimap button toggle
---------------------------------------------------------------------------
function ns:ToggleMinimapButton()
    local ldbi = LibStub("LibDBIcon-1.0", true)
    if not ldbi or not PTMinimapIconDB then return end

    if ns.settings.showMinimapButton then
        PTMinimapIconDB.hide = false
        ldbi:Show("PrescienceTimer")
    else
        PTMinimapIconDB.hide = true
        ldbi:Hide("PrescienceTimer")
    end
end

function ns:DestroyFrames()
    if container then container:Hide() end
    if cdTracker then cdTracker:Hide() end
    if glowFrame then glowFrame:Hide() end
    if combatTickFrame then combatTickFrame:Hide() end
    for i = 1, MAX_VISIBLE_BARS do
        if timerBars[i] then timerBars[i]:Hide() end
    end
end
