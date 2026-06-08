local addonName, ns = ...

ns.PRESCIENCE_BUFF_ID = 410089
ns.PRESCIENCE_CAST_ID = 409311
ns.PRESCIENCE_DURATION = 18

---------------------------------------------------------------------------
-- Alert sound options (SOUNDKIT IDs for built-in WoW sounds)
---------------------------------------------------------------------------
ns.ALERT_SOUNDS = {
    { label = "Raid Warning",   value = "raid_warning",  soundID = 8959 },
    { label = "Ready Check",    value = "ready_check",   soundID = 8960 },
    { label = "Alarm Clock",    value = "alarm_clock",   soundID = 12867 },
    { label = "Flag Taken",     value = "flag_taken",    soundID = 8174 },
    { label = "PvP Warning",    value = "pvp_warning",   soundID = 8332 },
}

-- State
ns.settings = {}

function ns:Print(msg)
    print("|cff33ff99Prescience Timer|r: " .. msg)
end

---------------------------------------------------------------------------
-- SavedVariables
---------------------------------------------------------------------------
local DEFAULTS = {
    containerPosition = nil,
    settings = {
        locked = false,
        showCDTracker = true,
        frameScale = 1.0,
        -- "always", "group" (default), "combat", "groupcombat"
        visibility = "group",
        -- "auto" (default), "manual"
        targetMode = "auto",
        -- Player names for manual assignment (slots 1 and 2)
        manualTargets = { nil, nil },
        -- "default" (green>yellow>red), "class", "custom"
        colorMode = "default",
        -- RGB for custom color mode
        customColor = { r = 0.1, g = 0.7, b = 0.1 },
        -- Combat glow alert when <2 Prescience buffs active
        glowAlert = true,
        -- Alert sound (plays on same conditions as glow)
        alertSound = false,
        alertSoundChoice = "raid_warning",
        -- Repeat interval in seconds (0 = play once per activation)
        alertSoundRepeat = 0,
        -- Show container frame background and border
        showFrame = true,
        -- Auto-assign DPS targets in 5-man groups
        autoDPS = true,
        -- Show minimap button
        showMinimapButton = true,
    },
}

function ns:LoadSavedVariables()
    if not PrescienceTimerDB then
        PrescienceTimerDB = CopyTable(DEFAULTS)
    end

    for k, v in pairs(DEFAULTS) do
        if PrescienceTimerDB[k] == nil then
            PrescienceTimerDB[k] = CopyTable(v)
        end
    end
    for k, v in pairs(DEFAULTS.settings) do
        if PrescienceTimerDB.settings[k] == nil then
            if type(v) == "table" then
                PrescienceTimerDB.settings[k] = CopyTable(v)
            else
                PrescienceTimerDB.settings[k] = v
            end
        end
    end

    -- Migrate legacy showFrames setting to visibility
    if PrescienceTimerDB.settings.showFrames ~= nil then
        if not PrescienceTimerDB.settings.showFrames then
            PrescienceTimerDB.settings.visibility = "never"
        end
        PrescienceTimerDB.settings.showFrames = nil
    end

    ns.settings = PrescienceTimerDB.settings
end

function ns:SaveData()
    if PrescienceTimerDB then
        PrescienceTimerDB.settings = ns.settings
    end
end

---------------------------------------------------------------------------
-- Spec gate: Augmentation Evoker only (class 13, spec index 3)
---------------------------------------------------------------------------
local EVOKER_CLASS_ID = 13
local AUGMENTATION_SPEC_INDEX = 3

local function IsAugmentationEvoker()
    local _, _, classID = UnitClass("player")
    if classID ~= EVOKER_CLASS_ID then return false end
    local specIndex = GetSpecialization()
    return specIndex == AUGMENTATION_SPEC_INDEX
end

---------------------------------------------------------------------------
-- Event frame
---------------------------------------------------------------------------
local eventFrame = CreateFrame("Frame")
local addonReady = false

-- Register all core events once during addon load. Do not defer RegisterEvent
-- through C_Timer.After or call it later from protected/tainted execution paths.
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
eventFrame:RegisterEvent("GROUP_ROSTER_UPDATE")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
eventFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")

local function EnableAddon()
    ns:InitializeFrames()
    ns.BuffTracker:Enable()
    ns:Print("Loaded. Type /pt help for commands.")

    C_Timer.After(1, function()
        ns.BuffTracker:ScanAllUnits()
    end)

    ns.enabled = true
end

local function DisableAddon()
    ns.BuffTracker:Disable()

    if ns.DestroyFrames then ns:DestroyFrames() end

    if ns.enabled then
        ns:Print("Disabled (not Augmentation spec).")
    end

    ns.enabled = false
end

eventFrame:SetScript("OnEvent", function(self, event, ...)
    if event == "ADDON_LOADED" then
        local loaded = ...
        if loaded ~= addonName then return end

        local _, _, classID = UnitClass("player")
        if classID ~= EVOKER_CLASS_ID then
            addonReady = true
            return
        end

        ns:LoadSavedVariables()
        addonReady = true

        if IsAugmentationEvoker() and not ns.enabled then
            EnableAddon()
        end

    elseif event == "PLAYER_LOGIN" then
        if addonReady and not ns.enabled and IsAugmentationEvoker() then
            EnableAddon()
        end

    elseif event == "PLAYER_SPECIALIZATION_CHANGED" then
        if not addonReady then return end

        if IsAugmentationEvoker() then
            if not ns.enabled then EnableAddon() end
        else
            if ns.enabled then DisableAddon() end
        end

    elseif event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD" then
        if ns.enabled and ns.BuffTracker then
            ns.BuffTracker:ScanAllUnits()
        end

    elseif event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
        -- Combat state changed — refresh visibility for combat-based modes
        if ns.enabled and ns.UpdateFrameVisibility then
            ns:UpdateFrameVisibility()
        end
        -- Start/stop the combat tick frame that drives charge tracking + glow
        if ns.enabled then
            if event == "PLAYER_REGEN_DISABLED" then
                if ns.StartCombatTick then ns:StartCombatTick() end
                -- UpdateFrameVisibility above already triggered
                -- RefreshDisplay → UpdateTimerBars → UpdateGlowState,
                -- so glow fires immediately without a redundant call here.
            else
                if ns.StopCombatTick then ns:StopCombatTick() end
            end
        end
    end
end)
