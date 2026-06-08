local addonName, ns = ...

local BuffTracker = {}
ns.BuffTracker = BuffTracker

local CAST_ID = ns.PRESCIENCE_CAST_ID
local BUFF_ID = ns.PRESCIENCE_BUFF_ID
local FALLBACK_DURATION = ns.PRESCIENCE_DURATION

BuffTracker.debug = false

---------------------------------------------------------------------------
-- Per-GUID tracking state
-- buffs[guid] = { name, class, expirationTime, duration, active }
---------------------------------------------------------------------------
BuffTracker.buffs = {}
BuffTracker.initialScanDone = false

local function dbg(msg)
    if BuffTracker.debug then
        ns:Print("|cffAAAAFF[debug]|r " .. msg)
    end
end

---------------------------------------------------------------------------
-- Safe wrappers for APIs that may return Midnight/Retail secret values.
-- Never branch directly on a value until after issecretvalue() says it is safe.
---------------------------------------------------------------------------
local function SafeBool(value)
    if issecretvalue(value) then return false end
    return value and true or false
end

local function SafeUnitExists(unit)
    local ok, exists = pcall(UnitExists, unit)
    if not ok then return false end
    return SafeBool(exists)
end

local function SafeUnitGUID(unit)
    local ok, guid = pcall(UnitGUID, unit)
    if not ok or issecretvalue(guid) then return nil end
    return guid
end

local function SafeUnitName(unit)
    local ok, name = pcall(UnitName, unit)
    if not ok or issecretvalue(name) then return "?" end
    return name or "?"
end

local function SafeUnitClass(unit)
    local ok, _, class = pcall(UnitClass, unit)
    if not ok or issecretvalue(class) or class == nil then return "UNKNOWN" end
    return class
end

local function SafeUnitRole(unit)
    local ok, role = pcall(UnitGroupRolesAssigned, unit)
    if not ok or issecretvalue(role) or role == nil then return "NONE" end
    return role
end

---------------------------------------------------------------------------
-- Aura-based tracking
--
-- COMBAT_LOG_EVENT_UNFILTERED is restricted/protected in current Retail,
-- so Prescience tracking is driven by friendly UNIT_AURA scans with strict player-source filtering instead.
---------------------------------------------------------------------------
local function IsOurPrescienceAura(aura)
    if not aura then return false end

    local spellId = aura.spellId
    if issecretvalue(spellId) or spellId == nil then return false end

    -- The aura scan uses the HELPFUL|PLAYER filter, so reaching this function
    -- already means the client says the aura was applied by the player. Do not
    -- call UnitIsUnit(aura.sourceUnit, "player") here: in current Retail/Midnight
    -- that comparison can itself return a secret boolean and throw if used in
    -- an if/return expression.
    return spellId == BUFF_ID or spellId == CAST_ID
end

---------------------------------------------------------------------------
-- Try to read actual buff duration/expiration from aura data on a unit
-- Returns: expirationTime, duration (or nil if unreadable)
---------------------------------------------------------------------------
local function TryReadPrescienceAura(unit)
    if not unit or not SafeUnitExists(unit) then return nil, nil end

    local i = 1
    while true do
        local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HELPFUL|PLAYER")
        if not ok or issecretvalue(aura) or aura == nil then break end

        if IsOurPrescienceAura(aura) then
            local exp = aura.expirationTime
            local dur = aura.duration

            local safeExp = (not issecretvalue(exp) and exp and exp > 0) and exp or nil
            local safeDur = (not issecretvalue(dur) and dur and dur > 0) and dur or nil

            return safeExp, safeDur
        end

        i = i + 1
    end

    return nil, nil
end

---------------------------------------------------------------------------
-- Group iteration helpers
---------------------------------------------------------------------------
local function IterateGroupUnits(callback)
    -- Always scan the player — self-cast Prescience is valid (e.g. delves)
    if SafeUnitExists("player") then
        callback("player")
    end

    if IsInRaid() then
        for i = 1, 40 do
            local unit = "raid" .. i
            if SafeUnitExists(unit) then
                callback(unit)
            end
        end
    elseif IsInGroup() then
        for i = 1, 4 do
            local unit = "party" .. i
            if SafeUnitExists(unit) then
                callback(unit)
            end
        end
    end
