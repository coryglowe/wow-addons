----------------------------------------------------------------------
-- MFR - LFGIntegration.lua
-- Hooks into LFG tooltips, applicant frames, and search results to
-- show ratings, favorite/blacklist status, and run history
----------------------------------------------------------------------
local ADDON_NAME, MFR = ...

----------------------------------------------------------------------
-- Shared helpers
----------------------------------------------------------------------

-- Parse a "Name-Realm" string into (name, realm) components
local function ParseNameRealm(fullName)
    if not fullName or fullName == "" then return nil, nil end
    local name, realm = fullName:match("^(.+)-(.+)$")
    if not name then
        name = fullName
        realm = GetNormalizedRealmName()
    end
    return name, realm
end

-- Apply overlay + rating text to a button frame based on MFR player data.
-- Creates the child textures/fontstrings on first call, reuses on subsequent.
local function ApplyMFROverlay(button, player)
    -- Create overlay texture if needed
    if not button._mfrOverlay then
        button._mfrOverlay = button:CreateTexture(nil, "OVERLAY")
        button._mfrOverlay:SetPoint("TOPLEFT", 1, -1)
        button._mfrOverlay:SetPoint("BOTTOMLEFT", 1, 1)
        button._mfrOverlay:SetWidth(4)
    end

    -- Create rating text if needed
    if not button._mfrRatingText then
        button._mfrRatingText = button:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    end
    -- Always reapply anchor (upper-right, above role icons, in line with title)
    button._mfrRatingText:ClearAllPoints()
    button._mfrRatingText:SetPoint("TOPRIGHT", -8, -4)

    local bestEnvData = MFR:GetBestEnvData(player)

    if bestEnvData then
        if bestEnvData.status == MFR.STATUS.BLACKLIST then
            button._mfrOverlay:SetColorTexture(0.9, 0.1, 0.1, 0.8)
            button._mfrOverlay:Show()
        elseif bestEnvData.status == MFR.STATUS.FAVORITE then
            button._mfrOverlay:SetColorTexture(0.1, 0.9, 0.1, 0.8)
            button._mfrOverlay:Show()
        elseif bestEnvData.rating then
            button._mfrOverlay:SetColorTexture(1.0, 0.84, 0.25, 0.5)
            button._mfrOverlay:Show()
        else
            button._mfrOverlay:Hide()
        end

        if bestEnvData.rating then
            button._mfrRatingText:SetText(MFR:GetStarString(bestEnvData.rating))
            button._mfrRatingText:Show()
        else
            button._mfrRatingText:Hide()
        end
    else
        button._mfrOverlay:Hide()
        button._mfrRatingText:Hide()
    end
end

-- Clear overlay + rating text on a button (when no MFR data exists)
local function ClearMFROverlay(button)
    if button._mfrOverlay then button._mfrOverlay:Hide() end
    if button._mfrRatingText then button._mfrRatingText:Hide() end
end

-- Role display order for tooltip lines
local ROLE_DISPLAY_ORDER = { "TANK", "HEALER", "DAMAGER" }
local ROLE_LABELS = { TANK = "Tank", HEALER = "Healer", DAMAGER = "DPS" }

-- Build an inline texture escape string for a role icon (14px)
-- Format: |Tpath:h:w:xOff:yOff:dimX:dimY:left:right:top:bottom|t
local ROLE_ICON_TEXCOORDS_256 = {
    TANK    = "0:76:88:164",
    HEALER  = "80:156:0:76",
    DAMAGER = "80:156:88:164",
}

local function GetRoleIconString(role)
    local coords = ROLE_ICON_TEXCOORDS_256[role]
    if not coords then return "" end
    return "|TInterface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES:14:14:0:0:256:256:" .. coords .. "|t"
end

-- Build a roles display string from stored roles
-- queuedRoles (optional): highlights which role the applicant queued as
local function BuildRolesString(storedRoles, queuedRoles)
    if not storedRoles then return nil end

    local parts = {}
    for _, roleKey in ipairs(ROLE_DISPLAY_ORDER) do
        if storedRoles[roleKey] then
            local icon = GetRoleIconString(roleKey)
            local label = ROLE_LABELS[roleKey]
            if queuedRoles and queuedRoles[roleKey] then
                -- Queued role: bright white label
                table.insert(parts, icon .. " " .. label)
            elseif queuedRoles then
                -- Stored but not queued: gray label
                table.insert(parts, icon .. " |cff666666" .. label .. "|r")
            else
                -- No queue info: normal gray label
                table.insert(parts, icon .. " " .. label)
            end
        end
    end

    if #parts == 0 then return nil end
    return table.concat(parts, "  ")
