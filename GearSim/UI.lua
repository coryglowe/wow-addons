--[[
    GearSim - UI.lua
    Main display panel with Damage/Healing toggle, Monte Carlo, drag-and-drop comparison.
    12.0 compatible.
]]

GearSim = GearSim or {}

local FRAME_WIDTH = 330
local FRAME_HEIGHT = 580
local PADDING = 12
local ACCENT_R, ACCENT_G, ACCENT_B = 0.0, 0.7, 1.0

local MUTED_GREEN_R, MUTED_GREEN_G, MUTED_GREEN_B = 0.3, 0.8, 0.4
local MUTED_RED_R, MUTED_RED_G, MUTED_RED_B = 0.8, 0.4, 0.35

local function CreateSeparator(parent, yOffset)
    local sep = parent:CreateTexture(nil, "ARTWORK")
    sep:SetPoint("TOPLEFT", parent, "TOPLEFT", PADDING, yOffset)
    sep:SetPoint("RIGHT", parent, "RIGHT", -PADDING, 0)
    sep:SetHeight(1)
    sep:SetColorTexture(0.3, 0.3, 0.4, 0.5)
    return sep
end

function GearSim:CreateUI()
    if self.frame then return end

    local f = CreateFrame("Frame", "GearSimMainFrame", UIParent)
    f:SetSize(FRAME_WIDTH, FRAME_HEIGHT)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true)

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
    title:SetText("GearSim")
    title:SetTextColor(ACCENT_R, ACCENT_G, ACCENT_B, 1.0)

    local version = f:CreateFontString(nil, "OVERLAY")
    version:SetFontObject(GameFontNormalSmall)
    version:SetPoint("LEFT", title, "RIGHT", 6, 0)
    version:SetText("v0.8")
    version:SetTextColor(0.5, 0.5, 0.6, 1.0)

    -- Close button
    local closeBtn = CreateFrame("Button", nil, f)
    closeBtn:SetSize(20, 20)
    closeBtn:SetPoint("RIGHT", titleBG, "RIGHT", -4, 0)
    closeBtn:SetScript("OnClick", function() f:Hide() end)
    local closeTxt = closeBtn:CreateFontString(nil, "OVERLAY")

    -- Weights button (left of close)
    local weightsBtn = CreateFrame("Button", nil, f)
    weightsBtn:SetSize(18, 18)
    weightsBtn:SetPoint("RIGHT", closeBtn, "LEFT", -6, 0)
    local weightsTxt = weightsBtn:CreateFontString(nil, "OVERLAY")
    weightsTxt:SetFontObject(GameFontNormalSmall); weightsTxt:SetPoint("CENTER")
    weightsTxt:SetText("W"); weightsTxt:SetTextColor(0.6, 0.6, 0.6, 1.0)
    weightsBtn:SetScript("OnEnter", function()
        weightsTxt:SetTextColor(ACCENT_R, ACCENT_G, ACCENT_B, 1.0)
        GameTooltip:SetOwner(weightsBtn, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Stat Weights", ACCENT_R, ACCENT_G, ACCENT_B)
        GameTooltip:AddLine("Edit custom stat weights", 1, 1, 1)
        GameTooltip:Show()
    end)
    weightsBtn:SetScript("OnLeave", function()
        weightsTxt:SetTextColor(0.6, 0.6, 0.6, 1.0); GameTooltip:Hide()
    end)
    weightsBtn:SetScript("OnClick", function() self:ToggleWeightsPanel() end)
    closeTxt:SetFontObject(GameFontNormalLarge)
    closeTxt:SetPoint("CENTER"); closeTxt:SetText("x")
    closeTxt:SetTextColor(0.7, 0.7, 0.7, 1.0)
    closeBtn:SetScript("OnEnter", function() closeTxt:SetTextColor(1, 0.3, 0.3, 1) end)
    closeBtn:SetScript("OnLeave", function() closeTxt:SetTextColor(0.7, 0.7, 0.7, 1) end)

    ---------------------------------------------------------------------------
    -- Content layout
    ---------------------------------------------------------------------------
    local y = -36

    -- Spec info
    self.specLabel = f:CreateFontString(nil, "OVERLAY")
    self.specLabel:SetFontObject(GameFontHighlight)
    self.specLabel:SetPoint("TOPLEFT", f, "TOPLEFT", PADDING, y)
    y = y - 22

    -- Item level
    self.ilvlLabel = f:CreateFontString(nil, "OVERLAY")
    self.ilvlLabel:SetFontObject(GameFontNormal)
    self.ilvlLabel:SetPoint("TOPLEFT", f, "TOPLEFT", PADDING, y)
    self.ilvlLabel:SetTextColor(0.7, 0.7, 0.7, 1.0)
    y = y - 24

    CreateSeparator(f, y); y = y - 12

    -- STATS header
    local statsHeader = f:CreateFontString(nil, "OVERLAY")
    statsHeader:SetFontObject(GameFontNormal)
    statsHeader:SetPoint("TOPLEFT", f, "TOPLEFT", PADDING, y)
    statsHeader:SetText("STATS")
    statsHeader:SetTextColor(ACCENT_R, ACCENT_G, ACCENT_B, 0.8)
    y = y - 20

    self.statRows = {}
    local statNames = {"Primary", "Critical Strike", "Haste", "Mastery", "Versatility"}
    for i, name in ipairs(statNames) do
        self.statRows[i] = self:CreateStatRow(f, PADDING, y, name)
        y = y - 20
    end

    y = y - 8; CreateSeparator(f, y); y = y - 12

    ---------------------------------------------------------------------------
    -- ESTIMATED DPS/HPS section with toggle
    ---------------------------------------------------------------------------
    -- Section header (dynamic text)
    self.estimatedHeader = f:CreateFontString(nil, "OVERLAY")
    self.estimatedHeader:SetFontObject(GameFontNormal)
    self.estimatedHeader:SetPoint("TOPLEFT", f, "TOPLEFT", PADDING, y)
    self.estimatedHeader:SetText("DAMAGE SCORE")
    self.estimatedHeader:SetTextColor(ACCENT_R, ACCENT_G, ACCENT_B, 0.8)

    -- DPS/HPS toggle button (right side of header)
    local toggleBtn = CreateFrame("Button", nil, f)
    toggleBtn:SetSize(60, 18)
    toggleBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PADDING, y + 2)

    local toggleBG = toggleBtn:CreateTexture(nil, "BACKGROUND")
    toggleBG:SetAllPoints()
    toggleBG:SetColorTexture(0.15, 0.15, 0.2, 0.8)

    self.toggleBtnText = toggleBtn:CreateFontString(nil, "OVERLAY")
    self.toggleBtnText:SetFontObject(GameFontNormalSmall)
    self.toggleBtnText:SetPoint("CENTER")
    self.toggleBtnText:SetText("Damage")
    self.toggleBtnText:SetTextColor(ACCENT_R, ACCENT_G, ACCENT_B, 1.0)

    toggleBtn:SetScript("OnEnter", function()
        toggleBG:SetColorTexture(ACCENT_R * 0.2, ACCENT_G * 0.2, ACCENT_B * 0.2, 1.0)
    end)
    toggleBtn:SetScript("OnLeave", function()
        toggleBG:SetColorTexture(0.15, 0.15, 0.2, 0.8)
    end)
    toggleBtn:SetScript("OnClick", function()
        self:ToggleMode()
        self:RefreshModeLabels()
    end)
    self.toggleBtn = toggleBtn

    y = y - 22

    -- "Equipped" row
    local equippedLabel = f:CreateFontString(nil, "OVERLAY")
    equippedLabel:SetFontObject(GameFontNormal)
    equippedLabel:SetPoint("TOPLEFT", f, "TOPLEFT", PADDING, y)
    equippedLabel:SetText("Equipped")
    equippedLabel:SetTextColor(0.75, 0.75, 0.75, 1.0)

    self.dpsValue = f:CreateFontString(nil, "OVERLAY")
    self.dpsValue:SetFontObject(GameFontNormalHuge)
    self.dpsValue:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PADDING, y + 4)
    self.dpsValue:SetText("---")
    self.dpsValue:SetTextColor(1.0, 0.85, 0.0, 1.0)
    y = y - 26

    -- MC range
    self.mcRangeLabel = f:CreateFontString(nil, "OVERLAY")
    self.mcRangeLabel:SetFontObject(GameFontNormalSmall)
    self.mcRangeLabel:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PADDING, y)
    self.mcRangeLabel:SetTextColor(0.5, 0.5, 0.5, 1.0)
    self.mcRangeLabel:Hide()
    y = y - 14

    -- Sim type indicator (Simulated vs Estimated)
    self.simTypeLabel = f:CreateFontString(nil, "OVERLAY")
    self.simTypeLabel:SetFontObject(GameFontNormalSmall)
    self.simTypeLabel:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PADDING, y)
    self.simTypeLabel:SetTextColor(0.4, 0.4, 0.5, 1.0)
    self.simTypeLabel:Hide()
    y = y - 16

    -- "New" row
    self.newLabel = f:CreateFontString(nil, "OVERLAY")
    self.newLabel:SetFontObject(GameFontNormal)
    self.newLabel:SetPoint("TOPLEFT", f, "TOPLEFT", PADDING, y)
    self.newLabel:SetText("New")
    self.newLabel:SetTextColor(0.75, 0.75, 0.75, 1.0)
    self.newLabel:Hide()

    self.newDPSValue = f:CreateFontString(nil, "OVERLAY")
    self.newDPSValue:SetFontObject(GameFontNormalHuge)
    self.newDPSValue:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PADDING, y + 4)
    self.newDPSValue:Hide()
    y = y - 26

    self.newMCRangeLabel = f:CreateFontString(nil, "OVERLAY")
    self.newMCRangeLabel:SetFontObject(GameFontNormalSmall)
    self.newMCRangeLabel:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PADDING, y)
    self.newMCRangeLabel:SetTextColor(0.5, 0.5, 0.5, 1.0)
    self.newMCRangeLabel:Hide()
    y = y - 16

    -- DPS delta
    self.compareDeltaLabel = f:CreateFontString(nil, "OVERLAY")
    self.compareDeltaLabel:SetFontObject(GameFontNormalLarge)
    self.compareDeltaLabel:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PADDING, y)
    self.compareDeltaLabel:Hide()
    y = y - 22

    -- Stat delta lines
    self.compareStatLines = {}
    for i = 1, 5 do
        local line = f:CreateFontString(nil, "OVERLAY")
        line:SetFontObject(GameFontHighlightSmall)
        line:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PADDING, y)
        line:Hide()
        self.compareStatLines[i] = line
        y = y - 16
    end

    y = y - 4; CreateSeparator(f, y); y = y - 12

    ---------------------------------------------------------------------------
    -- GEAR COMPARISON
    ---------------------------------------------------------------------------
    local gcHeader = f:CreateFontString(nil, "OVERLAY")
    gcHeader:SetFontObject(GameFontNormal)
    gcHeader:SetPoint("TOPLEFT", f, "TOPLEFT", PADDING, y)
    gcHeader:SetText("GEAR COMPARISON")
    gcHeader:SetTextColor(ACCENT_R, ACCENT_G, ACCENT_B, 0.8)
    y = y - 24

    local slotSize = 40
    local dropSlot = self:CreateItemDropSlot(f, slotSize)
    dropSlot:SetPoint("TOPLEFT", f, "TOPLEFT", PADDING, y)

    self.dropSlotLabel = f:CreateFontString(nil, "OVERLAY")
    self.dropSlotLabel:SetFontObject(GameFontHighlightSmall)
    self.dropSlotLabel:SetPoint("LEFT", dropSlot, "RIGHT", 10, 2)
    self.dropSlotLabel:SetPoint("RIGHT", f, "RIGHT", -PADDING, 0)
    self.dropSlotLabel:SetJustifyH("LEFT"); self.dropSlotLabel:SetWordWrap(true)
    self.dropSlotLabel:SetText("Drag an item here to compare")
    self.dropSlotLabel:SetTextColor(0.5, 0.5, 0.5, 1.0)

    self.dropSlotInfo = f:CreateFontString(nil, "OVERLAY")
    self.dropSlotInfo:SetFontObject(GameFontNormalSmall)
    self.dropSlotInfo:SetPoint("LEFT", dropSlot, "RIGHT", 10, -12)
    self.dropSlotInfo:SetPoint("RIGHT", f, "RIGHT", -PADDING, 0)
    self.dropSlotInfo:SetJustifyH("LEFT")
    self.dropSlotInfo:SetTextColor(0.5, 0.5, 0.5, 1.0)
    self.dropSlotInfo:Hide()

    y = y - slotSize - 8

    local clearBtn = CreateFrame("Button", nil, f)
    clearBtn:SetSize(50, 18)
    clearBtn:SetPoint("TOPLEFT", f, "TOPLEFT", PADDING, y)
    local clearBG = clearBtn:CreateTexture(nil, "BACKGROUND")
    clearBG:SetAllPoints(); clearBG:SetColorTexture(0.15, 0.15, 0.2, 0.8)
    local clearTxt = clearBtn:CreateFontString(nil, "OVERLAY")
    clearTxt:SetFontObject(GameFontNormalSmall); clearTxt:SetPoint("CENTER")
    clearTxt:SetText("Clear"); clearTxt:SetTextColor(0.6, 0.6, 0.6, 1.0)
    clearBtn:SetScript("OnEnter", function() clearTxt:SetTextColor(1, 0.4, 0.4, 1.0) end)
    clearBtn:SetScript("OnLeave", function() clearTxt:SetTextColor(0.6, 0.6, 0.6, 1.0) end)
    clearBtn:SetScript("OnClick", function() self:ClearComparisonSlot() end)
    self.clearBtn = clearBtn; clearBtn:Hide()

    y = y - 26; CreateSeparator(f, y); y = y - 16

    ---------------------------------------------------------------------------
    -- Run Simulation button + progress
    ---------------------------------------------------------------------------
    local simBtn = CreateFrame("Button", nil, f)
    simBtn:SetSize(FRAME_WIDTH - (PADDING * 2), 32)
    simBtn:SetPoint("TOPLEFT", f, "TOPLEFT", PADDING, y)

    local simBtnBorder = simBtn:CreateTexture(nil, "BORDER")
    simBtnBorder:SetPoint("TOPLEFT", -1, 1); simBtnBorder:SetPoint("BOTTOMRIGHT", 1, -1)
    simBtnBorder:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 0.5)

    local simBtnInner = simBtn:CreateTexture(nil, "ARTWORK")
    simBtnInner:SetAllPoints()
    simBtnInner:SetColorTexture(ACCENT_R * 0.15, ACCENT_G * 0.15, ACCENT_B * 0.15, 1.0)
    self.simBtnInner = simBtnInner

    self.simBtnText = simBtn:CreateFontString(nil, "OVERLAY")
    self.simBtnText:SetFontObject(GameFontHighlight); self.simBtnText:SetPoint("CENTER")
    self.simBtnText:SetText("Run Simulation (1,000 iterations)")
    self.simBtnText:SetTextColor(ACCENT_R, ACCENT_G, ACCENT_B, 1.0)

    simBtn:SetScript("OnEnter", function()
        if not self.mcRunning then
            simBtnInner:SetColorTexture(ACCENT_R * 0.25, ACCENT_G * 0.25, ACCENT_B * 0.25, 1.0) end
    end)
    simBtn:SetScript("OnLeave", function()
        if not self.mcRunning then
            simBtnInner:SetColorTexture(ACCENT_R * 0.15, ACCENT_G * 0.15, ACCENT_B * 0.15, 1.0) end
    end)
    simBtn:SetScript("OnClick", function() self:OnSimButtonClick() end)
    self.simBtn = simBtn
    y = y - 36

    -- Progress bar
    self.progressBG = f:CreateTexture(nil, "ARTWORK")
    self.progressBG:SetPoint("TOPLEFT", f, "TOPLEFT", PADDING, y)
    self.progressBG:SetSize(FRAME_WIDTH - (PADDING * 2), 4)
    self.progressBG:SetColorTexture(0.15, 0.15, 0.2, 1.0)
    self.progressBG:Hide()

    self.progressFill = f:CreateTexture(nil, "OVERLAY")
    self.progressFill:SetPoint("TOPLEFT", self.progressBG, "TOPLEFT")
    self.progressFill:SetSize(1, 4)
    self.progressFill:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 0.9)
    self.progressFill:Hide()
    y = y - 10

    self.statusText = f:CreateFontString(nil, "OVERLAY")
    self.statusText:SetFontObject(GameFontNormalSmall)
    self.statusText:SetPoint("TOPLEFT", f, "TOPLEFT", PADDING, y)
    self.statusText:SetTextColor(0.5, 0.5, 0.5, 1.0)
    self.statusText:SetText("Run simulation for Monte Carlo score")

    f:SetHeight(math.max(FRAME_HEIGHT, math.abs(y) + 24))
    self.frame = f; f:Hide()
    self:RunSim()
    self:RefreshModeLabels()
