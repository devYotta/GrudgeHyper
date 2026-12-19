-- GrudgeHyper Services/MaintenanceService.lua
-- Bulk data actions: clear logs, fresh start, purge, and importing CamelGrudge data.
-- Confirmation belongs to the caller (dialog or "... confirm" slash command).
local _, ns = ...

--- deps: database, servers, players, journal, sessions, rulesets, environment, vengeance, bus, log
function ns.CreateMaintenanceService(deps)
    local database, servers, players, journal = deps.database, deps.servers, deps.players, deps.journal
    local sessions, rulesets, environment = deps.sessions, deps.rulesets, deps.environment
    local vengeance, bus, log = deps.vengeance, deps.bus, deps.log
    local maintenance = {}

    -- Everything that must happen after the root table was opened or swapped.
    local function Reinitialize()
        rulesets.Initialize()
        environment.RefreshZone()
        rulesets.RegisterCharacter()
        vengeance.Prepare()
    end

    --- First open at ADDON_LOADED.
    function maintenance.Open()
        local imported = database.Open()
        Reinitialize()
        if imported then
            log.Print("Imported your CamelGrudge data. The original is untouched; disable CamelGrudge so kills are not tracked twice.")
        end
    end

    --- Logs and sessions of the active ruleset. Tallies, grudges and Vengeance progress are kept.
    function maintenance.ClearLogs()
        players.ClearEncounters()
        journal.ClearAll()
        sessions.Clear()
        bus.Publish(ns.Events.LOGS_CLEARED)
        log.Print("Personal history, PvP kill log, death recaps, and addon combat sessions cleared for "
            .. servers.ActiveKey() .. " (lifetime tallies preserved).")
    end

    function maintenance.PurgeAll()
        database.Reset()
        Reinitialize()
        bus.Publish(ns.Events.DATA_RESET)
        log.Print("Purged all GrudgeHyper cached data, addon combat sessions, logs, characters, Vengeance Hall progression, and settings. Fresh character state recollected.")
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
        log.Printf("Fresh start complete on %s: addon combat sessions, character/log/cache data reset and recollected, preserving %d Grudge List entry(ies) and your Vengeance Hall progression.",
            servers.ActiveKey(), ns.Util.Count(players.Grudges()))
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
        log.Print("Replaced GrudgeHyper data with a copy of your CamelGrudge data. Disable CamelGrudge so kills are not tracked twice.")
        return true
    end

    return maintenance
end
