--[[
    GearSim - StatWeights.lua
    Custom stat weight editor panel.
    Allows creating, saving, loading, and resetting stat weight profiles.
    Persists via GearSimDB.savedWeights / GearSimDB.activeWeightSet.
    12.0 compatible.
]]

GearSim = GearSim or {}

local ACCENT_R, ACCENT_G, ACCENT_B = 0.0, 0.7, 1.0
local PANEL_WIDTH = 300
local PANEL_HEIGHT = 430
local PADDING = 12

-------------------------------------------------------------------------------
-- Initialize saved weight data
-------------------------------------------------------------------------------
function GearSim:InitWeights()
    if not GearSimDB then GearSimDB = {} end
    if not GearSimDB.savedWeights then GearSimDB.savedWeights = {} end
    if not GearSimDB.activeWeightSet then GearSimDB.activeWeightSet = "default" end
end

-------------------------------------------------------------------------------
-- Get the active stat weights (returns overrides or nil for defaults)
-------------------------------------------------------------------------------
function GearSim:GetActiveWeights()
    self:InitWeights()
    local name = GearSimDB.activeWeightSet
    if name == "default" or not name then return nil end
    return GearSimDB.savedWeights[name]
end

-------------------------------------------------------------------------------
-- Save a weight set
-------------------------------------------------------------------------------
function GearSim:SaveWeightSet(name, weights)
    self:InitWeights()
    GearSimDB.savedWeights[name] = {
        primaryCoeff = weights.primaryCoeff or 5.0,
        critValue    = weights.critValue or 1.0,
        hasteValue   = weights.hasteValue or 1.0,
        masteryValue = weights.masteryValue or 1.0,
        versValue    = weights.versValue or 1.0,
    }
    self:Print("Saved weight set: " .. name)
end

function GearSim:DeleteWeightSet(name)
    self:InitWeights()
    if GearSimDB.savedWeights[name] then
        GearSimDB.savedWeights[name] = nil
        if GearSimDB.activeWeightSet == name then
            GearSimDB.activeWeightSet = "default"
        end
        self:Print("Deleted weight set: " .. name)
    end
end

function GearSim:ActivateWeightSet(name)
    self:InitWeights()
    GearSimDB.activeWeightSet = name
    -- Re-run sim if panel is open
    if self.frame and self.frame:IsShown() then
        self.lastResult = nil
        local result = self:RunSim()
        self:UpdateUI(result)
    end
end

