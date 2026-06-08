----------------------------------------------------------------------
-- MFR - Settings.lua
-- Settings panel UI: popup toggles, tooltip, LFG, minimap, data mgmt
----------------------------------------------------------------------
local ADDON_NAME, MFR = ...

local FRAME_WIDTH = 460
local FRAME_HEIGHT = 540
local PADDING = 16
local SECTION_SPACING = 18
local ROW_HEIGHT = 24

----------------------------------------------------------------------
-- Helpers: create UI controls
----------------------------------------------------------------------

-- Section header
local function CreateSectionHeader(parent, text, yOffset)
    local header = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    header:SetPoint("TOPLEFT", PADDING, yOffset)
    header:SetText("|cffFFD640" .. text .. "|r")

    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -2)
    line:SetPoint("RIGHT", parent, "RIGHT", -PADDING, 0)
    line:SetColorTexture(0.3, 0.5, 0.7, 0.5)

    return header, -14 -- extra offset consumed by header+line
end

-- Checkbox
local function CreateCheckbox(parent, label, yOffset, settingKey, tooltipText)
    local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    check:SetSize(24, 24)
    check:SetPoint("TOPLEFT", PADDING + 8, yOffset)

    local text = check:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("LEFT", check, "RIGHT", 4, 0)
    text:SetText(label)

    check.settingKey = settingKey
    check.labelText = text

    if tooltipText then
        check:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(label, 1, 1, 1)
            GameTooltip:AddLine(tooltipText, nil, nil, nil, true)
            GameTooltip:Show()
        end)
        check:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end

    return check
end

-- Slider with value label
local function CreateSlider(parent, label, yOffset, minVal, maxVal, step, settingKey, formatFunc)
    local container = CreateFrame("Frame", nil, parent)
    container:SetSize(FRAME_WIDTH - (PADDING * 2) - 40, 44)
    container:SetPoint("TOPLEFT", PADDING + 8, yOffset)

    local nameText = container:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    nameText:SetPoint("TOPLEFT", 0, 0)
    nameText:SetText(label)

    local valueText = container:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    valueText:SetPoint("TOPRIGHT", 0, 0)

    local slider = CreateFrame("Slider", nil, container, "OptionsSliderTemplate")
    slider:SetPoint("TOPLEFT", 4, -16)
    slider:SetPoint("TOPRIGHT", -4, -16)
    slider:SetHeight(16)
    slider:SetMinMaxValues(minVal, maxVal)
    slider:SetValueStep(step)
    slider:SetObeyStepOnDrag(true)

    -- Hide the default low/high text
    slider.Low:SetText("")
    slider.High:SetText("")
    slider.Text:SetText("")

    slider.settingKey = settingKey

    formatFunc = formatFunc or function(v) return tostring(v) end

    slider:SetScript("OnValueChanged", function(self, value)
        value = math.floor(value / step + 0.5) * step
        valueText:SetText(formatFunc(value))
        self._currentValue = value
    end)

    container.slider = slider
    container.valueText = valueText

    return container
end

----------------------------------------------------------------------
-- Build the settings frame
----------------------------------------------------------------------