end

-------------------------------------------------------------------------------
-- Refresh all mode-dependent labels
-------------------------------------------------------------------------------
function GearSim:RefreshModeLabels()
    if not self.frame then return end
    local label = self:GetModeLabel()
    local short = self:GetModeShortLabel()
    self.estimatedHeader:SetText(string.upper(label))
    self.toggleBtnText:SetText(short)

    -- Re-run and update if visible
    if self.frame:IsShown() then
        self.lastResult = nil
        local result = self:RunSim()
        self:UpdateUI(result)
    end
end

-------------------------------------------------------------------------------
-- Item drop slot
-------------------------------------------------------------------------------
function GearSim:CreateItemDropSlot(parent, size)
    local slot = CreateFrame("Button", "GearSimDropSlot", parent)
    slot:SetSize(size, size)

    local border = slot:CreateTexture(nil, "BORDER")
    border:SetPoint("TOPLEFT", -1, 1); border:SetPoint("BOTTOMRIGHT", 1, -1)
    border:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 0.5)
    slot.border = border

    local slotBG = slot:CreateTexture(nil, "ARTWORK")
    slotBG:SetAllPoints(); slotBG:SetColorTexture(0.12, 0.12, 0.18, 1.0)
    slot.bg = slotBG

    local icon = slot:CreateTexture(nil, "OVERLAY")
    icon:SetPoint("TOPLEFT", 2, -2); icon:SetPoint("BOTTOMRIGHT", -2, 2)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92); icon:Hide()
    slot.icon = icon

    local hint = slot:CreateFontString(nil, "OVERLAY")
    hint:SetFontObject(GameFontNormalLarge); hint:SetPoint("CENTER")
    hint:SetText("+"); hint:SetTextColor(ACCENT_R, ACCENT_G, ACCENT_B, 0.6)
    slot.hint = hint

    slot:SetScript("OnEnter", function(self)
        slotBG:SetColorTexture(ACCENT_R * 0.2, ACCENT_G * 0.2, ACCENT_B * 0.2, 1.0)
        border:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 0.9)
        if GearSim.comparisonItemLink then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetHyperlink(GearSim.comparisonItemLink); GameTooltip:Show()
        else
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText("Compare Gear", ACCENT_R, ACCENT_G, ACCENT_B)
            GameTooltip:AddLine("Drag an item here to compare", 1, 1, 1)
            GameTooltip:Show()
        end
    end)
    slot:SetScript("OnLeave", function(self)
        if not GearSim.comparisonItemLink then slotBG:SetColorTexture(0.12, 0.12, 0.18, 1.0) end
        border:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 0.5); GameTooltip:Hide()
    end)

    slot:RegisterForDrag("LeftButton")
    slot:SetScript("OnReceiveDrag", function() GearSim:OnItemDropped() end)
    slot:RegisterForClicks("LeftButtonUp")
    slot:SetScript("OnClick", function() GearSim:OnItemDropped() end)
    self.dropSlot = slot; return slot
