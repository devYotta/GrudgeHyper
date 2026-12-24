-- GrudgeHyper Domain/GuildBoard.lua
-- The rules of the guild features. Members share events; Replay turns them into the Most Wanted list and the
-- scores. The result depends only on the events, so every member reaches the same one. No WoW API here.
local _, ns = ...

local L = ns.L
local WireFormat = ns.WireFormat

local GuildBoard = {
    RULES_VERSION = 2,         -- grows whenever these rules change. Members tell it, because other rules mean other scores
    NOMINATIONS_PER_WEEK = 3,
    REQUIRED_COPIES = 3,       -- other members who must store an event before it counts
    JOIN_SECONDS = 90,         -- how long after a kill group members can report that they took part
    POINTS = { KILL = 10, JOINED = 5, AID = 8, AID_JOINED = 4 },
    PAIR_SECONDS = 86400,      -- avenging the same member again within this time pays nothing
    WITNESS_SECONDS = 600,     -- a member who saw the enemy this long before a kill is a witness
    MAX_GROUP = 5,             -- group members a kill can name
    MAX_OFFICER_RANK = 9,
    MAX_GOLD = 99999,
    -- Reasons for reports and bans. Messages send the number, so new ones are added at the end.
    REASONS = { L("Fake kills"), L("Kills arranged with the enemy"), L("Points from a second character"), L("Something else") },
    -- How many past months an event is kept, if not 1.
    KEEP_MONTHS = { PLAN = 12, RESULT = 12, PAID = 12, BAN = 1200, UNBAN = 1200, RECRUIT = 1200, OFFICERS = 1200 },
}
ns.GuildBoard = GuildBoard

-- Fields of every kind of event, in the order they are sent.
local function Name(text) return text and #text >= 2 and #text <= 80 and text or nil end
local function Level(text) return WireFormat.ReadNumber(text, 99) end
local function Text(text) return ns.Util.Truncate(text or "", 40) end
local function Class(text) return text and text:find("^%u+$") and #text <= 20 and text or "UNKNOWN" end
local function OptionalName(text) return (text == nil or text == "") and "" or Name(text) end
local function Gold(text) return WireFormat.ReadNumber(text, GuildBoard.MAX_GOLD) end
local function Flag(text) return WireFormat.ReadNumber(text, 1) end
-- Canonical names separated by ";". Older kills don't have this field.
local function Group(text) return text and #text <= 150 and text or "" end
local function Number(max)
    return function(text)
        local number = WireFormat.ReadNumber(text, max)
        return number and number >= 1 and number or nil
    end
end
-- "2026-12"
local function Month(text)
    local number = tonumber(text and text:match("^%d%d%d%d%-(%d%d)$"))
    return number and number >= 1 and number <= 12 and text or nil