end

-- Append MFR data lines to GameTooltip for a given player
-- queuedRoles (optional): table of { TANK=true, ... } from applicant data
local function AppendMFRTooltipLines(player, displayName, queuedRoles)
    if not player or not player.environments then return false end

    local hasData = false
    for _ in pairs(player.environments) do hasData = true; break end
    if not hasData then return false end

    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("|cffFFD640[MFR]|r " .. (displayName or ""))

    for env, envData in pairs(player.environments) do
        local envLabel = MFR:GetEnvLabel(env)
        local ratingStr = envData.rating and MFR:GetStarString(envData.rating) or "Unrated"
        local statusInfo = MFR.STATUS_DISPLAY[envData.status]
        local statusStr = ""
        if envData.status ~= MFR.STATUS.NEUTRAL and statusInfo then
            statusStr = " " .. MFR:ColorText(statusInfo.label, statusInfo.color.r, statusInfo.color.g, statusInfo.color.b)
        end
        GameTooltip:AddLine("  " .. envLabel .. ": " .. ratingStr .. statusStr)

        -- Roles line with inline icons
        local rolesStr = BuildRolesString(envData.roles, queuedRoles)
        if rolesStr then
            GameTooltip:AddLine("    Roles: " .. rolesStr, 0.7, 0.7, 0.7)
        end

        if envData.timesRun and envData.timesRun > 0 then
            GameTooltip:AddLine("    Runs: " .. tostring(envData.timesRun), 0.5, 0.5, 0.5)
        end
        if envData.highestKeyTogether and envData.highestKeyTogether > 0 then
            GameTooltip:AddLine("    Best key: |cffFFD640+" .. envData.highestKeyTogether .. "|r", 0.5, 0.5, 0.5)
        end
    end

    GameTooltip:Show()
    return true
end

----------------------------------------------------------------------
-- Tooltip hook - inject MFR data into player tooltips
-- Pure OnUpdate approach: runs every frame, synchronously checks if
-- MFR lines are present, adds them if missing. No C_Timer.After(0)
-- means no 1-frame gap = no flicker. OnUpdate runs outside the
-- secure execution context so pcall-wrapped API calls are safe.
----------------------------------------------------------------------

-- Helper: scan tooltip lines for our [MFR] marker
-- Note: tooltip text may be a "secret string" in secure/tainted contexts
-- (e.g. LFG UI). Secret strings cannot be indexed with :find() etc.
-- We pcall both GetText and string.find to safely skip those lines.
local function TooltipHasMFRLines(tooltip)
    for i = 1, tooltip:NumLines() do
        local line = _G["GameTooltipTextLeft" .. i]
        if line then
            local ok, text = pcall(line.GetText, line)
            if ok and text then
                local ok2, found = pcall(string.find, text, "%[MFR%]")
                if ok2 and found then
                    return true
                end
            end
        end
    end
    return false
end

