----------------------------------------------------------------------
-- MFR - ExportImport.lua
-- UI for exporting and importing player data (blacklist/favorites)
----------------------------------------------------------------------
local ADDON_NAME, MFR = ...

local DIALOG_WIDTH = 500
local DIALOG_HEIGHT = 380

----------------------------------------------------------------------
-- Export Frame
----------------------------------------------------------------------

function MFR:ShowExportFrame()
    if not self.exportFrame then
        self.exportFrame = self:CreateExportImportFrame("Export", true)
    end

    local frame = self.exportFrame

    -- Generate export data
    local data = self:ExportData()
    frame.editBox:SetText(data)
    frame.editBox:HighlightText()
    frame.editBox:SetFocus()

    -- Count
    local totalEntries = self:GetEntryCount()
    local playerCount = self:GetPlayerCount()
    frame.infoText:SetText(string.format(
        "Exporting |cffFFD640%d entries|r across |cffFFD640%d players|r.\nCopy the text below to back up or share your data.",
        totalEntries, playerCount
    ))

    frame:Show()
end

----------------------------------------------------------------------
-- Import Frame
----------------------------------------------------------------------

function MFR:ShowImportFrame()
    if not self.importFrame then
        self.importFrame = self:CreateExportImportFrame("Import", false)
    end

    local frame = self.importFrame
    frame.editBox:SetText("")
    frame.infoText:SetText("Paste exported MFR data below and click Import.\nExisting players will not be overwritten unless you check the box.")

    frame:Show()
    frame.editBox:SetFocus()
end

----------------------------------------------------------------------
-- Shared frame creation
----------------------------------------------------------------------

function MFR:CreateExportImportFrame(mode, isExport)
    local frameName = "MFR" .. mode .. "Frame"
    local frame = CreateFrame("Frame", frameName, UIParent, "BackdropTemplate")
    frame:SetSize(DIALOG_WIDTH, DIALOG_HEIGHT)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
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

    tinsert(UISpecialFrames, frameName)

    -- Title
    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -16)
    title:SetText("|cffFFD640MythicFriendRater|r - " .. mode)

    -- Close button
    local closeBtn = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", -4, -4)

    -- Info text
    frame.infoText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    frame.infoText:SetPoint("TOPLEFT", 16, -40)
    frame.infoText:SetPoint("TOPRIGHT", -16, -40)
    frame.infoText:SetJustifyH("LEFT")
    frame.infoText:SetWordWrap(true)

    -- Scrollable edit box
    local scrollFrame = CreateFrame("ScrollFrame", frameName .. "Scroll", frame, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", 16, -90)
    scrollFrame:SetPoint("BOTTOMRIGHT", -32, 50)

    local editBox = CreateFrame("EditBox", frameName .. "EditBox", scrollFrame)
    editBox:SetMultiLine(true)
    editBox:SetAutoFocus(false)
    editBox:SetFontObject(GameFontHighlightSmall)
    editBox:SetWidth(DIALOG_WIDTH - 64)
    editBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    scrollFrame:SetScrollChild(editBox)

    frame.editBox = editBox

    if isExport then
        -- Select All button
        local selectBtn = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        selectBtn:SetSize(100, 26)
        selectBtn:SetPoint("BOTTOMLEFT", 16, 14)
        selectBtn:SetText("Select All")
        selectBtn:SetScript("OnClick", function()
            editBox:HighlightText()
            editBox:SetFocus()
        end)

        -- Close btn
        local doneBtn = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        doneBtn:SetSize(100, 26)
        doneBtn:SetPoint("BOTTOMRIGHT", -16, 14)
        doneBtn:SetText("Done")
        doneBtn:SetScript("OnClick", function() frame:Hide() end)
    else
        -- Overwrite checkbox
        local overwriteCheck = CreateFrame("CheckButton", frameName .. "Overwrite", frame, "UICheckButtonTemplate")
        overwriteCheck:SetPoint("BOTTOMLEFT", 16, 12)
        overwriteCheck:SetSize(24, 24)

        local checkLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        checkLabel:SetPoint("LEFT", overwriteCheck, "RIGHT", 4, 0)
        checkLabel:SetText("Overwrite existing players")
        frame.overwriteCheck = overwriteCheck

        -- Import button
        local importBtn = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        importBtn:SetSize(100, 26)
        importBtn:SetPoint("BOTTOMRIGHT", -16, 14)
        importBtn:SetText("Import")
        importBtn:SetScript("OnClick", function()
            local data = editBox:GetText()
            local overwrite = overwriteCheck:GetChecked()
            local success, msg = MFR:ImportData(data, overwrite)
            if success then
                MFR:Print(msg)
                MFR:RefreshMainFrame()
                frame:Hide()
            else
                MFR:Print("|cffff4444Import failed:|r " .. (msg or "Unknown error"))
            end
        end)

        -- Cancel button
        local cancelBtn = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        cancelBtn:SetSize(100, 26)
        cancelBtn:SetPoint("RIGHT", importBtn, "LEFT", -8, 0)
        cancelBtn:SetText("Cancel")
        cancelBtn:SetScript("OnClick", function() frame:Hide() end)
    end

    frame:Hide()
    return frame
end
