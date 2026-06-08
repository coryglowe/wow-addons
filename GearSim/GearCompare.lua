--[[
    GearSim - GearCompare.lua
    Gear comparison engine with tooltip injection. Mode-aware (Damage/Healing Score).
    Includes weapon DPS in scoring.
    12.0 compatible.
]]

GearSim = GearSim or {}

local STAT_KEY_MAP = {
    ["ITEM_MOD_STRENGTH_SHORT"]        = { delta = "primaryStat", primary = 1 },
    ["ITEM_MOD_AGILITY_SHORT"]         = { delta = "primaryStat", primary = 2 },
    ["ITEM_MOD_INTELLECT_SHORT"]       = { delta = "primaryStat", primary = 4 },
    ["ITEM_MOD_CRIT_RATING_SHORT"]     = { delta = "critRating" },
    ["ITEM_MOD_HASTE_RATING_SHORT"]    = { delta = "hasteRating" },
    ["ITEM_MOD_MASTERY_RATING_SHORT"]  = { delta = "masteryRating" },
    ["ITEM_MOD_VERSATILITY"]           = { delta = "versRating" },
    ["ITEM_MOD_STAMINA_SHORT"]         = { delta = "stamina" },
    ["ITEM_MOD_CR_CRIT_RATING_SHORT"]      = { delta = "critRating" },
    ["ITEM_MOD_CR_HASTE_RATING_SHORT"]     = { delta = "hasteRating" },
    ["ITEM_MOD_CR_MASTERY_RATING_SHORT"]   = { delta = "masteryRating" },
    ["ITEM_MOD_CR_VERSATILITY_DAMAGE_DONE_SHORT"] = { delta = "versRating" },
    -- Weapon DPS
    ["ITEM_MOD_DAMAGE_PER_SECOND_SHORT"] = { delta = "weaponDPS" },
}

local EQUIP_LOC_TO_SLOTS = {
    INVTYPE_HEAD = {1}, INVTYPE_NECK = {2}, INVTYPE_SHOULDER = {3},
    INVTYPE_CHEST = {5}, INVTYPE_ROBE = {5}, INVTYPE_WAIST = {6},
    INVTYPE_LEGS = {7}, INVTYPE_FEET = {8}, INVTYPE_WRIST = {9},
    INVTYPE_HAND = {10}, INVTYPE_FINGER = {11,12}, INVTYPE_TRINKET = {13,14},
    INVTYPE_CLOAK = {15}, INVTYPE_WEAPON = {16,17}, INVTYPE_2HWEAPON = {16},
    INVTYPE_WEAPONMAINHAND = {16}, INVTYPE_WEAPONOFFHAND = {17},
    INVTYPE_HOLDABLE = {17}, INVTYPE_SHIELD = {17},
    INVTYPE_RANGED = {16}, INVTYPE_RANGEDRIGHT = {16},
}

-- Weapon slot IDs for detecting weapon comparisons
local WEAPON_SLOTS = { [16] = true, [17] = true }

local MUTED_GREEN_R, MUTED_GREEN_G, MUTED_GREEN_B = 0.3, 0.8, 0.4
local MUTED_RED_R, MUTED_RED_G, MUTED_RED_B = 0.8, 0.4, 0.35