end

function GearSim:OnItemDropped()
    local infoType, itemID, itemLink = GetCursorInfo()
    if infoType == "item" and itemLink then self:SetComparisonItem(itemLink); ClearCursor() end
end

function GearSim:SetComparisonItem(itemLink)
    if not itemLink then return end
    if not self:GetItemEquipSlots(itemLink) then self:Print("That item is not equippable."); return end
    self.comparisonItemLink = itemLink

    local _, _, _, _, iconID = GetItemInfoInstant(itemLink)
    if iconID and self.dropSlot then
        self.dropSlot.icon:SetTexture(iconID); self.dropSlot.icon:Show()
        self.dropSlot.hint:Hide(); self.dropSlot.bg:SetColorTexture(0.05, 0.05, 0.08, 1.0)
    end

    local itemName = itemLink:match("%[(.-)%]") or "Unknown"
    local _, _, quality = GetItemInfo(itemLink)
    local qr, qg, qb = 1, 1, 1
    if quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality] then
        qr, qg, qb = ITEM_QUALITY_COLORS[quality].r, ITEM_QUALITY_COLORS[quality].g, ITEM_QUALITY_COLORS[quality].b
    end
    self.dropSlotLabel:SetText(itemName); self.dropSlotLabel:SetTextColor(qr, qg, qb, 1.0)

    if not self.lastResult then self:RunSim() end
    local result = self:CompareItem(itemLink)
    if result then
        local slotName = self:GetSlotName(result.slotID)
        local vsText = result.equippedLink and (result.equippedLink:match("%[(.-)%]") or "equipped") or "empty slot"
        self.dropSlotInfo:SetText(slotName .. " slot vs. " .. vsText); self.dropSlotInfo:Show()
        self:ShowComparisonResult(result)
    end
    self.clearBtn:Show()
