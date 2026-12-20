-- GrudgeHyper Domain/GuildBoard.lua
-- The rules of the guild features. Members share events; Replay turns them into the Most Wanted list and the
-- scores. The result depends only on the events, so every member reaches the same one. No WoW API here.
local _, ns = ...

local WireFormat = ns.WireFormat

local GuildBoard = {
    NOMINATIONS_PER_WEEK = 3,
    REQUIRED_COPIES = 3,       -- other members who must store an event before it counts
    JOIN_SECONDS = 90,         -- how long after a kill group members can report that they took part
    POINTS = { KILL = 10, JOINED = 5, AID = 8, AID_JOINED = 4 },
}
ns.GuildBoard = GuildBoard

-- Fields of every kind of event, in the order they are sent.
local function Name(text) return text and #text >= 2 and #text <= 80 and text or nil end
local function Level(text) return WireFormat.ReadNumber(text, 99) end
local function Text(text) return ns.Util.Truncate(text or "", 40) end
local function Class(text) return text and text:find("^%u+$") and #text <= 20 and text or "UNKNOWN" end
local SCHEMA = {
    NOMINATE = { { "enemy", Name }, { "class", Class }, { "level", Level } },
    WITHDRAW = { { "enemy", Name } },
    KILL = { { "enemy", Name }, { "ownLevel", Level }, { "level", Level }, { "zone", Text } },
    AID = { { "enemy", Name }, { "caller", Name }, { "ownLevel", Level }, { "level", Level }, { "zone", Text }, { "callId", Name } },
    JOINED = { { "killId", Name }, { "ownLevel", Level } },
}

GuildBoard.ReadName, GuildBoard.ReadClass = Name, Class

--- A checked event from plain text fields, or nil. author: "First Surname". authorKey: canonical name.
function GuildBoard.NewEvent(kind, author, authorKey, time, number, fields)
    local schema = SCHEMA[kind]
    if not schema or not Name(author) or not Name(authorKey) or type(time) ~= "number" or type(number) ~= "number" then
        return nil
    end
    local event = { kind = kind, author = author, authorKey = authorKey, time = time, number = number }
    for i, field in ipairs(schema) do
        local value = field[2](fields[i] ~= nil and tostring(fields[i]) or nil)
        if value == nil then return nil end
        event[field[1]] = value
    end
    event.id = string.format("%s:%d:%d", authorKey, time, number)
    return event
end

--- The fields of an event in sending order.
function GuildBoard.Fields(event)
    local fields = {}
    for i, field in ipairs(SCHEMA[event.kind]) do fields[i] = event[field[1]] end
    return fields
end

--- Copy of a saved event with the same checks as a new one, or nil.
function GuildBoard.Copy(saved)
    if type(saved) ~= "table" or not SCHEMA[saved.kind] then
        return nil
    end
    return GuildBoard.NewEvent(saved.kind, saved.author, saved.authorKey, saved.time, saved.number, GuildBoard.Fields(saved))
end

--- Number that is the same for the same content, used to compare the records of two members.
function GuildBoard.Hash(event)
    local hash = 7
    for char in (event.id .. event.kind .. table.concat(GuildBoard.Fields(event), "\t")):gmatch(".") do
        hash = (hash * 31 + char:byte()) % 2147483647
    end
    return hash
end

--- Points after the level rule: half when the target is more than 5 levels lower, nothing beyond 10. An unknown
--- level counts in full, because the game hides the level of much stronger players.
function GuildBoard.PointsFor(base, ownLevel, targetLevel)
    local gap = targetLevel > 0 and ownLevel - targetLevel or 0
    if gap > 10 then return 0 end
    return gap > 5 and math.floor(base / 2) or base
end

-- Nested tables on demand: Sub(t, "a", "b") is t.a.b
local function Sub(map, ...)
    for i = 1, select("#", ...) do
        local key = (select(i, ...))
        map[key] = map[key] or {}
        map = map[key]
    end
    return map
end

