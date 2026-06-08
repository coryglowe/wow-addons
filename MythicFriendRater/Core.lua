----------------------------------------------------------------------
-- MFR - Core.lua
-- Addon initialization, namespace, constants, slash commands
----------------------------------------------------------------------
local ADDON_NAME, MFR = ...

-- Public namespace
MythicFriendRater = MFR

-- Version
MFR.VERSION = "1.2.5"

-- Constants
MFR.STATUS = {
    NEUTRAL   = "neutral",
    FAVORITE  = "favorite",
    BLACKLIST = "blacklist",
}

MFR.MAX_RATING = 5

-- Environment types
MFR.ENV = {
    MYTHICPLUS = "mythicplus",
    DUNGEON    = "dungeon",
    RAID       = "raid",
    ARENA      = "arena",
    BG         = "bg",
}

MFR.ENV_DISPLAY = {
    [MFR.ENV.MYTHICPLUS] = { label = "M+",      color = { r = 0.0, g = 0.8, b = 1.0 } },
    [MFR.ENV.DUNGEON]    = { label = "Dungeon",  color = { r = 0.6, g = 0.8, b = 0.6 } },
    [MFR.ENV.RAID]       = { label = "Raid",     color = { r = 1.0, g = 0.5, b = 0.2 } },
    [MFR.ENV.ARENA]      = { label = "Arena",    color = { r = 1.0, g = 0.2, b = 0.2 } },
    [MFR.ENV.BG]         = { label = "BG",       color = { r = 0.2, g = 1.0, b = 0.2 } },
}

-- All env keys in display order for dropdowns
MFR.ENV_LIST = { "mythicplus", "dungeon", "raid", "arena", "bg" }

-- Detect environment from GetInstanceInfo
function MFR:DetectEnvironment()
    local _, instanceType, difficultyID = GetInstanceInfo()
    if instanceType == "party" then
        if difficultyID == 8 then
            return self.ENV.MYTHICPLUS
        else
            return self.ENV.DUNGEON
        end
    elseif instanceType == "raid" then
        return self.ENV.RAID
    elseif instanceType == "arena" then
        return self.ENV.ARENA
    elseif instanceType == "pvp" then
        return self.ENV.BG
    end
    return nil
end

-- Get colored env label
function MFR:GetEnvLabel(env)
    local info = self.ENV_DISPLAY[env]
    if info then
        return self:ColorText(info.label, info.color.r, info.color.g, info.color.b)
    end
    return env or "?"
end

-- Class colors (fallback if RAID_CLASS_COLORS unavailable)
MFR.CLASS_COLORS = {
    WARRIOR     = { r = 0.78, g = 0.61, b = 0.43 },
    PALADIN     = { r = 0.96, g = 0.55, b = 0.73 },
    HUNTER      = { r = 0.67, g = 0.83, b = 0.45 },
    ROGUE       = { r = 1.00, g = 0.96, b = 0.41 },
    PRIEST      = { r = 1.00, g = 1.00, b = 1.00 },
    DEATHKNIGHT = { r = 0.77, g = 0.12, b = 0.23 },
    SHAMAN      = { r = 0.00, g = 0.44, b = 0.87 },
    MAGE        = { r = 0.25, g = 0.78, b = 0.92 },
    WARLOCK     = { r = 0.53, g = 0.53, b = 0.93 },
    MONK        = { r = 0.00, g = 1.00, b = 0.60 },
    DRUID       = { r = 1.00, g = 0.49, b = 0.04 },
    DEMONHUNTER = { r = 0.64, g = 0.19, b = 0.79 },
    EVOKER      = { r = 0.20, g = 0.58, b = 0.50 },
}

-- Role icons - use texture file + texcoords (reliable across all WoW versions)
-- Source: Interface\LFGFrame\UI-LFG-ICON-PORTRAITROLES
MFR.ROLE_ICON_TEXTURE = "Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES"
MFR.ROLE_TEXCOORDS = {
    TANK    = { 0,       0.296875, 0.34375, 0.640625 },
    HEALER  = { 0.3125,  0.609375, 0,       0.296875 },
    DAMAGER = { 0.3125,  0.609375, 0.34375, 0.640625 },
}

-- Helper: apply role icon to a texture object
function MFR:SetRoleIcon(texture, role)
    local coords = self.ROLE_TEXCOORDS[role]
    if coords then
        texture:SetTexture(self.ROLE_ICON_TEXTURE)
        texture:SetTexCoord(unpack(coords))
        texture:Show()
        return true
    end
    texture:Hide()
    return false
end