end

local function IsGroupTrackedUnit(unit)
    if issecretvalue(unit) or type(unit) ~= "string" then return false end

    if unit == "player" then return true end
    if unit:match("^party%d+$") then return true end
    if unit:match("^raid%d+$") then return true end
    return false
end

---------------------------------------------------------------------------
-- Aura scan on load/reload, group changes, and UNIT_AURA
---------------------------------------------------------------------------
function BuffTracker:ScanAllUnits()
    if not self.enabled then return end

    local seenUnits = {}
    local activeGuids = {}

    IterateGroupUnits(function(unit)
        local guid = SafeUnitGUID(unit)
        if not guid then return end

        seenUnits[guid] = true

        local exp, dur = TryReadPrescienceAura(unit)
        if exp then
            local uName = SafeUnitName(unit)
            local class = SafeUnitClass(unit)

            -- Detect if this is a newly appearing buff (not previously tracked)
            local isNew = not self.buffs[guid] or not self.buffs[guid].active

            local entry = self.buffs[guid]
            if not entry then
                entry = {}
                self.buffs[guid] = entry
            end

            entry.name = uName
            entry.class = class
            entry.role = SafeUnitRole(unit)
            entry.active = true
            entry.expirationTime = exp
            entry.duration = dur or FALLBACK_DURATION
            activeGuids[guid] = true

            dbg("Scan: Prescience found on " .. tostring(uName))

            -- Backup cast detection: if this buff just appeared, notify the
            -- charge tracker. Handles encounters where UNIT_SPELLCAST_SUCCEEDED
            -- returns a secret spellID so the cast event can't detect the cast.
            -- Skip during initial scan (login/reload) to avoid false decrements.
            if isNew and self.initialScanDone
                and ns.cdTracker and ns.cdTracker.NotifyBuffDetected then
                ns.cdTracker.NotifyBuffDetected()
                dbg("Scan: notified charge tracker of new buff on " .. tostring(uName))
            end
        end
    end)

    -- Remove entries that are gone, expired, or no longer in the group.
    for guid, entry in pairs(self.buffs) do
        if not seenUnits[guid] or not activeGuids[guid]
            or not entry.expirationTime or entry.expirationTime <= GetTime() then
            self.buffs[guid] = nil
        end
    end

    if not self.initialScanDone then
        self.initialScanDone = true
    end

    self:RefreshDisplay()
end

---------------------------------------------------------------------------
-- Get sorted list of active Prescience buffs
-- Returns: array of { guid, name, class, remaining, duration }
-- Sorted by remaining time ascending (shortest first)
---------------------------------------------------------------------------
function BuffTracker:GetActiveBuffs()
    local result = {}
    local now = GetTime()

    for guid, entry in pairs(self.buffs) do
        if entry.active then
            local remaining = entry.expirationTime and (entry.expirationTime - now) or 0

            if remaining > 0 then
                table.insert(result, {
                    guid = guid,
                    name = entry.name,
                    class = entry.class,
                    role = entry.role,
                    remaining = remaining,
                    duration = entry.duration or FALLBACK_DURATION,
                })
            else
                entry.active = false
                entry.expirationTime = nil
                entry.duration = nil
            end
        end
    end

    table.sort(result, function(a, b)
        return a.remaining < b.remaining
    end)

    return result
end

