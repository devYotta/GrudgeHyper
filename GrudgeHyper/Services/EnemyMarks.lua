-- GrudgeHyper Services/EnemyMarks.lua
-- What an enemy the game shows is to the user, from local records. Used by the target badge, the nameplate icons and the
-- nearby alert. Kinds and texts: Domain/TargetMarks.lua.
local _, ns = ...

--- deps: players, rivals, wanted, pactTargets, identity, units
function ns.CreateEnemyMarks(deps)
    local players, identity, units = deps.players, deps.identity, deps.units
    local marks = {}

    function marks.OneLine(text)
        return (tostring(text or ""):gsub("[%c]", " "):gsub("|", "||"))
    end

    --- { mark, key, name, canonical, grudge, rival, hunted, pactTarget }, or nil for a player who is nothing special.
    --- skipGrudges, skipRivals: leave these records out.
    function marks.Of(unit, skipGrudges, skipRivals)
        if not units.IsPlayer(unit) then return nil end
        local key, name, realm = units.PlayerKey(unit)
        if not key then return nil end
        local grudge = not skipGrudges and players.FindGrudge(key, name, realm) or nil
        local rival = not skipRivals and deps.rivals.Find(key, name, realm) or nil
        local hunted, pactTarget
        if not (skipGrudges and skipRivals) then
            hunted, pactTarget = deps.wanted.FindOpen(key, name, realm), deps.pactTargets.FindOpen(key, name, realm)
        end
        if not grudge and not rival and not hunted and not pactTarget then return nil end
        local tally = players.Tally(key)
        local mark = ns.TargetMarks.Describe({
            guildBy = hunted and hunted.by, pactBy = pactTarget and pactTarget.by,
            pactReason = pactTarget and marks.OneLine(ns.L(pactTarget.reason)), isGrudge = grudge ~= nil,
            note = grudge and marks.OneLine(grudge.note), kills = tally.kills, deaths = tally.deaths,
            title = rival and rival.titleId, debts = rival and rival.activeCount, bounty = rival and rival.activeValue,
            settled = rival and rival.settled, pardoned = rival and rival.pardoned,
        })
        return mark and {
            mark = mark, key = key, name = identity.Display(key, name, realm), canonical = identity.Canonical(key, name, realm),
            grudge = grudge, rival = rival, hunted = hunted, pactTarget = pactTarget,
        } or nil
    end

    return marks
end