-- Status display config
MFR.STATUS_DISPLAY = {
    [MFR.STATUS.FAVORITE]  = { color = { r = 0.2, g = 0.9, b = 0.2 }, label = "Favorite" },
    [MFR.STATUS.BLACKLIST] = { color = { r = 0.9, g = 0.2, b = 0.2 }, label = "Blacklisted" },
    [MFR.STATUS.NEUTRAL]   = { color = { r = 0.7, g = 0.7, b = 0.7 }, label = "Neutral" },
}

-- Helper: set a texture to show a favorite (green +) or blacklist (red x) icon
-- Uses Interface\Buttons textures which are guaranteed to exist
function MFR:SetStatusIcon(texture, status)
    if status == MFR.STATUS.FAVORITE then
        texture:SetTexture("Interface\\BUTTONS\\UI-PlusButton-Up")
        texture:SetVertexColor(0.2, 1.0, 0.2)
        texture:SetDesaturated(false)
        texture:SetAlpha(1.0)
        texture:Show()
        return true
    elseif status == MFR.STATUS.BLACKLIST then
        texture:SetTexture("Interface\\BUTTONS\\UI-StopButton")
        texture:SetVertexColor(1.0, 0.2, 0.2)
        texture:SetDesaturated(false)
        texture:SetAlpha(1.0)
        texture:Show()
        return true
    else
        texture:Hide()
        return false
    end
end

-- Helper: set a fav/blacklist button to its dimmed "unselected" state
function MFR:SetStatusButtonDimmed(texture, isFav)
    if isFav then
        texture:SetTexture("Interface\\BUTTONS\\UI-PlusButton-Up")
        texture:SetVertexColor(0.3, 0.7, 0.3)
    else
        texture:SetTexture("Interface\\BUTTONS\\UI-StopButton")
        texture:SetVertexColor(0.7, 0.3, 0.3)
    end
    texture:SetDesaturated(false)
    texture:SetAlpha(0.6)
end

----------------------------------------------------------------------
-- Utility Functions
----------------------------------------------------------------------

function MFR:GetClassColor(classToken)
    if RAID_CLASS_COLORS and RAID_CLASS_COLORS[classToken] then
        return RAID_CLASS_COLORS[classToken]
    end
    return self.CLASS_COLORS[classToken] or { r = 1, g = 1, b = 1 }
end

function MFR:ColorText(text, r, g, b)
    return string.format("|cff%02x%02x%02x%s|r", r * 255, g * 255, b * 255, text)
end

function MFR:ClassColorText(text, classToken)
    local c = self:GetClassColor(classToken)
    return self:ColorText(text, c.r, c.g, c.b)
end

function MFR:FormatTimestamp(timestamp)
    if not timestamp then return "N/A" end
    return date("%m/%d/%y", timestamp)
end

function MFR:FormatDuration(seconds)
    if not seconds then return "N/A" end
    local m = math.floor(seconds / 60)
    local s = seconds % 60
    return string.format("%d:%02d", m, s)
end

function MFR:Print(msg)
    print("|cffFFD640[MFR]|r " .. tostring(msg))
end

-- Create a full-screen invisible overlay behind a popup frame.
-- Clicking the overlay closes the popup. The overlay shows/hides
-- with the popup via OnShow/OnHide scripts on the parent.
function MFR:CreateClickOutsideOverlay(popupFrame)
    local overlay = CreateFrame("Button", nil, UIParent)
    overlay:SetAllPoints(UIParent)
    overlay:SetFrameStrata("DIALOG")
    overlay:SetFrameLevel(popupFrame:GetFrameLevel() - 1)
    overlay:EnableMouse(true)
    overlay:RegisterForClicks("AnyUp")
    overlay:SetScript("OnClick", function()
        popupFrame:Hide()
    end)

    -- Dark background to dim everything behind the popup
    local bg = overlay:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.7)

    overlay:Hide()
    return overlay
end

-- Determine a unit's role using multiple fallback methods
-- 1. UnitGroupRolesAssigned (formal LFG role)
-- 2. GetInspectSpecialization + GetSpecializationRoleByID (spec-based)
function MFR:GetUnitRole(unit)
    if not unit or not UnitExists(unit) then return nil end

    -- Try formal role assignment first
    local role = UnitGroupRolesAssigned(unit)
    if role and role ~= "NONE" and role ~= "" then
        return role
    end

    -- Fallback: determine role from the unit's active spec
    local specID
    if UnitIsUnit(unit, "player") then
        -- For the player, use GetSpecialization + GetSpecializationInfo
        local specIndex = GetSpecialization()
        if specIndex then
            local id, _, _, _, specRole = GetSpecializationInfo(specIndex)
            if specRole and specRole ~= "" then
                return specRole
            end
        end
    else
        -- For other units, use inspect-based spec lookup
        specID = GetInspectSpecialization(unit)
        if specID and specID > 0 then
            local specRole = GetSpecializationRoleByID(specID)
            if specRole and specRole ~= "" and specRole ~= "0" then
                return specRole
            end
        end
    end

    return nil
