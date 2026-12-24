-- GrudgeHyper Domain/RecapSummary.lua
-- Adds up the damage events of a recorded death: who dealt how much, with what, and how close to the end.
local _, ns = ...

local RecapSummary = {}
ns.RecapSummary = RecapSummary

local function NewStats(name)
    return { name = name, damage = 0, hits = 0, spells = {}, lastHit = nil, killingBlow = nil }
end

local function AddEvent(stats, event, amount)
    stats.hits = stats.hits + 1
    stats.damage = stats.damage + amount
    local spellName = tostring(event.spellName or ns.L("Attack"))
    local spell
    for _, existing in ipairs(stats.spells) do
        if existing.name == spellName then spell = existing break end
    end
    if not spell then
        spell = { name = spellName, damage = 0 }
        stats.spells[#stats.spells + 1] = spell
    end
    spell.damage = spell.damage + amount
    local secondsBefore = tonumber(event.secondsBefore)
    if secondsBefore and (not stats.lastHit or secondsBefore < stats.lastHit) then
        stats.lastHit = secondsBefore
    end
    if event.killingBlow == true then
        stats.killingBlow = event
    end
end

--- The enemy player who landed the killing blow and its event, or nil while the killer is not known for sure.
function RecapSummary.Killer(death, identity)
    local blow
    for _, event in ipairs(type(death.recapEvents) == "table" and death.recapEvents or {}) do
        if type(event) == "table" and event.killingBlow == true and event.sourceName then blow = event end
    end
    local canonical = blow and identity.Canonical(blow.sourceName)
    for _, player in ipairs(canonical and type(death.players) == "table" and death.players or {}) do
        if type(player) == "table" and player.recapConfirmed == true
            and identity.LooselySame(canonical, identity.Canonical(player.displayKey or player.key, player.name, player.realm)) then
            return player, blow
        end
    end
end

local function ByDamage(a, b)
    if a.damage ~= b.damage then return a.damage > b.damage end
    return a.name < b.name
end

--- Returns { total, killingBlow, players, others }:
---   players: canonical key -> stats, one entry for every recap-confirmed player
---   others:  stats of all remaining sources (NPCs, pets, unknown players), highest damage first
--- stats: { name, damage, hits, lastHit (seconds before death), killingBlow (event), spells }
function RecapSummary.Build(death, identity)
    local summary = { total = 0, killingBlow = nil, players = {}, others = {} }
    local byShortName, othersByName = {}, {}
    for _, player in ipairs(type(death.players) == "table" and death.players or {}) do
        if type(player) == "table" and player.recapConfirmed == true then
            local canonical = identity.Canonical(player.displayKey or player.key, player.name, player.realm)
            if identity.IsUsable(canonical) and not summary.players[canonical] then
                local stats = NewStats(canonical)
                summary.players[canonical] = stats
                local short = string.lower(identity.Clean(player.name))
                if short ~= "" and not byShortName[short] then byShortName[short] = stats end
            end
        end
    end
    for _, event in ipairs(type(death.recapEvents) == "table" and death.recapEvents or {}) do
        if type(event) == "table" then
            local amount = math.max(0, tonumber(event.amount) or 0)
            local canonical = identity.Canonical(event.sourceName)
            local stats = summary.players[canonical] or byShortName[canonical] or othersByName[canonical]
            if not stats then
                stats = NewStats(tostring(event.sourceName or ns.L("Unknown")))
                othersByName[canonical] = stats
                summary.others[#summary.others + 1] = stats
            end
            AddEvent(stats, event, amount)
            summary.total = summary.total + amount
            if event.killingBlow == true then summary.killingBlow = event end
        end
    end
    table.sort(summary.others, ByDamage)
    for _, group in ipairs({ summary.players, summary.others }) do
        for _, stats in pairs(group) do table.sort(stats.spells, ByDamage) end
    end
    return summary
end
