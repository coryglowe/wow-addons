----------------------------------------------------------------------
-- MFR - GroupCheck.lua
-- "Group Check" panel: scans the current party/raid and shows which
-- members are already in the MFR database, with their ratings, status,
-- and environment data at a glance.
-- Access: /mfr group, or the "Group Check" button on the main frame.
----------------------------------------------------------------------
local ADDON_NAME, MFR = ...

local GC_WIDTH = 420
local GC_ROW_HEIGHT = 26
local GC_ENV_BADGE_WIDTH = 54
local GC_ENV_BADGE_HEIGHT = 18
local GC_PADDING = 12
local GC_MAX_VISIBLE_HEIGHT = 440  -- max content area before panel stops growing

----------------------------------------------------------------------
-- Gather group/raid members and match against DB
----------------------------------------------------------------------

local function ScanGroup()
    local myName = UnitName("player")
    local myRealm = GetNormalizedRealmName()
    local members = {}

    local numMembers = GetNumGroupMembers()
    if numMembers == 0 then return members end

    local isRaid = IsInRaid()
    local prefix = isRaid and "raid" or "party"
    local maxIdx = isRaid and numMembers or (numMembers - 1)

    -- Also include non-raid party members; for party we iterate 1..n-1 plus "player"
    local units = {}
    if not isRaid then
        table.insert(units, "player")
    end
    for i = 1, maxIdx do
        table.insert(units, prefix .. i)
    end

    for _, unit in ipairs(units) do
        if UnitExists(unit) and UnitIsPlayer(unit) then
            local name = GetUnitName(unit, false)
            local realm = select(2, UnitFullName(unit))
            if not realm or realm == "" then realm = GetNormalizedRealmName() end
            if name then
                name = name:gsub(" ?%(%*%)", "")
            end
            local _, classToken = UnitClass(unit)
            local role = MFR:GetUnitRole(unit)

            local isSelf = (name == myName and realm == myRealm)
            if not isSelf and name then
                local key = MFR:PlayerKey(name, realm)
                local player = MFR:GetPlayerByKey(key)

                -- Collect all env data for this player
                local envEntries = {}
                if player and player.environments then
                    for env, envData in pairs(player.environments) do
                        table.insert(envEntries, {
                            env     = env,
                            envData = envData,
                        })
                    end
                    -- Sort envs in display order
                    local ENV_ORDER = {}
                    for i, k in ipairs(MFR.ENV_LIST) do ENV_ORDER[k] = i end
                    table.sort(envEntries, function(a, b)
                        return (ENV_ORDER[a.env] or 99) < (ENV_ORDER[b.env] or 99)
                    end)
                end

                table.insert(members, {
                    name       = name,
                    realm      = realm,
                    class      = classToken or "UNKNOWN",
                    role       = role,
                    key        = key,
                    player     = player,       -- nil if not in DB
                    envEntries = envEntries,    -- {} if not in DB
                })
            end
        end
    end

    -- Sort: known players first (with any env data), then unknown.
    -- Within each bucket: Tank > Healer > DPS, then alphabetical.
    local ROLE_ORDER = { TANK = 1, HEALER = 2, DAMAGER = 3 }
    table.sort(members, function(a, b)
        local aKnown = #a.envEntries > 0 and 0 or 1
        local bKnown = #b.envEntries > 0 and 0 or 1
        if aKnown ~= bKnown then return aKnown < bKnown end
        local ra = ROLE_ORDER[a.role] or 4
        local rb = ROLE_ORDER[b.role] or 4
        if ra ~= rb then return ra < rb end
        return (a.name or ""):lower() < (b.name or ""):lower()
    end)

    return members
end

----------------------------------------------------------------------
-- Build (or rebuild) the panel content
----------------------------------------------------------------------

local function ClearContent(panel)
    if panel._rows then
        for _, row in ipairs(panel._rows) do
            row:Hide()
            row:SetParent(nil)
        end
    end
    panel._rows = {}
end

