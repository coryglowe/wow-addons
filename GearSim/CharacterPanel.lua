--[[
    GearSim - CharacterPanel.lua
    Hooks into the default Character Info panel and adds a "Sim Gear" button.
    12.0 compatible: SetColorTexture, SetFontObject, no file paths.
]]

GearSim = GearSim or {}

local ACCENT_R, ACCENT_G, ACCENT_B = 0.0, 0.7, 1.0

function GearSim:CreateCharacterPanelButton()
    if self.charPanelBtn then return end

    local anchor = PaperDollFrame or CharacterFrame
    if not anchor then return end

    local btn = CreateFrame("Button", "GearSimCharPanelButton", anchor)
    btn:SetSize(100, 26)
    btn:SetPoint("BOTTOMRIGHT", CharacterFrame, "BOTTOMRIGHT", -16, 8)
    btn:SetFrameStrata("HIGH")

    local bgBorder = btn:CreateTexture(nil, "BACKGROUND")
    bgBorder:SetPoint("TOPLEFT", -1, 1)
    bgBorder:SetPoint("BOTTOMRIGHT", 1, -1)
    bgBorder:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 0.6)

    local bgInner = btn:CreateTexture(nil, "BORDER")
    bgInner:SetAllPoints()
    bgInner:SetColorTexture(0.08, 0.08, 0.12, 0.95)

    local label = btn:CreateFontString(nil, "OVERLAY")
    label:SetFontObject(GameFontNormalSmall)
    label:SetPoint("CENTER", 0, 0)
    label:SetText("Sim Gear")
    label:SetTextColor(ACCENT_R, ACCENT_G, ACCENT_B, 1.0)

    btn:SetScript("OnEnter", function(self)
        bgInner:SetColorTexture(ACCENT_R * 0.2, ACCENT_G * 0.2, ACCENT_B * 0.2, 1.0)
        label:SetTextColor(1, 1, 1, 1.0)
        GameTooltip:SetOwner(self, "ANCHOR_TOPRIGHT")
        GameTooltip:SetText("GearSim", ACCENT_R, ACCENT_G, ACCENT_B)
        GameTooltip:AddLine("Simulate gear scores with your current equipment", 1, 1, 1)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function(self)
        bgInner:SetColorTexture(0.08, 0.08, 0.12, 0.95)
        label:SetTextColor(ACCENT_R, ACCENT_G, ACCENT_B, 1.0)
        GameTooltip:Hide()
    end)

    btn:RegisterForClicks("LeftButtonUp")
    btn:SetScript("OnClick", function()
        GearSim:Toggle()
    end)

    self.charPanelBtn = btn
    btn:Hide()
    self:HookCharacterPanelVisibility()
end

function GearSim:HookCharacterPanelVisibility()
    if not self.charPanelBtn then return end
    local btn = self.charPanelBtn

    if PaperDollFrame then
        -- Use only hooksecurefunc (safe, doesn't replace existing scripts)
        pcall(function()
            hooksecurefunc(PaperDollFrame, "Show", function() btn:Show() end)
        end)
        pcall(function()
            hooksecurefunc(PaperDollFrame, "Hide", function() btn:Hide() end)
        end)
        if CharacterFrame then
            pcall(function()
                hooksecurefunc(CharacterFrame, "Hide", function() btn:Hide() end)
            end)
        end

        -- Check current state
        if PaperDollFrame:IsVisible() then
            btn:Show()
        else
            btn:Hide()
        end
    else
        btn:Show()
    end
end

function GearSim:TryLateCharacterPanelInit()
    if self.charPanelBtn then return end
    if CharacterFrame and PaperDollFrame then
        self:CreateCharacterPanelButton()
    end
end