-------------------------------------------------------------------------------
-- Read stats from an item link (includes weapon DPS)
-- Returns parsed stats table and the raw GetItemStats table for debugging
-------------------------------------------------------------------------------
function GearSim:ReadItemStats(itemLink)
    if not itemLink then return nil, nil end
    local profile = self:GetActiveProfile()
    local myPrimary = profile.primaryStat
    local stats = {
        primaryStat = 0, critRating = 0, hasteRating = 0,
        masteryRating = 0, versRating = 0, stamina = 0, weaponDPS = 0,
    }
    local foundAny = false
    local rawDump = {}  -- for debug

    if GetItemStats then
        local raw = {}
        local ok = pcall(function() GetItemStats(itemLink, raw) end)
        if ok then
            for rawKey, value in pairs(raw) do
                rawDump[rawKey] = value
                local m = STAT_KEY_MAP[rawKey]
                if m then
                    if m.delta == "primaryStat" then
                        if m.primary == myPrimary then
                            stats.primaryStat = stats.primaryStat + value
                        end
                    else
                        stats[m.delta] = (stats[m.delta] or 0) + value
                    end
                    foundAny = true
                end
            end
        end
    end

    if not foundAny and C_Item and C_Item.GetItemStats then
        local raw2
        local ok = pcall(function() raw2 = C_Item.GetItemStats(itemLink) end)
        if ok and raw2 then
            for rawKey, value in pairs(raw2) do
                rawDump[rawKey] = value
                local m = STAT_KEY_MAP[rawKey]
                if m then
                    if m.delta == "primaryStat" then
                        if m.primary == myPrimary then
                            stats.primaryStat = stats.primaryStat + value
                        end
                    else
                        stats[m.delta] = (stats[m.delta] or 0) + value
                    end
                    foundAny = true
                end
            end
        end
    end

    if not foundAny then return nil, rawDump end
    return stats, rawDump
end

function GearSim:GetItemEquipSlots(itemLink)
    if not itemLink then return nil end
    local ok, itemID, itemType, itemSubType, equipLoc = pcall(GetItemInfoInstant, itemLink)
    if not ok or not equipLoc or equipLoc == "" then return nil end
    return EQUIP_LOC_TO_SLOTS[equipLoc]
end

-------------------------------------------------------------------------------
-- Compare an item against currently equipped gear
-- Weapon DPS delta is converted to an equivalent primary stat delta
-- using a configurable scaling factor
-------------------------------------------------------------------------------
local WEAPON_DPS_TO_STAT_FACTOR = 3.0  -- 1 weapon DPS ≈ 3 primary stat points

function GearSim:CompareItem(itemLink)
    if not itemLink then return nil end
    if not self.lastResult then self:RunSim() end
    if not self.lastResult then return nil end

    local slots = self:GetItemEquipSlots(itemLink)
    if not slots then return nil end
    local newItemStats = self:ReadItemStats(itemLink)
    if not newItemStats then return nil end

    local baseDPS = self.lastResult.estimatedDPS
    local bestResult = nil

    for _, slotID in ipairs(slots) do
        local equippedLink = GetInventoryItemLink("player", slotID)
        local equippedStats = self:ReadItemStats(equippedLink)

        local deltas = {}
        if equippedStats then
            deltas.primaryStat   = newItemStats.primaryStat   - equippedStats.primaryStat
            deltas.critRating    = newItemStats.critRating     - equippedStats.critRating
            deltas.hasteRating   = newItemStats.hasteRating    - equippedStats.hasteRating
            deltas.masteryRating = newItemStats.masteryRating  - equippedStats.masteryRating
            deltas.versRating    = newItemStats.versRating     - equippedStats.versRating
            deltas.weaponDPS     = newItemStats.weaponDPS      - equippedStats.weaponDPS
        else
            deltas.primaryStat   = newItemStats.primaryStat
            deltas.critRating    = newItemStats.critRating
            deltas.hasteRating   = newItemStats.hasteRating
            deltas.masteryRating = newItemStats.masteryRating
            deltas.versRating    = newItemStats.versRating
            deltas.weaponDPS     = newItemStats.weaponDPS
        end

        -- For weapon slots, convert weapon DPS delta into equivalent primary stat
        -- for the SCORE CALCULATION only. Keep raw deltas for display.
        local calcDeltas = {}
        for k, v in pairs(deltas) do calcDeltas[k] = v end

        if WEAPON_SLOTS[slotID] and deltas.weaponDPS and deltas.weaponDPS ~= 0 then
            calcDeltas.primaryStat = calcDeltas.primaryStat + (deltas.weaponDPS * WEAPON_DPS_TO_STAT_FACTOR)
        end

        local newDPS = self:ComputeDPSWithDelta(calcDeltas)

        -- Scale to MC baseline if MC has run
        local formulaBaseDPS = self:ComputeDPS(self.lastResult.stats, self.lastResult.profile)
        if formulaBaseDPS and formulaBaseDPS > 0 and baseDPS ~= formulaBaseDPS then
            local pctChange = (newDPS - formulaBaseDPS) / formulaBaseDPS
            newDPS = math.floor(baseDPS * (1 + pctChange))
        end

        local delta = newDPS - baseDPS

        local result = {
            dpsDelta = delta, dpsCurrent = baseDPS, dpsNew = newDPS,
            equippedLink = equippedLink, slotID = slotID,
            statDeltas = deltas, newItemStats = newItemStats, equippedStats = equippedStats,
            isWeapon = WEAPON_SLOTS[slotID] or false,
        }
        if not bestResult or delta > bestResult.dpsDelta then bestResult = result end
    end
    return bestResult
