-- A player who has used the addon for weeks, for the tests: a guild, a pact, met guilds and kills. All names are made up.
-- isMaster: the user leads the guild.
local DAY = 86400

-- A history of rallies. lines: { caller, seconds ago, enemy, class, level, zone, helpers, result, killer }. Name(who) returns
-- a name; "me" is the user.
local function History(lines, Name, now)
    local history = {}
    for i, line in ipairs(lines) do
        local entry = {
            id = "sample:" .. i, at = now - line[2], caller = Name(line[1]), enemy = line[3], class = line[4], level = line[5], zone = line[6],
            helpers = {}, result = line[8], killer = line[9] and Name(line[9]) or nil, isOwn = line[1] == "me",
        }
        for j, helper in ipairs(line[7]) do
            entry.helpers[j] = Name(helper)
            if helper == "me" then entry.isAnswered = true end
        end
        history[entry.id] = entry
    end
    return history
end

-- Guild ---------------------------------------------------------------------------------------------

local GUILDMATES = { "Mira Dawnfield", "Torvald Ironhand", "Selene Ashwood", "Corin Blackwell" }
-- seconds ago, member ("me" is the user), kind, fields. A list among the fields is the group of the killer.
local RECENT = {
    { 3000, 1, "NOMINATE", { "Grish Bonecleaver", "WARRIOR", 60 } },
    { 2900, 2, "NOMINATE", { "Zul Nightfang", "ROGUE", 58 } },
    { 2400, 2, "KILL", { "Grish Bonecleaver", 60, 60, "Stranglethorn Vale", "", { 3 } } },
    { 2390, 3, "JOINED", { "*", 59 } },
    { 2380, 1, "WITNESS", { "*" } },
    { 2100, 1, "NOMINATE", { "Morga Ashtusk", "SHAMAN", 60 } },
    { 1800, "me", "KILL", { "Zul Nightfang", 60, 58, "Hillsbrad Foothills", "", { 1 } } },
    { 1790, 1, "JOINED", { "*", 60 } },
    { 1500, 3, "NOMINATE", { "Vexa Gravewhisper", "WARLOCK", 57 } },
    { 900, 4, "NOMINATE", { "Rakthar Stonehoof", "DRUID", 0 } },
    { 800, 2, "AID", { "Uzgar Splitskull", "Mira Dawnfield", 60, 60, "Ashenvale", "sample-call:1" } },
    { 790, 1, "WITNESS", { "*" } },
}
local LAST_MONTH = {
    { 9000, 2, "NOMINATE", { "Skarn Bloodeye", "HUNTER", 60 } },
    { 8000, 1, "KILL", { "Skarn Bloodeye", 60, 60, "Ashenvale", "", { 4 } } },
    { 7990, 4, "JOINED", { "*", 60 } },
    { 6000, 3, "NOMINATE", { "Drek Hollowbone", "PRIEST", 60 } },
    { 5000, 1, "KILL", { "Drek Hollowbone", 60, 60, "Tarren Mill" } },
}
-- Kills for guildmates who called for help last month.
local HELPED = { [1] = 3, me = 5, [4] = 4, [2] = 4, [3] = 4 }
local HELPED_AGAINST = { "Uzgar Splitskull", "Nyx Duskthorn", "Garm Steelgut", "Ashra Windtusk", "Korzul Mudfist" }
local MASTER = 3

-- name, days since met, members met, active, avenged, finished, paid, unanswered, rewards, recruiting
local GUILDS = {
    { "Silver Vanguard", 0.1, 4, 38, 17, 21, 14, 1, 15, true },
    { "Ashen Covenant", 2, 1, 12, 3, 9, 0, 0, 0, true },
    { "Northgate Wardens", 5, 3, 24, 11, 14, 4, 3, 9, false },
    { "Last Light", 41, 2, 15, 6, 8, 3, 0, 3, true },
}

-- Vengeance Points and achievements of GUILDMATES and two more
local STANDINGS = { { 2140, 11 }, { 3480, 14 }, { 960, 7 }, { 1515, 9 }, { 655, 5, "Anwen Harrowgate" }, { 310, 3, "Doran Flintlock" } }
-- hours ago, accepted, avenged
local CALLS = {
    { 0.2, true, false }, { 0.6, true, true }, { 5, true, true }, { 9, false, false }, { 20, true, true }, { 40, true, true },
    { 70, true, false }, { 100, false, false }, { 130, true, true }, { 300, true, true }, { 420, true, true }, { 560, false, false },
}

