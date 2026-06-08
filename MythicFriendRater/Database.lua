----------------------------------------------------------------------
-- MFR - Database.lua
-- Environment-aware data model, SavedVariables, CRUD, filtering
----------------------------------------------------------------------
local ADDON_NAME, MFR = ...

-- Default database structure
local DB_DEFAULTS = {
    players = {},
    recentEncounters = {},
    notificationsSent = {},  -- [playerKey] = timestamp of last notification sent
    dbVersion = 2,  -- v2 = environment-aware
    settings = {
        autoPromptAfterRun = true,
        popupEnvironments  = {
            mythicplus = true,
            dungeon    = true,
            raid       = true,
            arena      = true,
            bg         = true,
        },
        popupDelay         = 3,        -- seconds before popup appears
        showLFGIndicators  = true,
        showTooltipInfo    = true,
        pruneUnratedDays   = 10,       -- days before unrated/neutral players are pruned
        defaultSort        = "lastRun",
        defaultSortDesc    = true,
        defaultEnvFilter   = "all",
        -- Rating notification whispers (opt-in, OFF by default)
        sendRatingNotification    = true,
        notifyOnFiveStar          = true,
        notifyOnFavorite          = true,
        notificationCooldownHours = 24,
    },
}

----------------------------------------------------------------------
-- DB Initialization & Migration
----------------------------------------------------------------------

function MFR:InitDB()
    if not MythicFriendRaterDB then
        MythicFriendRaterDB = CopyTable(DB_DEFAULTS)
    end

    -- Ensure all default keys exist
    for k, v in pairs(DB_DEFAULTS) do
        if MythicFriendRaterDB[k] == nil then
            if type(v) == "table" then
                MythicFriendRaterDB[k] = CopyTable(v)
            else
                MythicFriendRaterDB[k] = v
            end
        end
    end
    for k, v in pairs(DB_DEFAULTS.settings) do
        if MythicFriendRaterDB.settings[k] == nil then
            if type(v) == "table" then
                MythicFriendRaterDB.settings[k] = CopyTable(v)
            else
                MythicFriendRaterDB.settings[k] = v
            end
        elseif type(v) == "table" and type(MythicFriendRaterDB.settings[k]) == "table" then
            -- Merge sub-keys for nested tables (e.g. popupEnvironments)
            for sk, sv in pairs(v) do
                if MythicFriendRaterDB.settings[k][sk] == nil then
                    MythicFriendRaterDB.settings[k][sk] = sv
                end
            end
        end
    end

    self.db = MythicFriendRaterDB

    -- Run migration if needed
    if not self.db.dbVersion or self.db.dbVersion < 2 then
        self:MigrateToV2()
    end

    -- Clean up (*) cross-realm markers from player keys and stored names
    self:CleanCrossRealmMarkers()
end

----------------------------------------------------------------------
-- Clean (*) markers from stored player keys and names
-- WoW injects " (*)" into cross-realm names via GetUnitName.
-- Renames bad keys and scrubs stored name/realm fields.
----------------------------------------------------------------------

function MFR:CleanCrossRealmMarkers()
    local pattern = " ?%(%*%)"
    local toRename = {}

    for key, player in pairs(self.db.players) do
        -- Clean stored name/realm fields
        if player.name then player.name = player.name:gsub(pattern, "") end
        if player.realm then player.realm = player.realm:gsub(pattern, "") end

        -- Check if the key itself contains (*)
        if key:find("%(%*%)") then
            local cleanKey = key:gsub(pattern, "")
            toRename[key] = cleanKey
        end
    end

    for badKey, cleanKey in pairs(toRename) do
        if not self.db.players[cleanKey] then
            -- Simple rename
            self.db.players[cleanKey] = self.db.players[badKey]
        else
            -- Merge: keep the record with more data
            local old = self.db.players[badKey]
            local existing = self.db.players[cleanKey]
            if old.environments then
                for env, envData in pairs(old.environments) do
                    if not existing.environments[env] then
                        existing.environments[env] = envData
                    end
                end
            end
        end
        self.db.players[badKey] = nil
    end
