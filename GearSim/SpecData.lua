--[[
    GearSim - SpecData.lua
    Per-spec scaling profiles for Damage Score and Healing Score calculation.

    Stat weights updated for WoW 12.0.5 (Midnight - Lingering Shadows)
    based on SimulationCraft Pawn data from Noxxic, cross-referenced with
    Icy Veins, Method, and Maxroll guides. May 2026 class tuning pass applied.

    Scale: 1.0 = average secondary. >1.0 = above average. <1.0 = below average.
]]

GearSim = GearSim or {}

local STAT_STR = 1
local STAT_AGI = 2
local STAT_INT = 4

local function P(t)
    t.healCoeff        = t.healCoeff or (t.specCoeff * 0.4)
    t.healCritValue    = t.healCritValue or t.critValue
    t.healHasteValue   = t.healHasteValue or t.hasteValue
    t.healMasteryValue = t.healMasteryValue or t.masteryValue
    t.healVersValue    = t.healVersValue or t.versValue
    return t
end

GearSim.SpecProfiles = {

    ---------------------------------------------------------------------------
    -- WARRIOR (classID = 1)
    -- Arms Warrior: Haste > Crit > Mastery > Vers
    -- Fury Warrior: Crit > Haste > Mastery > Vers
    -- Protection Warrior: Crit > Haste > Mastery > Vers
    ---------------------------------------------------------------------------
    ["1-1"] = P({ name = "Arms Warrior", primaryStat = STAT_STR, role = "dps",
        specCoeff = 5.2,  critValue = 1.06, hasteValue = 1.09, masteryValue = 0.98, versValue = 0.87 }),
    ["1-2"] = P({ name = "Fury Warrior", primaryStat = STAT_STR, role = "dps",
        specCoeff = 5.4,  critValue = 1.02, hasteValue = 1.02, masteryValue = 1.01, versValue = 0.95 }),
    ["1-3"] = P({ name = "Protection Warrior", primaryStat = STAT_STR, role = "tank",
        specCoeff = 2.8,  critValue = 1.09, hasteValue = 1.02, masteryValue = 1.01, versValue = 0.88 }),
    ---------------------------------------------------------------------------
    -- PALADIN (classID = 2)
    -- Holy Paladin: Mastery > Crit > Haste > Vers
    -- Protection Paladin: Vers > Crit > Haste > Mastery
    -- Retribution Paladin: Mastery > Crit > Haste > Vers
    ---------------------------------------------------------------------------
    ["2-1"] = P({ name = "Holy Paladin", primaryStat = STAT_INT, role = "healer",
        specCoeff = 2.0,  critValue = 1.0, hasteValue = 1.0, masteryValue = 1.19, versValue = 0.82,
        healCoeff = 4.8,  healCritValue = 1.0, healHasteValue = 1.0, healMasteryValue = 1.19, healVersValue = 0.82 }),
    ["2-2"] = P({ name = "Protection Paladin", primaryStat = STAT_STR, role = "tank",
        specCoeff = 2.6,  critValue = 1.01, hasteValue = 1.0, masteryValue = 0.92, versValue = 1.07 }),
    ["2-3"] = P({ name = "Retribution Paladin", primaryStat = STAT_STR, role = "dps",
        specCoeff = 5.0,  critValue = 1.01, hasteValue = 0.99, masteryValue = 1.04, versValue = 0.97 }),
    ---------------------------------------------------------------------------
    -- HUNTER (classID = 3)
    -- Beast Mastery Hunter: Mastery > Haste > Vers > Crit
    -- Marksmanship Hunter: Mastery > Vers > Crit > Haste
    -- Survival Hunter: Mastery > Haste > Crit > Vers
    ---------------------------------------------------------------------------
    ["3-1"] = P({ name = "Beast Mastery Hunter", primaryStat = STAT_AGI, role = "dps",
        specCoeff = 5.1,  critValue = 0.95, hasteValue = 1.02, masteryValue = 1.03, versValue = 1.0 }),
    ["3-2"] = P({ name = "Marksmanship Hunter", primaryStat = STAT_AGI, role = "dps",
        specCoeff = 5.3,  critValue = 0.96, hasteValue = 0.91, masteryValue = 1.11, versValue = 1.02 }),
    ["3-3"] = P({ name = "Survival Hunter", primaryStat = STAT_AGI, role = "dps",
        specCoeff = 5.0,  critValue = 0.98, hasteValue = 1.04, masteryValue = 1.12, versValue = 0.86 }),
    ---------------------------------------------------------------------------
    -- ROGUE (classID = 4)
    -- Assassination Rogue: Crit > Vers > Haste > Mastery
    -- Outlaw Rogue: Haste > Vers > Crit > Mastery
    -- Subtlety Rogue: Haste > Vers > Mastery > Crit
    ---------------------------------------------------------------------------
    ["4-1"] = P({ name = "Assassination Rogue", primaryStat = STAT_AGI, role = "dps",
        specCoeff = 5.2,  critValue = 1.15, hasteValue = 0.98, masteryValue = 0.88, versValue = 0.99 }),
    ["4-2"] = P({ name = "Outlaw Rogue", primaryStat = STAT_AGI, role = "dps",
        specCoeff = 5.3,  critValue = 0.99, hasteValue = 1.1, masteryValue = 0.87, versValue = 1.04 }),
    ["4-3"] = P({ name = "Subtlety Rogue", primaryStat = STAT_AGI, role = "dps",
        specCoeff = 5.1,  critValue = 0.9, hasteValue = 1.15, masteryValue = 0.93, versValue = 1.02 }),
    ---------------------------------------------------------------------------
    -- PRIEST (classID = 5)
    -- Discipline Priest: Haste > Crit > Mastery > Vers
    -- Holy Priest: Crit > Mastery > Vers > Haste
    -- Shadow Priest: Crit > Mastery > Vers > Haste
    ---------------------------------------------------------------------------
    ["5-1"] = P({ name = "Discipline Priest", primaryStat = STAT_INT, role = "healer",
        specCoeff = 2.2,  critValue = 1.12, hasteValue = 1.33, masteryValue = 0.83, versValue = 0.72,
        healCoeff = 5.0,  healCritValue = 1.12, healHasteValue = 1.33, healMasteryValue = 0.83, healVersValue = 0.72 }),
    ["5-2"] = P({ name = "Holy Priest", primaryStat = STAT_INT, role = "healer",
        specCoeff = 1.8,  critValue = 1.3, hasteValue = 0.71, masteryValue = 1.09, versValue = 0.9,
        healCoeff = 5.2,  healCritValue = 1.3, healHasteValue = 0.71, healMasteryValue = 1.09, healVersValue = 0.9 }),
    ["5-3"] = P({ name = "Shadow Priest", primaryStat = STAT_INT, role = "dps",
        specCoeff = 5.0,  critValue = 1.09, hasteValue = 0.91, masteryValue = 1.04, versValue = 0.96 }),
    ---------------------------------------------------------------------------
    -- DEATH KNIGHT (classID = 6)
    -- Blood Death Knight: Crit > Haste > Vers > Mastery
    -- Frost Death Knight: Mastery > Crit > Haste > Vers
    -- Unholy Death Knight: Crit > Mastery > Haste > Vers
    ---------------------------------------------------------------------------
    ["6-1"] = P({ name = "Blood Death Knight", primaryStat = STAT_STR, role = "tank",
        specCoeff = 2.5,  critValue = 1.08, hasteValue = 1.03, masteryValue = 0.93, versValue = 0.97 }),
    ["6-2"] = P({ name = "Frost Death Knight", primaryStat = STAT_STR, role = "dps",
        specCoeff = 5.1,  critValue = 1.06, hasteValue = 0.89, masteryValue = 1.27, versValue = 0.78 }),
    ["6-3"] = P({ name = "Unholy Death Knight", primaryStat = STAT_STR, role = "dps",
        specCoeff = 5.3,  critValue = 1.25, hasteValue = 0.85, masteryValue = 1.15, versValue = 0.75 }),
    ---------------------------------------------------------------------------
    -- SHAMAN (classID = 7)
    -- Elemental Shaman: Crit > Mastery > Vers > Haste
    -- Enhancement Shaman: Crit > Mastery > Haste > Vers
    -- Restoration Shaman: Crit > Haste > Mastery > Vers
    ---------------------------------------------------------------------------
    ["7-1"] = P({ name = "Elemental Shaman", primaryStat = STAT_INT, role = "dps",
        specCoeff = 5.0,  critValue = 1.13, hasteValue = 0.9, masteryValue = 1.04, versValue = 0.93 }),
    ["7-2"] = P({ name = "Enhancement Shaman", primaryStat = STAT_AGI, role = "dps",
        specCoeff = 5.2,  critValue = 1.04, hasteValue = 0.98, masteryValue = 1.04, versValue = 0.94 }),
    ["7-3"] = P({ name = "Restoration Shaman", primaryStat = STAT_INT, role = "healer",
        specCoeff = 1.9,  critValue = 1.16, hasteValue = 1.03, masteryValue = 0.92, versValue = 0.88,
        healCoeff = 4.9,  healCritValue = 1.16, healHasteValue = 1.03, healMasteryValue = 0.92, healVersValue = 0.88 }),
    ---------------------------------------------------------------------------
    -- MAGE (classID = 8)
    -- Arcane Mage: Crit > Vers > Haste > Mastery
    -- Fire Mage: Vers > Mastery > Haste > Crit
    -- Frost Mage: Crit > Mastery > Haste > Vers
    ---------------------------------------------------------------------------
    ["8-1"] = P({ name = "Arcane Mage", primaryStat = STAT_INT, role = "dps",
        specCoeff = 5.4,  critValue = 1.11, hasteValue = 0.93, masteryValue = 0.92, versValue = 1.03 }),
    ["8-2"] = P({ name = "Fire Mage", primaryStat = STAT_INT, role = "dps",
        specCoeff = 5.2,  critValue = 0.49, hasteValue = 0.87, masteryValue = 1.22, versValue = 1.42 }),
    ["8-3"] = P({ name = "Frost Mage", primaryStat = STAT_INT, role = "dps",
        specCoeff = 5.1,  critValue = 1.17, hasteValue = 0.87, masteryValue = 1.14, versValue = 0.82 }),
    ---------------------------------------------------------------------------
    -- WARLOCK (classID = 9)
    -- Affliction Warlock: Haste > Mastery > Crit > Vers
    -- Demonology Warlock: Haste > Mastery > Crit > Vers
    -- Destruction Warlock: Haste > Crit > Vers > Mastery
    ---------------------------------------------------------------------------
    ["9-1"] = P({ name = "Affliction Warlock", primaryStat = STAT_INT, role = "dps",
        specCoeff = 5.0,  critValue = 0.96, hasteValue = 1.11, masteryValue = 1.03, versValue = 0.9 }),
    ["9-2"] = P({ name = "Demonology Warlock", primaryStat = STAT_INT, role = "dps",
        specCoeff = 5.3,  critValue = 0.95, hasteValue = 1.1, masteryValue = 1.02, versValue = 0.93 }),
    ["9-3"] = P({ name = "Destruction Warlock", primaryStat = STAT_INT, role = "dps",
        specCoeff = 5.1,  critValue = 1.04, hasteValue = 1.09, masteryValue = 0.91, versValue = 0.96 }),
    ---------------------------------------------------------------------------
    -- MONK (classID = 10)
    -- Brewmaster Monk: Vers > Crit > Mastery > Haste
    -- Mistweaver Monk: Haste > Crit > Vers > Mastery
    -- Windwalker Monk: Crit > Mastery > Haste > Vers
    ---------------------------------------------------------------------------
    ["10-1"] = P({ name = "Brewmaster Monk", primaryStat = STAT_AGI, role = "tank",
        specCoeff = 2.7,  critValue = 1.04, hasteValue = 0.9, masteryValue = 0.93, versValue = 1.12 }),
    ["10-2"] = P({ name = "Mistweaver Monk", primaryStat = STAT_INT, role = "healer",
        specCoeff = 2.0,  critValue = 1.06, hasteValue = 1.29, masteryValue = 0.71, versValue = 0.94,
        healCoeff = 5.1,  healCritValue = 1.06, healHasteValue = 1.29, healMasteryValue = 0.71, healVersValue = 0.94 }),
    ["10-3"] = P({ name = "Windwalker Monk", primaryStat = STAT_AGI, role = "dps",
        specCoeff = 5.2,  critValue = 1.1, hasteValue = 1.03, masteryValue = 1.08, versValue = 0.8 }),
    ---------------------------------------------------------------------------
    -- DRUID (classID = 11)
    -- Balance Druid: Haste > Crit > Mastery > Vers
    -- Feral Druid: Haste > Vers > Crit > Mastery
    -- Guardian Druid: Vers > Haste > Mastery > Crit
    -- Restoration Druid: Haste > Mastery > Crit > Vers
    ---------------------------------------------------------------------------
    ["11-1"] = P({ name = "Balance Druid", primaryStat = STAT_INT, role = "dps",
        specCoeff = 5.0,  critValue = 1.01, hasteValue = 1.09, masteryValue = 0.97, versValue = 0.94 }),
    ["11-2"] = P({ name = "Feral Druid", primaryStat = STAT_AGI, role = "dps",
        specCoeff = 5.3,  critValue = 0.99, hasteValue = 1.05, masteryValue = 0.95, versValue = 1.0 }),
    ["11-3"] = P({ name = "Guardian Druid", primaryStat = STAT_AGI, role = "tank",
        specCoeff = 2.6,  critValue = 0.9, hasteValue = 1.05, masteryValue = 0.92, versValue = 1.13 }),
    ["11-4"] = P({ name = "Restoration Druid", primaryStat = STAT_INT, role = "healer",
        specCoeff = 1.8,  critValue = 0.9, hasteValue = 1.19, masteryValue = 1.06, versValue = 0.85,
        healCoeff = 5.3,  healCritValue = 0.9, healHasteValue = 1.19, healMasteryValue = 1.06, healVersValue = 0.85 }),
    ---------------------------------------------------------------------------
    -- DEMON HUNTER (classID = 12)
    -- Havoc Demon Hunter: Crit > Mastery > Vers > Haste
    -- Vengeance Demon Hunter: Vers > Haste > Crit > Mastery
    ---------------------------------------------------------------------------
    ["12-1"] = P({ name = "Havoc Demon Hunter", primaryStat = STAT_AGI, role = "dps",
        specCoeff = 5.4,  critValue = 1.24, hasteValue = 0.75, masteryValue = 1.2, versValue = 0.81 }),
    ["12-2"] = P({ name = "Vengeance Demon Hunter", primaryStat = STAT_AGI, role = "tank",
        specCoeff = 2.8,  critValue = 0.92, hasteValue = 1.04, masteryValue = 0.88, versValue = 1.17 }),
    ---------------------------------------------------------------------------
    -- EVOKER (classID = 13)
    -- Devastation Evoker: Mastery > Haste > Crit > Vers
    -- Preservation Evoker: Crit > Mastery > Vers > Haste
    -- Augmentation Evoker: Crit > Haste > Mastery > Vers
    ---------------------------------------------------------------------------
    ["13-1"] = P({ name = "Devastation Evoker", primaryStat = STAT_INT, role = "dps",
        specCoeff = 5.3,  critValue = 0.99, hasteValue = 1.04, masteryValue = 1.08, versValue = 0.89 }),
    ["13-2"] = P({ name = "Preservation Evoker", primaryStat = STAT_INT, role = "healer",
        specCoeff = 2.1,  critValue = 1.15, hasteValue = 0.87, masteryValue = 1.03, versValue = 0.95,
        healCoeff = 5.0,  healCritValue = 1.15, healHasteValue = 0.87, healMasteryValue = 1.03, healVersValue = 0.95 }),
    ["13-3"] = P({ name = "Augmentation Evoker", primaryStat = STAT_INT, role = "dps",
        specCoeff = 4.2,  critValue = 1.12, hasteValue = 1.06, masteryValue = 0.94, versValue = 0.88 }),
}