-------------------------------------------------------------------------------
-- Create the stat weights editor panel
-------------------------------------------------------------------------------
function GearSim:CreateWeightsPanel()
    if self.weightsFrame then return end

    local f = CreateFrame("Frame", "GearSimWeightsFrame", UIParent)
    f:SetSize(PANEL_WIDTH, PANEL_HEIGHT)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)

    -- Position next to main panel if it exists
    if self.frame then
        f:SetPoint("TOPLEFT", self.frame, "TOPRIGHT", 4, 0)
    else
        f:SetPoint("CENTER")
    end

    -- Background
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.08, 0.08, 0.12, 0.95)

    -- Borders
    for _, info in ipairs({
        {"TOPLEFT","TOPRIGHT",true,1,0.8}, {"BOTTOMLEFT","BOTTOMRIGHT",true,1,0.4},
        {"TOPLEFT","BOTTOMLEFT",false,1,0.6}, {"TOPRIGHT","BOTTOMRIGHT",false,1,0.6},
    }) do
        local b = f:CreateTexture(nil, "BORDER")
        b:SetPoint(info[1]); b:SetPoint(info[2])
        if info[3] then b:SetHeight(info[4]) else b:SetWidth(info[4]) end
        b:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, info[5])
    end

    -- Title bar
    local titleBG = f:CreateTexture(nil, "ARTWORK")
    titleBG:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
    titleBG:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -1)
    titleBG:SetHeight(28)
    titleBG:SetColorTexture(0.12, 0.12, 0.18, 1.0)

    local title = f:CreateFontString(nil, "OVERLAY")
    title:SetFontObject(GameFontNormalLarge)
    title:SetPoint("LEFT", titleBG, "LEFT", PADDING, 0)
    title:SetText("Stat Weights")
    title:SetTextColor(ACCENT_R, ACCENT_G, ACCENT_B, 1.0)

    -- Close button
    local closeBtn = CreateFrame("Button", nil, f)
    closeBtn:SetSize(20, 20)
    closeBtn:SetPoint("RIGHT", titleBG, "RIGHT", -4, 0)
    closeBtn:SetScript("OnClick", function() f:Hide() end)
    local closeTxt = closeBtn:CreateFontString(nil, "OVERLAY")
    closeTxt:SetFontObject(GameFontNormalLarge)
    closeTxt:SetPoint("CENTER"); closeTxt:SetText("x")
    closeTxt:SetTextColor(0.7, 0.7, 0.7, 1.0)
    closeBtn:SetScript("OnEnter", function() closeTxt:SetTextColor(1, 0.3, 0.3, 1) end)
    closeBtn:SetScript("OnLeave", function() closeTxt:SetTextColor(0.7, 0.7, 0.7, 1) end)

    local y = -36

    ---------------------------------------------------------------------------
    -- Preset dropdown
    ---------------------------------------------------------------------------
    local presetLabel = f:CreateFontString(nil, "OVERLAY")
    presetLabel:SetFontObject(GameFontNormal)
    presetLabel:SetPoint("TOPLEFT", f, "TOPLEFT", PADDING, y)
    presetLabel:SetText("PRESETS")
    presetLabel:SetTextColor(ACCENT_R, ACCENT_G, ACCENT_B, 0.8)
    y = y - 20

    -- Active weight set display
    self.activeWeightLabel = f:CreateFontString(nil, "OVERLAY")
    self.activeWeightLabel:SetFontObject(GameFontHighlightSmall)
    self.activeWeightLabel:SetPoint("TOPLEFT", f, "TOPLEFT", PADDING, y)
    self.activeWeightLabel:SetText("Active: Default (spec profile)")
    self.activeWeightLabel:SetTextColor(0.7, 0.7, 0.7, 1.0)
    y = y - 22

    -- Preset buttons row
    local presetBtnWidth = (PANEL_WIDTH - PADDING * 2 - 8) / 3

    local defaultBtn = self:CreateSmallButton(f, "Default", presetBtnWidth, PADDING, y)
    defaultBtn:SetScript("OnClick", function()
        self:ActivateWeightSet("default")
        self:LoadWeightsIntoEditor()
        self:Print("Using default spec weights.")
    end)

    local specBtn = self:CreateSmallButton(f, "Spec", presetBtnWidth, PADDING + presetBtnWidth + 4, y)
    specBtn:SetScript("OnClick", function()
        local profile = self:GetActiveProfile()
        local coeff = self:GetModeCoeff(profile)
        local critW, hasteW, masteryW, versW = profile.critValue, profile.hasteValue, profile.masteryValue, profile.versValue
        if self.simMode == "hps" then
            critW, hasteW, masteryW, versW = profile.healCritValue, profile.healHasteValue, profile.healMasteryValue, profile.healVersValue
        end
        self.weightEditors.primary:SetText(string.format("%.2f", coeff))
        self.weightEditors.crit:SetText(string.format("%.2f", critW))
        self.weightEditors.haste:SetText(string.format("%.2f", hasteW))
        self.weightEditors.mastery:SetText(string.format("%.2f", masteryW))
        self.weightEditors.vers:SetText(string.format("%.2f", versW))
    end)

    local evenBtn = self:CreateSmallButton(f, "Even", presetBtnWidth, PADDING + (presetBtnWidth + 4) * 2, y)
    evenBtn:SetScript("OnClick", function()
        local profile = self:GetActiveProfile()
        local coeff = self:GetModeCoeff(profile)
        self.weightEditors.primary:SetText(string.format("%.2f", coeff))
        self.weightEditors.crit:SetText("1.00")
        self.weightEditors.haste:SetText("1.00")
        self.weightEditors.mastery:SetText("1.00")
        self.weightEditors.vers:SetText("1.00")
    end)

    y = y - 30

    ---------------------------------------------------------------------------
    -- Saved weight sets list
    ---------------------------------------------------------------------------
    local savedLabel = f:CreateFontString(nil, "OVERLAY")
    savedLabel:SetFontObject(GameFontNormal)
    savedLabel:SetPoint("TOPLEFT", f, "TOPLEFT", PADDING, y)
    savedLabel:SetText("SAVED SETS")
    savedLabel:SetTextColor(ACCENT_R, ACCENT_G, ACCENT_B, 0.8)
    y = y - 20

    -- Scrollable saved sets area (up to 4 visible)
    self.savedSetButtons = {}
    for i = 1, 4 do
        local row = CreateFrame("Button", nil, f)
        row:SetSize(PANEL_WIDTH - PADDING * 2, 20)
        row:SetPoint("TOPLEFT", f, "TOPLEFT", PADDING, y)

        local rowBG = row:CreateTexture(nil, "BACKGROUND")
        rowBG:SetAllPoints(); rowBG:SetColorTexture(0.12, 0.12, 0.18, 0.8)
        row.bg = rowBG

        local rowName = row:CreateFontString(nil, "OVERLAY")
        rowName:SetFontObject(GameFontHighlightSmall)
        rowName:SetPoint("LEFT", 4, 0)
        rowName:SetTextColor(0.8, 0.8, 0.8, 1.0)
        row.nameLabel = rowName

        -- Load button
        local loadBtn = CreateFrame("Button", nil, row)
        loadBtn:SetSize(36, 16)
        loadBtn:SetPoint("RIGHT", row, "RIGHT", -40, 0)
        local loadTxt = loadBtn:CreateFontString(nil, "OVERLAY")
        loadTxt:SetFontObject(GameFontNormalSmall); loadTxt:SetPoint("CENTER")
        loadTxt:SetText("Load"); loadTxt:SetTextColor(ACCENT_R, ACCENT_G, ACCENT_B, 1.0)
        row.loadBtn = loadBtn; row.loadTxt = loadTxt

        -- Delete button
        local delBtn = CreateFrame("Button", nil, row)
        delBtn:SetSize(20, 16)
        delBtn:SetPoint("RIGHT", row, "RIGHT", -4, 0)
        local delTxt = delBtn:CreateFontString(nil, "OVERLAY")
        delTxt:SetFontObject(GameFontNormalSmall); delTxt:SetPoint("CENTER")
        delTxt:SetText("X"); delTxt:SetTextColor(0.8, 0.3, 0.3, 1.0)
        row.delBtn = delBtn; row.delTxt = delTxt

        row:Hide()
        self.savedSetButtons[i] = row
        y = y - 22
    end

    -- "No saved sets" placeholder
    self.noSavedLabel = f:CreateFontString(nil, "OVERLAY")
    self.noSavedLabel:SetFontObject(GameFontNormalSmall)
    self.noSavedLabel:SetPoint("TOPLEFT", f, "TOPLEFT", PADDING, y + 22 * 4)
    self.noSavedLabel:SetText("No saved weight sets")
    self.noSavedLabel:SetTextColor(0.5, 0.5, 0.5, 1.0)

    y = y - 8

    ---------------------------------------------------------------------------
    -- Weight editors
    ---------------------------------------------------------------------------
    local editLabel = f:CreateFontString(nil, "OVERLAY")
    editLabel:SetFontObject(GameFontNormal)
    editLabel:SetPoint("TOPLEFT", f, "TOPLEFT", PADDING, y)
    editLabel:SetText("EDIT WEIGHTS")
    editLabel:SetTextColor(ACCENT_R, ACCENT_G, ACCENT_B, 0.8)
    y = y - 22

    self.weightEditors = {}
    self.primaryStatLabel = nil  -- will track the label for dynamic updates
    local statLabels = {
        { key = "primary", label = "Primary Stat" },
        { key = "crit",    label = "Critical Strike" },
        { key = "haste",   label = "Haste" },
        { key = "mastery", label = "Mastery" },
        { key = "vers",    label = "Versatility" },
    }

    for _, stat in ipairs(statLabels) do
        local lbl = f:CreateFontString(nil, "OVERLAY")
        lbl:SetFontObject(GameFontNormalSmall)
        lbl:SetPoint("TOPLEFT", f, "TOPLEFT", PADDING, y)
        lbl:SetTextColor(0.75, 0.75, 0.75, 1.0)

        if stat.key == "primary" then
            -- Dynamic: show actual primary stat name
            local profile = self:GetActiveProfile()
            lbl:SetText(self:GetStatName(profile.primaryStat) .. " (Primary)")
            self.primaryStatLabel = lbl
        else
            lbl:SetText(stat.label)
        end

        local editBox = CreateFrame("EditBox", "GearSimWeight_" .. stat.key, f)
        editBox:SetSize(60, 20)
        editBox:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PADDING, y + 2)
        editBox:SetFontObject(GameFontHighlightSmall)
        editBox:SetAutoFocus(false)
        editBox:SetNumeric(false)
        editBox:SetMaxLetters(6)
        editBox:SetText("1.00")
        editBox:SetTextColor(1, 1, 1, 1.0)

        -- EditBox background
        local ebBG = editBox:CreateTexture(nil, "BACKGROUND")
        ebBG:SetAllPoints()
        ebBG:SetColorTexture(0.15, 0.15, 0.2, 1.0)

        -- EditBox border
        local ebBorder = editBox:CreateTexture(nil, "BORDER")
        ebBorder:SetPoint("TOPLEFT", -1, 1)
        ebBorder:SetPoint("BOTTOMRIGHT", 1, -1)
        ebBorder:SetColorTexture(0.3, 0.3, 0.4, 0.5)

        editBox:SetTextInsets(4, 4, 0, 0)
        editBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        editBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

        self.weightEditors[stat.key] = editBox
        y = y - 24
    end

    y = y - 8

    ---------------------------------------------------------------------------
    -- Save name field + Save button
    ---------------------------------------------------------------------------
    local saveLabel = f:CreateFontString(nil, "OVERLAY")
    saveLabel:SetFontObject(GameFontNormalSmall)
    saveLabel:SetPoint("TOPLEFT", f, "TOPLEFT", PADDING, y)
    saveLabel:SetText("Save as:")
    saveLabel:SetTextColor(0.75, 0.75, 0.75, 1.0)

    local nameBox = CreateFrame("EditBox", "GearSimWeightName", f)
    nameBox:SetSize(120, 20)
    nameBox:SetPoint("LEFT", saveLabel, "RIGHT", 8, 0)
    nameBox:SetFontObject(GameFontHighlightSmall)
    nameBox:SetAutoFocus(false)
    nameBox:SetMaxLetters(30)
    nameBox:SetText("")
    nameBox:SetTextColor(1, 1, 1, 1.0)

    local nameBG = nameBox:CreateTexture(nil, "BACKGROUND")
    nameBG:SetAllPoints(); nameBG:SetColorTexture(0.15, 0.15, 0.2, 1.0)
    local nameBorder = nameBox:CreateTexture(nil, "BORDER")
    nameBorder:SetPoint("TOPLEFT", -1, 1); nameBorder:SetPoint("BOTTOMRIGHT", 1, -1)
    nameBorder:SetColorTexture(0.3, 0.3, 0.4, 0.5)
    nameBox:SetTextInsets(4, 4, 0, 0)
    nameBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    nameBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    self.weightNameBox = nameBox

    y = y - 28

    -- Save + Apply buttons
    local halfWidth = (PANEL_WIDTH - PADDING * 2 - 4) / 2

    local saveBtn = self:CreateSmallButton(f, "Save & Apply", halfWidth, PADDING, y)
    saveBtn:SetScript("OnClick", function()
        local name = self.weightNameBox:GetText():trim()
        if name == "" then
            self:Print("Enter a name for this weight set.")
            return
        end
        if name == "default" then
            self:Print("Cannot use 'default' as a name.")
            return
        end
        local weights = self:ReadEditorWeights()
        self:SaveWeightSet(name, weights)
        self:ActivateWeightSet(name)
        self:RefreshSavedSetsList()
        self:LoadWeightsIntoEditor()
    end)

    local applyBtn = self:CreateSmallButton(f, "Apply (no save)", halfWidth, PADDING + halfWidth + 4, y)
    applyBtn:SetScript("OnClick", function()
        local weights = self:ReadEditorWeights()
        -- Save as a temporary set
        self:SaveWeightSet("_temp_", weights)
        self:ActivateWeightSet("_temp_")
        self:LoadWeightsIntoEditor()
    end)

    y = y - 30

    -- Final height
    f:SetHeight(math.abs(y) + 10)

    self.weightsFrame = f
    f:Hide()