end

-- Get a player key from name and realm
function MFR:PlayerKey(name, realm)
    if not name then return nil end
    -- Strip WoW's cross-realm (*) marker, e.g. "Tygmarth (*)" -> "Tygmarth"
    name = name:gsub(" ?%(%*%)", "")
    realm = realm or GetNormalizedRealmName() or ""
    realm = realm:gsub(" ?%(%*%)", "")
    -- Strip realm from name if already included
    if name:find("-") then
        return name
    end
    if realm == "" then
        realm = GetNormalizedRealmName() or "UnknownRealm"
    end
    return name .. "-" .. realm
end

-- Split a player key into name and realm
function MFR:SplitPlayerKey(key)
    local name, realm = key:match("^(.+)-(.+)$")
    return name or key, realm or ""
end

-- Find the most relevant env data for a player (M+ > Dungeon > first available)
function MFR:GetBestEnvData(player)
    if not player or not player.environments then return nil end
    local best = player.environments[self.ENV.MYTHICPLUS]
        or player.environments[self.ENV.DUNGEON]
    if not best then
        for _, ed in pairs(player.environments) do
            best = ed
            break
        end
    end
    return best
end

-- Check if RaiderIO addon is available
function MFR:HasRaiderIO()
    return RaiderIO and RaiderIO.GetProfile and true or false
end

-- Get RaiderIO score for a player (returns nil if unavailable)
function MFR:GetRaiderIOScore(name, realm)
    if not self:HasRaiderIO() then return nil end
    local profile = RaiderIO.GetProfile(name, realm)
    if profile and profile.mythicKeystoneProfile and profile.mythicKeystoneProfile.hasRenderableData then
        return profile.mythicKeystoneProfile.currentScore
    end
    return nil
end

-- Get RaiderIO score color
function MFR:GetRaiderIOScoreColor(score)
    if not score or not self:HasRaiderIO() or not RaiderIO.GetScoreColor then
        return 1, 1, 1
    end
    return RaiderIO.GetScoreColor(score)
end

----------------------------------------------------------------------
-- Rating Notification Whispers
-- Sends an opt-in whisper to a player when they are given 5 stars
-- or favorited. OFF by default. Controlled via Settings panel.
----------------------------------------------------------------------

function MFR:SendRatingNotification(key, triggerType)
    local s = self.db and self.db.settings
    if not s then return end

    -- Master toggle must be on
    if not s.sendRatingNotification then return end

    -- Per-trigger checks
    if triggerType == "fivestar" and not s.notifyOnFiveStar then return end
    if triggerType == "favorite" and not s.notifyOnFavorite then return end

    -- Per-player cooldown
    local cooldownSecs = (s.notificationCooldownHours or 24) * 3600
    local now = time()
    self.db.notificationsSent = self.db.notificationsSent or {}
    local lastSent = self.db.notificationsSent[key] or 0
    if (now - lastSent) < cooldownSecs then return end

    -- Build the message — always includes sender name, no link
    local myName = UnitName("player") or "Someone"
    local stars = "5 out of 5"
    local msg

    if triggerType == "fivestar" then
        msg = "[MFR] " .. myName .. " rated you " .. stars .. " on MythicFriendRater!"
    else -- "favorite"
        msg = "[MFR] " .. myName .. " added you as a favorite on MythicFriendRater!"
    end

    -- Resolve whisper target (same-realm by name only, cross-realm as Name-Realm)
    local targetName, targetRealm = self:SplitPlayerKey(key)
    local myRealm = GetNormalizedRealmName() or ""
    local whisperTarget
    if targetRealm == "" or targetRealm == myRealm then
        whisperTarget = targetName
    else
        whisperTarget = targetName .. "-" .. targetRealm
    end

    -- Send safely; silently fails if target is offline / unreachable
    local ok = pcall(SendChatMessage, msg, "WHISPER", nil, whisperTarget)
    if ok then
        self.db.notificationsSent[key] = now
    end
end

----------------------------------------------------------------------
-- Initialization
----------------------------------------------------------------------

