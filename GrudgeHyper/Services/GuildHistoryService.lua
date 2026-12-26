-- GrudgeHyper Services/GuildHistoryService.lua
-- Brings members up to date who were away. Every sign of life carries a checksum of what a member has. Where it differs,
-- the user asks for the checksums of the days, and then one member for the events of each day that differs.
-- Old events can't be watched happening, so they need more proof than live ones:
--   * 3 members who are online now, and whom the user has known for a week, must have the same day.
--   * An event from a time when the user was online without noticing it needs its author among them, or a fourth member.
--   * Bans, canceled kills, rewards and other decisions only come from a member whose rank allows them.
--   * The author has the last word: their own addon tells everybody about events that it never sent.
local _, ns = ...

local GuildBoard, WireFormat = ns.GuildBoard, ns.WireFormat
local DAY = 86400
local COPIES, COPIES_WHEN_MISSED = GuildBoard.REQUIRED_COPIES, GuildBoard.REQUIRED_COPIES + 1
local KNOWN_SECONDS = 7 * DAY
local ONLINE_GAP, ONLINE_MARGIN = 150, 45
local MAX_CLOCK_DIFFERENCE = 120
local PULL_PAUSE, MAX_PULL_PAUSE = 300, 3600
local PULL_GAP = 20                     -- between two requests, so a newcomer doesn't ask everybody at once
local DAYS_PER_MESSAGE = 8
local BULK_SECONDS, BULK_WAITING = 1, 2 -- old events only fill the gaps between other messages
local MAX_BULK = 400
local MAX_FETCHES = 3                   -- days asked for at the same time, each from another member
local FETCH_SECONDS = 30                -- without a new event
local TRY_AGAIN_SECONDS = 600
local RARE_AFTER = 180                  -- a day that fewer than 3 members have in this form is asked for later
local MAX_PER_DAY, MAX_DAYS = 500, 400
local MAX_WAITING, WAITING_SECONDS = 100, 600 -- unconfirmed events that one member brought
local MAX_DENIALS = 20                  -- messages per 10 minutes
local MAX_BUNDLES = 200

