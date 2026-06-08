----------------------------------------------------------------------
-- MFR - UnitMenus.lua
-- Adds "MFR: Rate Player" to right-click unit popup menus
-- Uses the modern Menu.ModifyMenu API (WoW 11.0+)
----------------------------------------------------------------------
local ADDON_NAME, MFR = ...

----------------------------------------------------------------------
-- Get player info from unit popup context
----------------------------------------------------------------------

local function GetPlayerInfoFromContext(contextData)
    if not contextData then return nil end

    local unit = contextData.unit
    local name, realm

    if unit and UnitIsPlayer(unit) then
        name = GetUnitName(unit, false)
        realm = select(2, UnitFullName(unit))
        if not realm or realm == "" then
            realm = GetNormalizedRealmName()
        end

        local _, classToken = UnitClass(unit)
        local role = MFR:GetUnitRole(unit)

        return {
            name  = name,
            realm = realm,
            class = classToken,
            role  = role,
            unit  = unit,
        }
    end

    -- Fallback: try to extract from contextData.name
    if contextData.name then
        name = contextData.name
        realm = contextData.server or GetNormalizedRealmName()
        return {
            name  = name,
            realm = realm,
            class = contextData.classFilename or "UNKNOWN",
            role  = nil,
            unit  = nil,
        }
    end

    return nil
end

----------------------------------------------------------------------
-- Menu section when inside an instance (known environment)
----------------------------------------------------------------------

local function AddMBMenuSectionWithEnv(rootDescription, info, key, player, env)
    local envData = player and MFR:GetEnvData(key, env)

    rootDescription:CreateDivider()
    rootDescription:CreateTitle("|cffFFD640MFR|r " .. MFR:GetEnvLabel(env))

    -- Rate Player
    rootDescription:CreateButton("Rate Player", function()
        MFR:ShowSingleRatingDialog(info.name, info.realm, info.class, info.role, env)
    end)

    if envData then
        -- Show status
        local statusInfo = MFR.STATUS_DISPLAY[envData.status]
        if envData.status ~= MFR.STATUS.NEUTRAL then
            rootDescription:CreateButton(
                "Status: " .. MFR:ColorText(statusInfo.label, statusInfo.color.r, statusInfo.color.g, statusInfo.color.b),
                function() end
            )
        end

        -- Show rating
        if envData.rating then
            rootDescription:CreateButton(
                "Rating: " .. MFR:GetStarString(envData.rating),
                function() end
            )
        end

        -- Toggle Favorite
        local favLabel = envData.status == MFR.STATUS.FAVORITE and "Remove Favorite" or "Add to Favorites"
        rootDescription:CreateButton(favLabel, function()
            MFR:GetOrCreateEnvData(info.name, info.realm, info.class, env, info.role)
            MFR:ToggleFavorite(key, env)
            local ed = MFR:GetEnvData(key, env)
            local msg = ed and ed.status == MFR.STATUS.FAVORITE and "added to favorites" or "removed from favorites"
            MFR:Print(info.name .. " " .. msg .. " (" .. (MFR.ENV_DISPLAY[env] and MFR.ENV_DISPLAY[env].label or env) .. ").")
            MFR:RefreshMainFrame()
        end)

        -- Toggle Blacklist
        local blLabel = envData.status == MFR.STATUS.BLACKLIST and "Remove from Blacklist" or "Add to Blacklist"
        rootDescription:CreateButton(blLabel, function()
            MFR:GetOrCreateEnvData(info.name, info.realm, info.class, env, info.role)
            MFR:ToggleBlacklist(key, env)
            local ed = MFR:GetEnvData(key, env)
            local msg = ed and ed.status == MFR.STATUS.BLACKLIST and "blacklisted" or "removed from blacklist"
            MFR:Print(info.name .. " " .. msg .. " (" .. (MFR.ENV_DISPLAY[env] and MFR.ENV_DISPLAY[env].label or env) .. ").")
            MFR:RefreshMainFrame()
        end)

        -- View detail
        rootDescription:CreateButton("View in MFR", function()
            if not MFR.mainFrame or not MFR.mainFrame:IsShown() then
                MFR:ToggleMainFrame()
            end
            MFR:ShowPlayerDetail(key, env)
        end)
    else
        -- Not tracked in this env yet
        rootDescription:CreateButton("Add to Favorites", function()
            MFR:GetOrCreateEnvData(info.name, info.realm, info.class, env, info.role)
            MFR:SetStatus(key, env, MFR.STATUS.FAVORITE)
            MFR:Print(info.name .. " added to favorites (" .. (MFR.ENV_DISPLAY[env] and MFR.ENV_DISPLAY[env].label or env) .. ").")
            MFR:RefreshMainFrame()
        end)

        rootDescription:CreateButton("Add to Blacklist", function()
            MFR:GetOrCreateEnvData(info.name, info.realm, info.class, env, info.role)
            MFR:SetStatus(key, env, MFR.STATUS.BLACKLIST)
            MFR:Print(info.name .. " blacklisted (" .. (MFR.ENV_DISPLAY[env] and MFR.ENV_DISPLAY[env].label or env) .. ").")
            MFR:RefreshMainFrame()
        end)
    end
