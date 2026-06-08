--[[
    GearSim - DiminishingReturns.lua
    Diminishing returns on secondary stats.

    DR brackets (applied to percentage from rating only):
      0%  - 30%  : no penalty (100% effective)
      30% - 39%  : 10% penalty (90% effective)
      39% - 47%  : 20% penalty (80% effective)
      47% - 54%  : 30% penalty (70% effective)
      54% - 66%  : 40% penalty (60% effective)
      66% - 126% : 50% penalty (50% effective)

    12.0 compatible.
]]

GearSim = GearSim or {}

local DR_BRACKETS = {
    { cap = 0.30,  efficiency = 1.00 },
    { cap = 0.39,  efficiency = 0.90 },
    { cap = 0.47,  efficiency = 0.80 },
    { cap = 0.54,  efficiency = 0.70 },
    { cap = 0.66,  efficiency = 0.60 },
    { cap = 1.26,  efficiency = 0.50 },
}

-- GetCombatRatingBonus() returns ONLY the percentage gained from rating,
-- NOT including base stats. So basePct is always 0.
local BASE_CRIT_PCT = 0.0
local BASE_HASTE_PCT = 0.0
local BASE_MASTERY_PCT = 0.0
local BASE_VERS_PCT = 0.0

-- Approximate rating-per-1% at level 90 for each stat (pre-DR).
-- Used as fallback when currentRating is 0.
local FALLBACK_RATING_PER_PCT = 170

-------------------------------------------------------------------------------
-- Apply DR curve: raw % from rating -> effective % after DR
-------------------------------------------------------------------------------
function GearSim:ApplyDR(rawPctFromRating)
    if rawPctFromRating <= 0 then return 0 end

    local remaining = rawPctFromRating / 100
    local effective = 0
    local prevCap = 0

    for _, bracket in ipairs(DR_BRACKETS) do
        local bracketSize = bracket.cap - prevCap
        if remaining <= 0 then break end

        local used = math.min(remaining, bracketSize)
        effective = effective + (used * bracket.efficiency)
        remaining = remaining - used
        prevCap = bracket.cap
    end

    return effective * 100
end

-------------------------------------------------------------------------------
-- Invert DR: effective % -> raw % that would produce it
-------------------------------------------------------------------------------
function GearSim:InvertDR(effectivePct)
    if effectivePct <= 0 then return 0 end

    local remaining = effectivePct / 100
    local raw = 0
    local prevCap = 0

    for _, bracket in ipairs(DR_BRACKETS) do
        if remaining <= 0 then break end
        if bracket.efficiency <= 0 then break end

        local bracketSize = bracket.cap - prevCap
        local bracketEffective = bracketSize * bracket.efficiency

        if remaining <= bracketEffective then
            raw = raw + (remaining / bracket.efficiency)
            remaining = 0
        else
            raw = raw + bracketSize
            remaining = remaining - bracketEffective
        end
        prevCap = bracket.cap
    end

    return raw * 100
end

-------------------------------------------------------------------------------
-- Compute the effective pct after adding/removing deltaRating,
-- properly accounting for the DR curve.
--
-- FIX: Handles currentRating == 0 by using a fallback conversion rate.
-------------------------------------------------------------------------------
function GearSim:ComputeEffectivePctWithDelta(currentPct, currentRating, deltaRating, basePct)
    basePct = basePct or 0

    local pctFromRating = math.max(0, currentPct - basePct)
    local newRating = math.max(0, (currentRating or 0) + deltaRating)

    -- Determine the raw (pre-DR) conversion rate
    local rawRate
    if currentRating and currentRating > 0 and pctFromRating > 0 then
        -- Normal case: invert DR to find raw pct, derive rate
        local rawPctFromRating = self:InvertDR(pctFromRating)
        rawRate = rawPctFromRating / currentRating
    else
        -- Edge case: no current rating. Use fallback rate.
        -- At level 90, ~170 rating = 1% for most stats pre-DR.
        rawRate = 1.0 / FALLBACK_RATING_PER_PCT
    end

    -- Compute new raw pct and apply DR
    local newRawPct = newRating * rawRate
    local newEffective = self:ApplyDR(newRawPct) + basePct

    return newEffective
end

-------------------------------------------------------------------------------
-- Compute score with DR-aware stat deltas.
-------------------------------------------------------------------------------
function GearSim:ComputeDPSWithDeltaDR(statDeltas)
    if not self.lastResult then
        self:RunSim()
    end
    if not self.lastResult then return 0 end

    local profile = self:GetActiveProfile()
    local baseStats = self.lastResult.stats

    local modStats = {}
    for k, v in pairs(baseStats) do
        modStats[k] = v
    end

    if statDeltas.primaryStat then
        modStats.primaryStat = modStats.primaryStat + statDeltas.primaryStat
    end

    if statDeltas.critRating and statDeltas.critRating ~= 0 then
        modStats.critRating = modStats.critRating + statDeltas.critRating
        modStats.critPct = self:ComputeEffectivePctWithDelta(
            baseStats.critPct, baseStats.critRating, statDeltas.critRating, BASE_CRIT_PCT)
    end

    if statDeltas.hasteRating and statDeltas.hasteRating ~= 0 then
        modStats.hasteRating = modStats.hasteRating + statDeltas.hasteRating
        modStats.hastePct = self:ComputeEffectivePctWithDelta(
            baseStats.hastePct, baseStats.hasteRating, statDeltas.hasteRating, BASE_HASTE_PCT)
    end

    if statDeltas.masteryRating and statDeltas.masteryRating ~= 0 then
        modStats.masteryRating = modStats.masteryRating + statDeltas.masteryRating
        modStats.masteryPct = self:ComputeEffectivePctWithDelta(
            baseStats.masteryPct, baseStats.masteryRating, statDeltas.masteryRating, BASE_MASTERY_PCT)
    end

    if statDeltas.versRating and statDeltas.versRating ~= 0 then
        modStats.versRating = modStats.versRating + statDeltas.versRating
        modStats.versPct = self:ComputeEffectivePctWithDelta(
            baseStats.versPct, baseStats.versRating, statDeltas.versRating, BASE_VERS_PCT)
    end

    return self:ComputeDPS(modStats, profile)
end
