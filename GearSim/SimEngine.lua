--[[
    GearSim - SimEngine.lua
    Reads the player's current stats and computes a Damage Score or Healing Score
    using mode-aware coefficients from SpecData.lua.
]]

GearSim = GearSim or {}

local CR_CRIT      = 9
local CR_HASTE     = 18
local CR_MASTERY   = 26
local CR_VERS_DMG  = 29

local EQUIP_SLOTS = {
    1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17,
}

-------------------------------------------------------------------------------
-- Stat snapshot
-------------------------------------------------------------------------------
function GearSim:ReadStats()
    local profile = self:GetActiveProfile()
    local stats = {}

    local _, effectivePrimary = UnitStat("player", profile.primaryStat)
    stats.primaryStat = effectivePrimary or 0
    stats.primaryStatName = self:GetStatName(profile.primaryStat)

    stats.critRating   = GetCombatRating(CR_CRIT) or 0
    stats.critPct      = GetCombatRatingBonus(CR_CRIT) or 0
    stats.hasteRating  = GetCombatRating(CR_HASTE) or 0
    stats.hastePct     = GetCombatRatingBonus(CR_HASTE) or 0
    stats.masteryRating = GetCombatRating(CR_MASTERY) or 0
    stats.masteryPct    = GetCombatRatingBonus(CR_MASTERY) or 0
    stats.versRating   = GetCombatRating(CR_VERS_DMG) or 0
    stats.versPct      = GetCombatRatingBonus(CR_VERS_DMG) or 0

    local _, effectiveStam = UnitStat("player", 3)
    stats.stamina = effectiveStam or 0
    stats.avgItemLevel = self:GetAverageItemLevel()
    stats.equippedSlots = self:CountEquippedSlots()

    return stats
end

-------------------------------------------------------------------------------
-- Compute estimated output (DPS or HPS) from stats + profile, mode-aware
-------------------------------------------------------------------------------
function GearSim:ComputeDPS(stats, profile)
    if not stats or not profile then return 0 end
    if stats.primaryStat <= 0 then return 0 end

    local coeff = self:GetModeCoeff(profile)
    local critW, hasteW, masteryW, versW = self:GetModeStatWeights(profile)

    local base = stats.primaryStat * coeff
    local critMult    = 1 + (stats.critPct / 100)    * critW
    local hasteMult   = 1 + (stats.hastePct / 100)    * hasteW
    local masteryMult = 1 + (stats.masteryPct / 100)   * masteryW
    local versMult    = 1 + (stats.versPct / 100)      * versW

    return math.floor(base * critMult * hasteMult * masteryMult * versMult)
end

-------------------------------------------------------------------------------
-- Run a full sim: snapshot stats, compute output, return results
-------------------------------------------------------------------------------
function GearSim:RunSim()
    local profile = self:GetActiveProfile()
    local stats = self:ReadStats()
    local output = self:ComputeDPS(stats, profile)

    local result = {
        profile = profile,
        stats = stats,
        estimatedDPS = output,
        timestamp = time(),
    }

    self.lastResult = result
    return result
end

-------------------------------------------------------------------------------
-- Compute output with stat deltas applied (DR-aware)
-------------------------------------------------------------------------------
function GearSim:ComputeDPSWithDelta(statDeltas)
    -- Use DR-aware computation if available
    if self.ComputeDPSWithDeltaDR then
        return self:ComputeDPSWithDeltaDR(statDeltas)
    end

    -- Fallback to simple version if DR module not loaded
    if not self.lastResult then
        self:RunSim()
    end

    local profile = self:GetActiveProfile()
    local modStats = self:BuildStatsWithDelta(statDeltas)
    if not modStats then return 0 end

    return self:ComputeDPS(modStats, profile)
end

