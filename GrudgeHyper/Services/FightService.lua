-- GrudgeHyper Services/FightService.lua
-- Counts how many different players damaged the user in a fight that contained a revenge kill. The numbers
-- come from Blizzard's damage meter, whose data only becomes readable some seconds after combat.
local _, ns = ...

local CHECK_SECONDS, MAX_CHECKS = 2, 15
local CHECKS_WITHOUT_REVENGE = 2 -- a late kill message may still arrive shortly after combat

--- deps: meter, units, identity, vengeanceRepo, progress, clock, bus, log
function ns.CreateFightService(deps)
    local meter, units, identity = deps.meter, deps.units, deps.identity
    local repo, progress = deps.vengeanceRepo, deps.progress
    local clock, bus, log = deps.clock, deps.bus, deps.log
    local current
    local lastResult = "no fight with a revenge kill yet"
    local fights = {}

    --- Outcome of the last evaluated fight, for /ghyper debug.
    function fights.LastResult()
        return lastResult
    end

    local function AddAttacker(fight, name)
        local canonical = identity.Canonical(name)
        if identity.IsUsable(canonical) then
            fight.attackers[canonical] = true
        end
    end

    local function Evaluate(fight, meterWasRead)
        local count = ns.Util.Count(fight.attackers)
        lastResult = string.format("%d player attacker(s), damage meter %s", count, meterWasRead and "read" or "not readable")
        log.Trace("fight with a revenge kill: %s", lastResult)
        local state = repo.State()
        if state and count > 0 then
            progress.AfterRevengeFight(state, count)
            bus.Publish(ns.Events.VENGEANCE_CHANGED)
        end
    end

    local function Check(fight, attempt)
        if not fight.revenge and attempt >= CHECKS_WITHOUT_REVENGE then
            return
        end
        -- The newest meter session belongs to this fight only until the next one starts.
        if fight == current then
            fight.sessionId = meter.LatestSessionId() or fight.sessionId
        end
        local names = fight.revenge and fight.sessionId and meter.PlayerAttackers(fight.sessionId, units.GUID("player"))
        for _, name in ipairs(names or {}) do
            AddAttacker(fight, name)
        end
        if names or attempt >= MAX_CHECKS or not clock.HasTimers() then
            if fight.revenge then Evaluate(fight, type(names) == "table") end
            return
        end
        clock.After(CHECK_SECONDS, function() Check(fight, attempt + 1) end)
    end

    function fights.OnCombatStart()
        current = { attackers = {}, revenge = false }
    end

    function fights.OnCombatEnd()
        local fight = current
        if not fight then
            return
        end
        if clock.HasTimers() then
            clock.After(CHECK_SECONDS, function() Check(fight, 1) end)
        else
            Check(fight, 1)
        end
    end

    bus.Subscribe(ns.Events.REVENGE_TAKEN, function()
        if current then current.revenge = true end
    end)
    -- The death recap names attackers too, also when the damage meter is unavailable.
    bus.Subscribe(ns.Events.DEATH_RECORDED, function(death)
        for _, player in ipairs(current and death.players or {}) do
            if player.recapConfirmed then AddAttacker(current, player.displayKey) end
        end
    end)
    bus.Subscribe(ns.Events.DATA_RESET, function() current = nil end)

    return fights
end