end

-------------------------------------------------------------------------------
-- Debug: dumps raw GetItemStats for BOTH items side by side
-------------------------------------------------------------------------------
function GearSim:DebugComparison()
    self:Print("=== GearSim Debug ===")
    self:Print("Mode: " .. self:GetModeLabel())

    local itemLink = self.comparisonItemLink
    if not itemLink then
        self:Print("No item in comparison slot.")
        return
    end

    -- New item info
    self:Print("--- NEW ITEM ---")
    self:Print("Link: " .. tostring(itemLink))
    local newParsed, newRaw = self:ReadItemStats(itemLink)
    if newRaw then
        self:Print("Raw GetItemStats:")
        for k, v in pairs(newRaw) do
            self:Print("  " .. tostring(k) .. " = " .. tostring(v))
        end
    else
        self:Print("GetItemStats returned no data")
    end
    if newParsed then
        self:Print(string.format("Parsed: pri=%s crit=%s haste=%s mast=%s vers=%s wdps=%.1f",
            newParsed.primaryStat, newParsed.critRating, newParsed.hasteRating,
            newParsed.masteryRating, newParsed.versRating, newParsed.weaponDPS or 0))
    end

    -- Equipped item info
    local slots = self:GetItemEquipSlots(itemLink)
    if slots then
        for _, slotID in ipairs(slots) do
            local equippedLink = GetInventoryItemLink("player", slotID)
            self:Print("--- EQUIPPED (slot " .. slotID .. ") ---")
            if equippedLink then
                self:Print("Link: " .. tostring(equippedLink))
                local eqParsed, eqRaw = self:ReadItemStats(equippedLink)
                if eqRaw then
                    self:Print("Raw GetItemStats:")
                    for k, v in pairs(eqRaw) do
                        self:Print("  " .. tostring(k) .. " = " .. tostring(v))
                    end
                end
                if eqParsed then
                    self:Print(string.format("Parsed: pri=%s crit=%s haste=%s mast=%s vers=%s wdps=%.1f",
                        eqParsed.primaryStat, eqParsed.critRating, eqParsed.hasteRating,
                        eqParsed.masteryRating, eqParsed.versRating, eqParsed.weaponDPS or 0))
                end
            else
                self:Print("(empty slot)")
            end
        end
    end

    -- Comparison result
    local result = self:CompareItem(itemLink)
    if result then
        self:Print("--- RESULT ---")
        self:Print(string.format("Deltas: pri=%s crit=%s haste=%s mast=%s vers=%s wdps=%s",
            tostring(result.statDeltas.primaryStat), tostring(result.statDeltas.critRating),
            tostring(result.statDeltas.hasteRating), tostring(result.statDeltas.masteryRating),
            tostring(result.statDeltas.versRating), tostring(result.statDeltas.weaponDPS)))
        self:Print(string.format("Score: current=%s new=%s delta=%s slot=%s",
            result.dpsCurrent, result.dpsNew, result.dpsDelta, result.slotID))
    end
end