-- caller, seconds ago, enemy, class, level, zone, helpers, result, killer
local GUILD_RALLIES = {
    { 1, 800, "Uzgar Splitskull", "SHAMAN", 57, "Ashenvale", { 2, "me" }, "killed", 2 },
    { 4, 5 * 3600, "Nyx Duskthorn", "ROGUE", 60, "Hillsbrad Foothills", { "me" }, "killed", "me" },
    { "me", 20 * 3600, "Skarn Bloodeye", "HUNTER", 60, "Duskwood", { 1, 2, 3 }, "killed", 3 },
    { 3, 40 * 3600, "Garm Steelgut", "WARRIOR", 60, "Stranglethorn Vale", {}, "expired" },
    { 2, 4 * DAY, "Ashra Windtusk", "SHAMAN", 59, "Ashenvale", { 1 }, "expired" },
    { 1, 9 * DAY, "Korzul Mudfist", "WARRIOR", 58, "Arathi Highlands", {}, "canceled" },
}

local function Standings(now)
    local standings = {}
    for i, line in ipairs(STANDINGS) do
        local name = line[3] or GUILDMATES[i]
        standings[name:lower():gsub(" ", "-")] = { name = name, points = line[1], unlocked = line[2], at = now }
    end
    return standings
end
local function Calls(now)
    local calls = {}
    for i, line in ipairs(CALLS) do
        calls[i] = { at = now - line[1] * 3600, isAccepted = line[2], isOver = true, isAvenged = line[3] }
    end
    return calls
end

--- Guilds the user met, as Data/EncounteredGuilds.lua saves them.
local function Guilds(now)
    local guilds = {}
    for _, line in ipairs(GUILDS) do
        local guild = { members = {} }
        for i = 1, line[3] do
            guild.members[i] = { name = GUILDMATES[i], at = math.floor(now - line[2] * DAY) - i * 60, summary = {
                active = line[4], avenged = line[5], finished = line[6], paid = line[7], unanswered = line[8], rewards = line[9],
                isRecruiting = line[10],
            } }
        end
        guilds[line[1]] = guild
    end
    return guilds
end