--- deps: messages, guildSync, guildRepo, guildRoster, calendar, identity, units, clock, bus, log
function ns.CreateGuildHistoryService(deps)
    local messages, sync, repo, roster = deps.messages, deps.guildSync, deps.guildRepo, deps.guildRoster
    local calendar, identity, units, clock = deps.calendar, deps.identity, deps.units, deps.clock
    local bus, log = deps.bus, deps.log
    local claims = {}     -- member key -> { total, count, got, days }; days: day -> "count:digest"
    local daysOf = {}     -- checksum of everything -> days of a member who has it
    local bundles, bundleCount = {}, 0 -- "day:count:digest" -> list of events that match it
    local partial = {}    -- the same key -> { events = event ID -> event, count }: not complete yet
    local firstSeen = {}  -- the same key -> when a member first had it
    local tried = {}      -- the same key and member -> when it was asked for
    local fetches = {}    -- member key -> { id, day, count, at }
    local waiting = {}    -- event ID and content -> { event, sources, at, by }
    local pulls = {}      -- member key -> { after, pause }
    local authority = {}  -- kind -> fn(member key): may this member decide it?
    local checks = {}     -- kind -> fn(event): a reason against it, or nil
    local answered = {}
    local bulk, bulkTimer, lastPullAt, plannedAt, isWatching = {}, nil, nil, nil, false
    local denials, deniedSince = 0, 0
    local isOnline, isChanged = false, false
    local history = {}

    local function OwnKey() return identity.Canonical(units.OwnFullName()) end

    sync.OnStartOver(function()
        claims, daysOf, bundles, bundleCount, partial, firstSeen = {}, {}, {}, 0, {}, {}
        tried, fetches, waiting, pulls, answered, bulk = {}, {}, {}, {}, {}, {}
        plannedAt, isOnline = nil, false
    end)

    --- Old events of this kind are only accepted from members for whom fn(key) is true, and then at once. check(event)
    --- is optional and returns a reason against an event.
    function history.SetAuthority(kind, fn, check) authority[kind], checks[kind] = fn, check end

    --- Number of old events that need more members to confirm them.
    function history.Waiting() return ns.Util.Count(waiting) end

    -- Proof ----------------------------------------------------------------------------------------

    -- Whether a member's word counts for old events.
    local function IsTrusted(key)
        local store, now = repo.Store(), calendar.Now()
        if not sync.IsAvailable(key) or roster.IsOnline(key) == false then return false end
        return now - store.since < KNOWN_SECONDS or now - (store.known[key] or now) >= KNOWN_SECONDS
    end

    local function IsProven(entry)
        local event, count = entry.event, 0
        for key in pairs(entry.sources) do
            if IsTrusted(key) then count = count + 1 end
        end
        local isMissed = repo.WasOnline(event.time, ONLINE_MARGIN) and not repo.Store().heard[event.id] and not entry.sources[event.authorKey]
        return count >= (isMissed and COPIES_WHEN_MISSED or COPIES)
    end

    local function Accept(event)
        if repo.Add(event, true) ~= "new" then return end
        log.Trace("guild history: got a missing event, %s of %s", event.kind, log.Name(event.author))
        for id, entry in pairs(waiting) do
            if entry.event.id == event.id then waiting[id] = nil end
        end
        isChanged = true
    end

    -- Tells everybody that the user never sent this event.
    local function Deny(event)
        local now = clock.Now()
        if now - deniedSince >= TRY_AGAIN_SECONDS then denials, deniedSince = 0, now end
        if repo.Store().denied[event.id] or denials >= MAX_DENIALS then return end
        denials = denials + 1
        isChanged = repo.Deny(event.id) or isChanged
        sync.Broadcast("NOTMINE", event.time, event.number)
        log.Trace("guild history: an event %s has the user's name, but the user never sent it", event.kind)
    end

    -- One member has this event.
    local function Offer(event, memberKey)
        local store = repo.Store()
        if store.denied[event.id] or not repo.IsKept(event) or event.time > calendar.Now() + MAX_CLOCK_DIFFERENCE or repo.Has(event) then return end
        if store.events[event.id] and not store.late[event.id] then return end
        if event.authorKey == OwnKey() and not store.heard[event.id] and repo.WasOnline(event.time, ONLINE_MARGIN) then
            Deny(event)
            return
        end
        if authority[event.kind] then
            if authority[event.kind](memberKey) and not (checks[event.kind] and checks[event.kind](event)) then Accept(event) end
            return
        end
        local a, b = GuildBoard.Hash(event)
        local id = string.format("%s|%d|%d", event.id, a, b)
        local entry = waiting[id]
        if not entry then
            local count = 0
            for _, other in pairs(waiting) do
                if other.by == memberKey then count = count + 1 end
            end
            if count >= MAX_WAITING and not store.heard[event.id] then return end
            entry = { event = event, sources = {}, by = memberKey }
            waiting[id] = entry
        end
        entry.sources[memberKey], entry.at = true, clock.Now()
        if IsProven(entry) then Accept(event) end
    end

    sync.HandleLive("NOTMINE", function(fields, member)
        local at, number = fields[1] and fields[1]:match("^%d%d%d%d%d%d%d%d%d%d$"), WireFormat.ReadNumber(fields[2], 9999)
        if not at or not number then return end
        local id = string.format("%s:%s:%d", member.key, at, number)
        for key, entry in pairs(waiting) do
            if entry.event.id == id then waiting[key] = nil end
        end
        if repo.Deny(id) then bus.Publish(ns.Events.GUILD_DATA_CHANGED) end
    end)

    -- Sending old events -----------------------------------------------------------------------------

    local function SendBulk()
        bulkTimer = nil
        if #bulk > 0 and messages.Waiting() < BULK_WAITING then
            local item = table.remove(bulk, 1)
            if not messages.Whisper(item.target, item.text) then bulk = {} end
        end
        if #bulk > 0 then bulkTimer = clock.After(BULK_SECONDS, SendBulk) end
    end

    local function QueueBulk(target, text)
        if text and #bulk < MAX_BULK then bulk[#bulk + 1] = { target = target, text = text } end
        if not bulkTimer then bulkTimer = clock.After(0, SendBulk) end
    end

    -- Each request is answered once a minute.
    local function IsAllowed(id)
        local now = clock.Now()
        if answered[id] and now - answered[id] < 60 then return false end
        answered[id] = now
        return true
    end

    local function DayId(day, sum) return string.format("%d:%d:%s", day, sum.count, GuildBoard.Digest(sum)) end

    sync.HandleWhisper("PULL", function(_, member)
        if not IsAllowed(member.key) then return end
        local _, days = repo.Summary()
        local order = {}
        for day in pairs(days) do order[#order + 1] = day end
        table.sort(order, function(a, b) return a > b end)
        for first = 1, #order, DAYS_PER_MESSAGE do
            local parts = {}
            for i = first, math.min(#order, first + DAYS_PER_MESSAGE - 1) do parts[#parts + 1] = DayId(order[i], days[order[i]]) end
            QueueBulk(member.name, WireFormat.Encode("DAYS", table.concat(parts, ",")))
        end
    end)

    sync.HandleWhisper("GET", function(fields, member)
        local day = WireFormat.ReadNumber(fields[1], 99999)
        if not day or not IsAllowed(member.key .. day) then return end
        for _, event in ipairs(repo.EventsOfDay(day)) do
            QueueBulk(member.name, WireFormat.Encode("RE", event.author, event.time, event.number, event.kind, unpack(GuildBoard.Fields(event))))
        end
    end)

    -- Asking for them ----------------------------------------------------------------------------------

    local Plan

    -- Compares what the others have with the user's own days, and asks for what is missing: first the days that
    -- enough members agree on, the newest first.
    local function Compare()
        plannedAt = nil
        if not sync.IsReady() then return end
        local _, own = repo.Summary()
        local now, wanted, byId = clock.Now(), {}, {}
        for key, claim in pairs(claims) do
            if not sync.IsAvailable(key) then
                claims[key] = nil
            else
                for day, text in pairs(claim.days) do
                    local id = day .. ":" .. text
                    if not own[day] or DayId(day, own[day]) ~= id then
                        if not byId[id] then
                            byId[id] = { id = id, day = day, count = tonumber(text:match("^%d+")), members = {} }
                            wanted[#wanted + 1] = byId[id]
                        end
                        table.insert(byId[id].members, key)
                    end
                end
            end
        end
        table.sort(wanted, function(a, b)
            local isCommonA, isCommonB = #a.members >= COPIES, #b.members >= COPIES
            if isCommonA ~= isCommonB then return isCommonA end
            if a.day ~= b.day then return a.day > b.day end
            return a.id < b.id
        end)
        local isLater = false
        for _, item in ipairs(wanted) do
            firstSeen[item.id] = firstSeen[item.id] or now
            if bundles[item.id] then
                for _, key in ipairs(item.members) do
                    for _, event in ipairs(bundles[item.id]) do Offer(event, key) end
                end
            elseif #item.members < COPIES and now - firstSeen[item.id] < RARE_AFTER then
                isLater = true
            elseif ns.Util.Count(fetches) < MAX_FETCHES then
                for _, key in ipairs(item.members) do
                    local attempt = item.id .. key
                    if not fetches[key] and now - (tried[attempt] or -TRY_AGAIN_SECONDS) >= TRY_AGAIN_SECONDS then
                        local isAsked = false
                        for _, fetch in pairs(fetches) do isAsked = isAsked or fetch.id == item.id end
                        local member = not isAsked and sync.Member(key)
                        if member and sync.Whisper(member, "GET", item.day) then
                            tried[attempt] = now
                            fetches[key] = { id = item.id, day = item.day, count = item.count, at = now, got = {} }
                        end
                        break
                    end
                end
            end
        end
        if isChanged then
            isChanged = false
            bus.Publish(ns.Events.GUILD_DATA_CHANGED)
        end
        if isLater then Plan(60) end
    end

    function Plan(seconds)
        local at = clock.Now() + seconds
        if plannedAt and plannedAt <= at then return end
        plannedAt = at
        clock.After(seconds, function()
            if plannedAt == at then Compare() end
        end)
    end

    -- A day is complete, or nothing more arrives. A complete day speaks for every member who has the same one.
    local function EndFetch(key)
        local fetch = fetches[key]
        fetches[key] = nil
        local part = partial[fetch.id]
        local sum, list = GuildBoard.NewSum(), {}
        for _, event in pairs(part and part.events or {}) do
            list[#list + 1] = event
            GuildBoard.AddToSum(sum, GuildBoard.Hash(event))
        end
        if DayId(fetch.day, sum) == fetch.id then
            if bundleCount >= MAX_BUNDLES then bundles, bundleCount = {}, 0 end
            bundles[fetch.id], bundleCount, partial[fetch.id] = list, bundleCount + 1, nil
        else
            if #list >= fetch.count then partial[fetch.id] = nil end -- something in it is wrong
            for _, event in pairs(fetch.got) do Offer(event, key) end
        end
        Plan(1)
    end

    local function Watch()
        local now = clock.Now()
        for key, fetch in pairs(fetches) do
            if now - fetch.at >= FETCH_SECONDS then EndFetch(key) end
        end
        for id, entry in pairs(waiting) do
            if now - entry.at >= WAITING_SECONDS then waiting[id] = nil end
        end
        isWatching = next(fetches) ~= nil or next(waiting) ~= nil
        if isWatching then clock.After(10, Watch) end
    end

    sync.HandleWhisper("RE", function(fields, member)
        local fetch = fetches[member.key]
        if not fetch then return end -- nobody asked for it
        local event = sync.ReadEvent(fields[1] or "", fields[2], fields[3], fields[4], { unpack(fields, 5) })
        if not event or math.floor(event.time / DAY) ~= fetch.day or fetch.got[event.id] then return end
        fetch.at, fetch.got[event.id] = clock.Now(), event
        partial[fetch.id] = partial[fetch.id] or { events = {}, count = 0 }
        local part = partial[fetch.id]
        if not part.events[event.id] then part.events[event.id], part.count = event, part.count + 1 end
        if part.count >= fetch.count then EndFetch(member.key) end
        if not isWatching then
            isWatching = true
            clock.After(10, Watch)
        end
    end)

    sync.HandleWhisper("DAYS", function(fields, member)
        local claim = claims[member.key]
        if not claim or claim.isComplete then return end
        for day, count, digest in (fields[1] or ""):gmatch("(%d+):(%d+):(%d+)") do
            local number = tonumber(day)
            if #day <= 6 and #count <= 5 and #digest == 16 and number * DAY <= calendar.Now() and tonumber(count) <= MAX_PER_DAY
                and not claim.days[number] and claim.size < MAX_DAYS then
                claim.days[number], claim.size, claim.got = tonumber(count) .. ":" .. digest, claim.size + 1, claim.got + tonumber(count)
            end
        end
        if claim.got == claim.count then
            claim.isComplete = true
            daysOf[claim.total] = claim.days
        end
        if not isWatching then
            isWatching = true
            clock.After(10, Watch)
        end
        Plan(2)
    end)

    sync.OnHello(function(member, count, digest)
        local total, now = repo.Summary(), clock.Now()
        local pull = pulls[member.key] or { after = 0, pause = PULL_PAUSE }
        pulls[member.key] = pull
        if total.count == count and GuildBoard.Digest(total) == digest then
            claims[member.key], pull.after, pull.pause = nil, 0, PULL_PAUSE
            return
        end
        local id = count .. ":" .. digest
        if daysOf[id] then
            -- Another member with the same checksum already told what is behind it.
            claims[member.key] = { total = id, count = count, got = count, days = daysOf[id], size = 0, isComplete = true }
            Plan(1)
        elseif count > 0 and now >= pull.after and now - (lastPullAt or -PULL_GAP) >= PULL_GAP then
            -- Waits longer after every attempt. A match resets the wait.
            lastPullAt, pull.after, pull.pause = now, now + pull.pause, math.min(MAX_PULL_PAUSE, pull.pause * 2)
            claims[member.key] = { total = id, count = count, got = 0, days = {}, size = 0 }
            log.Trace("guild history: asking %s for what is missing", log.Name(member.name))
            clock.After(2 + math.random() * 6, function() sync.Whisper(member, "PULL") end)
        end
    end)

    --- Every minute. Remembers when the user could hear the guild.
    function history.Tick()
        if not sync.IsReady() then return end
        if sync.Available() > 0 and not messages.BlockReason() then
            repo.MarkOnline(isOnline and ONLINE_GAP or 0)
            isOnline = true
        else
            isOnline = false
        end
    end

    return history
end
