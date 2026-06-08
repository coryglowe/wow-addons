--[[
    GearSim - MinimapButton.lua
    Minimap button with drag-to-reposition around the minimap ring.
    12.0 compatible: SetColorTexture for fills, SetFontObject for text,
    no texture file paths.
]]

GearSim = GearSim or {}

local BUTTON_SIZE = 32
local MINIMAP_RADIUS = 80
local ACCENT_R, ACCENT_G, ACCENT_B = 0.0, 0.7, 1.0

-------------------------------------------------------------------------------
-- Minimap button positioning math
-------------------------------------------------------------------------------
local function GetMinimapButtonPosition(angle)
    local rads = math.rad(angle)
    local x = math.cos(rads) * MINIMAP_RADIUS
    local y = math.sin(rads) * MINIMAP_RADIUS
    return x, y
end

local function GetAngleFromCursor()
    local mx, my = Minimap:GetCenter()
    local cx, cy = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    cx, cy = cx / scale, cy / scale
    local angle = math.deg(math.atan2(cy - my, cx - mx))
    return angle
end

-------------------------------------------------------------------------------
-- Create the minimap button
-------------------------------------------------------------------------------
function GearSim:CreateMinimapButton()
    if self.minimapButton then return end

    local btn = CreateFrame("Button", "GearSimMinimapButton", Minimap)
    btn:SetSize(BUTTON_SIZE, BUTTON_SIZE)
    btn:SetFrameStrata("MEDIUM")
    btn:SetFrameLevel(8)
    btn:SetClampedToScreen(true)

    -- Circular background: dark circle
    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.1, 0.1, 0.15, 1.0)

    -- Inner colored circle (slightly smaller to create border effect)
    local inner = btn:CreateTexture(nil, "BORDER")
    inner:SetPoint("TOPLEFT", 2, -2)
    inner:SetPoint("BOTTOMRIGHT", -2, 2)
    inner:SetColorTexture(0.12, 0.12, 0.18, 1.0)

    -- Accent ring top
    local ringTop = btn:CreateTexture(nil, "ARTWORK")
    ringTop:SetPoint("TOPLEFT", 0, 0)
    ringTop:SetPoint("TOPRIGHT", 0, 0)
    ringTop:SetHeight(2)
    ringTop:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 0.9)

    -- Accent ring bottom
    local ringBot = btn:CreateTexture(nil, "ARTWORK")
    ringBot:SetPoint("BOTTOMLEFT", 0, 0)
    ringBot:SetPoint("BOTTOMRIGHT", 0, 0)
    ringBot:SetHeight(2)
    ringBot:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 0.9)

    -- Accent ring left
    local ringLeft = btn:CreateTexture(nil, "ARTWORK")
    ringLeft:SetPoint("TOPLEFT", 0, 0)
    ringLeft:SetPoint("BOTTOMLEFT", 0, 0)
    ringLeft:SetWidth(2)
    ringLeft:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 0.9)

    -- Accent ring right
    local ringRight = btn:CreateTexture(nil, "ARTWORK")
    ringRight:SetPoint("TOPRIGHT", 0, 0)
    ringRight:SetPoint("BOTTOMRIGHT", 0, 0)
    ringRight:SetWidth(2)
    ringRight:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 0.9)

    -- "GS" label in the center
    local label = btn:CreateFontString(nil, "OVERLAY")
    label:SetFontObject(GameFontNormalSmall)
    label:SetPoint("CENTER", 0, 0)
    label:SetText("GS")
    label:SetTextColor(ACCENT_R, ACCENT_G, ACCENT_B, 1.0)
    btn.label = label

    -- Hover highlight
    btn:SetScript("OnEnter", function(self)
        inner:SetColorTexture(ACCENT_R * 0.2, ACCENT_G * 0.2, ACCENT_B * 0.2, 1.0)
        label:SetTextColor(1, 1, 1, 1.0)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("GearSim", ACCENT_R, ACCENT_G, ACCENT_B)
        GameTooltip:AddLine("Left-click to toggle panel", 1, 1, 1)
        GameTooltip:AddLine("Right-click + drag to move", 0.7, 0.7, 0.7)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function(self)
        inner:SetColorTexture(0.12, 0.12, 0.18, 1.0)
        label:SetTextColor(ACCENT_R, ACCENT_G, ACCENT_B, 1.0)
        GameTooltip:Hide()
    end)

    -- Click handler
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:SetScript("OnClick", function(self, button)
        if button == "LeftButton" then
            GearSim:Toggle()
        end
    end)

    -- Drag to reposition around the minimap ring
    btn:RegisterForDrag("RightButton")
    btn:SetScript("OnDragStart", function(self)
        self.isDragging = true
        self:SetScript("OnUpdate", function(self)
            if self.isDragging then
                local angle = GetAngleFromCursor()
                GearSim:SetMinimapButtonAngle(angle)
            end
        end)
    end)
    btn:SetScript("OnDragStop", function(self)
        self.isDragging = false
        self:SetScript("OnUpdate", nil)
    end)

    self.minimapButton = btn

    -- Set initial position from saved data or default
    local angle = 225
    if GearSimDB and GearSimDB.minimapAngle then
        angle = GearSimDB.minimapAngle
    end
    self:SetMinimapButtonAngle(angle)
end

-------------------------------------------------------------------------------
-- Position the button at a given angle around the minimap
-------------------------------------------------------------------------------
function GearSim:SetMinimapButtonAngle(angle)
    if not self.minimapButton then return end

    local x, y = GetMinimapButtonPosition(angle)
    self.minimapButton:ClearAllPoints()
    self.minimapButton:SetPoint("CENTER", Minimap, "CENTER", x, y)

    -- Save angle
    if GearSimDB then
        GearSimDB.minimapAngle = angle
    end
end
