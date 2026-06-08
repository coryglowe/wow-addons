local addonName, ns = ...

---------------------------------------------------------------------------
-- Slash command handler
---------------------------------------------------------------------------
local function HandleSlashCommand(msg)
    local args = {}
    for word in msg:gmatch("%S+") do
        table.insert(args, word)
    end

    local cmd = args[1] and args[1]:lower() or "help"

    if cmd == "settings" then
        if ns.OpenSettings then
            ns:OpenSettings()
        end

    elseif cmd == "lock" then
        ns.settings.locked = not ns.settings.locked
        ns:SaveData()
        ns:Print("Frames " .. (ns.settings.locked and "locked." or "unlocked."))

    elseif cmd == "scale" then
        local scale = tonumber(args[2])
        if not scale or scale < 0.5 or scale > 3 then
            ns:Print("Usage: /pt scale <0.5-3.0>")
            return
        end
        ns.settings.frameScale = scale
        ns:SaveData()
        ns:Print("Frame scale set to " .. scale .. ".")
        if ns.UpdateFrameScale then
            ns:UpdateFrameScale()
        end

    elseif cmd == "debug" then
        ns.BuffTracker.debug = not ns.BuffTracker.debug
        ns:Print("Debug mode " .. (ns.BuffTracker.debug and "ON" or "OFF"))

    elseif cmd == "scan" then
        local activeBuffs = ns.BuffTracker:GetActiveBuffs()
        if #activeBuffs == 0 then
            ns:Print("No active Prescience buffs detected.")
        else
            ns:Print("Active Prescience buffs:")
            for i, buff in ipairs(activeBuffs) do
                ns:Print("  " .. i .. ": " .. buff.name ..
                    " (" .. buff.class .. ") — " ..
                    format("%.1f", buff.remaining) .. "s remaining")
            end
        end

    elseif cmd == "reset" then
        wipe(ns.BuffTracker.buffs)
        ns.BuffTracker:RefreshDisplay()
        ns:Print("Buff tracking data cleared.")

    elseif cmd == "help" then
        ns:Print("Commands:")
        ns:Print("  /pt settings — open settings panel")
        ns:Print("  /pt lock — toggle frame lock")
        ns:Print("  /pt scale <0.5-3.0> — frame scale")
        ns:Print("  /pt scan — show active Prescience buffs")
        ns:Print("  /pt reset — clear buff tracking data")
        ns:Print("  /pt debug — toggle debug output")

    else
        ns:Print("Unknown command. Type /pt help for usage.")
    end
end

SLASH_PRESCIENCETIMER1 = "/pt"
SLASH_PRESCIENCETIMER2 = "/presciencetimer"
SlashCmdList["PRESCIENCETIMER"] = HandleSlashCommand
