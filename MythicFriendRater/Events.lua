----------------------------------------------------------------------
-- MFR - Events.lua
-- Environment-aware event handlers: dungeon/raid/arena/BG detection,
-- party tracking, run recording, rating prompts
----------------------------------------------------------------------
local ADDON_NAME, MFR = ...

local eventFrame = CreateFrame("Frame")

-- State
local isInInstance    = false
local isInMythicPlus  = false
local currentEnv      = nil    -- MFR.ENV.* value
local currentDungeonName = nil
local currentDifficultyName = nil
local currentKeyLevel = 0
local instanceEntryTime = 0

-- Additive party snapshot (keyed by playerKey)
local partySnapshot = {}

----------------------------------------------------------------------
-- Check if the rating popup is enabled for a given environment
----------------------------------------------------------------------

function MFR:IsPopupEnabledForEnv(env)
    if not self.db or not self.db.settings then return false end
    if not self.db.settings.autoPromptAfterRun then return false end

    local popupEnvs = self.db.settings.popupEnvironments
    if not popupEnvs then return true end -- if not configured yet, default on

    local enabled = popupEnvs[env]
    if enabled == nil then return true end -- default on for unconfigured envs
    return enabled
end

----------------------------------------------------------------------
-- Register events
----------------------------------------------------------------------

function MFR:RegisterEvents()
    eventFrame:RegisterEvent("CHALLENGE_MODE_START")
    eventFrame:RegisterEvent("CHALLENGE_MODE_COMPLETED")
    eventFrame:RegisterEvent("CHALLENGE_MODE_RESET")
    eventFrame:RegisterEvent("GROUP_ROSTER_UPDATE")
    eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
    eventFrame:RegisterEvent("ZONE_CHANGED_NEW_AREA")

    eventFrame:SetScript("OnEvent", function(self, event, ...)
        MFR:HandleEvent(event, ...)
    end)

    self:InitLFGHooks()
    self:InitUnitMenus()
end

----------------------------------------------------------------------
-- Dispatcher
----------------------------------------------------------------------

function MFR:HandleEvent(event, ...)
    if event == "CHALLENGE_MODE_START" then
        self:OnChallengeModeStart()
    elseif event == "CHALLENGE_MODE_COMPLETED" then
        self:OnChallengeModeCompleted()
    elseif event == "CHALLENGE_MODE_RESET" then
        self:OnChallengeModeReset()
    elseif event == "GROUP_ROSTER_UPDATE" then
        self:OnGroupRosterUpdate()
    elseif event == "PLAYER_ENTERING_WORLD" then
        self:CheckInstanceState()
    elseif event == "ZONE_CHANGED_NEW_AREA" then
        self:CheckInstanceState()
    end
end

----------------------------------------------------------------------
-- Instance state detection (all types)
----------------------------------------------------------------------

function MFR:CheckInstanceState()
    local instanceName, instanceType, difficultyID, difficultyName = GetInstanceInfo()
    local detectedEnv = self:DetectEnvironment()

    if detectedEnv then
        if not isInInstance then
            -- Just entered an instance from the open world
            isInInstance = true
            currentEnv = detectedEnv
            currentDungeonName = instanceName or "Unknown"
            currentDifficultyName = difficultyName or ""
            currentKeyLevel = 0
            instanceEntryTime = time()
            isInMythicPlus = (detectedEnv == MFR.ENV.MYTHICPLUS)

            partySnapshot = {}
            self:MergePartySnapshot()
        elseif instanceName and instanceName ~= currentDungeonName then
            -- Transitioned directly from one instance to another
            -- (e.g., re-queued from inside a dungeon)
            -- Finalize the previous instance first
            self:OnLeaveInstance()

            -- Then start tracking the new one
            currentEnv = detectedEnv
            currentDungeonName = instanceName or "Unknown"
            currentDifficultyName = difficultyName or ""
            currentKeyLevel = 0
            instanceEntryTime = time()
            isInMythicPlus = (detectedEnv == MFR.ENV.MYTHICPLUS)

            partySnapshot = {}
            self:MergePartySnapshot()
        elseif currentEnv ~= detectedEnv then
            -- Environment changed within the same instance name
            currentEnv = detectedEnv
        end
    else
        if isInInstance then
            -- Just left
            self:OnLeaveInstance()
            isInInstance = false
            isInMythicPlus = false
            currentEnv = nil
        end
    end