end

-------------------------------------------------------------------------------
-- Small button helper (used for presets, save, etc.)
-------------------------------------------------------------------------------
function GearSim:CreateSmallButton(parent, text, width, x, y)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(width, 20)
    btn:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)

    local btnBG = btn:CreateTexture(nil, "BACKGROUND")
    btnBG:SetAllPoints(); btnBG:SetColorTexture(0.15, 0.15, 0.2, 0.8)

    local btnBorder = btn:CreateTexture(nil, "BORDER")
    btnBorder:SetPoint("TOPLEFT", -1, 1); btnBorder:SetPoint("BOTTOMRIGHT", 1, -1)
    btnBorder:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 0.3)

    local btnTxt = btn:CreateFontString(nil, "OVERLAY")
    btnTxt:SetFontObject(GameFontNormalSmall); btnTxt:SetPoint("CENTER")
    btnTxt:SetText(text); btnTxt:SetTextColor(ACCENT_R, ACCENT_G, ACCENT_B, 1.0)

    btn:SetScript("OnEnter", function()
        btnBG:SetColorTexture(ACCENT_R * 0.2, ACCENT_G * 0.2, ACCENT_B * 0.2, 1.0)
    end)
    btn:SetScript("OnLeave", function()
        btnBG:SetColorTexture(0.15, 0.15, 0.2, 0.8)
    end)

    return btn
