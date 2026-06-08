local addonName, ns = ...

---------------------------------------------------------------------------
-- Settings panel — a standalone frame opened via /pt or /pt settings
---------------------------------------------------------------------------
local panel
local manualDropdowns = {}
local soundDropdownBtn  -- forward ref for alert sound dropdown visibility toggle

local PANEL_WIDTH = 360
local PANEL_HEIGHT = 540

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------
local function CreateSection(parent, text, yOffset)
    local header = parent:CreateFontString(nil, "OVERLAY")
    header:SetFont("Fonts\\FRIZQT__.TTF", 12, "OUTLINE")
    header:SetTextColor(1, 0.82, 0)
    header:SetPoint("TOPLEFT", parent, "TOPLEFT", 16, yOffset)
    header:SetText(text)

    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -2)
    line:SetPoint("RIGHT", parent, "RIGHT", -16, 0)
    line:SetColorTexture(0.5, 0.5, 0.5, 0.5)

    return yOffset - 22
end

local function CreateCheckbox(parent, label, yOffset, getValue, setValue)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetPoint("TOPLEFT", parent, "TOPLEFT", 16, yOffset)
    cb:SetSize(26, 26)
    cb:SetChecked(getValue())
    cb.text:SetText(label)
    cb.text:SetFont("Fonts\\FRIZQT__.TTF", 11, "")
    cb:SetScript("OnClick", function(self)
        setValue(self:GetChecked())
        ns:SaveData()
    end)
    return cb, yOffset - 28
end

