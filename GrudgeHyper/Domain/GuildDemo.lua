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

--- events by ID. canonical(name) returns the stored form of a name. monthStart: first second of this month.
function GuildDemo.Events(ownName, canonical, now, monthStart)
    local events, number, killId = {}, 0, nil
    local function AddAll(script, base)
        for _, line in ipairs(script) do
            local ago, member, kind, fields = unpack(line)
            local author = member == "me" and ownName or MEMBERS[member]
            if fields[1] == "*" then fields = { killId, fields[2] } end
            number = number + 1
            local event = ns.GuildBoard.NewEvent(kind, author, canonical(author), base - ago, number, fields)
            events[event.id] = event
            if kind == "KILL" then killId = event.id end
        end
    end
    AddAll(LAST_MONTH, monthStart)
    AddAll(RECENT, now)
    return events
end