--- calendar: { Week(time), Month(time), WeekEnd(time) }
function GuildBoard.Replay(events, calendar)
    local listed = {}    -- enemy key -> nomination
    local used = {}      -- author key -> week -> nominations
    local killed = {}    -- month -> enemy key -> kill
    local nominated = {} -- month -> enemy key -> author key -> true
    local scores = {}    -- month -> author key -> score
    local kills = {}     -- event ID -> kill
    local answered = {}  -- call ID -> true: its enemy was killed and paid
    local points = {}    -- event ID -> points it earned
    local board = { ignored = {} } -- event ID -> { reason, detail }

    local function Active(key, time)
        local entry = listed[key]
        return entry and entry.endsAt > time and entry or nil
    end

    local function ActiveOf(authorKey, time)
        for _, entry in pairs(listed) do
            if entry.byKey == authorKey and entry.endsAt > time then return entry end
        end
        return nil
    end

    local function AddScore(event, earned, field)
        local score = Sub(scores, calendar.Month(event.time), event.authorKey)
        score.key, score.name = event.authorKey, event.author
        score.points = (score.points or 0) + earned
        points[event.id] = earned
        score.kills, score.assists = score.kills or 0, score.assists or 0
        score[field] = score[field] + 1
        if earned > 0 then score.reachedAt = event.time end
    end

    -- rule(event) returns a reason and a detail when the event is not allowed, otherwise a function that applies it.
    local RULES = {}

    function RULES.NOMINATE(event)
        local key, week, month = event.enemy:lower(), calendar.Week(event.time), calendar.Month(event.time)
        local entry = Active(key, event.time)
        if entry then return "listed", entry.by end
        if killed[month] and killed[month][key] then return "killed" end
        local own = ActiveOf(event.authorKey, event.time)
        if own then return "active", own.enemy end
        local weeks = Sub(used, event.authorKey)
        if (weeks[week] or 0) >= GuildBoard.NOMINATIONS_PER_WEEK then return "limit" end
        return function()
            weeks[week] = (weeks[week] or 0) + 1
            Sub(nominated, month, key)[event.authorKey] = true
            listed[key] = {
                key = key, enemy = event.enemy, class = event.class, level = event.level, by = event.author, byKey = event.authorKey,
                at = event.time, endsAt = calendar.WeekEnd(event.time),
            }
        end
    end

    function RULES.WITHDRAW(event)
        local key = event.enemy:lower()
        local entry = Active(key, event.time)
        if not entry or entry.byKey ~= event.authorKey then return "unlisted" end
        return function() listed[key] = nil end
    end

    local function IsNominator(authorKey, entry, month)
        return entry.byKey == authorKey or Sub(nominated, month, entry.key)[authorKey] == true
    end

    function RULES.KILL(event)
        local key, month = event.enemy:lower(), calendar.Month(event.time)
        local entry = Active(key, event.time)
        if not entry then return "unlisted" end
        return function()
            local isOwn = IsNominator(event.authorKey, entry, month)
            local earned = isOwn and 0 or GuildBoard.PointsFor(GuildBoard.POINTS.KILL, event.ownLevel, event.level)
            local kill = {
                id = event.id, entry = entry, month = month, by = event.author, byKey = event.authorKey, time = event.time,
                level = event.level, points = earned, joinPoints = GuildBoard.POINTS.JOINED, isOwnTarget = isOwn, joined = {},
            }
            kills[event.id], Sub(killed, month)[key], listed[key] = kill, kill, nil
            AddScore(event, earned, "kills")
        end
    end

    -- A helper killed the enemy of a member who called for assistance.
    function RULES.AID(event)
        local callerKey, month = event.callId:match("^(.*):%d+$"), calendar.Month(event.time)
        if not callerKey or callerKey == event.authorKey or answered[event.callId] then return "unlisted" end
        return function()
            local entry = { key = event.enemy:lower(), enemy = event.enemy }
            local earned = IsNominator(event.authorKey, entry, month) and 0
                or GuildBoard.PointsFor(GuildBoard.POINTS.AID, event.ownLevel, event.level)
            answered[event.callId] = true
            kills[event.id] = {
                id = event.id, entry = entry, month = month, by = event.author, byKey = event.authorKey, time = event.time,
                level = event.level, points = earned, joinPoints = GuildBoard.POINTS.AID_JOINED, callerKey = callerKey, joined = {},
            }
            AddScore(event, earned, "kills")
        end
    end

    function RULES.JOINED(event)
        local kill = kills[event.killId]
        if not kill or event.authorKey == kill.byKey or event.authorKey == kill.callerKey or kill.joined[event.authorKey]
            or event.time > kill.time + GuildBoard.JOIN_SECONDS then
            return "unlisted"
        end
        return function()
            kill.joined[event.authorKey] = true
            local isOwn = IsNominator(event.authorKey, kill.entry, kill.month)
            AddScore(event, isOwn and 0 or GuildBoard.PointsFor(kill.joinPoints, event.ownLevel, kill.level), "assists")
        end
    end

    local sorted = {}
    for _, event in pairs(events) do sorted[#sorted + 1] = event end
    table.sort(sorted, function(a, b)
        if a.time ~= b.time then return a.time < b.time end
        return a.id < b.id
    end)
    for _, event in ipairs(sorted) do
        local result, detail = RULES[event.kind](event)
        if type(result) == "function" then
            result()
        else
            board.ignored[event.id] = { reason = result, detail = detail }
        end
    end

    -- Queries --------------------------------------------------------------------------------------

    --- reason, detail when the rules do not allow a new event now; nil when they do.
    function board.Check(event)
        local result, detail = RULES[event.kind](event)
        if type(result) ~= "function" then return result, detail end
        return nil
    end

    --- Active nominations, newest first.
    function board.List(now)
        local list = {}
        for _, entry in pairs(listed) do
            if entry.endsAt > now then list[#list + 1] = entry end
        end
        table.sort(list, function(a, b)
            if a.at ~= b.at then return a.at > b.at end
            return a.key < b.key
        end)
        return list
    end

    function board.OwnNomination(authorKey, now) return ActiveOf(authorKey, now) end
    function board.Used(authorKey, now) return Sub(used, authorKey)[calendar.Week(now)] or 0 end
    function board.Kill(id) return kills[id] end
    function board.PointsOf(id) return points[id] or 0 end

    --- Scores of a month: most points first; with equal points, whoever reached them earlier.
    function board.Ranking(month)
        local ranking = {}
        for _, score in pairs(scores[month] or {}) do ranking[#ranking + 1] = score end
        table.sort(ranking, function(a, b)
            if a.points ~= b.points then return a.points > b.points end
            if a.reachedAt ~= b.reachedAt then return (a.reachedAt or math.huge) < (b.reachedAt or math.huge) end
            return a.key < b.key
        end)
        return ranking
    end

    return board
end
