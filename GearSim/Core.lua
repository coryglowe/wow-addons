--[[
    GearSim - Core.lua
    Addon initialization, event handling, and slash commands.
]]

GearSim = GearSim or {}

local addonFrame = CreateFrame("Frame")

addonFrame:RegisterEvent("ADDON_LOADED")
addonFrame:RegisterEvent("PLAYER_LOGIN")
addonFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
addonFrame:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")

addonFrame:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == "GearSim" then
            GearSim:OnAddonLoaded()
        elseif arg1 == "Blizzard_CharacterFrame" or arg1 == "Blizzard_CharacterUI" then
            GearSim:TryLateCharacterPanelInit()
        end
    elseif event == "PLAYER_LOGIN" then
        GearSim:OnPlayerLogin()
    elseif event == "PLAYER_ENTERING_WORLD" then
        GearSim:OnEnteringWorld()
    elseif event == "ACTIVE_TALENT_GROUP_CHANGED" then
        -- Spec changed: clear saved mode override so auto-detect picks up new role
        if GearSimDB then
            GearSimDB.simMode = nil
        end
        GearSim:AutoDetectMode()
        -- Refresh UI if open
        if GearSim.frame and GearSim.frame:IsShown() then
            GearSim:RefreshModeLabels()
        end
    end
end)

function GearSim:OnAddonLoaded()
    if not GearSimDB then
        GearSimDB = {
            simMode = nil,  -- nil = auto-detect
        }
    end
end

function GearSim:OnPlayerLogin()
    SLASH_GEARSIM1 = "/gearsim"
    SLASH_GEARSIM2 = "/gs"
    SlashCmdList["GEARSIM"] = function(msg)
        GearSim:HandleSlashCommand(msg)
    end

    self:AutoDetectMode()
    self:InitTooltipHook()
    self:TryLateCharacterPanelInit()

    self:Print("GearSim v0.9.0 loaded. Type /gs or /gearsim to open.")
end

function GearSim:OnEnteringWorld()
    if not self.frame then
        self:CreateUI()
    end
end

-------------------------------------------------------------------------------
-- Mode management
-------------------------------------------------------------------------------
function GearSim:AutoDetectMode()
    local profile = self:GetActiveProfile()
    if profile.role == "healer" then
        self.simMode = "hps"
    else
        self.simMode = "dps"
    end
    -- Override with saved preference if set (manual override persists until spec change)
    if GearSimDB and GearSimDB.simMode then
        self.simMode = GearSimDB.simMode
    end
end

function GearSim:SetMode(mode)
    if mode ~= "dps" and mode ~= "hps" then return end
    self.simMode = mode
    if GearSimDB then
        GearSimDB.simMode = mode
    end
    if self.frame and self.frame:IsShown() then
        self.lastResult = nil
        local result = self:RunSim()
        self:UpdateUI(result)
    end
    self:Print("Sim mode: " .. self:GetModeLabel())
end

function GearSim:ToggleMode()
    if self.simMode == "dps" then
        self:SetMode("hps")
    else
        self:SetMode("dps")
    end
end

-------------------------------------------------------------------------------
-- Slash command handler
-------------------------------------------------------------------------------
function GearSim:HandleSlashCommand(msg)
    msg = (msg or ""):lower():trim()

    if msg == "" or msg == "toggle" then
        self:Toggle()

    elseif msg == "sim" or msg == "run" then
        local result = self:RunSim()
        if result then
            self:Print(string.format("%s | iLvl %.1f | %s: %s",
                result.profile.name,
                result.stats.avgItemLevel,
                self:GetModeLabel(),
                self:FormatNumber(result.estimatedDPS)))
        end

    elseif msg == "stats" then
        local stats = self:ReadStats()
        local profile = self:GetActiveProfile()
        self:Print("--- GearSim Stats ---")
        self:Print(string.format("  Spec: %s (%s)", profile.name, self:GetModeShortLabel()))
        self:Print(string.format("  %s: %s", stats.primaryStatName, self:FormatNumber(stats.primaryStat)))
        self:Print(string.format("  Crit: %s (%.2f%%)", self:FormatNumber(stats.critRating), stats.critPct))
        self:Print(string.format("  Haste: %s (%.2f%%)", self:FormatNumber(stats.hasteRating), stats.hastePct))
        self:Print(string.format("  Mastery: %s (%.2f%%)", self:FormatNumber(stats.masteryRating), stats.masteryPct))
        self:Print(string.format("  Vers: %s (%.2f%%)", self:FormatNumber(stats.versRating), stats.versPct))
        self:Print(string.format("  Item Level: %.1f", stats.avgItemLevel))

    elseif msg == "mode" then
        self:ToggleMode()

    elseif msg == "dps" then
        self:SetMode("dps")

    elseif msg == "hps" then
        self:SetMode("hps")

    elseif msg == "debug" then
        self:DebugComparison()

    elseif msg == "weights" then
        self:ToggleWeightsPanel()

    elseif msg == "help" then
        self:Print("GearSim Commands:")
        self:Print("  /gs           - Toggle the GearSim panel")
        self:Print("  /gs sim       - Run sim and print result to chat")
        self:Print("  /gs stats     - Print current stats to chat")
        self:Print("  /gs mode      - Toggle Damage/Healing mode")
        self:Print("  /gs dps       - Set Damage Score mode")
        self:Print("  /gs hps       - Set Healing Score mode")
        self:Print("  /gs weights   - Open stat weights editor")
        self:Print("  /gs debug     - Debug comparison item")
        self:Print("  /gs help      - Show this help message")

    else
        self:Print("Unknown command: " .. msg .. ". Type /gs help for options.")
    end
end

function GearSim:Print(msg)
    local prefix = "|cFF00B4FF[GearSim]|r "
    DEFAULT_CHAT_FRAME:AddMessage(prefix .. msg)
end