local initFrame = CreateFrame("Frame")
initFrame:RegisterEvent("ADDON_LOADED")
initFrame:RegisterEvent("PLAYER_LOGIN")
initFrame:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        MFR:InitDB()
        MFR:Print("v" .. MFR.VERSION .. " loaded. Type |cff00ff00/mfr|r to open.")
    elseif event == "PLAYER_LOGIN" then
        MFR:RegisterEvents()
        MFR:CreateMinimapButton()
        MFR:AutoPrune()
        self:UnregisterEvent("PLAYER_LOGIN")
    end
end)

----------------------------------------------------------------------
-- Minimap Button (via LibDBIcon-1.0)
----------------------------------------------------------------------

function MFR:CreateMinimapButton()
    local ldbi = LibStub("LibDBIcon-1.0", true)
    if not ldbi then
        self:Print("Warning: LibDBIcon not found. Minimap button disabled.")
        return
    end

    -- Initialize the saved variable for minimap position
    if not MFRMinimapIconDB then
        MFRMinimapIconDB = { minimapPos = 220, hide = false }
    end

    -- Create a LibDataBroker data object
    local ldb = LibStub("LibDataBroker-1.1")
    local dataObj = ldb:NewDataObject("MythicFriendRater", {
        type = "launcher",
        icon = "Interface\\AddOns\\MythicFriendRater\\icon",
        OnClick = function(self, button)
            if button == "LeftButton" then
                if IsShiftKeyDown() then
                    MFR:ToggleGroupCheck()
                else
                    MFR:ToggleMainFrame()
                end
            elseif button == "RightButton" then
                MFR:ToggleSettings()
            end
        end,
        OnTooltipShow = function(tooltip)
            tooltip:SetText("|cffFFD640MythicFriendRater|r")
            local count = MFR:GetPlayerCount()
            tooltip:AddLine(count .. " players tracked", 0.7, 0.7, 0.7)
            tooltip:AddLine(" ")
            tooltip:AddLine("|cff00ff00Left-click:|r Open MFR", 0.8, 0.8, 0.8)
            tooltip:AddLine("|cff00ff00Shift+Left-click:|r Group Check", 0.8, 0.8, 0.8)
            tooltip:AddLine("|cff00ff00Right-click:|r Settings", 0.8, 0.8, 0.8)
            tooltip:AddLine("|cff00ff00Drag:|r Move button", 0.8, 0.8, 0.8)
        end,
    })

    -- Register with LibDBIcon
    ldbi:Register("MythicFriendRater", dataObj, MFRMinimapIconDB)
end

----------------------------------------------------------------------
-- Slash Commands
----------------------------------------------------------------------

SLASH_MYTHICFRIENDRATER1 = "/mfr"
SLASH_MYTHICFRIENDRATER2 = "/mythicfriendrater"
SLASH_MYTHICFRIENDRATER3 = "/mb"

SlashCmdList["MYTHICFRIENDRATER"] = function(input)
    local cmd = (input or ""):trim():lower()

    if cmd == "" or cmd == "open" or cmd == "show" then
        MFR:ToggleMainFrame()
    elseif cmd == "export" then
        MFR:ShowExportFrame()
    elseif cmd == "import" then
        MFR:ShowImportFrame()
    elseif cmd == "config" or cmd == "settings" then
        MFR:ToggleSettings()
    elseif cmd == "group" or cmd == "gc" then
        MFR:ToggleGroupCheck()
    elseif cmd == "minimap" then
        local ldbi = LibStub("LibDBIcon-1.0", true)
        if not ldbi then
            MFR:Print("Minimap button library not loaded.")
            return
        end
        MFRMinimapIconDB = MFRMinimapIconDB or {}
        MFRMinimapIconDB.hide = not MFRMinimapIconDB.hide
        if MFRMinimapIconDB.hide then
            ldbi:Hide("MythicFriendRater")
            MFR:Print("Minimap button hidden. Type |cff00ff00/mfr minimap|r to show again.")
        else
            ldbi:Show("MythicFriendRater")
            MFR:Print("Minimap button shown.")
        end
    elseif cmd == "help" then
        MFR:Print("Commands:")
        MFR:Print("  |cff00ff00/mfr|r - Toggle the main window")
        MFR:Print("  |cff00ff00/mfr config|r - Open settings panel")
        MFR:Print("  |cff00ff00/mfr group|r - Check group members against your MFR data")
        MFR:Print("  |cff00ff00/mfr export|r - Export player data")
        MFR:Print("  |cff00ff00/mfr import|r - Import player data")
        MFR:Print("  |cff00ff00/mfr minimap|r - Toggle minimap button")
        MFR:Print("  |cff00ff00/mfr help|r - Show this help")
    else
        MFR:Print("Unknown command. Type |cff00ff00/mfr help|r for help.")
    end
end