local function BuildContent(panel)
    local content = panel.content
    ClearContent(panel)

    local members = ScanGroup()
    local knownCount = 0
    for _, m in ipairs(members) do
        if #m.envEntries > 0 then knownCount = knownCount + 1 end
    end

    -- Summary line
    panel.summaryText:SetText(string.format(
        "|cffFFD640%d|r of |cffFFD640%d|r group members found in MFR",
        knownCount, #members
    ))

    if #members == 0 then
        panel.emptyText:SetText("You are not in a group.")
        panel.emptyText:Show()
        content:SetHeight(40)
        return
    elseif knownCount == 0 then
        panel.emptyText:SetText("No group members found in your MFR database.")
        panel.emptyText:Show()
        content:SetHeight(40)
        return
    else
        panel.emptyText:Hide()
    end

    local yOffset = 0
    local contentWidth = GC_WIDTH - (GC_PADDING * 2) - 18  -- account for scrollbar

    for idx, m in ipairs(members) do
        local hasData = #m.envEntries > 0

        local row = CreateFrame("Frame", nil, content)
        row:SetSize(contentWidth, GC_ROW_HEIGHT)
        row:SetPoint("TOPLEFT", 0, -yOffset)
        table.insert(panel._rows, row)

        -- Alternating background
        local bg = row:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()

        -- Tint known vs unknown
        if not hasData then
            bg:SetColorTexture(0.08, 0.08, 0.08, 0.3)
        elseif idx % 2 == 0 then
            bg:SetColorTexture(0.12, 0.12, 0.18, 0.5)
        else
            bg:SetColorTexture(0.08, 0.08, 0.14, 0.3)
        end

        -- Role icon
        local roleIcon = row:CreateTexture(nil, "ARTWORK")
        roleIcon:SetSize(14, 14)
        roleIcon:SetPoint("LEFT", 2, 0)
        if m.role and MFR.ROLE_TEXCOORDS[m.role] then
            MFR:SetRoleIcon(roleIcon, m.role)
        else
            roleIcon:Hide()
        end

        -- Name
        local nameText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        nameText:SetPoint("LEFT", 20, 0)
        nameText:SetWidth(100)
        nameText:SetJustifyH("LEFT")
        nameText:SetWordWrap(false)

        if hasData then
            nameText:SetText(MFR:ClassColorText(m.name, m.class))
        else
            nameText:SetText("|cff555555" .. m.name .. "|r")
        end

        -- Environment badges (only for known players)
        if hasData then
            local badgeX = 124
            for _, entry in ipairs(m.envEntries) do
                local envInfo = MFR.ENV_DISPLAY[entry.env]
                if envInfo then
                    local badge = CreateFrame("Frame", nil, row, "BackdropTemplate")
                    badge:SetSize(GC_ENV_BADGE_WIDTH, GC_ENV_BADGE_HEIGHT)
                    badge:SetPoint("LEFT", badgeX, 0)
                    badge:SetBackdrop({
                        bgFile   = "Interface\\Buttons\\WHITE8x8",
                        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                        tile     = true, tileSize = 16, edgeSize = 8,
                        insets   = { left = 2, right = 2, top = 2, bottom = 2 },
                    })

                    -- Tint badge background by status
                    local ed = entry.envData
                    if ed.status == MFR.STATUS.FAVORITE then
                        badge:SetBackdropColor(0.05, 0.18, 0.05, 0.8)
                        badge:SetBackdropBorderColor(0.2, 0.7, 0.2, 0.6)
                    elseif ed.status == MFR.STATUS.BLACKLIST then
                        badge:SetBackdropColor(0.22, 0.04, 0.04, 0.8)
                        badge:SetBackdropBorderColor(0.7, 0.2, 0.2, 0.6)
                    else
                        badge:SetBackdropColor(0.10, 0.10, 0.14, 0.8)
                        badge:SetBackdropBorderColor(0.3, 0.3, 0.4, 0.5)
                    end

                    -- Env label
                    local envLabel = badge:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
                    envLabel:SetPoint("LEFT", 3, 0)
                    envLabel:SetText(MFR:ColorText(envInfo.label, envInfo.color.r, envInfo.color.g, envInfo.color.b))

                    -- Compact star display (if rated)
                    if ed.rating and ed.rating > 0 then
                        local starStr = MFR:GetStarString(ed.rating)
                        local ratingText = badge:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
                        ratingText:SetPoint("RIGHT", -2, 0)
                        ratingText:SetText(starStr)
                    end

                    -- Status indicator icon (small, to the right of env label)
                    if ed.status == MFR.STATUS.FAVORITE or ed.status == MFR.STATUS.BLACKLIST then
                        local statusIcon = badge:CreateTexture(nil, "OVERLAY")
                        statusIcon:SetSize(10, 10)
                        statusIcon:SetPoint("RIGHT", -2, 0)
                        MFR:SetStatusIcon(statusIcon, ed.status)
                    end

                    -- Tooltip on badge hover
                    badge:EnableMouse(true)
                    local capturedKey = m.key
                    local capturedEnv = entry.env
                    badge:SetScript("OnEnter", function(self)
                        GameTooltip:SetOwner(self, "ANCHOR_TOP")
                        GameTooltip:SetText(MFR:ClassColorText(m.name, m.class) .. " " .. MFR:GetEnvLabel(entry.env))
                        local ed2 = entry.envData
                        if ed2.rating and ed2.rating > 0 then
                            local r, g, b = MFR:GetRatingColor(ed2.rating)
                            GameTooltip:AddLine("Rating: " .. MFR:GetStarString(ed2.rating), r, g, b)
                        end
                        local statusInfo = MFR.STATUS_DISPLAY[ed2.status]
                        if ed2.status ~= MFR.STATUS.NEUTRAL and statusInfo then
                            GameTooltip:AddLine(statusInfo.label, statusInfo.color.r, statusInfo.color.g, statusInfo.color.b)
                        end
                        if ed2.timesRun and ed2.timesRun > 0 then
                            GameTooltip:AddLine("Runs together: " .. ed2.timesRun, 0.7, 0.7, 0.7)
                        end
                        if ed2.highestKeyTogether and ed2.highestKeyTogether > 0 then
                            GameTooltip:AddLine("Best key: +" .. ed2.highestKeyTogether, 1.0, 0.84, 0.25)
                        end
                        if ed2.notes and ed2.notes ~= "" then
                            GameTooltip:AddLine("Notes: " .. ed2.notes, 0.9, 0.9, 0.7, true)
                        end
                        GameTooltip:AddLine(" ")
                        GameTooltip:AddLine("|cff888888Click to view details|r")
                        GameTooltip:Show()
                    end)
                    badge:SetScript("OnLeave", function() GameTooltip:Hide() end)
                    badge:SetScript("OnMouseDown", function()
                        if not MFR.mainFrame or not MFR.mainFrame:IsShown() then
                            MFR:ToggleMainFrame()
                        end
                        MFR:ShowPlayerDetail(capturedKey, capturedEnv)
                    end)

                    badgeX = badgeX + GC_ENV_BADGE_WIDTH + 3
                end
            end
        else
            -- Dimmed "not tracked" indicator
            local dimText = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            dimText:SetPoint("LEFT", 124, 0)
            dimText:SetText("|cff444444—|r")
        end

        yOffset = yOffset + GC_ROW_HEIGHT
    end

    content:SetHeight(math.max(yOffset, 1))

    -- Resize the panel to fit content, capped at max
    local contentAreaHeight = math.min(yOffset, GC_MAX_VISIBLE_HEIGHT)
    local totalHeight = contentAreaHeight + 70  -- title + summary + padding
    panel:SetHeight(totalHeight)
