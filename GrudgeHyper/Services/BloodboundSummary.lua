-- GrudgeHyper Services/BloodboundSummary.lua
-- The numbers and the latest events of Kindred and the pact, for the overview of the Bloodbound tab. Reads only.
local _, ns = ...

local L = ns.L
local PactBoard = ns.PactBoard

--- deps: kindred, pact, pactTargets, pactRally, pactRallies, pactRecord, units, calendar
function ns.CreateBloodboundSummary(deps)
    local kindred, pact, targets, rally = deps.kindred, deps.pact, deps.pactTargets, deps.pactRally
    local summary = {}

    --- { status, reason, count, warnings }
    function summary.Kindred()
        local status, reason = kindred.Status()
        return { status = status, reason = reason, count = #kindred.List(), warnings = #kindred.Active() }
    end

    --- { role, members, online, targets, seen, kills }, or nil.
    function summary.Pact()
        local own, members = pact.Own(), pact.Members()
        if not own then return nil end
        local result = { role = own.role, members = #members, online = 0, targets = 0, seen = 0, kills = #targets.Kills() }
        local told = 0 -- counted by the members themselves
        for _, member in ipairs(members) do
            if pact.IsOnline(member.key) then result.online = result.online + 1 end
            local stats = deps.pactRecord.Of(member)
            told = told + (stats and stats.kills or 0)
        end
        result.kills = math.max(result.kills, told)
        for _, target in ipairs(targets.List()) do
            result.targets = result.targets + 1
            if target.seen and deps.calendar.Now() - target.seen.at < 3600 then result.seen = result.seen + 1 end
        end
        return result
    end

    --- The user in the pact: { used, received, others, wait, stats }. stats: see PactRecord.Of. received: the slot that the fewest members have.
    function summary.Own()
        local result = { used = 0, wait = rally.WaitLeft(), stats = pact.Own() and deps.pactRecord.Of(pact.Own()) }
        for _, slot in ipairs(targets.Slots()) do
            if slot.target then
                result.used = result.used + 1
                if not result.received or slot.received < result.received then result.received, result.others = slot.received, slot.others end
            end
        end
        return result
    end

    --- The latest events, the newest first: { kind, at, text, detail, page }. kind: "death", "rally", "kill" or "seen".
    function summary.Events(limit)
        local list = {}
        local function Add(kind, at, page, text, detail)
            list[#list + 1] = { kind = kind, at = at, page = page, text = text, detail = detail }
        end
        for _, warning in ipairs(kindred.Warnings()) do
            Add("death", warning.at, "kindred", L("%s was killed", warning.caller), L("By %s in %s", warning.enemy, ns.Theme.ZoneName(warning.zone, warning.position)))
        end
        for _, call in ipairs(deps.pactRallies.List()) do
            Add("rally", call.at, "rally", call.isOwn and L("You rallied the pact") or L("%s rallied the pact", call.caller),
                L("Against %s in %s", call.enemy, ns.Theme.ZoneName(call.zone, call.position)))
        end
        for _, kill in ipairs(targets.Kills()) do
            local isOwn = kill.by == deps.units.OwnFullName()
            Add("kill", kill.at, "targets", isOwn and L("You killed %s", kill.enemy) or L("%s killed %s", kill.by, kill.enemy), L("A target of your pact"))
        end
        for _, target in ipairs(targets.List()) do
            if target.seen then
                local seen = target.seen
                Add("seen", seen.at, "targets", seen.by == deps.units.OwnFullName() and L("You saw %s", target.enemy) or L("%s saw %s", seen.by, target.enemy),
                    L("In %s", ns.Theme.ZoneName(seen.zone, seen.position)))
            end
        end
        table.sort(list, function(a, b)
            if a.at ~= b.at then return a.at > b.at end
            return a.text < b.text
        end)
        for i = #list, limit + 1, -1 do list[i] = nil end
        return list
    end

    --- Whether anything of the example is shown.
    function summary.IsDemo() return pact.IsDemo() or kindred.Status() == "demo" end

    --- Starts or ends the examples of Kindred and the pact together.
    function summary.ToggleDemo()
        local isOn = not summary.IsDemo()
        if (kindred.Status() == "demo") ~= isOn then kindred.ToggleDemo() end
        if pact.IsDemo() ~= isOn then pact.ToggleDemo() end
        return isOn
    end

    summary.SLOTS = PactBoard.SLOTS

    return summary
end