-- Core logic: add MFR lines if we have data and they aren't already present
local function AddMFRToTooltip(tooltip)
    if not MFR.db or not MFR.db.settings.showTooltipInfo then return end
    if not tooltip:IsShown() then return end

    local ok1, _, unit = pcall(tooltip.GetUnit, tooltip)
    if not ok1 or not unit then return end

    local ok2, isPlayer = pcall(UnitIsPlayer, unit)
    if not ok2 or not isPlayer then return end

    local ok3, name = pcall(GetUnitName, unit, false)
    if not ok3 or not name then return end

    local ok4, realm = pcall(function() return select(2, UnitFullName(unit)) end)
    if not ok4 then return end
    if not realm or realm == "" then
        realm = GetNormalizedRealmName()
    end

    local key = MFR:PlayerKey(name, realm)
    local player = MFR:GetPlayerByKey(key)
    if not player or not player.environments then return end

    local hasData = false
    for _ in pairs(player.environments) do hasData = true; break end
    if not hasData then return end

    -- Already present — nothing to do
    if TooltipHasMFRLines(tooltip) then return end

    tooltip:AddLine(" ")
    tooltip:AddLine("|cffFFD640[MFR]|r")

    for env, envData in pairs(player.environments) do
        local envLabel = MFR:GetEnvLabel(env)
        local ratingStr = envData.rating and MFR:GetStarString(envData.rating) or "Unrated"
        local statusInfo = MFR.STATUS_DISPLAY[envData.status]
        local statusStr = ""
        if envData.status ~= MFR.STATUS.NEUTRAL and statusInfo then
            statusStr = " - " .. MFR:ColorText(statusInfo.label, statusInfo.color.r, statusInfo.color.g, statusInfo.color.b)
        end

        tooltip:AddLine(envLabel .. ": " .. ratingStr .. statusStr)

        local rolesStr = BuildRolesString(envData.roles)
        if rolesStr then
            tooltip:AddLine("  Roles: " .. rolesStr, 0.7, 0.7, 0.7)
        end

        if envData.timesRun and envData.timesRun > 0 then
            tooltip:AddLine("  Runs: " .. tostring(envData.timesRun), 0.6, 0.6, 0.6)
        end
        if envData.highestKeyTogether and envData.highestKeyTogether > 0 then
            tooltip:AddLine("  Best key: |cffFFD640+" .. envData.highestKeyTogether .. "|r", 0.6, 0.6, 0.6)
        end
        if envData.notes and envData.notes ~= "" then
            local truncNotes = envData.notes
            if #truncNotes > 40 then truncNotes = truncNotes:sub(1, 40) .. "..." end
            tooltip:AddLine("  Note: " .. truncNotes, 0.9, 0.9, 0.7, true)
        end
    end

    tooltip:Show()
end

-- Single OnUpdate hook: fires every frame, catches both unit-frame
-- hovers and world-mouseover hovers with zero delay.
GameTooltip:HookScript("OnUpdate", function(tooltip)
    AddMFRToTooltip(tooltip)
end)

----------------------------------------------------------------------
-- LFG Applicant Tooltip Enhancement
-- Hooks the tooltip shown when hovering over applicants in the
-- Group Finder (LFGListApplicationViewer)
----------------------------------------------------------------------

local function HookLFGTooltips()
    -- The LFG applicant entries use GameTooltip; we augment based on
    -- the name shown. The entry frames are created dynamically by
    -- LFGListApplicationViewer. We hook SetUnit isn't reliable here
    -- since these are applicant data, not units. Instead we hook the
    -- tooltip show and check for applicant context.

    -- Hook the LFG applicant entry OnEnter to inject data
    if not LFGListFrame then return end

    local function HookApplicantEntry(entry)
        if entry._mfrApplicantHooked then return end
        entry._mfrApplicantHooked = true

        entry:HookScript("OnEnter", function(self)
            -- Try to get applicant info
            local applicantID = self.applicantID
            if not applicantID then return end
            if not MFR.db or not MFR.db.settings.showLFGIndicators then return end

            local info = C_LFGList.GetApplicantInfo(applicantID)
            if not info then return end

            for i = 1, info.numMembers do
                -- GetApplicantMemberInfo returns:
                -- name, class, localizedClass, level, itemLevel, honorLevel,
                -- tank, healer, damage, assignedRole, ...
                local name, _, _, _, _, _, tank, healer, damage = C_LFGList.GetApplicantMemberInfo(applicantID, i)
                if name then
                    local shortName, realm = ParseNameRealm(name)
                    if shortName then
                        local key = MFR:PlayerKey(shortName, realm)
                        local player = MFR:GetPlayerByKey(key)
                        local queuedRoles = {}
                        if tank then queuedRoles.TANK = true end
                        if healer then queuedRoles.HEALER = true end
                        if damage then queuedRoles.DAMAGER = true end
                        AppendMFRTooltipLines(player, shortName, queuedRoles)
                    end
                end
            end
        end)
    end

    -- Hook into the applicant viewer update cycle to catch new entries
    if LFGListFrame.ApplicationViewer then
        hooksecurefunc("LFGListApplicationViewer_UpdateResults", function(self)
            local buttons = self.ScrollBox and self.ScrollBox.GetFrames and self.ScrollBox:GetFrames()
            if buttons then
                for _, button in pairs(buttons) do
                    HookApplicantEntry(button)
                end
            end
        end)
    end