end

----------------------------------------------------------------------
-- Create the Group Check panel (lazy)
----------------------------------------------------------------------

local function CreateGroupCheckPanel()
    local panel = CreateFrame("Frame", "MFRGroupCheckPanel", UIParent, "BackdropTemplate")
    panel:SetSize(GC_WIDTH, 200)
    panel:SetPoint("CENTER", 0, 50)
    panel:SetFrameStrata("DIALOG")
    panel:SetFrameLevel(50)
    panel:SetMovable(true)
    panel:EnableMouse(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", panel.StartMoving)
    panel:SetScript("OnDragStop", panel.StopMovingOrSizing)
    panel:SetClampedToScreen(true)

    panel:SetBackdrop({
        bgFile   = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile     = true, tileSize = 32, edgeSize = 32,
        insets   = { left = 8, right = 8, top = 8, bottom = 8 },
    })
    panel:SetBackdropColor(0.06, 0.06, 0.10, 0.97)

    tinsert(UISpecialFrames, "MFRGroupCheckPanel")

    -- Click-outside overlay
    panel.overlay = MFR:CreateClickOutsideOverlay(panel)

    panel:SetScript("OnShow", function(self)
        if self.overlay then self.overlay:Show() end
    end)
    panel:SetScript("OnHide", function(self)
        if self.overlay then self.overlay:Hide() end
    end)

    -- Close button
    local closeBtn = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", -4, -4)

    -- Title
    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("|cffFFD640Group Check|r")

    -- Refresh button
    local refreshBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    refreshBtn:SetSize(70, 20)
    refreshBtn:SetPoint("LEFT", title, "RIGHT", 10, 0)
    refreshBtn:SetText("Refresh")
    refreshBtn:SetScript("OnClick", function()
        BuildContent(panel)
    end)
    refreshBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Re-scan group members", 0.8, 0.8, 0.8)
        GameTooltip:Show()
    end)
    refreshBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- Summary text
    panel.summaryText = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.summaryText:SetPoint("TOPLEFT", 16, -38)

    -- Scroll frame for content
    local scrollFrame = CreateFrame("ScrollFrame", "MFRGroupCheckScroll", panel, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", GC_PADDING, -54)
    scrollFrame:SetPoint("BOTTOMRIGHT", -GC_PADDING - 16, GC_PADDING)

    local content = CreateFrame("Frame", nil, scrollFrame)
    content:SetWidth(GC_WIDTH - (GC_PADDING * 2) - 18)
    content:SetHeight(1)
    scrollFrame:SetScrollChild(content)

    panel.scrollFrame = scrollFrame
    panel.content = content
    panel._rows = {}

    -- Empty text (hidden by default)
    panel.emptyText = content:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    panel.emptyText:SetPoint("TOP", 0, -10)
    panel.emptyText:SetJustifyH("CENTER")
    panel.emptyText:Hide()

    panel:Hide()
    return panel
end

----------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------

function MFR:ShowGroupCheck()
    if not self.groupCheckPanel then
        self.groupCheckPanel = CreateGroupCheckPanel()
    end

    BuildContent(self.groupCheckPanel)
    self.groupCheckPanel:Show()
end

function MFR:ToggleGroupCheck()
    if self.groupCheckPanel and self.groupCheckPanel:IsShown() then
        self.groupCheckPanel:Hide()
    else
        self:ShowGroupCheck()
    end
end