---------------------------------------------------------------------------
-- Resolve a player name to unit info for manual mode
---------------------------------------------------------------------------
local function ResolveManualTarget(targetName)
    if not targetName or targetName == "" then return nil end

    local function CheckUnit(unit)
        local name = SafeUnitName(unit)
        if name == targetName then
            return {
                guid = SafeUnitGUID(unit),
                name = name,
                class = SafeUnitClass(unit),
                role = SafeUnitRole(unit),
            }
        end
        return nil
    end

    -- Check the player first (self-cast in delves)
    if SafeUnitExists("player") then
        local result = CheckUnit("player")
        if result then return result end
    end

    if IsInRaid() then
        for i = 1, 40 do
            local unit = "raid" .. i
            if SafeUnitExists(unit) then
                local result = CheckUnit(unit)
                if result then return result end
            end
        end
    elseif IsInGroup() then
        for i = 1, 4 do
            local unit = "party" .. i
            if SafeUnitExists(unit) then
                local result = CheckUnit(unit)
                if result then return result end
            end
        end
    end

    -- Player not found in group — return name-only placeholder
    return { guid = nil, name = targetName, class = "UNKNOWN", role = "NONE" }
end

---------------------------------------------------------------------------
-- Auto-DPS: detect full 5-man group and identify non-player DPS targets
-- Returns: array of 2 { guid, name, class, role } tables, or nil
---------------------------------------------------------------------------
local function GetFiveManDPSTargets()
    if not ns.settings.autoDPS then return nil end
    if IsInRaid() then return nil end
    if not IsInGroup() then return nil end

    -- Count group size: player + party1-4
    local groupSize = 1
    for i = 1, 4 do
        if SafeUnitExists("party" .. i) then
            groupSize = groupSize + 1
        end
    end
    if groupSize ~= 5 then return nil end

    -- Collect non-player DPS
    local dpsTargets = {}
    for i = 1, 4 do
        local unit = "party" .. i
        if SafeUnitExists(unit) then
            local role = SafeUnitRole(unit)
            if role == "DAMAGER" then
                table.insert(dpsTargets, {
                    guid = SafeUnitGUID(unit),
                    name = SafeUnitName(unit),
                    class = SafeUnitClass(unit),
                    role = role,
                })
            end
        end
    end

    -- Need exactly 2 non-player DPS (aug evoker is the 3rd DPS = player)
    if #dpsTargets == 2 then
        return dpsTargets
    end

    return nil
end

---------------------------------------------------------------------------
-- Get display data based on target mode
-- In auto mode: returns active buffs sorted by remaining time.
--   If autoDPS is on in a full 5-man, pins slots 1-2 to the other DPS.
-- In manual mode: returns manual targets first (with or without buff),
--   then any additional buffs on other players (slot 3)
---------------------------------------------------------------------------
function BuffTracker:GetDisplayData()
    local activeBuffs = self:GetActiveBuffs()

    if ns.settings.targetMode ~= "manual" then
        -- Check for auto-DPS 5-man pinning
        local dpsTargets = GetFiveManDPSTargets()
        if dpsTargets then
            local result = {}
            local usedGUIDs = {}

            -- Slots 1 and 2: pinned DPS targets
            for slot = 1, 2 do
                local target = dpsTargets[slot]
                -- Check if this DPS has an active buff
                local found = false
                for _, buff in ipairs(activeBuffs) do
                    if buff.guid == target.guid then
                        -- Ensure role is populated on the buff entry
                        buff.role = buff.role or target.role
                        table.insert(result, buff)
                        usedGUIDs[buff.guid] = true
                        found = true
                        break
                    end
                end

                if not found then
                    -- DPS target doesn't have the buff — show as assigned
                    table.insert(result, {
                        guid = target.guid,
                        name = target.name,
                        class = target.class,
                        role = target.role,
                        remaining = 0,
                        duration = FALLBACK_DURATION,
                        assigned = true,
                    })
                    usedGUIDs[target.guid] = true
                end
            end

            -- Slot 3: any other active buff not already shown (e.g. on tank/healer/self)
            for _, buff in ipairs(activeBuffs) do
                if not usedGUIDs[buff.guid] then
                    table.insert(result, buff)
                    break
                end
            end

            return result
        end

        -- Normal auto mode — return active buffs as-is
        return activeBuffs
    end

    -- Manual mode
    local result = {}
    local usedGUIDs = {}
    local manualTargets = ns.settings.manualTargets or {}

    -- Slots 1 and 2: manual targets
    for slot = 1, 2 do
        local targetName = manualTargets[slot]
        if targetName and targetName ~= "" then
            -- Check if this player has an active buff
            local found = false
            for _, buff in ipairs(activeBuffs) do
                local buffShortName = buff.name and buff.name:match("^([^%-]+)") or ""
                if buffShortName == targetName then
                    table.insert(result, buff)
                    usedGUIDs[buff.guid] = true
                    found = true
                    break
                end
            end

            if not found then
                -- Player assigned but no buff — show as empty/assigned
                local info = ResolveManualTarget(targetName)
                table.insert(result, {
                    guid = info.guid,
                    name = info.name,
                    class = info.class,
                    role = info.role,
                    remaining = 0,
                    duration = FALLBACK_DURATION,
                    assigned = true,  -- flag for Frames to show as assigned but unbuffed
                })
                if info.guid then usedGUIDs[info.guid] = true end
            end
        else
            -- No assignment for this slot — empty placeholder
            table.insert(result, { empty = true })
        end
    end

    -- Slot 3: any other active buff not already shown
    for _, buff in ipairs(activeBuffs) do
        if not usedGUIDs[buff.guid] then
            table.insert(result, buff)
            break  -- only one extra slot
        end
    end

    return result