end

-- Get current environment (for external callers like UnitMenus)
function MFR:GetCurrentEnv()
    return currentEnv
end

----------------------------------------------------------------------
-- Leaving an instance: log the recent encounter
----------------------------------------------------------------------

function MFR:OnLeaveInstance()
    local myName = UnitName("player")
    local myRealm = GetNormalizedRealmName()
    local members = {}

    for key, info in pairs(partySnapshot) do
        if info.name ~= myName or info.realm ~= myRealm then
            table.insert(members, {
                name  = info.name,
                realm = info.realm,
                class = info.class,
                role  = info.role,
                key   = key,
            })
        end
    end

    if #members > 0 then
        local env = currentEnv or MFR.ENV.DUNGEON

        self:AddRecentEncounter({
            date           = instanceEntryTime or time(),
            dungeonName    = currentDungeonName or "Unknown",
            keyLevel       = currentKeyLevel or 0,
            difficultyName = currentDifficultyName or "",
            env            = env,
            timed          = nil,
            members        = members,
        })

        -- Record basic run data for non-M+ environments
        -- (M+ runs are recorded in OnChallengeModeCompleted with richer data)
        if env ~= MFR.ENV.MYTHICPLUS then
            for _, info in ipairs(members) do
                local key = self:PlayerKey(info.name, info.realm)
                self:GetOrCreateEnvData(info.name, info.realm, info.class, env, info.role)
                self:AddRun(key, env, {
                    dungeonName       = currentDungeonName or "Unknown",
                    difficultyName    = currentDifficultyName or "",
                    date              = time(),
                    playerRole        = info.role,
                    playerScore       = nil,
                })
            end
        end

        -- Show rating popup for non-M+ environments on instance exit
        -- (M+ popup fires from CHALLENGE_MODE_COMPLETED while still inside)
        if env ~= MFR.ENV.MYTHICPLUS and self:IsPopupEnabledForEnv(env) then
            local playersInfo = self:GetPartySnapshotList()
            local dungeonInfo = {
                dungeonName    = currentDungeonName or "Unknown",
                difficultyName = currentDifficultyName or "",
            }
            local delay = self.db.settings.popupDelay or 3
            C_Timer.After(delay, function()
                self:ShowRatingDialog(playersInfo, dungeonInfo, env)
            end)
        end
    end

    partySnapshot = {}
    currentDungeonName = nil
    currentKeyLevel = 0
end

----------------------------------------------------------------------
-- Additive party snapshot
----------------------------------------------------------------------

function MFR:MergePartySnapshot()
    local function AddUnit(unit)
        if not UnitExists(unit) or not UnitIsPlayer(unit) then return end

        local name = GetUnitName(unit, false)
        local realm = select(2, UnitFullName(unit))
        local _, classToken = UnitClass(unit)
        local role = self:GetUnitRole(unit)

        if not name then return end
        -- Strip WoW's cross-realm (*) marker
        name = name:gsub(" ?%(%*%)", "")
        if not realm or realm == "" then
            realm = GetNormalizedRealmName()
        end

        local key = self:PlayerKey(name, realm)

        if not partySnapshot[key] then
            partySnapshot[key] = {
                name  = name,
                realm = realm,
                class = classToken,
                role  = role,
                unit  = unit,
                score = nil,
            }
        else
            if classToken and classToken ~= "UNKNOWN" then
                partySnapshot[key].class = classToken
            end
            if role then
                partySnapshot[key].role = role
            end
            partySnapshot[key].unit = unit
        end

        if not partySnapshot[key].score then
            partySnapshot[key].score = self:GetRaiderIOScore(name, realm)
        end
    end

    AddUnit("player")

    local numMembers = GetNumGroupMembers()
    if numMembers > 0 then
        local prefix = IsInRaid() and "raid" or "party"
        local maxIdx = IsInRaid() and numMembers or (numMembers - 1)
        for i = 1, maxIdx do
            AddUnit(prefix .. i)
        end
    end
end

function MFR:GetPartySnapshotList()
    local list = {}
    for _, info in pairs(partySnapshot) do
        table.insert(list, info)
    end
    return list