local function CreateDropdown(parent, label, yOffset, options, getValue, setValue)
    local lbl = parent:CreateFontString(nil, "OVERLAY")
    lbl:SetFont("Fonts\\FRIZQT__.TTF", 11, "")
    lbl:SetTextColor(1, 1, 1)
    lbl:SetPoint("TOPLEFT", parent, "TOPLEFT", 20, yOffset)
    lbl:SetText(label)

    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn:SetSize(160, 24)
    btn:SetPoint("TOPLEFT", parent, "TOPLEFT", 140, yOffset + 2)
    btn:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 12,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    btn:SetBackdropColor(0.1, 0.1, 0.1, 0.9)
    btn:SetBackdropBorderColor(0.4, 0.4, 0.4, 1)

    local btnText = btn:CreateFontString(nil, "OVERLAY")
    btnText:SetFont("Fonts\\FRIZQT__.TTF", 10, "")
    btnText:SetPoint("LEFT", 6, 0)
    btnText:SetPoint("RIGHT", -16, 0)
    btnText:SetJustifyH("LEFT")
    btn.label = btnText

    local arrow = btn:CreateFontString(nil, "OVERLAY")
    arrow:SetFont("Fonts\\FRIZQT__.TTF", 10, "")
    arrow:SetPoint("RIGHT", -4, 0)
    arrow:SetText("v")
    arrow:SetTextColor(0.7, 0.7, 0.7)

    -- Find current display label
    local function RefreshLabel()
        local val = getValue()
        for _, opt in ipairs(options) do
            if opt.value == val then
                btnText:SetText(opt.label)
                return
            end
        end
        btnText:SetText("?")
    end
    btn.RefreshLabel = RefreshLabel
    RefreshLabel()

    -- Dropdown menu
    local menuFrame = CreateFrame("Frame", nil, btn, "BackdropTemplate")
    menuFrame:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 12,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    menuFrame:SetBackdropColor(0.05, 0.05, 0.05, 0.95)
    menuFrame:SetBackdropBorderColor(0.4, 0.4, 0.4, 1)
    menuFrame:SetFrameStrata("DIALOG")
    menuFrame:SetPoint("TOPLEFT", btn, "BOTTOMLEFT", 0, -2)
    menuFrame:SetSize(160, #options * 20 + 8)
    menuFrame:Hide()

    for idx, opt in ipairs(options) do
        local item = CreateFrame("Button", nil, menuFrame)
        item:SetSize(156, 20)
        item:SetPoint("TOPLEFT", 2, -(idx - 1) * 20 - 4)
        item:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")

        local itemText = item:CreateFontString(nil, "OVERLAY")
        itemText:SetFont("Fonts\\FRIZQT__.TTF", 10, "")
        itemText:SetPoint("LEFT", 6, 0)
        itemText:SetText(opt.label)
        itemText:SetTextColor(1, 1, 1)

        item:SetScript("OnClick", function()
            setValue(opt.value)
            ns:SaveData()
            RefreshLabel()
            menuFrame:Hide()
        end)
    end

    btn:SetScript("OnClick", function()
        if menuFrame:IsShown() then
            menuFrame:Hide()
        else
            menuFrame:Show()
        end
    end)

    -- Close menu when clicking elsewhere
    menuFrame:SetScript("OnShow", function(self)
        self:SetScript("OnUpdate", function()
            if not MouseIsOver(self) and not MouseIsOver(btn) and IsMouseButtonDown("LeftButton") then
                self:Hide()
            end
        end)
    end)
    menuFrame:SetScript("OnHide", function(self)
        self:SetScript("OnUpdate", nil)
    end)

    return btn, yOffset - 28
end

local function CreateSlider(parent, label, yOffset, minVal, maxVal, step, getValue, setValue, formatFunc)
    formatFunc = formatFunc or function(v) return format("%.1f", v) end

    local lbl = parent:CreateFontString(nil, "OVERLAY")
    lbl:SetFont("Fonts\\FRIZQT__.TTF", 11, "")
    lbl:SetTextColor(1, 1, 1)
    lbl:SetPoint("TOPLEFT", parent, "TOPLEFT", 20, yOffset)
    lbl:SetText(label)

    local slider = CreateFrame("Slider", nil, parent, "OptionsSliderTemplate")
    slider:SetPoint("TOPLEFT", parent, "TOPLEFT", 140, yOffset - 2)
    slider:SetSize(130, 17)
    slider:SetMinMaxValues(minVal, maxVal)
    slider:SetValueStep(step)
    slider:SetObeyStepOnDrag(true)
    slider:SetValue(getValue())
    slider.Low:SetText(tostring(minVal))
    slider.High:SetText(tostring(maxVal))

    local valText = slider:CreateFontString(nil, "OVERLAY")
    valText:SetFont("Fonts\\FRIZQT__.TTF", 10, "")
    valText:SetPoint("TOP", slider, "BOTTOM", 0, -2)
    valText:SetText(formatFunc(getValue()))

    slider:SetScript("OnValueChanged", function(self, value)
        value = math.floor(value / step + 0.5) * step
        valText:SetText(formatFunc(value))
        setValue(value)
        ns:SaveData()
    end)

    return slider, yOffset - 40
end

---------------------------------------------------------------------------
-- Color picker helper
---------------------------------------------------------------------------
local colorSwatch

local function CreateColorPicker(parent, yOffset)
    local lbl = parent:CreateFontString(nil, "OVERLAY")
    lbl:SetFont("Fonts\\FRIZQT__.TTF", 11, "")
    lbl:SetTextColor(1, 1, 1)
    lbl:SetPoint("TOPLEFT", parent, "TOPLEFT", 20, yOffset)
    lbl:SetText("Custom Color")

    colorSwatch = CreateFrame("Button", nil, parent, "BackdropTemplate")
    colorSwatch:SetSize(24, 24)
    colorSwatch:SetPoint("TOPLEFT", parent, "TOPLEFT", 140, yOffset + 2)
    colorSwatch:SetBackdrop({
        bgFile = "Interface\\ChatFrame\\ChatFrameColorSwatch",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 8,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })

    local function UpdateSwatchColor()
        local c = ns.settings.customColor or { r = 0.1, g = 0.7, b = 0.1 }
        colorSwatch:SetBackdropColor(c.r, c.g, c.b, 1)
    end
    UpdateSwatchColor()

    colorSwatch:SetScript("OnClick", function()
        local c = ns.settings.customColor or { r = 0.1, g = 0.7, b = 0.1 }

        local info = {}
        info.r = c.r
        info.g = c.g
        info.b = c.b
        info.swatchFunc = function()
            local r, g, b = ColorPickerFrame:GetColorRGB()
            ns.settings.customColor = { r = r, g = g, b = b }
            ns:SaveData()
            UpdateSwatchColor()
            if ns.UpdateFrameVisibility then ns:UpdateFrameVisibility() end
        end
        info.cancelFunc = function()
            ns.settings.customColor = { r = c.r, g = c.g, b = c.b }
            ns:SaveData()
            UpdateSwatchColor()
            if ns.UpdateFrameVisibility then ns:UpdateFrameVisibility() end
        end

        ColorPickerFrame:SetupColorPickerAndShow(info)
    end)

    -- Visibility tied to color mode
    local function UpdateColorPickerVisibility()
        if ns.settings.colorMode == "custom" then
            lbl:Show()
            colorSwatch:Show()
        else
            lbl:Hide()
            colorSwatch:Hide()
        end
    end
    colorSwatch.UpdateVisibility = UpdateColorPickerVisibility
    colorSwatch.label = lbl
    UpdateColorPickerVisibility()

    return colorSwatch, yOffset - 28
end

---------------------------------------------------------------------------
-- Manual target dropdowns
---------------------------------------------------------------------------
local ROLE_SORT_ORDER = { DAMAGER = 1, TANK = 2, HEALER = 3, NONE = 4 }
local ROLE_ICONS = {
    DAMAGER = "|TInterface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES:14:14:0:0:64:64:20:39:22:41|t ",
    TANK    = "|TInterface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES:14:14:0:0:64:64:0:19:22:41|t ",
    HEALER  = "|TInterface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES:14:14:0:0:64:64:20:39:1:20|t ",
    NONE    = "",
}

local function GetGroupMemberList()
    local list = { { label = "None", value = "" } }
    local members = {}

    local function AddUnit(unit)
        local name = UnitName(unit)
        if not name or issecretvalue(name) then return end
        local role = UnitGroupRolesAssigned(unit)
        if issecretvalue(role) then role = "NONE" end
        table.insert(members, { name = name, role = role })
    end

    -- Include the player (self-cast in delves)
    AddUnit("player")

    if IsInRaid() then
        for i = 1, 40 do
            local unit = "raid" .. i
            if UnitExists(unit) and not UnitIsUnit(unit, "player") then
                AddUnit(unit)
            end
        end
    elseif IsInGroup() then
        for i = 1, 4 do
            local unit = "party" .. i
            if UnitExists(unit) then
                AddUnit(unit)
            end
        end
    end

    -- Sort: DPS first, then Tank, Healer, None; alphabetical within each role
    table.sort(members, function(a, b)
        local ra = ROLE_SORT_ORDER[a.role] or 4
        local rb = ROLE_SORT_ORDER[b.role] or 4
        if ra ~= rb then return ra < rb end
        return a.name < b.name
    end)

    for _, m in ipairs(members) do
        local icon = ROLE_ICONS[m.role] or ""
        table.insert(list, { label = icon .. m.name, value = m.name })
    end

    return list
end

local function CreateManualTargetDropdowns(parent, yOffset)
    local elements = {}

    local lbl1 = parent:CreateFontString(nil, "OVERLAY")
    lbl1:SetFont("Fonts\\FRIZQT__.TTF", 11, "")
    lbl1:SetTextColor(1, 1, 1)
    lbl1:SetPoint("TOPLEFT", parent, "TOPLEFT", 20, yOffset)
    lbl1:SetText("Slot 1")

    local btn1 = CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn1:SetSize(160, 24)
    btn1:SetPoint("TOPLEFT", parent, "TOPLEFT", 140, yOffset + 2)
    btn1:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 12,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    btn1:SetBackdropColor(0.1, 0.1, 0.1, 0.9)
    btn1:SetBackdropBorderColor(0.4, 0.4, 0.4, 1)

    local btn1Text = btn1:CreateFontString(nil, "OVERLAY")
    btn1Text:SetFont("Fonts\\FRIZQT__.TTF", 10, "")
    btn1Text:SetPoint("LEFT", 6, 0)
    btn1Text:SetJustifyH("LEFT")
    btn1.label = btn1Text

    yOffset = yOffset - 28

    local lbl2 = parent:CreateFontString(nil, "OVERLAY")
    lbl2:SetFont("Fonts\\FRIZQT__.TTF", 11, "")
    lbl2:SetTextColor(1, 1, 1)
    lbl2:SetPoint("TOPLEFT", parent, "TOPLEFT", 20, yOffset)
    lbl2:SetText("Slot 2")

    local btn2 = CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn2:SetSize(160, 24)
    btn2:SetPoint("TOPLEFT", parent, "TOPLEFT", 140, yOffset + 2)
    btn2:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 12,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    btn2:SetBackdropColor(0.1, 0.1, 0.1, 0.9)
    btn2:SetBackdropBorderColor(0.4, 0.4, 0.4, 1)

    local btn2Text = btn2:CreateFontString(nil, "OVERLAY")
    btn2Text:SetFont("Fonts\\FRIZQT__.TTF", 10, "")
    btn2Text:SetPoint("LEFT", 6, 0)
    btn2Text:SetJustifyH("LEFT")
    btn2.label = btn2Text

    yOffset = yOffset - 28

    -- Create popup menus for each slot
    local function CreateSlotMenu(btn, btnTextFS, slotIndex)
        local menuFrame = CreateFrame("Frame", nil, btn, "BackdropTemplate")
        menuFrame:SetBackdrop({
            bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 12,
            insets = { left = 2, right = 2, top = 2, bottom = 2 },
        })
        menuFrame:SetBackdropColor(0.05, 0.05, 0.05, 0.95)
        menuFrame:SetBackdropBorderColor(0.4, 0.4, 0.4, 1)
        menuFrame:SetFrameStrata("DIALOG")
        menuFrame:SetPoint("TOPLEFT", btn, "BOTTOMLEFT", 0, -2)
        menuFrame:Hide()

        btn:SetScript("OnClick", function()
            if menuFrame:IsShown() then
                menuFrame:Hide()
                return
            end

            -- Rebuild options from current group
            local children = { menuFrame:GetChildren() }
            for _, child in ipairs(children) do child:Hide() end

            local options = GetGroupMemberList()
            menuFrame:SetSize(160, #options * 20 + 8)

            for idx, opt in ipairs(options) do
                local item = CreateFrame("Button", nil, menuFrame)
                item:SetSize(156, 20)
                item:SetPoint("TOPLEFT", 2, -(idx - 1) * 20 - 4)
                item:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")

                local itemText = item:CreateFontString(nil, "OVERLAY")
                itemText:SetFont("Fonts\\FRIZQT__.TTF", 10, "")
                itemText:SetPoint("LEFT", 6, 0)
                itemText:SetText(opt.label)
                itemText:SetTextColor(1, 1, 1)
                item:Show()

                item:SetScript("OnClick", function()
                    local val = opt.value ~= "" and opt.value or nil
                    ns.settings.manualTargets[slotIndex] = val
                    ns:SaveData()
                    btnTextFS:SetText(val or "None")
                    menuFrame:Hide()
                    if ns.BuffTracker then
                        ns.BuffTracker:ScanAllUnits()
                    end
                end)
            end

            menuFrame:Show()
        end)

        menuFrame:SetScript("OnShow", function(self)
            self:SetScript("OnUpdate", function()
                if not MouseIsOver(self) and not MouseIsOver(btn) and IsMouseButtonDown("LeftButton") then
                    self:Hide()
                end
            end)
        end)
        menuFrame:SetScript("OnHide", function(self)
            self:SetScript("OnUpdate", nil)
        end)
    end

    CreateSlotMenu(btn1, btn1Text, 1)
    CreateSlotMenu(btn2, btn2Text, 2)

    -- Refresh display text
    local function RefreshManualLabels()
        btn1Text:SetText(ns.settings.manualTargets[1] or "None")
        btn2Text:SetText(ns.settings.manualTargets[2] or "None")
    end

    -- Visibility tied to target mode
    local function UpdateManualVisibility()
        if ns.settings.targetMode == "manual" then
            lbl1:Show(); btn1:Show()
            lbl2:Show(); btn2:Show()
            RefreshManualLabels()
        else
            lbl1:Hide(); btn1:Hide()
            lbl2:Hide(); btn2:Hide()
        end
    end

    manualDropdowns.update = UpdateManualVisibility
    manualDropdowns.refresh = RefreshManualLabels
    UpdateManualVisibility()

    return yOffset
end

---------------------------------------------------------------------------
-- Build the settings panel
---------------------------------------------------------------------------
local function CreateSettingsPanel()
    panel = CreateFrame("Frame", "PrescienceTimerSettings", UIParent, "BackdropTemplate")
    panel:SetSize(PANEL_WIDTH, PANEL_HEIGHT)
    panel:SetPoint("CENTER", UIParent, "CENTER", 0, 50)
    panel:SetFrameStrata("DIALOG")
    panel:SetMovable(true)
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", panel.StartMoving)
    panel:SetScript("OnDragStop", panel.StopMovingOrSizing)

    panel:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    panel:SetBackdropColor(0.08, 0.08, 0.08, 0.95)
    panel:SetBackdropBorderColor(0.6, 0.6, 0.6, 1)

    -- Title
    local title = panel:CreateFontString(nil, "OVERLAY")
    title:SetFont("Fonts\\FRIZQT__.TTF", 14, "OUTLINE")
    title:SetTextColor(1, 0.82, 0)
    title:SetPoint("TOP", panel, "TOP", 0, -12)
    title:SetText("Prescience Timer")

    -- Close button
    local closeBtn = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -2, -2)
    closeBtn:SetScript("OnClick", function() panel:Hide() end)

    local y = -36

    -- === Display section ===
    y = CreateSection(panel, "Display", y)

    local visDropdown
    visDropdown, y = CreateDropdown(panel, "Visibility", y, {
        { label = "Always",             value = "always" },
        { label = "In Group",           value = "group" },
        { label = "In Combat",          value = "combat" },
        { label = "In Group + Combat",  value = "groupcombat" },
    }, function() return ns.settings.visibility end,
    function(val)
        ns.settings.visibility = val
        if ns.UpdateFrameVisibility then ns:UpdateFrameVisibility() end
    end)

    local scaleSlider
    scaleSlider, y = CreateSlider(panel, "Scale", y, 0.5, 3.0, 0.1,
        function() return ns.settings.frameScale end,
        function(val)
            ns.settings.frameScale = val
            if ns.UpdateFrameScale then ns:UpdateFrameScale() end
        end)

    local lockCB
    lockCB, y = CreateCheckbox(panel, "Lock Position", y,
        function() return ns.settings.locked end,
        function(val) ns.settings.locked = val end)

    local frameCB
    frameCB, y = CreateCheckbox(panel, "Show Frame Background", y,
        function() return ns.settings.showFrame end,
        function(val)
            ns.settings.showFrame = val
            if ns.BuffTracker then ns.BuffTracker:RefreshDisplay() end
        end)

    local cdCB
    cdCB, y = CreateCheckbox(panel, "Show Prescience Icon", y,
        function() return ns.settings.showCDTracker end,
        function(val)
            ns.settings.showCDTracker = val
            if ns.BuffTracker then ns.BuffTracker:RefreshDisplay() end
        end)

    local glowCB
    glowCB, y = CreateCheckbox(panel, "Combat Glow Alert", y,
        function() return ns.settings.glowAlert end,
        function(val)
            ns.settings.glowAlert = val
            if ns.UpdateGlowState then ns:UpdateGlowState() end
        end)

    local soundCB
    soundCB, y = CreateCheckbox(panel, "Alert Sound", y,
        function() return ns.settings.alertSound end,
        function(val)
            ns.settings.alertSound = val
            if soundDropdownBtn then
                local elements = { soundDropdownBtn, soundDropdownBtn.lbl,
                    soundDropdownBtn.previewBtn, soundDropdownBtn.repeatSlider,
                    soundDropdownBtn.repeatLbl }
                for _, el in ipairs(elements) do
                    if el then
                        if val then el:Show() else el:Hide() end
                    end
                end
            end
        end)

    -- Sound choice dropdown (only visible when alert sound is on)
    local soundOptions = {}
    for _, snd in ipairs(ns.ALERT_SOUNDS) do
        table.insert(soundOptions, { label = snd.label, value = snd.value })
    end

    local soundLbl = panel:CreateFontString(nil, "OVERLAY")
    soundLbl:SetFont("Fonts\\FRIZQT__.TTF", 11, "")
    soundLbl:SetTextColor(1, 1, 1)
    soundLbl:SetPoint("TOPLEFT", panel, "TOPLEFT", 36, y)
    soundLbl:SetText("Sound")

    local soundDDy = y  -- capture y before CreateDropdown advances it
    local soundDD
    soundDD, y = CreateDropdown(panel, "", soundDDy, soundOptions,
        function() return ns.settings.alertSoundChoice end,
        function(val)
            ns.settings.alertSoundChoice = val
            if ns.PreviewAlertSound then ns:PreviewAlertSound(val) end
        end)

    -- Preview button
    local previewBtn = CreateFrame("Button", nil, panel, "BackdropTemplate")
    previewBtn:SetSize(20, 20)
    previewBtn:SetPoint("LEFT", soundDD, "RIGHT", 4, 0)
    previewBtn:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 8, edgeSize = 8,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    previewBtn:SetBackdropColor(0.2, 0.2, 0.2, 0.9)
    previewBtn:SetBackdropBorderColor(0.4, 0.4, 0.4, 1)

    local playIcon = previewBtn:CreateTexture(nil, "OVERLAY")
    playIcon:SetSize(12, 12)
    playIcon:SetPoint("CENTER")
    playIcon:SetTexture("Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up")

    previewBtn:SetScript("OnClick", function()
        if ns.PreviewAlertSound then ns:PreviewAlertSound() end
    end)
    previewBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Preview Sound")
        GameTooltip:Show()
    end)
    previewBtn:SetScript("OnLeave", GameTooltip_Hide)

    -- Repeat interval slider
    local repeatLbl = panel:CreateFontString(nil, "OVERLAY")
    repeatLbl:SetFont("Fonts\\FRIZQT__.TTF", 11, "")
    repeatLbl:SetTextColor(1, 1, 1)
    repeatLbl:SetPoint("TOPLEFT", panel, "TOPLEFT", 36, y)
    repeatLbl:SetText("Repeat")

    local repeatSlider
    repeatSlider, y = CreateSlider(panel, "", y, 0, 10, 1,
        function() return ns.settings.alertSoundRepeat or 0 end,
        function(val) ns.settings.alertSoundRepeat = val end,
        function(v) return v == 0 and "Once" or format("%ds", v) end)

    -- Store references for visibility toggling
    soundDD.lbl = soundLbl
    soundDD.previewBtn = previewBtn
    soundDD.repeatSlider = repeatSlider
    soundDD.repeatLbl = repeatLbl
    soundDropdownBtn = soundDD

    -- Initial visibility
    if not ns.settings.alertSound then
        soundDD:Hide()
        soundLbl:Hide()
        previewBtn:Hide()
        repeatSlider:Hide()
        repeatLbl:Hide()
    end

    local mmCB
    mmCB, y = CreateCheckbox(panel, "Show Minimap Button", y,
        function() return ns.settings.showMinimapButton end,
        function(val)
            ns.settings.showMinimapButton = val
            if ns.ToggleMinimapButton then ns:ToggleMinimapButton() end
        end)

    -- === Timer Bars section ===
    y = y - 6
    y = CreateSection(panel, "Timer Bars", y)

    local colorDropdown
    colorDropdown, y = CreateDropdown(panel, "Color Mode", y, {
        { label = "Default",     value = "default" },
        { label = "Class Color", value = "class" },
        { label = "Custom",      value = "custom" },
    }, function() return ns.settings.colorMode end,
    function(val)
        ns.settings.colorMode = val
        if colorSwatch and colorSwatch.UpdateVisibility then
            colorSwatch.UpdateVisibility()
        end
        if ns.UpdateFrameVisibility then ns:UpdateFrameVisibility() end
    end)

    local cpicker
    cpicker, y = CreateColorPicker(panel, y)

    -- === Target Mode section ===
    y = y - 6
    y = CreateSection(panel, "Target Mode", y)

    local tmDropdown
    tmDropdown, y = CreateDropdown(panel, "Mode", y, {
        { label = "Auto (current buffs)", value = "auto" },
        { label = "Manual Assignment",    value = "manual" },
    }, function() return ns.settings.targetMode end,
    function(val)
        ns.settings.targetMode = val
        if manualDropdowns.update then manualDropdowns.update() end
        if ns.BuffTracker then ns.BuffTracker:ScanAllUnits() end
    end)

    -- Auto-DPS checkbox (only visible in auto mode)
    local autoDPSCB
    autoDPSCB, y = CreateCheckbox(panel, "Auto-assign DPS in 5-man", y,
        function() return ns.settings.autoDPS end,
        function(val)
            ns.settings.autoDPS = val
            if ns.BuffTracker then ns.BuffTracker:ScanAllUnits() end
        end)

    y = CreateManualTargetDropdowns(panel, y)

    -- Tie auto-DPS checkbox visibility to target mode.
    -- manualDropdowns.update is now set by CreateManualTargetDropdowns above.
    local function UpdateAutoDPSVisibility()
        if ns.settings.targetMode == "auto" then
            autoDPSCB:Show()
        else
            autoDPSCB:Hide()
        end
    end

    local baseManualUpdate = manualDropdowns.update
    manualDropdowns.update = function()
        if baseManualUpdate then baseManualUpdate() end
        UpdateAutoDPSVisibility()
    end
    UpdateAutoDPSVisibility()

    -- Adjust panel height to content
    local contentHeight = math.abs(y) + 20
    panel:SetHeight(math.max(PANEL_HEIGHT, contentHeight))

    panel:Hide()

    -- ESC to close
    table.insert(UISpecialFrames, "PrescienceTimerSettings")

    -- Track open state for live preview of timer bars
    panel:SetScript("OnShow", function()
        ns.settingsOpen = true
        ns:UpdateFrameVisibility()
    end)
    panel:SetScript("OnHide", function()
        ns.settingsOpen = false
        ns:UpdateFrameVisibility()
    end)
end

---------------------------------------------------------------------------
-- Public API
---------------------------------------------------------------------------
function ns:OpenSettings()
    if not panel then
        CreateSettingsPanel()
    end

    -- Refresh manual target dropdowns with current group
    if manualDropdowns.update then
        manualDropdowns.update()
    end

    if panel:IsShown() then
        panel:Hide()
    else
        panel:Show()
    end
end
