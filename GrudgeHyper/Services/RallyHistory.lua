-- GrudgeHyper Services/RallyHistory.lua
-- Every rally this player was told about in the last 30 days, one history for the guild and one for the pact. Rallies
-- from while the player was offline are missing, because nobody sends old ones.
local _, ns = ...

local AssistCall = ns.AssistCall
local MAX_RALLIES = 300

--- deps: units, identity, calendar, bus
--- store(): saved table with the history in its field rallies, or nil. event: what is published when a rally changes.
function ns.CreateRallyHistory(deps, store, event)
    local calendar = deps.calendar
    local history = {}

    function history.IsOver(entry) return entry.result ~= nil or calendar.Now() >= entry.at + AssistCall.CALL_SECONDS end

    --- The newest first: { id, at, caller, enemy, class, level, zone, helpers, result, killer, isOwn, isAnswered }.
    --- result: "killed", "canceled", "expired", or nil while it runs.
    function history.List()
        local saved, list = store(), {}
        for id, entry in pairs(saved and saved.rallies or {}) do
            if calendar.Now() - entry.at >= AssistCall.HISTORY_SECONDS then
                saved.rallies[id] = nil
            else
                if not entry.result and history.IsOver(entry) then entry.result = "expired" end
                list[#list + 1] = entry
            end
        end
        table.sort(list, function(a, b)
            if a.at ~= b.at then return a.at > b.at end
            return a.id < b.id
        end)
        for i = #list, MAX_RALLIES + 1, -1 do saved.rallies[table.remove(list).id] = nil end
        return list
    end

    -- Runs before the pages are drawn. call is nil when only the user's chance to rally changed.
    deps.bus.Subscribe(event, function(call)
        local saved = store()
        if not saved or not call then return end
        local ownKey = deps.identity.Canonical(deps.units.OwnFullName())
        local entry = saved.rallies[call.id]
        if not entry then
            entry = {
                id = call.id, at = call.at, caller = call.caller, enemy = call.enemy, class = call.class, level = call.level, zone = call.zone,
                isOwn = call.callerKey == ownKey,
            }
            saved.rallies[call.id] = entry
        end
        entry.helpers = {}
        for key, helper in pairs(call.helpers) do
            table.insert(entry.helpers, helper.name)
            if key == ownKey then entry.isAnswered = true end
        end
        table.sort(entry.helpers)
        entry.result, entry.killer = call.result, call.killer
    end, 20)

    return history
end

--- deps: also guildRepo
function ns.CreateGuildRallies(deps)
    return ns.CreateRallyHistory(deps, deps.guildRepo.Store, ns.Events.ASSIST_CHANGED)
end

--- deps: also pactRepo
function ns.CreatePactRallies(deps)
    return ns.CreateRallyHistory(deps, deps.pactRepo.Pact, ns.Events.PACT_RALLY_CHANGED)
end
