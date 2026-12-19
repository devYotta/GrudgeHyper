-- GrudgeHyper Data/JournalRepository.lua
-- Capped, chronological logs of the active ruleset: kills, deaths and addon combat sessions.
local _, ns = ...

local PushCapped = ns.Util.PushCapped

--- deps: database, servers, settings
function ns.CreateJournalRepository(deps)
    local database, servers, settings = deps.database, deps.servers, deps.settings
    local journal = {}

    local function List(name)
        local server = servers.Active()
        return server and server[name] or {}
    end

    function journal.Kills() return List("kills") end
    function journal.Deaths() return List("deaths") end
    function journal.Sessions() return List("combatSessions") end

    function journal.AddKill(record)
        PushCapped(journal.Kills(), record, settings.Number("maxKillHistory"))
    end

    function journal.AddDeath(record)
        PushCapped(journal.Deaths(), record, settings.Number("maxDeathHistory"))
    end

    function journal.AddSession(record)
        PushCapped(journal.Sessions(), record, settings.Number("maxCombatSessions"))
    end

    --- "cg1", "cg2", ... (prefix kept so imported and new sessions share one sequence).
    function journal.NextSessionId()
        local db = database.Root()
        db.sessionSeq = (tonumber(db.sessionSeq) or 0) + 1
        return "cg" .. db.sessionSeq
    end

    function journal.ClearSessions()
        local server = servers.Active()
        if server then server.combatSessions = {} end
    end

    --- Clears logs only. Tallies, lifetime stats, grudges and Vengeance progress stay.
    function journal.ClearAll()
        local server = servers.Active()
        if server then
            server.kills, server.deaths, server.combatSessions = {}, {}, {}
        end
    end

    return journal
end