end

-------------------------------------------------------------------------------
-- Show comparison results
-------------------------------------------------------------------------------
function GearSim:ShowComparisonResult(result)
    if not result then return end
    local modeLabel = self:GetModeLabel()

    self.newLabel:Show()
    self.newDPSValue:SetText(self:FormatNumber(result.dpsNew))
    if result.dpsDelta > 0 then self.newDPSValue:SetTextColor(0.4, 1.0, 0.5, 1.0)
    elseif result.dpsDelta < 0 then self.newDPSValue:SetTextColor(1.0, 0.5, 0.4, 1.0)
    else self.newDPSValue:SetTextColor(1.0, 0.85, 0.0, 1.0) end
    self.newDPSValue:Show()

    local delta = result.dpsDelta
    local pctChange = (result.dpsCurrent > 0) and (delta / result.dpsCurrent * 100) or 0
    local sign, r, g, b
    if delta > 0 then sign = "+"; r, g, b = 0.0, 1.0, 0.4
    elseif delta < 0 then sign = ""; r, g, b = 1.0, 0.3, 0.3
    else sign = ""; r, g, b = 0.7, 0.7, 0.7 end

    self.compareDeltaLabel:SetText(string.format("%s%s %s (%s%.1f%%)",
        sign, self:FormatNumber(delta), modeLabel, sign, pctChange))
    self.compareDeltaLabel:SetTextColor(r, g, b, 1.0); self.compareDeltaLabel:Show()

    self:ShowStatDeltaLines(result.statDeltas)