end

----------------------------------------------------------------------
-- Menu section when in the open world (no known environment)
-- Shows per-env rate buttons so the user picks the environment
----------------------------------------------------------------------

local function AddMBMenuSectionOpenWorld(rootDescription, info, key, player)
    rootDescription:CreateDivider()
    rootDescription:CreateTitle("|cffFFD640MFR|r Rate Player")

    -- Show existing ratings across all environments (if any)
    if player and player.environments then
        local hasAnyData = false
        for env, envData in pairs(player.environments) do
            local envLabel = MFR:GetEnvLabel(env)
            local parts = envLabel
            if envData.rating then
                parts = parts .. " " .. MFR:GetStarString(envData.rating)
            end
            local statusInfo = MFR.STATUS_DISPLAY[envData.status]
            if envData.status ~= MFR.STATUS.NEUTRAL and statusInfo then
                parts = parts .. " " .. MFR:ColorText(statusInfo.label, statusInfo.color.r, statusInfo.color.g, statusInfo.color.b)
            end
            -- Clicking shows the detail panel for that env
            local capturedEnv = env
            rootDescription:CreateButton(parts, function()
                if not MFR.mainFrame or not MFR.mainFrame:IsShown() then
                    MFR:ToggleMainFrame()
                end
                MFR:ShowPlayerDetail(key, capturedEnv)
            end)
            hasAnyData = true
        end
        if hasAnyData then
            rootDescription:CreateDivider()
        end
    end

    -- Per-environment rate buttons
    for _, envKey in ipairs(MFR.ENV_LIST) do
        local envInfo = MFR.ENV_DISPLAY[envKey]
        if envInfo then
            local capturedEnv = envKey
            rootDescription:CreateButton("Rate as " .. envInfo.label, function()
                MFR:ShowSingleRatingDialog(info.name, info.realm, info.class, info.role, capturedEnv)
            end)
        end
    end
end

----------------------------------------------------------------------
-- Main entry point: decide which menu section to show
----------------------------------------------------------------------

local function AddMBMenuSection(rootDescription, contextData)
    local info = GetPlayerInfoFromContext(contextData)
    if not info then return end

    if info.name == UnitName("player") and info.realm == GetNormalizedRealmName() then
        return
    end

    local key = MFR:PlayerKey(info.name, info.realm)
    local player = MFR:GetPlayerByKey(key)
    local env = MFR:GetCurrentEnv()

    if env then
        -- Inside an instance: use the detected environment
        AddMBMenuSectionWithEnv(rootDescription, info, key, player, env)
    else
        -- Open world: let user pick the environment
        AddMBMenuSectionOpenWorld(rootDescription, info, key, player)
    end
end

----------------------------------------------------------------------
-- Register menu hooks (called after PLAYER_LOGIN)
----------------------------------------------------------------------

function MFR:InitUnitMenus()
    -- Only register if Menu.ModifyMenu exists (WoW 11.0+)
    if not Menu or not Menu.ModifyMenu then
        self:Print("Warning: Menu.ModifyMenu not available. Right-click menus disabled.")
        return
    end

    -- Party member menus
    Menu.ModifyMenu("MENU_UNIT_PARTY", function(ownerRegion, rootDescription, contextData)
        AddMBMenuSection(rootDescription, contextData)
    end)

    -- Player target menu (right-clicking a player in the world)
    Menu.ModifyMenu("MENU_UNIT_PLAYER", function(ownerRegion, rootDescription, contextData)
        AddMBMenuSection(rootDescription, contextData)
    end)

    -- Focus frame menu
    Menu.ModifyMenu("MENU_UNIT_FOCUS", function(ownerRegion, rootDescription, contextData)
        if contextData and contextData.unit then
            local unit = contextData.unit
            if UnitIsPlayer(unit) and not UnitIsUnit(unit, "player") then
                AddMBMenuSection(rootDescription, contextData)
            end
        end
    end)

    -- Raid member menu (also works in M+ 5-mans shown as raid)
    Menu.ModifyMenu("MENU_UNIT_RAID_PLAYER", function(ownerRegion, rootDescription, contextData)
        AddMBMenuSection(rootDescription, contextData)
    end)
end