local function CreateSettingsFrame()
    local frame = CreateFrame("Frame", "MFRSettingsFrame", UIParent, "BackdropTemplate")
    frame:SetSize(FRAME_WIDTH, FRAME_HEIGHT)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetFrameLevel(50)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetClampedToScreen(true)

    frame:SetBackdrop({
        bgFile   = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile     = true, tileSize = 32, edgeSize = 32,
        insets   = { left = 8, right = 8, top = 8, bottom = 8 },
    })
    frame:SetBackdropColor(0.08, 0.08, 0.12, 0.95)

    tinsert(UISpecialFrames, "MFRSettingsFrame")

    -- Click-outside-to-close overlay
    frame.overlay = MFR:CreateClickOutsideOverlay(frame)

    frame:SetScript("OnShow", function(self)
        if self.overlay then self.overlay:Show() end
    end)
    frame:SetScript("OnHide", function(self)
        if self.overlay then self.overlay:Hide() end
    end)

    -- Title
    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -16)
    title:SetText("|cffFFD640MythicFriendRater|r - Settings")

    -- Version
    local ver = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ver:SetPoint("TOPRIGHT", -16, -18)
    ver:SetText("v" .. MFR.VERSION)

    -- Close button
    local closeBtn = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", -4, -4)

    -- Scrollable content area
    local scrollFrame = CreateFrame("ScrollFrame", "MFRSettingsScroll", frame, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", 8, -40)
    scrollFrame:SetPoint("BOTTOMRIGHT", -28, 48)

    local content = CreateFrame("Frame", nil, scrollFrame)
    content:SetSize(FRAME_WIDTH - 48, 850) -- tall enough for all settings
    scrollFrame:SetScrollChild(content)

    frame.content = content
    frame.controls = {} -- keyed list of all setting controls

    local y = -4

    ------------------------------------------------------------------
    -- Section: Rating Popup
    ------------------------------------------------------------------
    local _, hOff = CreateSectionHeader(content, "Rating Popup", y)
    y = y + hOff - 6

    -- Master toggle
    local autoPrompt = CreateCheckbox(content, "Show rating popup after runs", y, "autoPromptAfterRun",
        "When enabled, a compact rating popup appears after completing content. Disable to never see the popup.")
    frame.controls.autoPromptAfterRun = autoPrompt
    y = y - ROW_HEIGHT - 2

    -- Per-environment checkboxes
    local envLabel = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    envLabel:SetPoint("TOPLEFT", PADDING + 36, y)
    envLabel:SetText("|cffaaaaaaShow popup for:|r")
    y = y - ROW_HEIGHT + 4

    frame.controls.popupEnvs = {}
    for _, envKey in ipairs(MFR.ENV_LIST) do
        local info = MFR.ENV_DISPLAY[envKey]
        local colorLabel = MFR:ColorText(info.label, info.color.r, info.color.g, info.color.b)
        local cb = CreateCheckbox(content, colorLabel, y, nil,
            "Show the rating popup after " .. info.label .. " runs.")
        cb:SetPoint("TOPLEFT", PADDING + 36, y)
        frame.controls.popupEnvs[envKey] = cb
        y = y - ROW_HEIGHT + 4
    end

    y = y - 4

    -- Popup delay slider
    local delaySlider = CreateSlider(content, "Popup Delay", y, 1, 10, 1, "popupDelay",
        function(v) return v .. " seconds" end)
    frame.controls.popupDelay = delaySlider
    y = y - 52

    ------------------------------------------------------------------
    -- Section: Tooltip Display
    ------------------------------------------------------------------
    local _, hOff2 = CreateSectionHeader(content, "Tooltip Display", y)
    y = y + hOff2 - 6

    local tooltipCheck = CreateCheckbox(content, "Show MFR data in player tooltips", y, "showTooltipInfo",
        "Inject rating, status, and run info into the GameTooltip when hovering over players.")
    frame.controls.showTooltipInfo = tooltipCheck
    y = y - ROW_HEIGHT - 2

    ------------------------------------------------------------------
    -- Section: LFG Integration
    ------------------------------------------------------------------
    local _, hOff3 = CreateSectionHeader(content, "LFG Integration", y)
    y = y + hOff3 - 6

    local lfgCheck = CreateCheckbox(content, "Show MFR indicators on LFG applicants", y, "showLFGIndicators",
        "Adds colored borders and rating text on Group Finder applicant entries. Disable if you encounter taint errors.")
    frame.controls.showLFGIndicators = lfgCheck
    y = y - ROW_HEIGHT - 2

    ------------------------------------------------------------------
    -- Section: Rating Notifications
    ------------------------------------------------------------------
    local _, hOffN = CreateSectionHeader(content, "Rating Notifications", y)
    y = y + hOffN - 6

    local notifDesc = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    notifDesc:SetPoint("TOPLEFT", PADDING + 8, y)
    notifDesc:SetPoint("RIGHT", content, "RIGHT", -PADDING, 0)
    notifDesc:SetJustifyH("LEFT")
    notifDesc:SetWordWrap(true)
    notifDesc:SetText("|cffff9900Off by default. Whispers a short message to players you rate 5"
        .. " stars or favorite, using your character name. 24-hour cooldown per player.|r")
    y = y - 32

    local notifMaster = CreateCheckbox(content, "Send notification whisper to rated players", y, "sendRatingNotification",
        "Master switch. When enabled, a whisper is sent when you give 5 stars or favorite a player. OFF by default.")
    frame.controls.sendRatingNotification = notifMaster
    y = y - ROW_HEIGHT - 2

    local notifFivestar = CreateCheckbox(content, "Notify on 5-star rating", y, "notifyOnFiveStar",
        "Send a whisper when you give a player exactly 5 stars.")
    notifFivestar:SetPoint("TOPLEFT", PADDING + 36, y)
    frame.controls.notifyOnFiveStar = notifFivestar
    y = y - ROW_HEIGHT + 4

    local notifFav = CreateCheckbox(content, "Notify when favoriting a player", y, "notifyOnFavorite",
        "Send a whisper when you mark a player as a Favorite.")
    notifFav:SetPoint("TOPLEFT", PADDING + 36, y)
    frame.controls.notifyOnFavorite = notifFav
    y = y - ROW_HEIGHT - 4

    ------------------------------------------------------------------
    -- Section: Minimap Button
    ------------------------------------------------------------------
    local _, hOff4 = CreateSectionHeader(content, "Minimap Button", y)
    y = y + hOff4 - 6

    local minimapCheck = CreateCheckbox(content, "Show minimap button", y, nil,
        "Toggle the MFR minimap button on or off.")
    frame.controls.showMinimapButton = minimapCheck
    y = y - ROW_HEIGHT - 2

    ------------------------------------------------------------------
    -- Section: Data Management
    ------------------------------------------------------------------
    local _, hOff5 = CreateSectionHeader(content, "Data Management", y)
    y = y + hOff5 - 6

    -- Prune explanation
    local pruneDesc = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    pruneDesc:SetPoint("TOPLEFT", PADDING + 8, y)
    pruneDesc:SetPoint("RIGHT", content, "RIGHT", -PADDING, 0)
    pruneDesc:SetJustifyH("LEFT")
    pruneDesc:SetWordWrap(true)
    pruneDesc:SetText("|cffaaaaaaFavorited, blacklisted, and rated players are kept indefinitely. "
        .. "Unrated players with no status are automatically removed after the configured number of days.|r")
    y = y - 36

    -- Prune days slider
    local pruneSlider = CreateSlider(content, "Remove unrated players after", y, 1, 90, 1, "pruneUnratedDays",
        function(v)
            if v == 1 then return "1 day"
            else return v .. " days" end
        end)
    frame.controls.pruneUnratedDays = pruneSlider
    y = y - 56

    -- Stats text
    frame.statsText = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.statsText:SetPoint("TOPLEFT", PADDING + 8, y)
    frame.statsText:SetPoint("RIGHT", content, "RIGHT", -PADDING, 0)
    frame.statsText:SetJustifyH("LEFT")
    frame.statsText:SetWordWrap(true)
    y = y - 36

    -- Action buttons
    local exportBtn = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
    exportBtn:SetSize(120, 26)
    exportBtn:SetPoint("TOPLEFT", PADDING + 8, y)
    exportBtn:SetText("Export Data")
    exportBtn:SetScript("OnClick", function() MFR:ShowExportFrame() end)

    local importBtn = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
    importBtn:SetSize(120, 26)
    importBtn:SetPoint("LEFT", exportBtn, "RIGHT", 8, 0)
    importBtn:SetText("Import Data")
    importBtn:SetScript("OnClick", function() MFR:ShowImportFrame() end)

    y = y - 34

    -- Purge now button
    local purgeBtn = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
    purgeBtn:SetSize(160, 26)
    purgeBtn:SetPoint("TOPLEFT", PADDING + 8, y)
    purgeBtn:SetText("Purge Old Data Now")
    purgeBtn:SetScript("OnClick", function()
        StaticPopup_Show("MFR_CONFIRM_PURGE")
    end)
    y = y - 34

    -- Resize content to fit
    content:SetHeight(math.abs(y) + 20)

    ------------------------------------------------------------------
    -- Bottom bar: Save / Defaults / Close
    ------------------------------------------------------------------

    local saveBtn = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    saveBtn:SetSize(100, 26)
    saveBtn:SetPoint("BOTTOMRIGHT", -16, 14)
    saveBtn:SetText("Save")
    saveBtn:SetScript("OnClick", function()
        MFR:SaveSettings()
        MFR:Print("Settings saved.")
        frame:Hide()
    end)

    local defaultsBtn = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    defaultsBtn:SetSize(120, 26)
    defaultsBtn:SetPoint("BOTTOMLEFT", 16, 14)
    defaultsBtn:SetText("Reset Defaults")
    defaultsBtn:SetScript("OnClick", function()
        StaticPopup_Show("MFR_CONFIRM_DEFAULTS")
    end)

    frame:Hide()
    return frame
end

----------------------------------------------------------------------
-- Static popup dialogs
----------------------------------------------------------------------

StaticPopupDialogs["MFR_CONFIRM_PURGE"] = {
    text = "Remove all unrated, non-favorited, non-blacklisted players older than the configured threshold?\n\nThis cannot be undone.",
    button1 = "Purge",
    button2 = "Cancel",
    OnAccept = function()
        local removed = MFR:PruneOldPlayers(true)
        MFR:Print(string.format("Purged %d old player entries.", removed))
        MFR:RefreshSettingsStats()
        MFR:RefreshMainFrame()
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

StaticPopupDialogs["MFR_CONFIRM_DEFAULTS"] = {
    text = "Reset all MFR settings to their defaults?\n\nThis will not delete player data.",
    button1 = "Reset",
    button2 = "Cancel",
    OnAccept = function()
        MFR:ResetSettingsToDefaults()
        MFR:LoadSettingsIntoControls()
        MFR:Print("Settings reset to defaults.")
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

----------------------------------------------------------------------
-- Load settings values into UI controls
----------------------------------------------------------------------

function MFR:LoadSettingsIntoControls()
    local f = self.settingsFrame
    if not f then return end
    local s = self.db.settings

    -- Checkboxes with direct settingKey
    f.controls.autoPromptAfterRun:SetChecked(s.autoPromptAfterRun)
    f.controls.showTooltipInfo:SetChecked(s.showTooltipInfo)
    f.controls.showLFGIndicators:SetChecked(s.showLFGIndicators)

    -- Per-env popup checkboxes
    local popupEnvs = s.popupEnvironments or {}
    for envKey, cb in pairs(f.controls.popupEnvs) do
        -- Default to true if not yet set
        local val = popupEnvs[envKey]
        if val == nil then val = true end
        cb:SetChecked(val)
    end

    -- Popup delay slider (SetValue triggers OnValueChanged which sets the text)
    local delay = s.popupDelay or 3
    f.controls.popupDelay.slider:SetValue(delay)

    -- Minimap button
    local minimapHidden = MFRMinimapIconDB and MFRMinimapIconDB.hide
    f.controls.showMinimapButton:SetChecked(not minimapHidden)

    -- Rating notifications
    f.controls.sendRatingNotification:SetChecked(s.sendRatingNotification and true or false)
    f.controls.notifyOnFiveStar:SetChecked(s.notifyOnFiveStar ~= false)
    f.controls.notifyOnFavorite:SetChecked(s.notifyOnFavorite ~= false)

    -- Prune slider
    local pruneDays = s.pruneUnratedDays or 10
    f.controls.pruneUnratedDays.slider:SetValue(pruneDays)

    -- Stats
    self:RefreshSettingsStats()
end

----------------------------------------------------------------------
-- Save controls back to DB
----------------------------------------------------------------------

function MFR:SaveSettings()
    local f = self.settingsFrame
    if not f then return end
    local s = self.db.settings

    s.autoPromptAfterRun = f.controls.autoPromptAfterRun:GetChecked() and true or false
    s.showTooltipInfo    = f.controls.showTooltipInfo:GetChecked() and true or false
    s.showLFGIndicators  = f.controls.showLFGIndicators:GetChecked() and true or false

    -- Per-env popups
    if not s.popupEnvironments then s.popupEnvironments = {} end
    for envKey, cb in pairs(f.controls.popupEnvs) do
        s.popupEnvironments[envKey] = cb:GetChecked() and true or false
    end

    -- Popup delay
    s.popupDelay = f.controls.popupDelay.slider._currentValue or f.controls.popupDelay.slider:GetValue()

    -- Prune days
    s.pruneUnratedDays = f.controls.pruneUnratedDays.slider._currentValue or f.controls.pruneUnratedDays.slider:GetValue()

    -- Rating notifications
    s.sendRatingNotification = f.controls.sendRatingNotification:GetChecked() and true or false
    s.notifyOnFiveStar       = f.controls.notifyOnFiveStar:GetChecked() and true or false
    s.notifyOnFavorite       = f.controls.notifyOnFavorite:GetChecked() and true or false

    -- Minimap button (sync with LibDBIcon)
    local showMinimap = f.controls.showMinimapButton:GetChecked()
    local ldbi = LibStub("LibDBIcon-1.0", true)
    if ldbi then
        MFRMinimapIconDB = MFRMinimapIconDB or {}
        if showMinimap then
            MFRMinimapIconDB.hide = false
            ldbi:Show("MythicFriendRater")
        else
            MFRMinimapIconDB.hide = true
            ldbi:Hide("MythicFriendRater")
        end
    end
end

----------------------------------------------------------------------
-- Refresh stats display
----------------------------------------------------------------------

function MFR:RefreshSettingsStats()
    local f = self.settingsFrame
    if not f or not f.statsText then return end

    local totalPlayers = 0
    local totalEntries = 0
    local favCount = 0
    local blCount = 0
    local ratedCount = 0
    local unratedCount = 0

    for _, player in pairs(self.db.players) do
        totalPlayers = totalPlayers + 1
        if player.environments then
            for _, envData in pairs(player.environments) do
                totalEntries = totalEntries + 1
                if envData.status == MFR.STATUS.FAVORITE then
                    favCount = favCount + 1
                elseif envData.status == MFR.STATUS.BLACKLIST then
                    blCount = blCount + 1
                end
                if envData.rating and envData.rating > 0 then
                    ratedCount = ratedCount + 1
                else
                    unratedCount = unratedCount + 1
                end
            end
        end
    end

    f.statsText:SetText(string.format(
        "|cffffffffDatabase:|r %d players, %d entries\n"
        .. "|cff33ee33Favorites:|r %d  |cffee3333Blacklisted:|r %d  "
        .. "|cffffcc00Rated:|r %d  |cffaaaaaaUnrated:|r %d",
        totalPlayers, totalEntries,
        favCount, blCount, ratedCount, unratedCount
    ))
end

----------------------------------------------------------------------
-- Show / Toggle
----------------------------------------------------------------------

function MFR:ShowSettings()
    if not self.settingsFrame then
        self.settingsFrame = CreateSettingsFrame()
    end

    self:LoadSettingsIntoControls()
    self.settingsFrame:Show()
end

function MFR:ToggleSettings()
    if self.settingsFrame and self.settingsFrame:IsShown() then
        self.settingsFrame:Hide()
    else
        self:ShowSettings()
    end
end
