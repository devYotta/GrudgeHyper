-- GrudgeHyper Domain/GuildDemo.lua
-- Example events, so the Guild tab can be tried without other players. All names are made up.
local _, ns = ...

local GuildDemo = {
    HELPER = "Torvald Ironhand",
    CALLER = "Mira Dawnfield",
    KILLER = { name = "Skarn Bloodeye", class = "HUNTER", level = 60 },
}
ns.GuildDemo = GuildDemo

local MEMBERS = { "Mira Dawnfield", "Torvald Ironhand", "Selene Ashwood", "Corin Blackwell" }
-- seconds ago, member ("me" is the user), kind, fields
local RECENT = {
    { 3000, 1, "NOMINATE", { "Grish Bonecleaver", "WARRIOR", 60 } },
    { 2900, 2, "NOMINATE", { "Zul Nightfang", "ROGUE", 58 } },
    { 2400, 2, "KILL", { "Grish Bonecleaver", 60, 60, "Stranglethorn Vale" } },
    { 2390, 3, "JOINED", { "*", 59 } },
    { 2100, 1, "NOMINATE", { "Morga Ashtusk", "SHAMAN", 60 } },
    { 1800, "me", "KILL", { "Zul Nightfang", 60, 58, "Hillsbrad Foothills" } },
    { 1790, 1, "JOINED", { "*", 60 } },
    { 1500, 3, "NOMINATE", { "Vexa Gravewhisper", "WARLOCK", 57 } },
    { 900, 4, "NOMINATE", { "Rakthar Stonehoof", "DRUID", 0 } },
}
local LAST_MONTH = {
    { 9000, 2, "NOMINATE", { "Skarn Bloodeye", "HUNTER", 60 } },
    { 8000, 1, "KILL", { "Skarn Bloodeye", 60, 60, "Ashenvale" } },
    { 7990, 4, "JOINED", { "*", 60 } },
    { 6000, 3, "NOMINATE", { "Drek Hollowbone", "PRIEST", 60 } },
    { 5000, 1, "KILL", { "Drek Hollowbone", 60, 60, "Tarren Mill" } },
}
-- Kills for guildmates who called for help last month.
local HELPED = { [1] = 3, me = 5, [4] = 4, [2] = 4, [3] = 4 }
local HELPED_AGAINST = { "Uzgar Splitskull", "Nyx Duskthorn", "Garm Steelgut", "Ashra Windtusk", "Korzul Mudfist" }
local DAY = 86400
local MASTER = 3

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
            number = number + 1
            local event = ns.GuildBoard.NewEvent(kind, author, canonical(author), base - ago, number, fields)
            events[event.id] = event
            if kind == "KILL" then killId = event.id end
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
