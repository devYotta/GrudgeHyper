-- GrudgeHyper Services/MaintenanceService.lua
-- Bulk data actions: clear logs, fresh start, purge, and importing CamelGrudge data.
-- Confirmation belongs to the caller (dialog or "... confirm" slash command).
local _, ns = ...

local L = ns.L

--- deps: database, servers, players, journal, rulesets, environment, vengeance, bus, log
function ns.CreateMaintenanceService(deps)
    local database, servers, players, journal = deps.database, deps.servers, deps.players, deps.journal
    local rulesets, environment = deps.rulesets, deps.environment
    local vengeance, bus, log = deps.vengeance, deps.bus, deps.log
    local maintenance = {}

    local function Prepare()
        rulesets.Initialize()
        environment.RefreshZone()
        vengeance.Prepare()
    end

    -- Everything that must happen after the root table was swapped.
    local function Reinitialize()
        Prepare()
        rulesets.RegisterCharacter()
    end

    --- First open at ADDON_LOADED. The character is registered at login, when the ruleset is certain.
    function maintenance.Open()
        local imported = database.Open()
        Prepare()
        if imported then
            log.Print(L("Imported your CamelGrudge data. The original is untouched. You can disable CamelGrudge now, so the two don't track the same kills."))
        end
    end

    --- Logs of the active ruleset. Tallies, grudges and Vengeance progress are kept.
    function maintenance.ClearLogs()
        players.ClearEncounters()
        journal.ClearAll()
        bus.Publish(ns.Events.LOGS_CLEARED)
        log.Print(L("Cleared your PvP history, kill log and death recaps on %s. Lifetime totals are still there.",
            servers.ActiveKey()))
    end

    function maintenance.PurgeAll()
        database.Reset()
        Reinitialize()
        bus.Publish(ns.Events.DATA_RESET)
        log.Print(L("Everything is gone. GrudgeHyper starts from scratch."))
    end

    --- Everything except Grudge Lists and Vengeance progression, on every ruleset.
    function maintenance.FreshStart()
        local grudges, progression = servers.Snapshot("grudgeList"), servers.Snapshot("vengeance")
        database.Reset()
        rulesets.Initialize()
        servers.Restore("grudgeList", grudges)
        servers.Restore("vengeance", progression)
        Reinitialize()
        bus.Publish(ns.Events.DATA_RESET)
        log.Print(L("Fresh start done. Your Vengeance Hall and Grudge List were kept (%s on %s).",
            ns.Util.CountOf(ns.Util.Count(players.Grudges()), "grudge"), servers.ActiveKey()))
    end

    function maintenance.CanImport()
        return database.HasLegacyData()
    end

    --- Replaces the current data with a copy of CamelGrudge's.
    function maintenance.ImportLegacy()
        if not database.HasLegacyData() then
            return false
        end
        database.ImportLegacy()
        Reinitialize()
        bus.Publish(ns.Events.DATA_RESET)
        log.Print(L("Replaced everything with a copy of your CamelGrudge data. You can disable CamelGrudge now, so the two don't track the same kills."))
        return true
    end

    return maintenance
end
