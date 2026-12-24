-- GrudgeHyper Domain/GuildDemo.lua
-- Example events, so the Guild Vendetta tab can be tried without other players. All names are made up.
local _, ns = ...

local GuildDemo = {
    HELPER = "Torvald Ironhand",
    CALLER = "Mira Dawnfield",
    KILLER = { name = "Skarn Bloodeye", class = "HUNTER", level = 60 },
    OTHER_KILLER = { name = "Vexa Gravewhisper", class = "WARLOCK", level = 60 },
}
ns.GuildDemo = GuildDemo

local MEMBERS = { "Mira Dawnfield", "Torvald Ironhand", "Selene Ashwood", "Corin Blackwell" }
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
    { 800, 2, "AID", { "Uzgar Splitskull", GuildDemo.CALLER, 60, 60, "Ashenvale", "demo-call:1" } },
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
local DAY = 86400
local MASTER = 3

-- name, days since met, members met, active, avenged, finished, paid, unanswered, rewards, recruiting
local GUILDS = {
    { "Silver Vanguard", 0.1, 4, 38, 17, 21, 14, 1, 15, true },
    { "Ashen Covenant", 2, 1, 12, 3, 9, 0, 0, 0, true },
    { "Northgate Wardens", 5, 3, 24, 11, 14, 4, 3, 9, false },
    { "Last Light", 41, 2, 15, 6, 8, 3, 0, 3, true },
}

-- Vengeance Points and achievements of MEMBERS and two more
local STANDINGS = { { 2140, 11 }, { 3480, 14 }, { 960, 7 }, { 1515, 9 }, { 655, 5, "Anwen Harrowgate" }, { 310, 3, "Doran Flintlock" } }
-- hours ago, accepted, avenged
local CALLS = {
    { 0.2, true, false }, { 0.6, true, true }, { 5, true, true }, { 9, false, false }, { 20, true, true }, { 40, true, true },
    { 70, true, false }, { 100, false, false }, { 130, true, true }, { 300, true, true }, { 420, true, true }, { 560, false, false },
}

-- caller, seconds ago, enemy, class, level, zone, helpers, result, killer
local RALLIES = {
    { 1, 800, "Uzgar Splitskull", "SHAMAN", 57, "Ashenvale", { 2, "me" }, "killed", 2 },
    { 4, 5 * 3600, "Nyx Duskthorn", "ROGUE", 60, "Hillsbrad Foothills", { "me" }, "killed", "me" },
    { "me", 20 * 3600, "Skarn Bloodeye", "HUNTER", 60, "Duskwood", { 1, 2, 3 }, "killed", 3 },
    { 3, 40 * 3600, "Garm Steelgut", "WARRIOR", 60, "Stranglethorn Vale", {}, "expired" },
    { 2, 4 * DAY, "Ashra Windtusk", "SHAMAN", 59, "Ashenvale", { 1 }, "expired" },
    { 1, 9 * DAY, "Korzul Mudfist", "WARRIOR", 58, "Arathi Highlands", {}, "canceled" },
}
function GuildDemo.Rallies(ownName, now)
    return ns.AssistCall.ExampleHistory(RALLIES, function(who) return who == "me" and ownName or MEMBERS[who] end, now)
end

--- Saved data of Services/GuildOverviewService.lua.
function GuildDemo.Standings(now)
    local standings = {}
    for i, line in ipairs(STANDINGS) do
        local name = line[3] or MEMBERS[i]
        standings[name] = { name = name, points = line[1], unlocked = line[2], at = now }
    end
    return standings
end
function GuildDemo.Calls(now)
    local calls = {}
    for i, line in ipairs(CALLS) do
        calls[i] = { at = now - line[1] * 3600, isAccepted = line[2], isOver = true, isAvenged = line[3] }
    end
    return calls
end

--- Guilds the user met, in the form of Data/EncounteredGuilds.lua.
function GuildDemo.Guilds(now)
    local guilds = {}
    for _, line in ipairs(GUILDS) do
        local guild = { members = {} }
        for i = 1, line[3] do
            guild.members[i] = { name = MEMBERS[i], at = math.floor(now - line[2] * DAY) - i * 60, summary = {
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
function GuildDemo.Create(ownName, canonical, now, monthStart, months, isMaster)
    local events, number, killId = {}, 0, nil
    local function Name(member) return member == "me" and ownName or MEMBERS[member] end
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
                { HELPED_AGAINST[i], GuildDemo.CALLER == Name(member) and GuildDemo.HELPER or GuildDemo.CALLER, 60, 60, "Ashenvale",
                    string.format("demo-%s-%d:1", tostring(member), i) } }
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
        local witness = canonical(MEMBERS[4]) == line[4] and 2 or 4
        count = count + 1
        local event = ns.GuildBoard.NewEvent("WITNESS", MEMBERS[witness], canonical(MEMBERS[witness]), line[1] + 20, 5000 + count, { line[3] })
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
            local by = MEMBERS[i + 2]
            reports[by] = {
                by = by, month = months.last, playerKey = canonical(GuildDemo.HELPER), player = GuildDemo.HELPER, reason = reason,
                at = monthStart - i * 3600,
            }
        end
    else
        AddAll({ { 0, MASTER, "RESULT", { months.last, MEMBERS[1], 50, ownName, 30, MEMBERS[4], 10 } },
            { -1, 1, "PAID", { months.last, 1, 1 } } }, approvedAt)
    end
    return events, reports
end