end

----------------------------------------------------------------------
-- LFG Applicant Visual Indicators
-- Adds colored border/icon overlays on applicant entries for
-- players we have rated, favorited, or blacklisted
----------------------------------------------------------------------

local function UpdateApplicantVisuals()
    if not MFR.db or not MFR.db.settings.showLFGIndicators then return end
    if not LFGListFrame or not LFGListFrame.ApplicationViewer then return end

    local viewer = LFGListFrame.ApplicationViewer
    if not viewer.ScrollBox then return end

    local buttons = viewer.ScrollBox.GetFrames and viewer.ScrollBox:GetFrames()
    if not buttons then return end

    for _, button in pairs(buttons) do
        local applicantID = button.applicantID
        if applicantID then
            local info = C_LFGList.GetApplicantInfo(applicantID)
            if info then
                -- Check first member (multi-member groups are rarer in M+)
                local name = C_LFGList.GetApplicantMemberInfo(applicantID, 1)
                if name then
                    local shortName, realm = ParseNameRealm(name)
                    if shortName then
                        local key = MFR:PlayerKey(shortName, realm)
                        local player = MFR:GetPlayerByKey(key)
                        if player then
                            ApplyMFROverlay(button, player)
                        else
                            ClearMFROverlay(button)
                        end
                    else
                        ClearMFROverlay(button)
                    end
                else
                    ClearMFROverlay(button)
                end
            end
        end
    end
end

----------------------------------------------------------------------
-- LFG Search Result Visual Indicators
-- When browsing groups to apply to, shows colored sidebar + star
-- rating on listings whose leaders you have MFR data for.
-- Green = favorite, Red = blacklisted, Blue = rated
----------------------------------------------------------------------

-- Look up MFR player data for a search result's leader
local function GetSearchResultLeaderData(resultID)
    if not resultID then return nil, nil, nil end

    local ok, info = pcall(C_LFGList.GetSearchResultInfo, resultID)
    if not ok or not info then return nil, nil, nil end

    -- leaderName may be a tainted secret string in BG/PvP contexts.
    -- Wrap the access and comparison in pcall to avoid taint errors.
    local leaderName
    local ok2 = pcall(function()
        local raw = info.leaderName
        if raw ~= "" then leaderName = raw end
    end)
    if not ok2 or not leaderName then return nil, nil, nil end

    local shortName, realm = ParseNameRealm(leaderName)
    if not shortName then return nil, nil, nil end

    local key = MFR:PlayerKey(shortName, realm)
    local player = MFR:GetPlayerByKey(key)

    return player, shortName, key
end