end

function GearSim:ShowMCComparisonResult(equippedMean, newMean, delta, pctChange, statDeltas, newMCResult)
    local modeLabel = self:GetModeLabel()
    self.newLabel:Show()
    self.newDPSValue:SetText(self:FormatNumber(newMean))
    if delta > 0 then self.newDPSValue:SetTextColor(0.4, 1.0, 0.5, 1.0)
    elseif delta < 0 then self.newDPSValue:SetTextColor(1.0, 0.5, 0.4, 1.0)
    else self.newDPSValue:SetTextColor(1.0, 0.85, 0.0, 1.0) end
    self.newDPSValue:Show()

    if newMCResult then
        self.newMCRangeLabel:SetText(string.format("%s - %s range (p5-p95)",
            self:FormatNumber(newMCResult.p5), self:FormatNumber(newMCResult.p95)))
        self.newMCRangeLabel:Show()
    end

    local sign, r, g, b
    if delta > 0 then sign = "+"; r, g, b = 0.0, 1.0, 0.4
    elseif delta < 0 then sign = ""; r, g, b = 1.0, 0.3, 0.3
    else sign = ""; r, g, b = 0.7, 0.7, 0.7 end

    self.compareDeltaLabel:SetText(string.format("%s%s %s (%s%.1f%%)",
        sign, self:FormatNumber(delta), modeLabel, sign, pctChange))
    self.compareDeltaLabel:SetTextColor(r, g, b, 1.0); self.compareDeltaLabel:Show()

    self:ShowStatDeltaLines(statDeltas)