GearSim.DefaultProfile = P({
    name = "Unknown", primaryStat = STAT_INT, role = "dps",
    specCoeff = 4.5, critValue = 1.0, hasteValue = 1.0, masteryValue = 1.0, versValue = 1.0,
})

function GearSim:GetActiveProfile()
    local specIndex = GetSpecialization()
    if not specIndex then return self.DefaultProfile end
    local _, _, classID = UnitClass("player")
    local key = classID .. "-" .. specIndex
    return self.SpecProfiles[key] or self.DefaultProfile
end

-------------------------------------------------------------------------------
-- Mode-aware coefficient getters
-------------------------------------------------------------------------------
function GearSim:GetModeCoeff(profile)
    local w = self:GetActiveWeights()
    if w and w.primaryCoeff then return w.primaryCoeff end
    if self.simMode == "hps" then return profile.healCoeff end
    return profile.specCoeff
end

function GearSim:GetModeStatWeights(profile)
    local w = self:GetActiveWeights()
    if w then
        if self.simMode == "hps" then
            return w.healCritValue or w.critValue,
                   w.healHasteValue or w.hasteValue,
                   w.healMasteryValue or w.masteryValue,
                   w.healVersValue or w.versValue
        end
        return w.critValue, w.hasteValue, w.masteryValue, w.versValue
    end
    if self.simMode == "hps" then
        return profile.healCritValue, profile.healHasteValue, profile.healMasteryValue, profile.healVersValue
    end
    return profile.critValue, profile.hasteValue, profile.masteryValue, profile.versValue
end

function GearSim:GetModeLabel()
    if self.simMode == "hps" then return "Healing Score" end
    return "Damage Score"
end

function GearSim:GetModeShortLabel()
    if self.simMode == "hps" then return "Healing" end
    return "Damage"
end