end
local SCHEMA = {
    NOMINATE = { { "enemy", Name }, { "class", Class }, { "level", Level } },
    WITHDRAW = { { "enemy", Name } },
    KILL = { { "enemy", Name }, { "ownLevel", Level }, { "level", Level }, { "zone", Text }, { "callId", OptionalName },
        { "group", Group } },
    AID = { { "enemy", Name }, { "caller", Name }, { "ownLevel", Level }, { "level", Level }, { "zone", Text }, { "callId", Name },
        { "group", Group } },
    WITNESS = { { "killId", Name } },
    JOINED = { { "killId", Name }, { "ownLevel", Level } },
    VOID = { { "killId", Name } },
    BAN = { { "playerKey", Name }, { "player", Name }, { "month", Month }, { "isOpen", Flag }, { "reason", Number(#GuildBoard.REASONS) } },
    UNBAN = { { "playerKey", Name }, { "player", Name } },
    PLAN = { { "month", Month }, { "first", Gold }, { "second", Gold }, { "third", Gold } },
    RESULT = { { "month", Month }, { "name1", OptionalName }, { "gold1", Gold }, { "name2", OptionalName }, { "gold2", Gold },
        { "name3", OptionalName }, { "gold3", Gold } },
    PAID = { { "month", Month }, { "place", Number(3) }, { "isPaid", Flag } },
    RECRUIT = { { "isOn", Flag } },
    OFFICERS = { { "rank", Number(GuildBoard.MAX_OFFICER_RANK) } },
}

GuildBoard.ReadName, GuildBoard.ReadClass, GuildBoard.ReadMonth = Name, Class, Month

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

--- As many of the group members as fit into a message next to the other fields of a kill. keys: canonical names.
function GuildBoard.WriteGroup(keys, fields)
    local room = 160
    for _, value in ipairs(fields) do room = room - #tostring(value) - 1 end
    local text, count = "", 0
    for _, key in ipairs(keys) do
        if count < GuildBoard.MAX_GROUP and #text + #key + 1 <= room then
            text, count = text .. (count > 0 and ";" or "") .. key, count + 1
        end
    end
    return text
end

local SIZE_A, SIZE_B = 67108859, 67108837

--- Two numbers that are the same for the same content, used to compare the records of two members.
function GuildBoard.Hash(event)
    local text, a, b = event.id .. event.kind .. table.concat(GuildBoard.Fields(event), "\t"), 7, 11
    for i = 1, #text do
        local byte = text:byte(i)
        a, b = (a * b + byte * 7919 + 1) % SIZE_A, (b * 8191 + a + byte) % SIZE_B
    end
    return a, b
end

--- The sum of many events: { count, a, b }. Digest writes it as text.
function GuildBoard.NewSum() return { count = 0, a = 0, b = 0 } end
function GuildBoard.AddToSum(sum, a, b, isRemoved)
    local sign = isRemoved and -1 or 1
    sum.count, sum.a, sum.b = sum.count + sign, (sum.a + sign * a) % SIZE_A, (sum.b + sign * b) % SIZE_B
end
function GuildBoard.Digest(sum) return string.format("%08d%08d", sum.a, sum.b) end
function GuildBoard.ReadDigest(text) return type(text) == "string" and #text == 16 and text:match("^%d+$") or nil end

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

--- calendar: { Week(time), Month(time), WeekEnd(time), MonthAfter(month) }
function GuildBoard.Replay(events, calendar)
    local listed = {}    -- enemy key -> nomination
    local used = {}      -- author key -> week -> list of nominations
    local paidPairs = {} -- caller and helper -> time of the last paid help
    local officerRank = 1
    local killed = {}    -- month -> enemy key -> kill
    local nominated = {} -- month -> enemy key -> author key -> true
    local scores = {}    -- month -> author key -> score
    local kills = {}     -- event ID -> kill
    local answered = {}  -- call ID -> true: its enemy was killed and paid
    local points = {}    -- event ID -> points it earned
    local bans = {}      -- player key -> list of bans
    local plans = {}     -- month -> { first, second, third }
    local results = {}   -- month -> { month, places = { { name, gold, answer } } }
    local isRecruiting = false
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

    -- fields: counters of the score that go up. kill: nil when no kill is involved.
    local function AddScore(event, earned, fields, kill)
        local score = Sub(scores, calendar.Month(event.time), event.authorKey)
        score.key, score.name = event.authorKey, event.author
        score.points = (score.points or 0) + earned
        points[event.id] = earned
        for _, field in ipairs({ "kills", "assists", "bounties", "answered" }) do score[field] = score[field] or 0 end
        for _, field in ipairs(fields) do score[field] = score[field] + 1 end
        if earned > 0 then score.reachedAt = event.time end
        score.awards = score.awards or {}
        score.awards[event.id] = { earned = earned, time = event.time, fields = fields }
        if kill then table.insert(kill.awarded, { score = score, id = event.id }) end
    end

    -- Takes every point of a kill back, as if it had not happened.
    local function RemoveScores(kill)
        for _, award in ipairs(kill.awarded) do
            local score = award.score
            local entry = score.awards[award.id]
            score.awards[award.id], points[award.id] = nil, 0
            score.points = score.points - entry.earned
            for _, field in ipairs(entry.fields) do score[field] = score[field] - 1 end
            score.reachedAt = nil
            for _, other in pairs(score.awards) do
                if other.earned > 0 then score.reachedAt = math.max(score.reachedAt or 0, other.time) end
            end
            if not next(score.awards) then scores[kill.month][score.key] = nil end
        end
        kill.awarded = {}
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
        if #(weeks[week] or {}) >= GuildBoard.NOMINATIONS_PER_WEEK then return "limit" end
        return function()
            weeks[week] = weeks[week] or {}
            Sub(nominated, month, key)[event.authorKey] = true
            listed[key] = {
                key = key, enemy = event.enemy, class = event.class, level = event.level, by = event.author, byKey = event.authorKey,
                at = event.time, endsAt = calendar.WeekEnd(event.time),
            }
            table.insert(weeks[week], listed[key])
        end
    end

    -- Kept for history from older versions. New withdrawals are refused when they arrive (WantedService).
    function RULES.WITHDRAW(event)
        local key = event.enemy:lower()
        local entry = Active(key, event.time)
        if not entry or entry.byKey ~= event.authorKey then return "unlisted" end
        return function() listed[key] = nil end
    end

    local function IsNominator(authorKey, entry, month)
        return entry.byKey == authorKey or Sub(nominated, month, entry.key)[authorKey] == true
    end

    -- Whether helping this member pays. Two friends could otherwise kill the same victim again and again.
    local function TakePair(callerKey, helperKey, time)
        local pair = callerKey .. ">" .. helperKey
        if time - (paidPairs[pair] or 0) < GuildBoard.PAIR_SECONDS then return false end
        paidPairs[pair] = time
        return true
    end

    local function GroupSet(text)
        local group = {}
        for key in text:gmatch("[^;]+") do group[key] = true end
        return group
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
                level = event.level, points = earned, joinPoints = GuildBoard.POINTS.JOINED, isOwnTarget = isOwn, isBounty = true,
                zone = event.zone, joined = {}, awarded = {}, group = GroupSet(event.group), witnesses = {},
            }
            kills[event.id], Sub(killed, month)[key], listed[key] = kill, kill, nil
            entry.killedBy = event.author
            -- The enemy can be the one of a call for help as well. The bounty pays, and the call counts as avenged.
            local callerKey = event.callId:match("^(.*):%d+$")
            if callerKey and callerKey ~= event.authorKey and not answered[event.callId] then
                answered[event.callId], kill.answeredKey = true, callerKey
            end
            AddScore(event, earned, kill.answeredKey and { "kills", "bounties", "answered" } or { "kills", "bounties" }, kill)
        end
    end

    -- A helper killed the enemy of a member who called for assistance.
    function RULES.AID(event)
        local callerKey, month = event.callId:match("^(.*):%d+$"), calendar.Month(event.time)
        if not callerKey or callerKey == event.authorKey or answered[event.callId] then return "unlisted" end
        return function()
            local entry = { key = event.enemy:lower(), enemy = event.enemy }
            local isPaid = TakePair(callerKey, event.authorKey, event.time)
            local earned = (not isPaid or IsNominator(event.authorKey, entry, month)) and 0
                or GuildBoard.PointsFor(GuildBoard.POINTS.AID, event.ownLevel, event.level)
            answered[event.callId] = true
            kills[event.id] = {
                id = event.id, entry = entry, month = month, by = event.author, byKey = event.authorKey, time = event.time,
                level = event.level, points = earned, joinPoints = GuildBoard.POINTS.AID_JOINED, callerKey = callerKey, answeredKey = callerKey,
                caller = event.caller, zone = event.zone, joined = {}, awarded = {}, group = GroupSet(event.group), witnesses = {},
                isRepeated = not isPaid,
            }
            AddScore(event, earned, { "kills", "answered" }, kills[event.id])
        end
    end

    function RULES.JOINED(event)
        local kill = kills[event.killId]
        if not kill or kill.isVoid or event.authorKey == kill.byKey or event.authorKey == kill.callerKey or kill.joined[event.authorKey]
            or event.time > kill.time + GuildBoard.JOIN_SECONDS or not kill.group[event.authorKey] then
            return "unlisted"
        end
        return function()
            kill.joined[event.authorKey], kill.witnesses[event.authorKey] = true, event.author
            local isUnpaid = IsNominator(event.authorKey, kill.entry, kill.month)
                or kill.callerKey and not TakePair(kill.callerKey, event.authorKey, event.time)
            AddScore(event, isUnpaid and 0 or GuildBoard.PointsFor(kill.joinPoints, event.ownLevel, kill.level),
                kill.answeredKey and kill.answeredKey ~= event.authorKey and { "assists", "answered" } or { "assists" }, kill)
        end
    end

    -- A member who was in the group, or who saw the enemy shortly before. Pays nothing, but officers see it.
    function RULES.WITNESS(event)
        local kill = kills[event.killId]
        if not kill or kill.byKey == event.authorKey or kill.witnesses[event.authorKey] or event.time < kill.time
            or event.time > kill.time + GuildBoard.WITNESS_SECONDS then
            return "unlisted"
        end
        return function() kill.witnesses[event.authorKey] = event.author end
    end

    -- An officer or the guild master cancels a kill. A bounty is open again if its week is not over and its
    -- nominator has no other one.
    function RULES.VOID(event)
        local kill = kills[event.killId]
        if not kill or kill.isVoid then return "unlisted" end
        if results[kill.month] then return "approved" end
        return function()
            kill.isVoid = true
            RemoveScores(kill)
            if kill.isBounty then
                local key, entry = kill.entry.key, kill.entry
                killed[kill.month][key], entry.killedBy = nil, nil
                if entry.endsAt > event.time and not Active(key, event.time) and not ActiveOf(entry.byKey, event.time) then
                    listed[key] = entry
                end
            end
        end
    end

    -- The ban that applies to a player in a month, or nil.
    local function BanOf(playerKey, month)
        for _, ban in ipairs(bans[playerKey] or {}) do
            if ban.month == month or (ban.isOpen and ban.month < month) then return ban end
        end
        return nil
    end

    function RULES.BAN(event)
        local ban = BanOf(event.playerKey, event.month)
        if ban and (ban.isOpen or event.isOpen == 0) then return "banned" end
        return function()
            table.insert(Sub(bans, event.playerKey), { month = event.month, isOpen = event.isOpen == 1, reason = event.reason, name = event.player })
        end
    end

    function RULES.UNBAN(event)
        if not bans[event.playerKey] then return "unlisted" end
        return function() bans[event.playerKey] = nil end
    end

    -- Amounts are set before their month begins, so nobody can change the rewards of a running month.
    function RULES.PLAN(event)
        if event.month ~= calendar.MonthAfter(calendar.Month(event.time)) then return "month" end
        return function() plans[event.month] = { event.first, event.second, event.third } end
    end

    function RULES.RESULT(event)
        local plan = plans[event.month]
        if event.month >= calendar.Month(event.time) then return "month" end
        if results[event.month] then return "approved" end
        if not plan then return "noplan" end
        local result = { month = event.month, places = {} }
        for place = 1, 3 do
            local name, gold = event["name" .. place], event["gold" .. place]
            if gold ~= (name ~= "" and plan[place] or 0) then return "noplan" end
            if name ~= "" then result.places[place] = { name = name, gold = gold } end
        end
        return function() results[event.month] = result end
    end

    function RULES.PAID(event)
        local winner = results[event.month] and results[event.month].places[event.place]
        if not winner or winner.name:lower() ~= event.author:lower() or winner.answer == "paid" then return "unlisted" end
        return function() winner.answer = event.isPaid == 1 and "paid" or "unpaid" end
    end

    function RULES.RECRUIT(event)
        if isRecruiting == (event.isOn == 1) then return "unlisted" end
        return function() isRecruiting = event.isOn == 1 end
    end

    function RULES.OFFICERS(event)
        if officerRank == event.rank then return "unlisted" end
        return function() officerRank = event.rank end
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
    function board.Used(authorKey, now) return #(Sub(used, authorKey)[calendar.Week(now)] or {}) end

    --- Nominations of a member this week, oldest first: { entry, state = "active", "killed" or "withdrawn" }
    function board.Nominations(authorKey, now)
        local list = {}
        for i, entry in ipairs(Sub(used, authorKey)[calendar.Week(now)] or {}) do
            local isActive = listed[entry.key] == entry and entry.endsAt > now
            list[i] = { entry = entry, state = isActive and "active" or entry.killedBy and "killed" or "withdrawn" }
        end
        return list
    end

    function board.Kill(id) return kills[id] end
    function board.PointsOf(id) return points[id] or 0 end

    function board.BanOf(playerKey, month) return BanOf(playerKey, month) end

    --- Players banned in a month: { key, name, ban }
    function board.Banned(month)
        local list = {}
        for key in pairs(bans) do
            local ban = BanOf(key, month)
            if ban then list[#list + 1] = { key = key, name = ban.name, ban = ban } end
        end
        table.sort(list, function(a, b) return a.key < b.key end)
        return list
    end
    function board.IsRecruiting() return isRecruiting end
    --- The lowest rank that counts as officer. The guild master has rank 0.
    function board.OfficerRank() return officerRank end
    function board.Plan(month) return plans[month] end
    function board.Result(month) return results[month] end

    --- Approved results, newest first.
    function board.Results()
        local list = {}
        for _, result in pairs(results) do list[#list + 1] = result end
        table.sort(list, function(a, b) return a.month > b.month end)
        return list
    end

    --- Kills of a player in a month, canceled ones included, newest first.
    function board.KillsOf(playerKey, month)
        local list = {}
        for _, kill in pairs(kills) do
            if kill.byKey == playerKey and kill.month == month then list[#list + 1] = kill end
        end
        table.sort(list, function(a, b)
            if a.time ~= b.time then return a.time > b.time end
            return a.id < b.id
        end)
        return list
    end

    --- Every kill of a month that was not canceled.
    function board.Kills(month)
        local list = {}
        for _, kill in pairs(kills) do
            if kill.month == month and not kill.isVoid then list[#list + 1] = kill end
        end
        return list
    end

    --- Scores of a month: most points first; with equal points, whoever reached them earlier. Banned players are
    --- left out unless withBanned is true.
    function board.Ranking(month, withBanned)
        local ranking = {}
        for key, score in pairs(scores[month] or {}) do
            if withBanned or not BanOf(key, month) then ranking[#ranking + 1] = score end
        end
        table.sort(ranking, function(a, b)
            if a.points ~= b.points then return a.points > b.points end
            if a.reachedAt ~= b.reachedAt then return (a.reachedAt or math.huge) < (b.reachedAt or math.huge) end
            return a.key < b.key
        end)
        return ranking
    end

    return board
end
