-- GrudgeHyper Data/GuildRepository.lua
-- Guild events of the user's guild, saved per ruleset and guild. Only confirmed events are saved and count:
-- events that 3 other members stored, or that two different members passed on later.
local _, ns = ...

local GuildBoard = ns.GuildBoard
local MAX_EVENTS, MAX_WAITING = 3000, 600
local DAY = 86400
local CALL_SECONDS = 30 * DAY

--- deps: servers, units, calendar
function ns.CreateGuildRepository(deps)
    local servers, units, calendar = deps.servers, deps.units, deps.calendar
    local opened = setmetatable({}, { __mode = "k" }) -- stores checked this session
    local waiting, waitingStore = {}, nil -- ID and content -> { event, source }: passed on by one member
    local board, boardStore
    local demo
    local repo = {}

    --- Scores are kept for two months, rewards for a year, and bans until they are lifted.
    function repo.IsKept(event)
        return calendar.IsKept(event.time, GuildBoard.KEEP_MONTHS[event.kind] or 1)
    end

    -- Saved reports of this and the previous month. check(report) is true for well-formed ones.
    local function ReadReports(saved, check)
        local reports, current = {}, calendar.Month(calendar.Now())
        for id, report in pairs(type(saved) == "table" and saved or {}) do
            if type(report) == "table" and GuildBoard.REASONS[report.reason] and type(report.player) == "string"
                and type(report.playerKey) == "string" and (report.month == current or report.month == calendar.MonthBefore(current))
                and check(report) then
                reports[id] = report
            end
        end
        return reports
    end

    -- Removes old and malformed entries, and makes sure every table exists.
    local function Open(store)
        local events = {}
        for _, saved in pairs(type(store.events) == "table" and store.events or {}) do
            local event = GuildBoard.Copy(saved)
            if event and repo.IsKept(event) then events[event.id] = event end
        end
        store.events = events
        store.seen = type(store.seen) == "table" and store.seen or {}
        store.asked = type(store.asked) == "table" and store.asked or {}
        local calls = {}
        for id, call in pairs(type(store.calls) == "table" and store.calls or {}) do
            if type(call) == "table" and type(call.at) == "number" and calendar.Now() - call.at <= CALL_SECONDS then calls[id] = call end
        end
        store.calls = calls
        store.rallies = ns.AssistCall.ReadHistory(store.rallies, calendar.Now())
        local standings = {}
        for key, entry in pairs(type(store.standings) == "table" and store.standings or {}) do
            if type(entry) == "table" and type(entry.name) == "string" and type(entry.points) == "number" and type(entry.unlocked) == "number"
                and type(entry.at) == "number" and calendar.Now() - entry.at <= CALL_SECONDS then
                standings[key] = entry
            end
        end
        store.standings = standings
        local told, calledAt = {}, {}
        for id, entry in pairs(type(store.told) == "table" and store.told or {}) do
            if type(entry) == "table" and type(entry.at) == "number" then told[id] = entry end
        end
        for key, at in pairs(type(store.calledAt) == "table" and store.calledAt or {}) do
            if type(at) == "number" and calendar.Now() - at < ns.AssistCall.PAUSE_SECONDS then calledAt[key] = at end
        end
        store.told, store.calledAt = told, calledAt
        store.reports = ReadReports(store.reports, function(report) return type(report.by) == "string" and type(report.at) == "number" end)
        store.ownReports = ReadReports(store.ownReports, function(report) return type(report.received) == "table" end)
    end

    function repo.IsDemo() return demo ~= nil end

    --- Name of the user's guild, or nil.
    function repo.GuildName()
        return demo and "Demo Guild" or units.Guild("player")
    end

    --- Saved data of the user's guild, or nil without a guild or open saved data:
    --- { events, seen, asked (month -> when the user was asked about payment), reports (for reviewers), ownReports,
    --- standings (member -> { name, points, unlocked, at }: Vengeance Points and achievements),
    --- calls (calls for help the user saw: call ID -> { at, isAccepted, isOver, isAvenged }), calledAt (member -> time of their last call),
    --- rallies (the history, see Services/RallyHistory.lua), told (calls the user was told about: call ID -> { at, isAnswered, isOver }) }
    function repo.Store()
        if demo then return demo end
        local server, guild = servers.Active(), units.Guild("player")
        if not server or not guild then return nil end
        server.guilds = type(server.guilds) == "table" and server.guilds or {}
        local store = server.guilds[guild]
        if type(store) ~= "table" then
            store = {}
            server.guilds[guild] = store
        end
        if not opened[store] then
            opened[store] = true
            Open(store)
        end
        if waitingStore ~= store then waiting, waitingStore = {}, store end
        return store
    end

    --- The list and scores, rebuilt after a change. Nil without a guild.
    function repo.Board()
        local store = repo.Store()
        if not store then return nil end
        if not board or boardStore ~= store then
            board, boardStore = GuildBoard.Replay(store.events, calendar), store
        end
        return board
    end

    function repo.Event(id)
        local store = repo.Store()
        return store and store.events[id] or nil
    end

    --- Number of events that need a second member to confirm them.
    function repo.Waiting()
        return demo and 0 or ns.Util.Count(waiting)
    end

    --- source: canonical name of the member who passed the event on, nil when 3 members stored it live.
    --- Returns "new", "waiting" (one member has it), "known", "conflict" (other content) or "full".
    function repo.Add(event, source)
        local store = repo.Store()
        if not store then return "full" end
        local id = event.id
        local known, hash = store.events[id], GuildBoard.Hash(event)
        if known then return GuildBoard.Hash(known) == hash and "known" or "conflict" end
        local key = id .. ":" .. hash
        if source and (not waiting[key] or waiting[key].source == source) then
            if not waiting[key] and ns.Util.Count(waiting) >= MAX_WAITING then return "full" end
            waiting[key] = { event = event, source = source }
            return "waiting"
        end
        if ns.Util.Count(store.events) >= MAX_EVENTS then return "full" end
        store.events[id], board = event, nil
        for other, entry in pairs(waiting) do
            if entry.event.id == id then waiting[other] = nil end
        end
        return "new"
    end

    --- Number of confirmed events and a sum of their contents, overall and per day: total, days[day] = { count, sum }
    function repo.Summary()
        local total, days = { count = 0, sum = 0 }, {}
        local store = repo.Store()
        for _, event in pairs(store and store.events or {}) do
            if repo.IsKept(event) then
                local day, hash = math.floor(event.time / DAY), GuildBoard.Hash(event)
                days[day] = days[day] or { count = 0, sum = 0 }
                for _, part in ipairs({ total, days[day] }) do
                    part.count, part.sum = part.count + 1, (part.sum + hash) % 2147483647
                end
            end
        end
        return total, days
    end

    function repo.EventsOfDay(day)
        local events, store = {}, repo.Store()
        for _, event in pairs(store and store.events or {}) do
            if math.floor(event.time / DAY) == day and repo.IsKept(event) then events[#events + 1] = event end
        end
        return events
    end

    --- Whether the user is the guild master in the demo.
    function repo.IsDemoMaster() return demo ~= nil and demo.isMaster end

    --- Example events and reports that are never saved or sent. Nil returns to the real data.
    function repo.SetDemo(events, reports, isMaster, rallies)
        demo = events and { events = events, seen = {}, asked = {}, reports = reports, ownReports = {}, calls = {}, calledAt = {}, told = {}, rallies = rallies or {},
            standings = {}, isMaster = isMaster == true } or nil
        board = nil
    end

    return repo
end