end

----------------------------------------------------------------------
-- M+ Start
----------------------------------------------------------------------

function MFR:OnChallengeModeStart()
    isInMythicPlus = true
    currentEnv = MFR.ENV.MYTHICPLUS

    local activeKeystoneLevel = C_ChallengeMode.GetActiveKeystoneInfo()
    currentKeyLevel = activeKeystoneLevel or 0

    self:MergePartySnapshot()
end

----------------------------------------------------------------------
-- M+ Completed
----------------------------------------------------------------------

function MFR:OnChallengeModeCompleted()
    local mapID, keyLevel, completionTime, onTime

    if C_ChallengeMode.GetChallengeCompletionInfo then
        local info = C_ChallengeMode.GetChallengeCompletionInfo()
        if info then
            mapID          = info.mapChallengeModeID
            keyLevel       = info.level
            completionTime = info.time
            onTime         = info.onTime
        end
    elseif C_ChallengeMode.GetCompletionInfo then
        mapID, keyLevel, completionTime, onTime = C_ChallengeMode.GetCompletionInfo()
    end

    if not mapID then
        self:Print("Warning: Could not retrieve M+ completion data.")
        return
    end

    local dungeonName, _, timeLimit = C_ChallengeMode.GetMapUIInfo(mapID)
    timeLimit = timeLimit or 0
    local completionTimeSec = completionTime and math.floor(completionTime / 1000) or 0
    local numDeaths = C_ChallengeMode.GetDeathCount()

    currentKeyLevel = keyLevel or currentKeyLevel
    local env = MFR.ENV.MYTHICPLUS

    local dungeonInfo = {
        dungeonName    = dungeonName or "Unknown Dungeon",
        dungeonID      = mapID,
        keyLevel       = keyLevel or 0,
        timed          = onTime or false,
        completionTime = completionTimeSec,
        timeLimit      = timeLimit,
        deaths         = numDeaths or 0,
    }

    self:MergePartySnapshot()
    local playersInfo = self:GetPartySnapshotList()

    -- Record run data
    local myName = UnitName("player")
    local myRealm = GetNormalizedRealmName()

    for _, info in ipairs(playersInfo) do
        if info.name ~= myName or info.realm ~= myRealm then
            local key = self:PlayerKey(info.name, info.realm)
            self:GetOrCreateEnvData(info.name, info.realm, info.class, env, info.role)
            self:AddRun(key, env, {
                dungeonName       = dungeonInfo.dungeonName,
                dungeonID         = dungeonInfo.dungeonID,
                keyLevel          = dungeonInfo.keyLevel,
                timed             = dungeonInfo.timed,
                completionTimeSec = dungeonInfo.completionTime,
                timeLimitSec      = dungeonInfo.timeLimit,
                deaths            = dungeonInfo.deaths,
                date              = time(),
                playerRole        = info.role,
                playerScore       = info.score,
            })
        end
    end

    -- Update most recent encounter with timed status
    local encounters = self:GetRecentEncounters()
    if encounters[1] and encounters[1].dungeonName == (dungeonName or currentDungeonName) then
        encounters[1].timed = onTime
        encounters[1].keyLevel = keyLevel or 0
    end

    -- Show rating dialog
    if self:IsPopupEnabledForEnv(env) then
        local delay = self.db.settings.popupDelay or 3
        C_Timer.After(delay, function()
            self:ShowRatingDialog(playersInfo, dungeonInfo, env)
        end)
    end

    local timedStr = dungeonInfo.timed and "|cff00ff00Timed!|r" or "|cffff4444Depleted|r"
    self:Print(string.format("%s +%d %s - Run data recorded for %d players.",
        dungeonInfo.dungeonName, dungeonInfo.keyLevel, timedStr, #playersInfo - 1))
end

----------------------------------------------------------------------
-- M+ Reset
----------------------------------------------------------------------

function MFR:OnChallengeModeReset()
    isInMythicPlus = false
    currentKeyLevel = 0
end

----------------------------------------------------------------------
-- Group Roster Update
----------------------------------------------------------------------

function MFR:OnGroupRosterUpdate()
    if isInInstance then
        self:MergePartySnapshot()
    end
end