--- events by ID, reports by ID. canonical(name) returns the stored form of a name. monthStart: first second of this
--- month. months: { before, last, current }. isMaster: the user is the guild master, and last month is not approved yet.
local function CreateGuild(ns, ownName, canonical, now, monthStart, months, isMaster)
    local events, number, killId = {}, 0, nil
    local function Name(member) return member == "me" and ownName or GUILDMATES[member] end
    local function AddAll(script, base)
        for _, line in ipairs(script) do
            local ago, member, kind, fields = unpack(line)
            local author = Name(member)
            if fields[1] == "*" then fields = { killId, fields[2] } end
            if type(fields[6]) == "table" then
                local group = {}
                for i, who in ipairs(fields[6]) do group[i] = canonical(Name(who)) end
                fields = { fields[1], fields[2], fields[3], fields[4], fields[5], table.concat(group, ";") }
            end
            number = number + 1
            local event = ns.GuildBoard.NewEvent(kind, author, canonical(author), base - ago, number, fields)
            events[event.id] = event
            if kind == "KILL" or kind == "AID" then killId = event.id end
        end
    end
    local helped = {}
    for member, count in pairs(HELPED) do
        for i = 1, count do
            helped[#helped + 1] = { i * 2 * DAY + #Name(member) * 60, member, "AID",
                { HELPED_AGAINST[i], "Mira Dawnfield" == Name(member) and "Torvald Ironhand" or "Mira Dawnfield", 60, 60, "Ashenvale",
                    string.format("sample-%s-%d:1", tostring(member), i) } }
        end
    end
    AddAll(helped, monthStart)
    -- Most of these kills were seen by somebody. The others are for the guild master to look at.
    local seen, count = {}, 0
    for id, event in pairs(events) do
        if event.kind == "AID" and event.number % 4 ~= 0 then seen[#seen + 1] = { event.time, 4, id, event.authorKey } end
    end
    table.sort(seen, function(a, b) return a[3] < b[3] end)
    for _, line in ipairs(seen) do
        local witness = canonical(GUILDMATES[4]) == line[4] and 2 or 4
        count = count + 1
        local event = ns.GuildBoard.NewEvent("WITNESS", GUILDMATES[witness], canonical(GUILDMATES[witness]), line[1] + 20, 5000 + count, { line[3] })
        events[event.id] = event
    end
    AddAll(LAST_MONTH, monthStart)
    AddAll(RECENT, now)

    -- Amounts are always set in the month before. No month is longer than 31 days.
    local master, approvedAt = isMaster and "me" or MASTER, math.max(monthStart, now - 3000)
    AddAll({ { 32 * DAY, master, "PLAN", { months.last, 50, 30, 10 } }, { 600, master, "PLAN", { months.current, 60, 30, 10 } } }, monthStart)
    local reports = {}
    if isMaster then
        for i, reason in ipairs({ 2, 1 }) do
            local by = GUILDMATES[i + 2]
            reports[by] = {
                by = by, month = months.last, playerKey = canonical("Torvald Ironhand"), player = "Torvald Ironhand", reason = reason,
                at = monthStart - i * 3600,
            }
        end
    else
        AddAll({ { 0, MASTER, "RESULT", { months.last, GUILDMATES[1], 50, ownName, 30, GUILDMATES[4], 10 } },
            { -1, 1, "PAID", { months.last, 1, 1 } } }, approvedAt)
    end
    return events, reports
end

-- Pact ----------------------------------------------------------------------------------------------

-- name, class, role, days in the pact, seconds since they were heard (0: online), Vengeance Points, slain targets, rallies
-- they were told about, rallies they answered
local PACT_MEMBERS = {
    { "Mira Dawnfield", "PRIEST", "C", 40, 0, 2140, 4, 12, 9 }, { "Torvald Ironhand", "WARRIOR", "C", 40, 0, 3480, 6, 14, 13 },
    { "Selene Ashwood", "DRUID", "M", 31, 0, 910, 2, 11, 5 }, { "Corin Blackwell", "ROGUE", "M", 22, 7200, 1515, 3, 8, 6 },
    { "Edda Stonebrook", "PALADIN", "M", 9, 0, nil, 1, 4, 2 }, { "Doran Flintlock", "HUNTER", "M", 2, 3 * DAY },
}
-- member ("me" is the user), slot, seconds ago, enemy, class, level, reason
local PACT_TARGETS = {
    { "me", 1, 5 * 3600, "Vexa Gravewhisper", "WARLOCK", 60, "Camps the same place" },
    { "me", 2, 1200, "Grish Bonecleaver", "WARRIOR", 60, "" },
    { 1, 1, 9 * 3600, "Skarn Bloodeye", "HUNTER", 60, "Killed me many times" },
    { 2, 1, 2 * DAY, "Morga Ashtusk", "SHAMAN", 58, "" },
    { 3, 2, 4 * 3600, "Zul Nightfang", "ROGUE", 60, "Kills low levels" },
}

-- caller ("me" is the user), seconds ago, enemy, class, level, zone, helpers, result, killer
local PACT_RALLIES = {
    { 1, 3 * 3600, "Skarn Bloodeye", "HUNTER", 60, "Duskwood", { "me", 2 }, "killed", 2 },
    { "me", 15 * 3600, "Uzgar Splitskull", "SHAMAN", 57, "Ashenvale", { 1, 5 }, "killed", 5 },
    { 3, 26 * 3600, "Zul Nightfang", "ROGUE", 60, "Hillsbrad Foothills", {}, "expired" },
    { 2, 3 * DAY, "Morga Ashtusk", "SHAMAN", 58, "Stranglethorn Vale", { "me", 1, 4 }, "expired" },
}

--- repo: PactRepository. The user is the founder.
local function CreatePact(repo, ownName, ownClass, now)
    local pact, own = repo.New("1-1"), repo.OwnKey()
    pact.name, pact.namedAt = "The Last Lantern", now - 40 * DAY
    pact.records[own] = { key = own, name = ownName, class = ownClass, role = "F", joinedAt = now - 40 * DAY - 1, at = now - 40 * DAY }
    local keys = { me = own }
    for i, line in ipairs(PACT_MEMBERS) do
        local key = repo.Canonical(line[1])
        keys[i] = key
        pact.records[key] = { key = key, name = line[1], class = line[2], role = line[3], joinedAt = now - line[4] * DAY, at = now - line[4] * DAY }
        pact.lastSeen[key] = now - line[5]
        if line[7] then pact.stats[key] = { points = line[6], kills = line[7], told = line[8], helped = line[9] } end
    end
    pact.rallies = History(PACT_RALLIES, function(who) return who == "me" and ownName or PACT_MEMBERS[who][1] end, now)
    pact.ownKills = { now - 6 * DAY, now - 11 * DAY }
    for _, line in ipairs(PACT_TARGETS) do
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

-- Kills ---------------------------------------------------------------------------------------------

local function Spells(...)
    local list = {}
    for _, spell in ipairs({ ... }) do list[#list + 1] = { name = spell[1], damage = spell[2], overkill = spell[3] } end
    return list
end

local function Person(name, class, spells)
    local person = { name = name, class = class, isPlayer = true, isYou = name == "You" or nil, damage = 0, spells = spells }
    for _, spell in ipairs(spells) do person.damage = person.damage + spell.damage end
    return person
end

--- The kills, oldest first.
local function CreateKills(now, character)
    return {
        {
            timestamp = now - 90000, victim = "Uzgar-Splitskull", class = "SHAMAN", level = 57, guild = "Bonebreakers", isPlayer = true,
            zone = "Stranglethorn Vale", characterFullName = character, source = "Honor Kill", levelGap = -3, ownLevel = 60, players = {},
        },
        {
            timestamp = now - 4200, victim = "Vexa-Gravewhisper", class = "WARLOCK", level = 60, guild = "Night Watch", isPlayer = true,
            zone = "Duskwood", characterFullName = character, source = "Party Kill", levelGap = 0, ownLevel = 60, layerId = 77, players = {},
            fight = {
                seconds = 17,
                dealt = { Person("You", nil, Spells({ "Eviscerate", 1340, 212 }, { "Sinister Strike", 1120 }, { "Ambush", 905 })) },
                taken = { Person("Vexa Gravewhisper", "WARLOCK", Spells({ "Shadow Bolt", 1480 }, { "Corruption", 420 })) },
            },
        },
        {
            timestamp = now - 240, victim = "Skarn-Bloodeye", class = "HUNTER", level = 62, guild = "Night Watch", isPlayer = true,
            zone = "Duskwood / Raven Hill", characterFullName = character, source = "Party Kill", levelGap = 2, ownLevel = 60, layerId = 77,
            players = {
                { key = "korzul-mudfist", displayKey = "Korzul-Mudfist", name = "Korzul", realm = "Mudfist", class = "WARRIOR", level = 60, guild = "Night Watch", faction = nil, lastSeen = now - 246 },
                { key = "uzgar-splitskull", displayKey = "Uzgar-Splitskull", name = "Uzgar", realm = "Splitskull", class = "SHAMAN", level = 57, lastSeen = now - 300 },
            },
            fight = {
                seconds = 41,
                dealt = {
                    Person("You", nil, Spells({ "Eviscerate", 1610, 95 }, { "Sinister Strike", 1490 }, { "Backstab", 700 })),
                    Person("Mira Dawnfield", "PRIEST", Spells({ "Mind Blast", 820 }, { "Shadow Word: Pain", 510 })),
                    { name = "Wolf", isPlayer = false, damage = 160, spells = Spells({ "Bite", 160 }) },
                },
                taken = {
                    Person("Skarn Bloodeye", "HUNTER", Spells({ "Aimed Shot", 1250 }, { "Arcane Shot", 610 })),
                    Person("Korzul Mudfist", "WARRIOR", Spells({ "Mortal Strike", 740 })),
                },
            },
        },
    }
end

local samples = {}

--- First second of the month.
function samples.MonthStart(time) return time - time % 86400 - (tonumber(os.date("!%d", time)) - 1) * 86400 end

function samples.OwnName(world)
    local player = world.units.player
    return player.realm and player.name .. " " .. player.realm or player.name
end

--- Members of the guild, the guild master first and an officer second.
function samples.Roster(ownName, isMaster)
    local roster = isMaster and { ownName, "Selene Ashwood" } or { "Selene Ashwood", "Corin Blackwell", ownName }
    for _, name in ipairs({ "Mira Dawnfield", "Torvald Ironhand", "Selene Ashwood", "Corin Blackwell", "Anwen Harrowgate", "Doran Flintlock" }) do
        local isListed = false
        for _, other in ipairs(roster) do isListed = isListed or other == name end
        if not isListed then roster[#roster + 1] = name end
    end
    for i = 1, 10 do roster[#roster + 1] = "Extra Member" .. string.char(64 + i) end
    return roster
end

--- Writes everything into the saved data of a world, for the guild and the character it has now.
function samples.Fill(world, server, isMaster)
    local ns, now, calendar = world.ns, world.now, world.calendar
    local ownName, Canonical = samples.OwnName(world), world.pactRepo.Canonical
    local months = { current = calendar.Month(now) }
    months.last = calendar.MonthBefore(months.current)
    local events, reports = CreateGuild(ns, ownName, Canonical, now, samples.MonthStart(now), months, isMaster)
    local seen = {}
    for _, name in ipairs(samples.Roster(ownName, isMaster)) do seen[Canonical(name)] = now - 3600 end
    server.guilds = { [world.units.player.guild] = {
        events = events, reports = reports, standings = Standings(now), calls = Calls(now), seen = seen, since = now - 60 * DAY,
        rallies = History(GUILD_RALLIES, function(who) return who == "me" and ownName or GUILDMATES[who] end, now),
    } }
    server.encounteredGuilds = Guilds(now)
    world.pactRepo.Save(CreatePact(world.pactRepo, ownName, "ROGUE", now))
    server.kills = CreateKills(now, ownName)
end

return samples