end

-------------------------------------------------------------------------------
-- Read weight values from the editor fields
-------------------------------------------------------------------------------
function GearSim:ReadEditorWeights()
    local function readVal(key)
        local text = self.weightEditors[key]:GetText()
        local num = tonumber(text)
        if not num or num < 0 then return 1.0 end
        return num
    end
    return {
        primaryCoeff = readVal("primary"),
        critValue    = readVal("crit"),
        hasteValue   = readVal("haste"),
        masteryValue = readVal("mastery"),
        versValue    = readVal("vers"),
    }
end

-------------------------------------------------------------------------------
-- Load current active weights into editor fields
-------------------------------------------------------------------------------
function GearSim:LoadWeightsIntoEditor()
    if not self.weightsFrame then return end

    local activeName = GearSimDB.activeWeightSet or "default"
    local w = self:GetActiveWeights()

    if w then
        self.weightEditors.primary:SetText(string.format("%.2f", w.primaryCoeff or 5.0))
        self.weightEditors.crit:SetText(string.format("%.2f", w.critValue or 1.0))
        self.weightEditors.haste:SetText(string.format("%.2f", w.hasteValue or 1.0))
        self.weightEditors.mastery:SetText(string.format("%.2f", w.masteryValue or 1.0))
        self.weightEditors.vers:SetText(string.format("%.2f", w.versValue or 1.0))
        local displayName = (activeName == "_temp_") and "Unsaved" or activeName
        self.activeWeightLabel:SetText("Active: " .. displayName)
        self.activeWeightLabel:SetTextColor(ACCENT_R, ACCENT_G, ACCENT_B, 1.0)
    else
        -- Load spec defaults
        local profile = self:GetActiveProfile()
        local coeff = self:GetModeCoeff(profile)
        local critW, hasteW, masteryW, versW = profile.critValue, profile.hasteValue, profile.masteryValue, profile.versValue
        if self.simMode == "hps" then
            critW, hasteW, masteryW, versW = profile.healCritValue, profile.healHasteValue, profile.healMasteryValue, profile.healVersValue
        end
        self.weightEditors.primary:SetText(string.format("%.2f", coeff))
        self.weightEditors.crit:SetText(string.format("%.2f", critW))
        self.weightEditors.haste:SetText(string.format("%.2f", hasteW))
        self.weightEditors.mastery:SetText(string.format("%.2f", masteryW))
        self.weightEditors.vers:SetText(string.format("%.2f", versW))
        self.activeWeightLabel:SetText("Active: Default (spec profile)")
        self.activeWeightLabel:SetTextColor(0.7, 0.7, 0.7, 1.0)
    end