end

----------------------------------------------------------------------
-- Migration: v1 (flat) -> v2 (environment-aware)
-- Wraps existing flat player data into environments.mythicplus
----------------------------------------------------------------------

function MFR:MigrateToV2()
    self:Print("Migrating database to v2 (environment-aware)...")
    local migrated = 0

    for key, player in pairs(self.db.players) do
        -- Check if already migrated (has environments table)
        if not player.environments then
            -- This is a v1 flat record — wrap it
            local envData = {
                rating          = player.rating,
                status          = player.status or MFR.STATUS.NEUTRAL,
                notes           = player.notes or "",
                roles           = player.roles or {},
                runs            = player.runs or {},
                highestKeyTogether = player.highestKeyTogether or 0,
                timesRun        = player.timesRun or 0,
                lastRunDate     = player.lastRunDate or 0,
                lastRIOScore    = player.lastRIOScore,
            }

            -- Rebuild as v2 structure
            self.db.players[key] = {
                name       = player.name,
                realm      = player.realm,
                class      = player.class or "UNKNOWN",
                firstSeen  = player.firstSeen or time(),
                environments = {
                    [MFR.ENV.MYTHICPLUS] = envData,
                },
            }
            migrated = migrated + 1
        end
    end

    self.db.dbVersion = 2
    if migrated > 0 then
        self:Print(string.format("Migrated %d player records.", migrated))
    end
end

----------------------------------------------------------------------
-- Player Record CRUD
----------------------------------------------------------------------

-- Get or create a player's base record (identity only)
function MFR:GetOrCreatePlayerBase(name, realm, classToken)
    -- Strip WoW's cross-realm (*) marker
    if name then name = name:gsub(" ?%(%*%)", "") end
    if realm then realm = realm:gsub(" ?%(%*%)", "") end
    local key = self:PlayerKey(name, realm)
    if not key then return nil, nil end

    if not self.db.players[key] then
        self.db.players[key] = {
            name         = name,
            realm        = realm or "",
            class        = classToken or "UNKNOWN",
            firstSeen    = time(),
            environments = {},
        }
    end

    local player = self.db.players[key]

    -- Update class if better data
    if classToken and classToken ~= "UNKNOWN" then
        player.class = classToken
    end

    -- Clean stored name/realm of (*) marker from older data
    if player.name then player.name = player.name:gsub(" ?%(%*%)", "") end
    if player.realm then player.realm = player.realm:gsub(" ?%(%*%)", "") end

    -- Ensure environments table exists (handles pre-migration records)
    if not player.environments then
        player.environments = {}
    end

    return player, key
end

-- Get or create env-specific data for a player
function MFR:GetOrCreateEnvData(name, realm, classToken, env, role)
    local player, key = self:GetOrCreatePlayerBase(name, realm, classToken)
    if not player then return nil, nil end

    env = env or MFR.ENV.MYTHICPLUS

    if not player.environments[env] then
        player.environments[env] = {
            rating             = nil,
            status             = MFR.STATUS.NEUTRAL,
            notes              = "",
            roles              = {},
            runs               = {},
            highestKeyTogether = 0,
            timesRun           = 0,
            lastRunDate        = 0,
            lastRIOScore       = nil,
        }
    end

    local envData = player.environments[env]

    -- Track role
    if role then
        envData.roles[role] = true
    end

    return envData, key
end

-- Get existing player base record
function MFR:GetPlayerBase(name, realm)
    local key = self:PlayerKey(name, realm)
    if not key then return nil end
    return self.db.players[key], key
end

-- Get player base by key
function MFR:GetPlayerByKey(key)
    return self.db.players[key]
end

-- Get env data for a player (returns nil if not found)
function MFR:GetEnvData(key, env)
    local player = self.db.players[key]
    if not player or not player.environments then return nil end
    return player.environments[env]
