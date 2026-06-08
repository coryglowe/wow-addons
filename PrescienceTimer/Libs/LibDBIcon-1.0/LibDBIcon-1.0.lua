-- LibDBIcon-1.0
-- Based on the standard WoW community library
-- Handles minimap button creation, positioning, and dragging
assert(LibStub, "LibDBIcon-1.0 requires LibStub")

local DBICON_MAJOR, DBICON_MINOR = "LibDBIcon-1.0", 50
local lib = LibStub:NewLibrary(DBICON_MAJOR, DBICON_MINOR)
if not lib then return end

lib.objects = lib.objects or {}
lib.callbackRegistered = lib.callbackRegistered or false
lib.callbacks = lib.callbacks or LibStub("CallbackHandler-1.0"):New(lib)
lib.notCreated = lib.notCreated or {}
lib.disabled = lib.disabled or {}

local ldb = LibStub("LibDataBroker-1.1")

-- Minimap shape definitions
local minimapShapes = {
    ["ROUND"]           = {true,  true,  true,  true },
    ["SQUARE"]          = {false, false, false, false},
    ["CORNER-TOPLEFT"]  = {false, false, false, true },
    ["CORNER-TOPRIGHT"] = {false, false, true,  false},
    ["CORNER-BOTTOMLEFT"]  = {false, true,  false, false},
    ["CORNER-BOTTOMRIGHT"] = {true,  false, false, false},
    ["SIDE-LEFT"]   = {false, true,  false, true },
    ["SIDE-RIGHT"]  = {true,  false, true,  false},
    ["SIDE-TOP"]    = {false, false, true,  true },
    ["SIDE-BOTTOM"] = {true,  true,  false, false},
    ["TRICORNER-TOPLEFT"]    = {false, true,  true,  true },
    ["TRICORNER-TOPRIGHT"]   = {true,  false, true,  true },
    ["TRICORNER-BOTTOMLEFT"] = {true,  true,  false, true },
    ["TRICORNER-BOTTOMRIGHT"]= {true,  true,  true,  false},
}

local function updatePosition(button, position)
    local angle = math.rad(position or 225)
    local x, y, q = math.cos(angle), math.sin(angle), 1
    if x < 0 then q = q + 1 end
    if y > 0 then q = q + 2 end
    local minimapShape = GetMinimapShape and GetMinimapShape() or "ROUND"
    local isDiag = minimapShapes[minimapShape] and minimapShapes[minimapShape][q]
    if isDiag then
        x = x * 80
        y = y * 80
    else
        x = math.max(-82, math.min(x * 110, 84))
        y = math.max(-86, math.min(y * 110, 82))
    end
    button:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

local function onDragStart(self)
    self:LockHighlight()
    self.isMouseDown = true
    self:SetScript("OnUpdate", function(self)
        local mx, my = Minimap:GetCenter()
        local cx, cy = GetCursorPosition()
        local scale = Minimap:GetEffectiveScale()
        cx, cy = cx / scale, cy / scale
        local pos = math.deg(math.atan2(cy - my, cx - mx)) % 360
        self.db.minimapPos = pos
        updatePosition(self, pos)
    end)
end

local function onDragStop(self)
    self:SetScript("OnUpdate", nil)
    self.isMouseDown = false
    self:UnlockHighlight()
end

local function onClick(self, button)
    local obj = self.dataObject
    if obj.OnClick then
        obj.OnClick(self, button)
    end
end

local function onEnter(self)
    if self.isMouseDown then return end
    local obj = self.dataObject
    if obj.OnTooltipShow then
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        obj.OnTooltipShow(GameTooltip)
        GameTooltip:Show()
    elseif obj.OnEnter then
        obj.OnEnter(self)
    end
end

local function onLeave(self)
    GameTooltip:Hide()
    local obj = self.dataObject
    if obj.OnLeave then
        obj.OnLeave(self)
    end
end

local function createButton(name, object, db)
    local button = CreateFrame("Button", "LibDBIcon10_"..name, Minimap)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:SetSize(32, 32)
    button:SetMovable(true)
    button:SetClampedToScreen(true)
    button:RegisterForClicks("anyUp")
    button:RegisterForDrag("LeftButton")

    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local overlay = button:CreateTexture(nil, "OVERLAY")
    overlay:SetSize(54, 54)
    overlay:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    overlay:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)

    local background = button:CreateTexture(nil, "BACKGROUND")
    background:SetSize(26, 26)
    background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    background:SetPoint("CENTER", button, "CENTER", 0, 1)

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER", button, "CENTER", 0, 1)
    button.icon = icon

    -- Apply circular mask if available
    pcall(function()
        icon:SetMask("Interface\\CharacterFrame\\TempPortraitAlphaMask")
    end)

    button.dataObject = object
    button.db = db

    button:SetScript("OnClick", onClick)
    button:SetScript("OnDragStart", onDragStart)
    button:SetScript("OnDragStop", onDragStop)
    button:SetScript("OnEnter", onEnter)
    button:SetScript("OnLeave", onLeave)

    -- Set initial icon
    icon:SetTexture(object.icon or "Interface\\Icons\\INV_Misc_QuestionMark")

    lib.objects[name] = button

    if db.minimapPos == nil then
        db.minimapPos = 225
    end

    if db.hide then
        button:Hide()
    else
        button:Show()
    end

    updatePosition(button, db.minimapPos)
    lib.callbacks:Fire("LibDBIcon_IconCreated", button, name)
end

function lib:Register(name, object, db)
    if not object.icon then
        object.icon = "Interface\\Icons\\INV_Misc_QuestionMark"
    end
    if not db or not db.minimapPos then
        if db then
            db.minimapPos = db.minimapPos or 225
            db.hide = db.hide or false
        else
            db = { minimapPos = 225, hide = false }
        end
    end

    if lib.objects[name] then return end
    lib.notCreated[name] = { object = object, db = db }

    -- Create immediately if Minimap exists
    if Minimap then
        createButton(name, object, db)
        lib.notCreated[name] = nil
    end
end

function lib:Show(name)
    if lib.objects[name] then
        lib.objects[name]:Show()
        lib.objects[name]:SetAlpha(1)
    end
end

function lib:Hide(name)
    if lib.objects[name] then
        lib.objects[name]:Hide()
    end
end

function lib:IsRegistered(name)
    return lib.objects[name] and true or false
end

function lib:Refresh(name, db)
    local button = lib.objects[name]
    if button then
        if db then button.db = db end
        updatePosition(button, button.db.minimapPos)
    end
end

function lib:GetMinimapButton(name)
    return lib.objects[name]
end

-- Compartment stubs
function lib:IsButtonCompartmentAvailable()
    return false
end

function lib:IsButtonInCompartment(name)
    return false
end

function lib:AddButtonToCompartment(name) end
function lib:RemoveButtonFromCompartment(name) end

-- Create any queued buttons
local f = CreateFrame("Frame")
f:SetScript("OnEvent", function()
    for name, data in pairs(lib.notCreated) do
        createButton(name, data.object, data.db)
        lib.notCreated[name] = nil
    end
end)
f:RegisterEvent("PLAYER_LOGIN")
