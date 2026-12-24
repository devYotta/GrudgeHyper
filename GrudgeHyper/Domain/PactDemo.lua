-- GrudgeHyper Domain/PactDemo.lua
-- An example pact, so the Bloodbound tab can be tried without other players. All names are made up.
local _, ns = ...

local PactDemo = {
    NAME = "The Last Lantern",
    CLASSES = { "WARRIOR", "MAGE", "ROGUE", "DRUID", "HUNTER", "PRIEST", "WARLOCK" }, -- for invited players
    CO_FOUNDERS = { { name = "Mira Dawnfield", class = "PRIEST" }, { name = "Torvald Ironhand", class = "WARRIOR" } },
}
ns.PactDemo = PactDemo

local DAY = 86400
-- name, class, role, days in the pact, seconds since they were heard (0: online), Vengeance Points, slain targets, rallies
-- they were told about, rallies they answered
local MEMBERS = {
    { "Mira Dawnfield", "PRIEST", "C", 40, 0, 2140, 4, 12, 9 }, { "Torvald Ironhand", "WARRIOR", "C", 40, 0, 3480, 6, 14, 13 },
    { "Selene Ashwood", "DRUID", "M", 31, 0, 910, 2, 11, 5 }, { "Corin Blackwell", "ROGUE", "M", 22, 7200, 1515, 3, 8, 6 },
    { "Edda Stonebrook", "PALADIN", "M", 9, 0, nil, 1, 4, 2 }, { "Doran Flintlock", "HUNTER", "M", 2, 3 * DAY },
}
-- member ("me" is the user), slot, seconds ago, enemy, class, level, reason
local TARGETS = {
    { "me", 1, 5 * 3600, "Vexa Gravewhisper", "WARLOCK", 60, "Camps the same place" },
    { "me", 2, 1200, "Grish Bonecleaver", "WARRIOR", 60, "" },
    { 1, 1, 9 * 3600, "Skarn Bloodeye", "HUNTER", 60, "Killed me many times" },
    { 2, 1, 2 * DAY, "Morga Ashtusk", "SHAMAN", 58, "" },
    { 3, 2, 4 * 3600, "Zul Nightfang", "ROGUE", 60, "Kills low levels" },
}

-- caller ("me" is the user), seconds ago, enemy, class, level, zone, helpers, result, killer
local RALLIES = {
    { 1, 3 * 3600, "Skarn Bloodeye", "HUNTER", 60, "Duskwood", { "me", 2 }, "killed", 2 },
    { "me", 15 * 3600, "Uzgar Splitskull", "SHAMAN", 57, "Ashenvale", { 1, 5 }, "killed", 5 },
    { 3, 26 * 3600, "Zul Nightfang", "ROGUE", 60, "Hillsbrad Foothills", {}, "expired" },
    { 2, 3 * DAY, "Morga Ashtusk", "SHAMAN", 58, "Stranglethorn Vale", { "me", 1, 4 }, "expired" },
}

--- repo: PactRepository. The user is the founder.
function PactDemo.Create(repo, ownName, ownClass, now)
    local pact, own = repo.New("1-1"), repo.OwnKey()
    pact.name, pact.namedAt = PactDemo.NAME, now - 40 * DAY
    pact.records[own] = { key = own, name = ownName, class = ownClass, role = "F", joinedAt = now - 40 * DAY - 1, at = now - 40 * DAY }
    local keys = { me = own }
    for i, line in ipairs(MEMBERS) do
        local key = repo.Canonical(line[1])
        keys[i] = key
        pact.records[key] = { key = key, name = line[1], class = line[2], role = line[3], joinedAt = now - line[4] * DAY, at = now - line[4] * DAY }
        pact.lastSeen[key] = now - line[5]
        if line[7] then pact.stats[key] = { points = line[6], kills = line[7], told = line[8], helped = line[9] } end
    end
    pact.rallies = ns.AssistCall.ExampleHistory(RALLIES, function(who) return who == "me" and ownName or MEMBERS[who][1] end, now)
    pact.ownKills = { now - 6 * DAY, now - 11 * DAY }
    for _, line in ipairs(TARGETS) do
        local key, at = keys[line[1]], now - line[3]
        pact.targets[key] = pact.targets[key] or {}
        pact.targets[key][line[2]] = { version = at, since = at, enemy = line[4], class = line[5], level = line[6], reason = line[7] }
    end
    pact.got = { { [keys[1]] = now, [keys[2]] = now, [keys[3]] = now, [keys[4]] = now, [keys[5]] = now, [keys[6]] = now },
        { [keys[1]] = now, [keys[2]] = now, [keys[3]] = now, [keys[5]] = now } }
    pact.seen[repo.Canonical("Skarn Bloodeye")] = { at = now - 2700, by = "Selene Ashwood", zone = "Ashenvale" }
    pact.kills[repo.Canonical("Uzgar Splitskull")] = { enemy = "Uzgar Splitskull", class = "SHAMAN", level = 57, at = now - 15 * 3600, by = "Edda Stonebrook",
        ownerKey = own, reason = "Attacks with a group" }
    return pact
end

--- Whether a made-up member counts as online.
function PactDemo.IsOnline(pact, key, now) return pact.lastSeen[key] == nil or now - pact.lastSeen[key] < 1800 and pact.records[key] ~= nil end