end

-- Delete a player entirely
function MFR:DeletePlayer(key)
    self.db.players[key] = nil
end

-- Delete a specific environment from a player
function MFR:DeletePlayerEnv(key, env)
    local player = self.db.players[key]
    if not player or not player.environments then return end
    player.environments[env] = nil

    -- If no environments left, remove the whole record
    local hasAny = false
    for _ in pairs(player.environments) do
        hasAny = true
        break
    end
    if not hasAny then
        self.db.players[key] = nil
    end
end

-- Set rating for a player in a specific environment
function MFR:SetRating(key, env, rating)
    local player = self.db.players[key]
    if not player then return end
    local envData = player.environments and player.environments[env]
    if not envData then return end
    if rating and (rating < 1 or rating > MFR.MAX_RATING) then return end
    envData.rating = rating
    -- Fire notification on 5-star
    if rating == MFR.MAX_RATING then
        self:SendRatingNotification(key, "fivestar")
    end
end

-- Set status for a player in a specific environment
function MFR:SetStatus(key, env, status)
    local player = self.db.players[key]
    if not player then return end
    local envData = player.environments and player.environments[env]
    if not envData then return end
    envData.status = status or MFR.STATUS.NEUTRAL
end

-- Toggle favorite
function MFR:ToggleFavorite(key, env)
    local player = self.db.players[key]
    if not player then return end
    local envData = player.environments and player.environments[env]
    if not envData then return end
    if envData.status == MFR.STATUS.FAVORITE then
        envData.status = MFR.STATUS.NEUTRAL
    else
        envData.status = MFR.STATUS.FAVORITE
        -- Fire notification when adding a favorite
        self:SendRatingNotification(key, "favorite")
    end
    return envData.status
end

-- Toggle blacklist
function MFR:ToggleBlacklist(key, env)
    local player = self.db.players[key]
    if not player then return end
    local envData = player.environments and player.environments[env]
    if not envData then return end
    if envData.status == MFR.STATUS.BLACKLIST then
        envData.status = MFR.STATUS.NEUTRAL
    else
        envData.status = MFR.STATUS.BLACKLIST
    end
    return envData.status
end

-- Set notes
function MFR:SetNotes(key, env, notes)
    local player = self.db.players[key]
    if not player then return end
    local envData = player.environments and player.environments[env]
    if not envData then return end
    envData.notes = notes or ""
end

----------------------------------------------------------------------
-- Run Recording
----------------------------------------------------------------------

function MFR:AddRun(playerKey, env, runData)
    local player = self.db.players[playerKey]
    if not player then return end
    local envData = player.environments and player.environments[env]
    if not envData then return end

    table.insert(envData.runs, runData)
    envData.timesRun = (envData.timesRun or 0) + 1
    envData.lastRunDate = runData.date or time()

    if runData.keyLevel and runData.keyLevel > (envData.highestKeyTogether or 0) then
        envData.highestKeyTogether = runData.keyLevel
    end

    if runData.playerRole then
        envData.roles[runData.playerRole] = true
    end

    if runData.playerScore then
        envData.lastRIOScore = runData.playerScore
    end
end

----------------------------------------------------------------------
-- Query / Filtering
-- Returns a list of { key, env } pairs (one per player+environment)
----------------------------------------------------------------------

function MFR:GetPlayerCount()
    local count = 0
    for _ in pairs(self.db.players) do
        count = count + 1
    end
    return count
end

-- Count total player+env entries
function MFR:GetEntryCount()
    local count = 0
    for _, player in pairs(self.db.players) do
        if player.environments then
            for _ in pairs(player.environments) do
                count = count + 1
            end
        end
    end
    return count
end

