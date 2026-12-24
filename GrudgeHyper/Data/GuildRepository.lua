-- GrudgeHyper Data/GuildRepository.lua
-- Guild events of the user's guild, saved per ruleset and guild. Only confirmed events are saved and count:
-- events that 3 other members stored, or that enough members passed on later (Services/GuildHistoryService.lua).
local _, ns = ...

local GuildBoard = ns.GuildBoard
local MAX_EVENTS = 3000
local MAX_DENIED, MAX_ONLINE = 300, 500
local DAY = 86400
local CALL_SECONDS = 30 * DAY
local KEEP_SECONDS = 62 * DAY -- of what the addon remembers about old events

--- deps: servers, units, calendar
function ns.CreateGuildRepository(deps)
    local servers, units, calendar = deps.servers, deps.units, deps.calendar
    local opened = setmetatable({}, { __mode = "k" }) -- stores checked this session
    local summary                                      -- { store, month, total, days, size }: see Records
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

    -- The entries of a saved table whose value is a number and not older than maxAge seconds.
    local function ReadTimes(saved, maxAge)
        local times, now = {}, calendar.Now()
        for key, at in pairs(type(saved) == "table" and saved or {}) do
            if type(at) == "number" and now - at <= maxAge then times[key] = at end
        end
        return times
    end

    -- Removes old and malformed entries, and makes sure every table exists.
    local function Open(store)
        local events, late = {}, {}
        store.since = type(store.since) == "number" and store.since or calendar.Now()
        for _, saved in pairs(type(store.events) == "table" and store.events or {}) do
            local event = GuildBoard.Copy(saved)
            if event and repo.IsKept(event) then
                events[event.id] = event
                if type(store.late) == "table" and store.late[event.id] then late[event.id] = true end
            end
        end
        store.events, store.late = events, late
        store.denied, store.heard = ReadTimes(store.denied, KEEP_SECONDS), ReadTimes(store.heard, KEEP_SECONDS)
        store.known = ReadTimes(store.known, math.huge)
        local online = {}
        for _, span in ipairs(type(store.online) == "table" and store.online or {}) do
            if type(span) == "table" and type(span.from) == "number" and type(span.to) == "number" and calendar.Now() - span.to <= KEEP_SECONDS then
                online[#online + 1] = span
            end
        end
        store.online = online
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
        store.told = nil
        store.calledAt = ReadTimes(store.calledAt, ns.AssistCall.PAUSE_SECONDS)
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
    --- since (when this data began), known (member -> first heard), online (list of { from, to }: when the user could hear the guild),
    --- late (event ID -> true: received later, not live), heard (event ID -> time: others confirmed an event the user missed),
    --- denied (event ID -> time: its supposed author never sent it),
    --- rallies (the history, see Services/RallyHistory.lua) }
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

    -- Adds an event to the sums, or takes it out.
    local function Count(records, event, isRemoved)
        local day, a, b = math.floor(event.time / DAY), GuildBoard.Hash(event)
        records.days[day] = records.days[day] or GuildBoard.NewSum()
        GuildBoard.AddToSum(records.total, a, b, isRemoved)
        GuildBoard.AddToSum(records.days[day], a, b, isRemoved)
        if records.days[day].count == 0 then records.days[day] = nil end
    end

    -- Number and contents of the confirmed events, overall and per day. Kept up to date with every change, because it is
    -- compared with every sign of life of every member. A new month drops old events, so it starts over then.
    local function Records()
        local store, month = repo.Store(), calendar.Month(calendar.Now())
        if summary and summary.store == store and summary.month == month then return summary end
        summary = { store = store, month = month, total = GuildBoard.NewSum(), days = {}, size = 0 }
        for _, event in pairs(store and store.events or {}) do
            summary.size = summary.size + 1
            if repo.IsKept(event) then Count(summary, event) end
        end
        return summary
    end

    local function IsSame(a, b)
        local a1, a2 = GuildBoard.Hash(a)
        local b1, b2 = GuildBoard.Hash(b)
        return a1 == b1 and a2 == b2
    end

    --- isLate: other members passed it on later. A late event with other content is replaced.
    --- Returns "new", "known", "conflict" (other content) or "full".
    function repo.Add(event, isLate)
        local store = repo.Store()
        if not store then return "full" end
        local known = store.events[event.id]
        if known and IsSame(known, event) then return "known" end
        if known and not (isLate and store.late[event.id]) then return "conflict" end
        if known then repo.Remove(event.id) end
        local records = Records()
        if records.size >= MAX_EVENTS then return "full" end
        store.events[event.id], store.late[event.id], board = event, isLate and true or nil, nil
        records.size = records.size + 1
        if repo.IsKept(event) then Count(records, event) end
        return "new"
    end

    function repo.Remove(id)
        local store, records = repo.Store(), Records()
        local event = store and store.events[id]
        if not event then return end
        store.events[id], store.late[id], board = nil, nil, nil
        records.size = records.size - 1
        if repo.IsKept(event) then Count(records, event, true) end
    end

    --- The author says that they never sent this event. An event the user received live stays. Returns whether one was removed.
    function repo.Deny(id)
        local store = repo.Store()
        if store.events[id] and not store.late[id] then return false end
        if ns.Util.Count(store.denied) < MAX_DENIED then store.denied[id] = calendar.Now() end
        local isRemoved = store.events[id] ~= nil
        repo.Remove(id)
        return isRemoved
    end

    --- Whether an event with the same ID and content is stored.
    function repo.Has(event)
        local known = repo.Event(event.id)
        return known ~= nil and IsSame(known, event)
    end

    --- Remembers that the user can hear the guild right now. gap: seconds without a call after which a new period begins.
    function repo.MarkOnline(gap)
        local online, now = repo.Store().online, calendar.Now()
        local last = online[#online]
        if last and now - last.to <= gap and now >= last.to then
            last.to = now
        else
            online[#online + 1] = { from = now, to = now }
            if #online > MAX_ONLINE then table.remove(online, 1) end
        end
    end

    --- Whether the user could hear the guild at that time. margin: seconds that don't count at both ends.
    function repo.WasOnline(time, margin)
        for _, span in ipairs(repo.Store().online) do
            if time >= span.from + margin and time <= span.to - margin then return true end
        end
        return false
    end

    --- Number and contents of the confirmed events: total, days[day]. Both are sums, see GuildBoard.NewSum.
    function repo.Summary()
        local records = Records()
        return records.total, records.days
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
        demo = events and { events = events, late = {}, denied = {}, heard = {}, known = {}, online = {}, since = 0, seen = {}, asked = {}, reports = reports, ownReports = {}, calls = {}, calledAt = {}, rallies = rallies or {},
            standings = {}, isMaster = isMaster == true } or nil
        board = nil
    end

    return repo
end
