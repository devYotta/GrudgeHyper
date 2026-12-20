-- GrudgeHyper Data/VengeanceRepository.lua
-- Vengeance state of the active ruleset: lazy creation, one repair per session, the bounded event
-- ledger, processed-event keys, and pruning of rivals / debts.
local _, ns = ...

local LIMITS = ns.VengeanceRules.LIMITS
local PushCapped = ns.Util.PushCapped

--- deps: servers, clock, log
function ns.CreateVengeanceRepository(deps)
    local servers, clock, log = deps.servers, deps.clock, deps.log
    -- Weak: replaced state tables (reset, restore) are repaired and indexed afresh.
    local repaired = setmetatable({}, { __mode = "k" })
    local keySets = setmetatable({}, { __mode = "k" })
    local vengeance = {}

    --- State table, or nil while the database is closed.
    function vengeance.State()
        local server = servers.Active()
        if not server then
            return nil
        end
        if type(server.vengeance) ~= "table" then
            server.vengeance = ns.VengeanceState.New()
        end
        local state = server.vengeance
        if not repaired[state] then
            repaired[state] = true
            local ok, err = pcall(ns.VengeanceState.Repair, state)
            if not ok then
                log.ReportError("Vengeance repair", err)
            end
        end
        return state
    end

    function vengeance.Reset()
        local server = servers.Active()
        if server then server.vengeance = ns.VengeanceState.New() end
    end

    function vengeance.NextId(state, prefix)
        state.seq = state.seq + 1
        return prefix .. state.seq
    end

    --- Claims a processed-event key. False when this event was already handled.
    function vengeance.ClaimKey(state, key)
        local set = keySets[state]
        if not set then
            set = {}
            for _, existing in ipairs(state.keys) do set[existing] = true end
            keySets[state] = set
        end
        if set[key] then
            return false
        end
        set[key] = true
        state.keys[#state.keys + 1] = key
        while #state.keys > LIMITS.KEYS do
            set[table.remove(state.keys, 1)] = nil
        end
        return true
    end

    --- Appends a ledger event; id, time and character are filled in when missing.
    function vengeance.AddLedger(state, event)
        event.id = event.id or vengeance.NextId(state, "ev")
        event.t = tonumber(event.t) or clock.Now()
        event.char = event.char or servers.OwnCharacterName()
        return PushCapped(state.ledger, event, LIMITS.LEDGER)
    end

    --- Puts an event that was added late in its place. Events with the same time keep their order.
    function vengeance.SortLedger(state)
        local ledger = state.ledger
        for i = 2, #ledger do
            local event, position = ledger[i], i - 1
            while position >= 1 and ledger[position].t > event.t do
                ledger[position + 1] = ledger[position]
                position = position - 1
            end
            ledger[position + 1] = event
        end
    end

    function vengeance.ActiveDebts(state, rival)
        local active = {}
        for _, id in ipairs(rival.debtIds) do
            local debt = state.debts[id]
            if debt and debt.status == "WANTED" then
                active[#active + 1] = debt
            end
        end
        return active
    end

    function vengeance.CountActiveDebts(state)
        local count = 0
        for _, debt in pairs(state.debts) do
            if debt.status == "WANTED" then count = count + 1 end
        end
        return count
    end

    -- Drops the stalest rivals beyond the limit; rivals with an active debt are never dropped.
    local function PruneRivals(state)
        local list = {}
        for _, rival in pairs(state.rivals) do list[#list + 1] = rival end
        local excess = #list - LIMITS.RIVALS
        if excess <= 0 then
            return
        end
        table.sort(list, function(a, b) return (a.lastAt or 0) < (b.lastAt or 0) end)
        for _, rival in ipairs(list) do
            if excess <= 0 then break end
            if #vengeance.ActiveDebts(state, rival) == 0 then
                for _, id in ipairs(rival.debtIds) do state.debts[id] = nil end
                state.rivals[rival.key] = nil
                excess = excess - 1
            end
        end
    end

    function vengeance.AddRival(state, rival)
        state.rivals[rival.key] = rival
        PruneRivals(state)
        return rival
    end

    -- Only settled or pardoned debts are ever pruned, oldest first.
    local function PruneDebts(state)
        local closed, total = {}, 0
        for _, debt in pairs(state.debts) do
            total = total + 1
            if debt.status ~= "WANTED" then closed[#closed + 1] = debt end
        end
        if total <= LIMITS.DEBTS then
            return
        end
        table.sort(closed, function(a, b) return (a.createdAt or 0) < (b.createdAt or 0) end)
        for i = 1, math.min(#closed, total - LIMITS.DEBTS) do
            local debt = closed[i]
            state.debts[debt.id] = nil
            local rival = state.rivals[debt.rivalKey]
            for index, id in ipairs(rival and rival.debtIds or {}) do
                if id == debt.id then table.remove(rival.debtIds, index) break end
            end
        end
    end

    function vengeance.AddDebt(state, rival, debt)
        state.debts[debt.id] = debt
        rival.debtIds[#rival.debtIds + 1] = debt.id
        PruneDebts(state)
        return debt
    end

    return vengeance
end