end

function GearSim:ShowStatDeltaLines(statDeltas)
    local profile = self:GetActiveProfile()
    local entries = {}
    local d = statDeltas
    if d.primaryStat and d.primaryStat ~= 0 then
        table.insert(entries, { name = self:GetStatName(profile.primaryStat), val = d.primaryStat, isInt = true }) end
    if d.critRating and d.critRating ~= 0 then table.insert(entries, { name = "Crit", val = d.critRating, isInt = true }) end
    if d.hasteRating and d.hasteRating ~= 0 then table.insert(entries, { name = "Haste", val = d.hasteRating, isInt = true }) end
    if d.masteryRating and d.masteryRating ~= 0 then table.insert(entries, { name = "Mastery", val = d.masteryRating, isInt = true }) end
    if d.versRating and d.versRating ~= 0 then table.insert(entries, { name = "Vers", val = d.versRating, isInt = true }) end
    if d.weaponDPS and d.weaponDPS ~= 0 then table.insert(entries, { name = "Weapon DPS", val = d.weaponDPS, isInt = false }) end

    for i = 1, 5 do
        local line = self.compareStatLines[i]
        if i <= #entries then
            local e = entries[i]; local s = e.val > 0 and "+" or ""
            local sr, sg, sb
            if e.val > 0 then sr, sg, sb = MUTED_GREEN_R, MUTED_GREEN_G, MUTED_GREEN_B
            else sr, sg, sb = MUTED_RED_R, MUTED_RED_G, MUTED_RED_B end
            local valStr
            if e.isInt then
                valStr = s .. math.floor(e.val)
            else
                valStr = string.format("%s%.1f", s, e.val)
            end
            line:SetText(valStr .. " " .. e.name); line:SetTextColor(sr, sg, sb, 1.0); line:Show()
        else line:Hide() end
    end
end

function GearSim:ClearComparisonSlot()
    self.comparisonItemLink = nil
    if self.dropSlot then
        self.dropSlot.icon:Hide(); self.dropSlot.hint:Show()
        self.dropSlot.bg:SetColorTexture(0.12, 0.12, 0.18, 1.0)
    end
    self.dropSlotLabel:SetText("Drag an item here to compare")
    self.dropSlotLabel:SetTextColor(0.5, 0.5, 0.5, 1.0)
    self.dropSlotInfo:Hide(); self.newLabel:Hide(); self.newDPSValue:Hide()
    self.newMCRangeLabel:Hide(); self.compareDeltaLabel:Hide()
    for i = 1, 5 do self.compareStatLines[i]:Hide() end
    self.lastComparisonMC = nil; self.clearBtn:Hide()
end