end

---------------------------------------------------------------------------
-- Event frame: safe events only; no COMBAT_LOG_EVENT_UNFILTERED registration.
---------------------------------------------------------------------------
local scanPending = false
local function ScheduleScan(delay)
    if scanPending then return end
    scanPending = true

    C_Timer.After(delay or 0.05, function()
        scanPending = false
        if BuffTracker.enabled then
            BuffTracker:ScanAllUnits()
        end
    end)
end

local eventFrame = CreateFrame("Frame")
eventFrame:SetScript("OnEvent", function(_, event, ...)
    if not BuffTracker.enabled then return end

    if event == "UNIT_AURA" then
        local unit = ...
        if IsGroupTrackedUnit(unit) then
            ScheduleScan(0.05)
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local unit, _, spellID = ...
        if not issecretvalue(unit) and unit == "player" and not issecretvalue(spellID) and spellID == CAST_ID then
            -- Aura application can land just after the cast event.
            ScheduleScan(0.10)
            C_Timer.After(0.35, function()
                if BuffTracker.enabled then
                    BuffTracker:ScanAllUnits()
                end
            end)
        end
    end
end)

eventFrame:RegisterEvent("UNIT_AURA")
eventFrame:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")

local timerFrame = CreateFrame("Frame")
local timerElapsed = 0

---------------------------------------------------------------------------
-- Timer management
---------------------------------------------------------------------------
function BuffTracker:StartTimer()
    if self.timerRunning then return end
    self.timerRunning = true
    timerFrame:SetScript("OnUpdate", function(_, dt)
        timerElapsed = timerElapsed + dt
        if timerElapsed < 0.1 then return end
        timerElapsed = 0
        BuffTracker:RefreshDisplay()
    end)
end

function BuffTracker:StopTimer()
    if not self.timerRunning then return end
    self.timerRunning = false
    timerFrame:SetScript("OnUpdate", nil)
end

---------------------------------------------------------------------------
-- Refresh the display frames
---------------------------------------------------------------------------
function BuffTracker:RefreshDisplay()
    local activeBuffs = self:GetActiveBuffs()
    local displayData = self:GetDisplayData()

    if #activeBuffs > 0 then
        self:StartTimer()
    else
        self:StopTimer()
    end

    if ns.UpdateTimerBars then
        ns:UpdateTimerBars(displayData)
    end
end

---------------------------------------------------------------------------
-- Enable / Disable
---------------------------------------------------------------------------
function BuffTracker:Enable()
    self.timerRunning = false
    self.enabled = true
    self:ScanAllUnits()
end

function BuffTracker:Disable()
    self.enabled = false
    self.initialScanDone = false
    self:StopTimer()
    wipe(self.buffs)
    self:RefreshDisplay()
end