-------------------------------------------------------------------------------
-- Tooltip hooking
-------------------------------------------------------------------------------
function GearSim:InitTooltipHook()
    if self.tooltipHooked then return end
    self.tooltipHooked = true

    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall
       and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
        pcall(function()
            TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item,
                function(tooltip, data) GearSim:HandleTooltipEvent("TDP", tooltip, data) end)
        end)
    end
    if GameTooltip then
        pcall(function()
            GameTooltip:HookScript("OnTooltipSetItem", function(tooltip)
                GearSim:HandleTooltipEvent("OnSetItem", tooltip, nil) end)
        end)
        pcall(function()
            GameTooltip:HookScript("OnTooltipCleared", function(tooltip)
                tooltip.gearSimProcessed = nil end)
        end)
        local methods = { "SetBagItem", "SetInventoryItem", "SetHyperlink" }
        for _, method in ipairs(methods) do
            if GameTooltip[method] then
                pcall(function()
                    hooksecurefunc(GameTooltip, method, function(tooltip)
                        C_Timer.After(0.01, function()
                            GearSim:HandleTooltipEvent("Hook-" .. method, tooltip, nil) end)
                    end)
                end)
            end
        end
    end
    if ItemRefTooltip then
        pcall(function()
            ItemRefTooltip:HookScript("OnTooltipSetItem", function(tooltip)
                GearSim:HandleTooltipEvent("ItemRef", tooltip, nil) end)
        end)
    end
end

function GearSim:HandleTooltipEvent(source, tooltip, data)
    if not tooltip then return end
    if tooltip.gearSimProcessed then return end

    local itemLink = nil
    if data then
        if data.hyperlink then itemLink = data.hyperlink end
        if not itemLink and data.guid and C_Item and C_Item.GetItemLinkByGUID then
            pcall(function() itemLink = C_Item.GetItemLinkByGUID(data.guid) end)
        end
        if not itemLink and data.id then
            pcall(function() local _, link = GetItemInfo(data.id); itemLink = link end)
        end
    end
    if not itemLink and tooltip.GetItem then
        local ok, name, link = pcall(tooltip.GetItem, tooltip)
        if ok then itemLink = link end
    end
    if not itemLink then return end

    local slots = self:GetItemEquipSlots(itemLink)
    if not slots then return end
    local result = self:CompareItem(itemLink)
    if not result then return end

    tooltip.gearSimProcessed = true

    local delta = result.dpsDelta
    local pctChange = (result.dpsCurrent > 0) and (delta / result.dpsCurrent * 100) or 0

    local sign, r, g, b
    if delta > 0 then sign = "+"; r, g, b = 0.0, 1.0, 0.4
    elseif delta < 0 then sign = ""; r, g, b = 1.0, 0.3, 0.3
    else sign = ""; r, g, b = 0.7, 0.7, 0.7 end

    tooltip:AddLine(" ")
    tooltip:AddLine(string.format("GearSim: %s%.1f%% %s",
        sign, pctChange, self:GetModeShortLabel()), r, g, b)

    -- Stat deltas
    local d = result.statDeltas
    local profile = self:GetActiveProfile()
    local statEntries = {}
    if d.primaryStat and d.primaryStat ~= 0 then
        table.insert(statEntries, { name = self:GetStatName(profile.primaryStat), val = d.primaryStat })
    end
    if d.critRating and d.critRating ~= 0 then table.insert(statEntries, { name = "Crit", val = d.critRating }) end
    if d.hasteRating and d.hasteRating ~= 0 then table.insert(statEntries, { name = "Haste", val = d.hasteRating }) end
    if d.masteryRating and d.masteryRating ~= 0 then table.insert(statEntries, { name = "Mastery", val = d.masteryRating }) end
    if d.versRating and d.versRating ~= 0 then table.insert(statEntries, { name = "Vers", val = d.versRating }) end
    -- Show weapon DPS delta for weapon items
    if d.weaponDPS and d.weaponDPS ~= 0 then
        table.insert(statEntries, { name = "Weapon DPS", val = d.weaponDPS })
    end

    for _, entry in ipairs(statEntries) do
        local s = entry.val > 0 and "+" or ""
        local sr, sg, sb
        if entry.val > 0 then sr, sg, sb = MUTED_GREEN_R, MUTED_GREEN_G, MUTED_GREEN_B
        else sr, sg, sb = MUTED_RED_R, MUTED_RED_G, MUTED_RED_B end
        -- Format weapon DPS with decimal
        local valStr
        if entry.name == "Weapon DPS" then
            valStr = string.format("%s%.1f", s, entry.val)
        else
            valStr = s .. math.floor(entry.val)
        end
        tooltip:AddLine("    " .. valStr .. " " .. entry.name, sr, sg, sb)
    end
    tooltip:Show()
end
