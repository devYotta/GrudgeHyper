-- GrudgeHyper Data/JournalRepository.lua
-- Capped, chronological logs of the active ruleset: kills and deaths.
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

    function journal.AddKill(record)
        PushCapped(journal.Kills(), record, settings.Number("maxKillHistory"))
    end

    function journal.AddDeath(record)
        PushCapped(journal.Deaths(), record, settings.Number("maxDeathHistory"))
    end

    --- Clears logs only, the fights saved by earlier versions included. Tallies, lifetime stats, grudges and Vengeance progress stay.
    function journal.ClearAll()
        local server = servers.Active()
        if server then
            server.kills, server.deaths, server.combatSessions = {}, {}, {}
        end
    end

    return journal
end