end

-------------------------------------------------------------------------------
-- Refresh the list of saved weight sets
-------------------------------------------------------------------------------
function GearSim:RefreshSavedSetsList()
    if not self.weightsFrame then return end
    self:InitWeights()

    -- Collect saved set names (skip _temp_)
    local names = {}
    for name, _ in pairs(GearSimDB.savedWeights) do
        if name ~= "_temp_" then
            table.insert(names, name)
        end
    end
    table.sort(names)

    local hasAny = #names > 0
    self.noSavedLabel:SetShown(not hasAny)

    for i = 1, 4 do
        local row = self.savedSetButtons[i]
        if i <= #names then
            local name = names[i]
            local isActive = (GearSimDB.activeWeightSet == name)
            row.nameLabel:SetText(isActive and ("|cFF00B4FF> " .. name .. "|r") or name)
            row.loadBtn:SetScript("OnClick", function()
                self:ActivateWeightSet(name)
                self:LoadWeightsIntoEditor()
                self:RefreshSavedSetsList()
            end)
            row.delBtn:SetScript("OnClick", function()
                self:DeleteWeightSet(name)
                self:RefreshSavedSetsList()
                self:LoadWeightsIntoEditor()
            end)
            row:Show()
        else
            row:Hide()
        end
    end
end

-------------------------------------------------------------------------------
-- Toggle the weights panel
-------------------------------------------------------------------------------
function GearSim:ToggleWeightsPanel()
    if not self.weightsFrame then
        self:CreateWeightsPanel()
    end
    if self.weightsFrame:IsShown() then
        self.weightsFrame:Hide()
    else
        -- Re-anchor to main panel
        if self.frame and self.frame:IsShown() then
            self.weightsFrame:ClearAllPoints()
            self.weightsFrame:SetPoint("TOPLEFT", self.frame, "TOPRIGHT", 4, 0)
        end
        -- Update primary stat label for current spec
        if self.primaryStatLabel then
            local profile = self:GetActiveProfile()
            self.primaryStatLabel:SetText(self:GetStatName(profile.primaryStat) .. " (Primary)")
        end
        self.weightsFrame:Show()
        self:LoadWeightsIntoEditor()
        self:RefreshSavedSetsList()
    end
end