-- Get the resultID from a search entry frame (tries multiple approaches
-- since the property name may vary between WoW versions)
local function GetEntryResultID(entry)
    -- Direct property (most common in Blizzard's LFGList code)
    if entry.resultID then return entry.resultID end

    -- Alternative property name
    if entry.searchResultID then return entry.searchResultID end

    -- DataProvider element data approach (ScrollBox pattern)
    if entry.GetElementData then
        local ok, data = pcall(entry.GetElementData, entry)
        if ok and data then
            if type(data) == "number" then return data end
            if type(data) == "table" then
                return data.resultID or data.searchResultID or data[1]
            end
        end
    end

    return nil
end

-- Apply MFR overlay to a single search result entry frame
local function UpdateSearchEntryOverlay(entry)
    if not MFR.db or not MFR.db.settings.showLFGIndicators then
        ClearMFROverlay(entry)
        return
    end

    local resultID = GetEntryResultID(entry)
    if not resultID then
        ClearMFROverlay(entry)
        return
    end

    local player = GetSearchResultLeaderData(resultID)
    if player then
        ApplyMFROverlay(entry, player)
    else
        ClearMFROverlay(entry)
    end
end

-- Hook OnEnter on a search entry to inject MFR tooltip data about the leader
local function HookSearchEntryTooltip(entry)
    if entry._mfrSearchHooked then return end
    entry._mfrSearchHooked = true

    entry:HookScript("OnEnter", function(self)
        if not MFR.db or not MFR.db.settings.showTooltipInfo then return end

        local resultID = GetEntryResultID(self)
        if not resultID then return end

        local player, shortName = GetSearchResultLeaderData(resultID)
        if player then
            -- Check if we already have MFR lines (from the OnUpdate tooltip hook)
            if not TooltipHasMFRLines(GameTooltip) then
                AppendMFRTooltipLines(player, shortName)
            end
        end
    end)
end

-- Iterate visible search entry frames and update overlays + tooltip hooks
local function RefreshSearchEntryFrames()
    if not LFGListFrame or not LFGListFrame.SearchPanel then return end
    local scrollBox = LFGListFrame.SearchPanel.ScrollBox
    if not scrollBox then return end

    -- Try GetFrames() first, then ForEachFrame()
    local frames = scrollBox.GetFrames and scrollBox:GetFrames()
    if frames then
        for _, entry in pairs(frames) do
            pcall(UpdateSearchEntryOverlay, entry)
            pcall(HookSearchEntryTooltip, entry)
        end
    elseif scrollBox.ForEachFrame then
        pcall(scrollBox.ForEachFrame, scrollBox, function(entry)
            pcall(UpdateSearchEntryOverlay, entry)
            pcall(HookSearchEntryTooltip, entry)
        end)
    end
end

-- Hook LFGListSearchEntry_Update (called per-entry by the ScrollBox
-- initializer when search results are rendered). This is the cleanest
-- hook point — fires exactly once per visible entry on each refresh.
local function HookSearchEntryUpdate()
    -- LFGListSearchEntry_Update is a global function in Blizzard's
    -- GroupFinder code. It receives (self) where self is the entry frame.
    if type(LFGListSearchEntry_Update) ~= "function" then return false end

    hooksecurefunc("LFGListSearchEntry_Update", function(self)
        -- self is the search entry button; resultID should be set by
        -- the time our post-hook runs
        pcall(UpdateSearchEntryOverlay, self)
        pcall(HookSearchEntryTooltip, self)
    end)

    return true
end

-- Fallback: if LFGListSearchEntry_Update doesn't exist as a global,
-- hook LFGListSearchPanel_UpdateResults and iterate visible frames
local function HookSearchPanelFallback()
    if type(LFGListSearchPanel_UpdateResults) ~= "function" then return false end

    hooksecurefunc("LFGListSearchPanel_UpdateResults", function(self)
        -- Slight delay to let the ScrollBox finish rendering
        C_Timer.After(0.05, RefreshSearchEntryFrames)
    end)

    return true
end

-- Set up all search panel hooks
local function InitSearchHooks()
    -- Try the per-entry hook first (cleanest), fall back to panel-level
    if not HookSearchEntryUpdate() then
        HookSearchPanelFallback()
    end
end

----------------------------------------------------------------------
-- Initialize LFG hooks (called after PLAYER_LOGIN)
----------------------------------------------------------------------

function MFR:InitLFGHooks()
    -- Applicant-side event hooks (for group leaders reviewing applicants)
    local applicantFrame = CreateFrame("Frame")
    applicantFrame:RegisterEvent("LFG_LIST_APPLICATION_STATUS_UPDATED")
    applicantFrame:RegisterEvent("LFG_LIST_APPLICANT_LIST_UPDATED")
    applicantFrame:RegisterEvent("LFG_LIST_APPLICANT_UPDATED")

    applicantFrame:SetScript("OnEvent", function()
        C_Timer.After(0.1, UpdateApplicantVisuals)
    end)

    -- Search-side event hooks (for players browsing groups)
    local searchFrame = CreateFrame("Frame")
    searchFrame:RegisterEvent("LFG_LIST_SEARCH_RESULTS_RECEIVED")
    searchFrame:RegisterEvent("LFG_LIST_SEARCH_RESULT_UPDATED")

    searchFrame:SetScript("OnEvent", function()
        -- When new search results arrive, the ScrollBox will re-render
        -- entries via LFGListSearchEntry_Update. Our hooksecurefunc will
        -- fire automatically. But for the fallback path or edge cases,
        -- also do a manual sweep after a brief delay.
        C_Timer.After(0.2, RefreshSearchEntryFrames)
    end)

    -- Defer hook setup until LFG frames are loaded
    C_Timer.After(2, function()
        pcall(HookLFGTooltips)
        pcall(InitSearchHooks)
    end)
end