-------------------------------------------------------------------------------
-- Build a modified stat snapshot with deltas applied (DR-aware)
-- Used by Monte Carlo comparison runs
-------------------------------------------------------------------------------
function GearSim:BuildStatsWithDelta(statDeltas)
    if not self.lastResult then
        self:RunSim()
    end
    if not self.lastResult then return nil end

    local baseStats = self.lastResult.stats
    local modStats = {}
    for k, v in pairs(baseStats) do
        modStats[k] = v
    end

    -- Primary stat: no DR
    if statDeltas.primaryStat then
        modStats.primaryStat = modStats.primaryStat + statDeltas.primaryStat
    end

    -- Secondary stats: use DR-aware pct if the DR module is loaded
    -- basePct = 0 because GetCombatRatingBonus returns rating-only values
    if self.ComputeEffectivePctWithDelta then
        if statDeltas.critRating and statDeltas.critRating ~= 0 then
            modStats.critRating = modStats.critRating + statDeltas.critRating
            modStats.critPct = self:ComputeEffectivePctWithDelta(
                baseStats.critPct, baseStats.critRating, statDeltas.critRating, 0)
        end
        if statDeltas.hasteRating and statDeltas.hasteRating ~= 0 then
            modStats.hasteRating = modStats.hasteRating + statDeltas.hasteRating
            modStats.hastePct = self:ComputeEffectivePctWithDelta(
                baseStats.hastePct, baseStats.hasteRating, statDeltas.hasteRating, 0)
        end
        if statDeltas.masteryRating and statDeltas.masteryRating ~= 0 then
            modStats.masteryRating = modStats.masteryRating + statDeltas.masteryRating
            modStats.masteryPct = self:ComputeEffectivePctWithDelta(
                baseStats.masteryPct, baseStats.masteryRating, statDeltas.masteryRating, 0)
        end
        if statDeltas.versRating and statDeltas.versRating ~= 0 then
            modStats.versRating = modStats.versRating + statDeltas.versRating
            modStats.versPct = self:ComputeEffectivePctWithDelta(
                baseStats.versPct, baseStats.versRating, statDeltas.versRating, 0)
        end
    else
        -- Fallback: simple linear ratio (pre-DR behavior)
        if statDeltas.critRating then
            modStats.critRating = modStats.critRating + statDeltas.critRating
            if baseStats.critRating > 0 then
                modStats.critPct = modStats.critRating * (baseStats.critPct / baseStats.critRating)
            end
        end
        if statDeltas.hasteRating then
            modStats.hasteRating = modStats.hasteRating + statDeltas.hasteRating
            if baseStats.hasteRating > 0 then
                modStats.hastePct = modStats.hasteRating * (baseStats.hastePct / baseStats.hasteRating)
            end
        end
        if statDeltas.masteryRating then
            modStats.masteryRating = modStats.masteryRating + statDeltas.masteryRating
            if baseStats.masteryRating > 0 then
                modStats.masteryPct = modStats.masteryRating * (baseStats.masteryPct / baseStats.masteryRating)
            end
        end
        if statDeltas.versRating then
            modStats.versRating = modStats.versRating + statDeltas.versRating
            if baseStats.versRating > 0 then
                modStats.versPct = modStats.versRating * (baseStats.versPct / baseStats.versRating)
            end
        end
    end

    return modStats
end

-------------------------------------------------------------------------------
-- Utilities
-------------------------------------------------------------------------------
function GearSim:GetStatName(statIndex)
    if statIndex == 1 then return "Strength"
    elseif statIndex == 2 then return "Agility"
    elseif statIndex == 4 then return "Intellect"
    else return "Unknown"
    end
end

function GearSim:GetAverageItemLevel()
    local ok, overall, equipped = pcall(GetAverageItemLevel)
    if ok and equipped then
        return math.floor(equipped * 10 + 0.5) / 10
    end
    return 0
end

function GearSim:CountEquippedSlots()
    local count = 0
    for _, slotID in ipairs(EQUIP_SLOTS) do
        if GetInventoryItemLink("player", slotID) then
            count = count + 1
        end
    end
    return count
end

function GearSim:FormatNumber(n)
    local formatted = tostring(math.floor(n))
    local k
    while true do
        formatted, k = formatted:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
        if k == 0 then break end
    end
    return formatted
end