function GearSim:CreateStatRow(parent, x, y, label)
    local row = {}
    row.label = parent:CreateFontString(nil, "OVERLAY")
    row.label:SetFontObject(GameFontNormalSmall)
    row.label:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    row.label:SetText(label); row.label:SetTextColor(0.75, 0.75, 0.75, 1.0)
    row.value = parent:CreateFontString(nil, "OVERLAY")
    row.value:SetFontObject(GameFontHighlightSmall)
    row.value:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -PADDING, y)
    row.value:SetText("--"); row.value:SetTextColor(1, 1, 1, 1.0)
    row.pct = parent:CreateFontString(nil, "OVERLAY")
    row.pct:SetFontObject(GameFontNormalSmall)
    row.pct:SetPoint("RIGHT", row.value, "LEFT", -8, 0)
    row.pct:SetTextColor(0.6, 0.6, 0.6, 1.0)
    return row
end

-------------------------------------------------------------------------------
-- Update UI
-------------------------------------------------------------------------------
function GearSim:UpdateUI(result)
    if not self.frame or not result then return end
    local profile = result.profile; local stats = result.stats

    local classColor = self:GetClassColor()
    self.specLabel:SetText(profile.name)
    self.specLabel:SetTextColor(classColor.r, classColor.g, classColor.b, 1.0)
    self.ilvlLabel:SetText(string.format("Item Level: %.1f  |  %d/16 slots",
        stats.avgItemLevel, stats.equippedSlots))

    self.statRows[1].label:SetText(stats.primaryStatName)
    self.statRows[1].value:SetText(self:FormatNumber(stats.primaryStat)); self.statRows[1].pct:SetText("")
    self.statRows[2].value:SetText(self:FormatNumber(stats.critRating))
    self.statRows[2].pct:SetText(string.format("%.2f%%", stats.critPct))
    self.statRows[3].value:SetText(self:FormatNumber(stats.hasteRating))
    self.statRows[3].pct:SetText(string.format("%.2f%%", stats.hastePct))
    self.statRows[4].value:SetText(self:FormatNumber(stats.masteryRating))
    self.statRows[4].pct:SetText(string.format("%.2f%%", stats.masteryPct))
    self.statRows[5].value:SetText(self:FormatNumber(stats.versRating))
    self.statRows[5].pct:SetText(string.format("%.2f%%", stats.versPct))

    self.dpsValue:SetText(self:FormatNumber(result.estimatedDPS))
    if profile.role == "tank" then self.dpsValue:SetTextColor(0.7, 0.7, 1.0, 1.0)
    elseif profile.role == "healer" and self.simMode == "hps" then self.dpsValue:SetTextColor(0.5, 1.0, 0.5, 1.0)
    else self.dpsValue:SetTextColor(1.0, 0.85, 0.0, 1.0) end

    if result.monteCarlo then
        local mc = result.monteCarlo
        self.mcRangeLabel:SetText(string.format("%s - %s range (p5-p95)  |  %s iter",
            self:FormatNumber(mc.p5), self:FormatNumber(mc.p95), self:FormatNumber(mc.iterations)))
        self.mcRangeLabel:Show()

        -- Show sim type: "Simulated" (rotation engine) vs "Estimated" (formula fallback)
        if mc.isSimulated then
            self.simTypeLabel:SetText("Simulated (rotation engine)")
            self.simTypeLabel:SetTextColor(0.3, 0.7, 0.4, 0.9)
        else
            self.simTypeLabel:SetText("Estimated (formula-based)")
            self.simTypeLabel:SetTextColor(0.6, 0.5, 0.3, 0.9)
        end
        self.simTypeLabel:Show()
    else
        self.mcRangeLabel:Hide()
        self.simTypeLabel:Hide()
    end

    self.statusText:SetText("Last run: " .. date("%H:%M:%S", result.timestamp))

    if self.comparisonItemLink then
        local compResult = self:CompareItem(self.comparisonItemLink)
        if compResult then self:ShowComparisonResult(compResult) end
    end
end

