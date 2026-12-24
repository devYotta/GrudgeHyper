-- GrudgeHyper Domain/KillSummary.lua
-- Everybody who had a part in a recorded kill, and the damage behind it. Pure: a stored kill in, plain tables out. Kills
-- saved by earlier versions have no details of the fight, so every part of them is optional.
local _, ns = ...

local KillSummary = {}
ns.KillSummary = KillSummary

-- What a person did, in the order of the list.
KillSummary.ROLES = { "VICTIM", "HELPED", "FOUGHT", "NEARBY" }

-- Readable people of a stored list, each with a readable list of spells.
local function People(raw)
    local list = {}
    for _, person in ipairs(type(raw) == "table" and raw or {}) do
        if type(person) == "table" and type(person.name) == "string" then
            local spells = {}
            for _, spell in ipairs(type(person.spells) == "table" and person.spells or {}) do
                if type(spell) == "table" then
                    spells[#spells + 1] = {
                        name = tostring(spell.name or ns.L("Attack")), damage = tonumber(spell.damage) or 0, overkill = tonumber(spell.overkill),
                    }
                end
            end
            list[#list + 1] = {
                name = person.name, class = person.class, isYou = person.isYou == true, isPlayer = person.isPlayer == true,
                damage = tonumber(person.damage) or 0, spells = spells,
            }
        end
    end
    return list
end

--- Returns { hasFight, seconds, total, blow, you, helpers, people, others, log }:
---   blow:    { person, spell, overkill }, or nil. Damage beyond the last bit of health marks the killing blow.
---   people:  { role, player (name, class, level, ...), dealt, taken } - dealt: damage to the victim, taken: to the user
---   others:  creatures and pets that damaged the victim
---   log:     { person, spell, damage, overkill, isTaken }, first the damage to the victim, then that to the user
function KillSummary.Build(kill, identity)
    local fight = type(kill.fight) == "table" and kill.fight or nil
    local summary = {
        hasFight = fight ~= nil, seconds = fight and tonumber(fight.seconds), total = 0, helpers = 0, people = {}, others = {}, log = {},
    }
    local victimName, seen = identity.Canonical(kill.victim), {}
    -- Somebody of whom only the full name is known, and what else is known about them.
    local function Named(fullName, player)
        player.displayKey, player.name, player.realm = identity.Split(fullName)
        return player
    end
    local victim = { role = "VICTIM", player = Named(kill.victim, {
        class = kill.class, level = kill.level, guild = kill.guild, zone = kill.zone, lastSeen = kill.timestamp,
    }) }
    summary.people[1] = victim
    local dealt, taken = People(fight and fight.dealt), People(fight and fight.taken)

    for _, person in ipairs(dealt) do
        summary.total = summary.total + person.damage
        if person.isYou then
            summary.you = person
        elseif person.isPlayer then
            summary.helpers = summary.helpers + 1
            seen[identity.Canonical(person.name)] = true
            summary.people[#summary.people + 1] = { role = "HELPED", player = Named(person.name, { class = person.class }), dealt = person }
        else
            summary.others[#summary.others + 1] = person
        end
        for _, spell in ipairs(person.spells) do
            if spell.overkill and spell.overkill > (summary.blow and summary.blow.overkill or 0) then
                summary.blow = { person = person, spell = spell.name, overkill = spell.overkill }
            end
            summary.log[#summary.log + 1] = { person = person, spell = spell.name, damage = spell.damage, overkill = spell.overkill }
        end
    end
    table.sort(summary.log, function(a, b)
        if a.damage ~= b.damage then return a.damage > b.damage end
        return a.person.name .. a.spell < b.person.name .. b.spell
    end)

    -- Players seen around the kill; whoever also damaged the user fought them.
    local around = {}
    for _, player in ipairs(type(kill.players) == "table" and kill.players or {}) do
        if type(player) == "table" then
            around[#around + 1] = { canonical = identity.Canonical(player.displayKey or player.key, player.name, player.realm), player = player }
        end
    end
    local function Around(canonical)
        for _, item in ipairs(around) do
            if not item.isTaken and identity.LooselySame(item.canonical, canonical) then
                item.isTaken = true
                return item.player
            end
        end
    end
    for _, person in ipairs(taken) do
        local canonical = identity.Canonical(person.name)
        if person.isPlayer and not person.isYou and not seen[canonical] then
            if identity.LooselySame(canonical, victimName) then
                victim.taken = person
            else
                summary.people[#summary.people + 1] = {
                    role = "FOUGHT", taken = person,
                    player = Around(canonical) or Named(person.name, { class = person.class, zone = kill.zone }),
                }
            end
            for _, spell in ipairs(person.spells) do
                summary.log[#summary.log + 1] = { person = person, spell = spell.name, damage = spell.damage, isTaken = true }
            end
        end
    end
    for _, item in ipairs(around) do
        if not item.isTaken then summary.people[#summary.people + 1] = { role = "NEARBY", player = item.player } end
    end
    return summary
end