-- Filter and sort. Returns list of { key=playerKey, env=envKey, player=record, envData=envRecord }
function MFR:FilterPlayers(filters)
    filters = filters or {}

    local results = {}
    local searchLower = filters.search and filters.search:lower() or nil

    for key, player in pairs(self.db.players) do
        if player.environments then
            for env, envData in pairs(player.environments) do
                local pass = true

                -- Environment filter
                if pass and filters.env and filters.env ~= "all" then
                    if env ~= filters.env then
                        pass = false
                    end
                end

                -- Search filter
                if pass and searchLower and searchLower ~= "" then
                    local nameLower = (player.name or ""):lower()
                    local realmLower = (player.realm or ""):lower()
                    local notesLower = (envData.notes or ""):lower()
                    if not nameLower:find(searchLower, 1, true)
                       and not realmLower:find(searchLower, 1, true)
                       and not notesLower:find(searchLower, 1, true) then
                        pass = false
                    end
                end

                -- Status filter
                if pass and filters.status and filters.status ~= "all" then
                    if envData.status ~= filters.status then
                        pass = false
                    end
                end

                -- Role filter
                if pass and filters.role and filters.role ~= "all" then
                    if not envData.roles or not envData.roles[filters.role] then
                        pass = false
                    end
                end

                -- Min rating
                if pass and filters.minRating and filters.minRating > 0 then
                    if not envData.rating or envData.rating < filters.minRating then
                        pass = false
                    end
                end

                -- Min key level
                if pass and filters.minKeyLevel and filters.minKeyLevel > 0 then
                    if not envData.highestKeyTogether or envData.highestKeyTogether < filters.minKeyLevel then
                        pass = false
                    end
                end

                -- Hide encounter-only entries: unrated + neutral + no notes
                -- Players must have a rating, non-neutral status, or notes to appear
                if pass then
                    local hasRating = envData.rating and envData.rating > 0
                    local hasStatus = envData.status ~= MFR.STATUS.NEUTRAL
                    local hasNotes  = envData.notes and envData.notes ~= ""
                    if not hasRating and not hasStatus and not hasNotes then
                        pass = false
                    end
                end

                if pass then
                    table.insert(results, {
                        key     = key,
                        env     = env,
                        player  = player,
                        envData = envData,
                    })
                end
            end
        end
    end

    -- Sort
    local sortField = filters.sortField or self.db.settings.defaultSort or "rating"
    local descending = filters.descending
    if descending == nil then descending = self.db.settings.defaultSortDesc end
    if descending == nil then descending = true end

    table.sort(results, function(a, b)
        local valA, valB

        if sortField == "rating" then
            valA = a.envData.rating or 0
            valB = b.envData.rating or 0
        elseif sortField == "lastRun" then
            valA = a.envData.lastRunDate or 0
            valB = b.envData.lastRunDate or 0
        elseif sortField == "name" then
            valA = (a.player.name or ""):lower()
            valB = (b.player.name or ""):lower()
            if descending then return valA > valB else return valA < valB end
        elseif sortField == "highestKey" then
            valA = a.envData.highestKeyTogether or 0
            valB = b.envData.highestKeyTogether or 0
        elseif sortField == "timesRun" then
            valA = a.envData.timesRun or 0
            valB = b.envData.timesRun or 0
        elseif sortField == "status" then
            local so = { [MFR.STATUS.FAVORITE] = 3, [MFR.STATUS.NEUTRAL] = 2, [MFR.STATUS.BLACKLIST] = 1 }
            valA = so[a.envData.status] or 2
            valB = so[b.envData.status] or 2
        elseif sortField == "role" then
            local ro = { TANK = 3, HEALER = 2, DAMAGER = 1 }
            local function pr(ed)
                if ed.roles then
                    if ed.roles["TANK"] then return 3 end
                    if ed.roles["HEALER"] then return 2 end
                    if ed.roles["DAMAGER"] then return 1 end
                end
                return 0
            end
            valA = pr(a.envData)
            valB = pr(b.envData)
        elseif sortField == "env" then
            local eo = { mythicplus=5, raid=4, arena=3, bg=2, dungeon=1 }
            valA = eo[a.env] or 0
            valB = eo[b.env] or 0
        else
            valA = a.envData.rating or 0
            valB = b.envData.rating or 0
        end

        if descending then return valA > valB else return valA < valB end
    end)

    return results