-------------------------------------------------------------------------------
-- Run Simulation (chained dual MC)
-------------------------------------------------------------------------------
function GearSim:OnSimButtonClick()
    if self.mcRunning then return end
    self.mcRunning = true
    local hasComparison = self.comparisonItemLink ~= nil
    local barWidth = FRAME_WIDTH - (PADDING * 2)
    local iterations = 1000

    self.simBtnText:SetText("Simulating...")
    self.simBtnInner:SetColorTexture(0.1, 0.1, 0.15, 1.0)
    self.progressBG:Show(); self.progressFill:Show(); self.progressFill:SetWidth(1)
    self.statusText:SetText("Running Monte Carlo simulation...")

    local quickResult = self:RunSim(); self:UpdateUI(quickResult)

    self:RunMonteCarlo(iterations,
        function(current, total)
            local pct = hasComparison and (current / total * 0.5) or (current / total)
            self.progressFill:SetWidth(math.max(1, barWidth * pct))
            local lbl = hasComparison and "Equipped" or "Simulating"
            self.simBtnText:SetText(string.format("%s... %d%%", lbl, math.floor(pct * 100)))
        end,
        function(mcResult)
            if not mcResult then
                self.mcRunning = false
                self.simBtnText:SetText("Run Simulation (1,000 iterations)")
                self.simBtnInner:SetColorTexture(ACCENT_R * 0.15, ACCENT_G * 0.15, ACCENT_B * 0.15, 1.0)
                return
            end
            self:UpdateUI(self.lastResult)

            if not hasComparison then
                self.mcRunning = false
                local ml = self:GetModeLabel()
                local simType = mcResult.isSimulated and "Sim" or "Est"
                self.statusText:SetText(string.format("%s complete: %s %s (median %s)  |  %s",
                    simType, self:FormatNumber(mcResult.mean), ml, self:FormatNumber(mcResult.median),
                    date("%H:%M:%S", mcResult.timestamp)))
                self.simBtnText:SetText("Run Simulation (1,000 iterations)")
                self.simBtnInner:SetColorTexture(ACCENT_R * 0.15, ACCENT_G * 0.15, ACCENT_B * 0.15, 1.0)
                C_Timer.After(1.5, function() self.progressBG:Hide(); self.progressFill:Hide() end)
                return
            end

            -- Phase 2: comparison MC
            local compResult = self:CompareItem(self.comparisonItemLink)
            if not compResult then self.mcRunning = false; self.simBtnText:SetText("Run Simulation (1,000 iterations)"); return end

            -- Build calcDeltas with weapon DPS conversion for MC (same as CompareItem)
            local calcDeltas = {}
            for k, v in pairs(compResult.statDeltas) do calcDeltas[k] = v end
            if compResult.isWeapon and calcDeltas.weaponDPS and calcDeltas.weaponDPS ~= 0 then
                calcDeltas.primaryStat = (calcDeltas.primaryStat or 0) + (calcDeltas.weaponDPS * 3.0)
            end

            local modStats = self:BuildStatsWithDelta(calcDeltas)
            if not modStats then self.mcRunning = false; self.simBtnText:SetText("Run Simulation (1,000 iterations)"); return end
            local equippedMCMean = mcResult.mean

            self:RunMonteCarlo(iterations,
                function(current, total)
                    local pct = 0.5 + (current / total) * 0.5
                    self.progressFill:SetWidth(math.max(1, barWidth * pct))
                    self.simBtnText:SetText(string.format("New gear... %d%%", math.floor(pct * 100)))
                end,
                function(newMCResult)
                    self.mcRunning = false
                    if newMCResult then
                        self.lastComparisonMC = newMCResult
                        local delta = newMCResult.mean - equippedMCMean
                        local pctChange = equippedMCMean > 0 and (delta / equippedMCMean * 100) or 0
                        self:ShowMCComparisonResult(equippedMCMean, newMCResult.mean, delta, pctChange,
                            compResult.statDeltas, newMCResult)
                        local ml = self:GetModeLabel()
                        self.statusText:SetText(string.format("MC: Equipped %s | New %s (%s%s %s)  |  %s",
                            self:FormatNumber(equippedMCMean), self:FormatNumber(newMCResult.mean),
                            delta >= 0 and "+" or "", self:FormatNumber(delta), ml,
                            date("%H:%M:%S", newMCResult.timestamp)))
                    end
                    self.simBtnText:SetText("Run Simulation (1,000 iterations)")
                    self.simBtnInner:SetColorTexture(ACCENT_R * 0.15, ACCENT_G * 0.15, ACCENT_B * 0.15, 1.0)
                    C_Timer.After(1.5, function() self.progressBG:Hide(); self.progressFill:Hide() end)
                end,
                modStats
            )
        end
    )
end

function GearSim:Toggle()
    if not self.frame then self:CreateUI() end
    if self.frame:IsShown() then self.frame:Hide()
    else
        self.frame:Show()
        self:RefreshModeLabels()
        local result = self:RunSim(); self:UpdateUI(result)
    end
end

function GearSim:GetClassColor()
    local _, className = UnitClass("player")
    if className and RAID_CLASS_COLORS and RAID_CLASS_COLORS[className] then return RAID_CLASS_COLORS[className] end
    return { r = 1, g = 1, b = 1 }
end

function GearSim:GetSlotName(slotID)
    local n = {[1]="Head",[2]="Neck",[3]="Shoulder",[5]="Chest",[6]="Waist",[7]="Legs",
        [8]="Feet",[9]="Wrist",[10]="Hands",[11]="Ring 1",[12]="Ring 2",
        [13]="Trinket 1",[14]="Trinket 2",[15]="Back",[16]="Main Hand",[17]="Off Hand"}
    return n[slotID] or ("Slot " .. slotID)
end