end

----------------------------------------------------------------------
-- Recent Encounters
----------------------------------------------------------------------

local MAX_RECENT_ENCOUNTERS = 50

function MFR:AddRecentEncounter(encounter)
    if not self.db.recentEncounters then
        self.db.recentEncounters = {}
    end
    table.insert(self.db.recentEncounters, 1, encounter)
    while #self.db.recentEncounters > MAX_RECENT_ENCOUNTERS do
        table.remove(self.db.recentEncounters)
    end
end

function MFR:GetRecentEncounters()
    return self.db.recentEncounters or {}
end

----------------------------------------------------------------------
-- Export / Import (environment-aware, v2 format)
----------------------------------------------------------------------

function MFR:ExportData()
    local lines = {}
    table.insert(lines, "MythicFriendRater Export v2")
    table.insert(lines, "---")

    for key, player in pairs(self.db.players) do
        if player.environments then
            for env, envData in pairs(player.environments) do
                local parts = {
                    key,
                    env,
                    envData.status or MFR.STATUS.NEUTRAL,
                    tostring(envData.rating or 0),
                    player.class or "UNKNOWN",
                    tostring(envData.highestKeyTogether or 0),
                    tostring(envData.timesRun or 0),
                    tostring(envData.lastRunDate or 0),
                }
                if envData.notes and envData.notes ~= "" then
                    local safeNotes = envData.notes:gsub("\n", "\\n"):gsub("|", "\\p")
                    table.insert(parts, safeNotes)
                end
                table.insert(lines, table.concat(parts, "|"))
            end
        end
    end

    return table.concat(lines, "\n")
end

function MFR:ImportData(dataString, overwrite)
    if not dataString or dataString == "" then
        return false, "Empty import string"
    end

    local lines = { strsplit("\n", dataString) }
    local header = lines[1] or ""

    -- Detect version
    local isV2 = header:find("v2")

    local imported, skipped = 0, 0

    for i = 3, #lines do
        local line = lines[i]
        if line and line ~= "" then
            local parts = { strsplit("|", line) }

            if isV2 and #parts >= 5 then
                local key = parts[1]
                local env = parts[2]
                local status = parts[3]
                local rating = tonumber(parts[4]) or nil
                local class = parts[5]
                local highKey = tonumber(parts[6]) or 0

                -- Detect old vs new v2 format:
                -- Old: key|env|status|rating|class|highKey[|notes]  (6-7 fields)
                -- New: key|env|status|rating|class|highKey|timesRun|lastRunDate[|notes]  (8-9 fields)
                local timesRun, lastRunDate, notes
                if #parts >= 8 then
                    -- New format
                    timesRun = tonumber(parts[7]) or 0
                    lastRunDate = tonumber(parts[8]) or 0
                    notes = parts[9] or ""
                else
                    -- Old format
                    timesRun = 0
                    lastRunDate = 0
                    notes = parts[7] or ""
                end
                notes = notes:gsub("\\n", "\n"):gsub("\\p", "|")
                if rating == 0 then rating = nil end

                -- Validate env is a known environment type
                local validEnv = false
                for _, ek in ipairs(MFR.ENV_LIST) do
                    if env == ek then validEnv = true; break end
                end
                if not validEnv then
                    skipped = skipped + 1
                else
                    -- Normalize the key through PlayerKey
                    local name, realm = self:SplitPlayerKey(key)
                    local normalizedKey = self:PlayerKey(name, realm)

                    local existing = self:GetEnvData(normalizedKey, env)
                    if existing and not overwrite then
                        skipped = skipped + 1
                    else
                        self:GetOrCreateEnvData(name, realm, class, env)
                        local envData = self:GetEnvData(normalizedKey, env)
                        if envData then
                            envData.status = status
                            if rating then envData.rating = rating end
                            if highKey > (envData.highestKeyTogether or 0) then
                                envData.highestKeyTogether = highKey
                            end
                            if timesRun > (envData.timesRun or 0) then
                                envData.timesRun = timesRun
                            end
                            if lastRunDate > (envData.lastRunDate or 0) then
                                envData.lastRunDate = lastRunDate
                            end
                            if notes ~= "" and (not envData.notes or envData.notes == "" or overwrite) then
                                envData.notes = notes
                            end
                            imported = imported + 1
                        end
                    end
                end
            elseif not isV2 and #parts >= 4 then
                -- v1 import: treat as mythicplus
                local key = parts[1]
                local status = parts[2]
                local rating = tonumber(parts[3]) or nil
                local class = parts[4]
                local highKey = tonumber(parts[5]) or 0
                local notes = parts[6] or ""
                notes = notes:gsub("\\n", "\n"):gsub("\\p", "|")
                if rating == 0 then rating = nil end

                local env = MFR.ENV.MYTHICPLUS
                local name, realm = self:SplitPlayerKey(key)
                local normalizedKey = self:PlayerKey(name, realm)

                local existing = self:GetEnvData(normalizedKey, env)
                if existing and not overwrite then
                    skipped = skipped + 1
                else
                    self:GetOrCreateEnvData(name, realm, class, env)
                    local envData = self:GetEnvData(normalizedKey, env)
                    if envData then
                        envData.status = status
                        if rating then envData.rating = rating end
                        if highKey > (envData.highestKeyTogether or 0) then
                            envData.highestKeyTogether = highKey
                        end
                        if notes ~= "" then envData.notes = notes end
                        imported = imported + 1
                    end
                end
            end
        end
    end

    return true, string.format("Imported %d entries, skipped %d existing.", imported, skipped)
end

----------------------------------------------------------------------
-- Data Pruning
-- Removes players who are: not favorited, not blacklisted, not rated,
-- and whose most recent activity is older than pruneUnratedDays.
-- Favorited, blacklisted, and rated players are NEVER pruned.
----------------------------------------------------------------------

function MFR:PruneOldPlayers(force)
    local pruneDays = self.db.settings.pruneUnratedDays or 10
    local cutoff = time() - (pruneDays * 86400)
    local removed = 0

    for key, player in pairs(self.db.players) do
        if player.environments then
            -- Check each environment independently
            local envsToRemove = {}
            for env, envData in pairs(player.environments) do
                -- Skip if favorited, blacklisted, or rated
                if envData.status == MFR.STATUS.FAVORITE or envData.status == MFR.STATUS.BLACKLIST then
                    -- Keep forever
                elseif envData.rating and envData.rating > 0 then
                    -- Rated: keep forever
                else
                    -- Unrated + neutral: check age
                    local lastActivity = envData.lastRunDate or 0
                    if lastActivity == 0 then
                        lastActivity = player.firstSeen or 0
                    end
                    if lastActivity > 0 and lastActivity < cutoff then
                        table.insert(envsToRemove, env)
                    end
                end
            end

            -- Remove expired environments
            for _, env in ipairs(envsToRemove) do
                player.environments[env] = nil
                removed = removed + 1
            end

            -- If no environments remain, remove the whole player
            local hasAny = false
            for _ in pairs(player.environments) do
                hasAny = true
                break
            end
            if not hasAny then
                self.db.players[key] = nil
            end
        end
    end

    return removed
end

-- Run auto-prune on login (silent)
function MFR:AutoPrune()
    local removed = self:PruneOldPlayers()
    if removed > 0 then
        self:Print(string.format("Auto-pruned %d old player entries.", removed))
    end
end

----------------------------------------------------------------------
-- Reset settings to defaults (preserves player data)
----------------------------------------------------------------------

function MFR:ResetSettingsToDefaults()
    self.db.settings = CopyTable(DB_DEFAULTS.settings)
end
