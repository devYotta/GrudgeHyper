-- GrudgeHyper Services/GuildSyncService.lua
-- Keeps the guild's events equal on every member's computer.
--   Live: an event goes to the guild and counts once 3 other members answered that they stored it.
--   Later: members compare a checksum. Where it differs, they ask each other for the days that differ. Events
--   received this way count once two different members sent the same.
-- The game only delivers guild messages from guild members and attaches the sender's name, so that is trusted.
local _, ns = ...

local GuildBoard, WireFormat = ns.GuildBoard, ns.WireFormat
local HELLO_SECONDS, AWAY_SECONDS = 120, 280 -- a member is available until two signs of life are missing
local STORE_SECONDS = 30
local ANSWER_DELAY = 3                       -- answers are spread, so most members can stay silent
local MAX_CLOCK_DIFFERENCE = 120
local PULL_PAUSE, MAX_PULL_PAUSE = 300, 3600
local DAYS_PER_MESSAGE = 9
local PULL_GAP = 20                          -- between two requests, so a newcomer does not ask everybody at once
local BULK_SECONDS, BULK_WAITING = 1, 2      -- old events only fill the gaps between other messages
local MAX_BULK = 400

--- deps: messages, guildRepo, calendar, identity, units, settings, clock, bus, log
function ns.CreateGuildSyncService(deps)
    local messages, repo, calendar = deps.messages, deps.guildRepo, deps.calendar
    local identity, units, settings = deps.identity, deps.units, deps.settings
    local clock, bus, log = deps.clock, deps.bus, deps.log
    local members = {}  -- canonical name -> { name, heardAt, pullAfter, pullPause }
    local pending = {}  -- event ID -> { event, stored, count, isOwn, onDone }
    local answeredPull = {}
    local bulk, bulkTimer = {}, nil
    local number, guildName, lastHelloAt, wasShown = 0, nil, nil, nil
    local lastPullAt
    local liveChecks = {} -- kind -> fn(event)
    local greeting, onGreeting = function() end, function() end
    local sync = {}

    local function OwnKey() return identity.Canonical(units.OwnFullName()) end

    function sync.IsSharing()
        return settings.Get("shareGuild") == true
    end

    -- Own nominations and kills on their way are reported as not stored.
    local function StartOver()
        local dropped = pending
        members, pending, answeredPull, bulk, lastHelloAt = {}, {}, {}, {}, nil
        for _, entry in pairs(dropped) do
            if entry.onDone then entry.onDone(false, 0, entry.event) end
        end
    end

    -- Forgets the members of a guild the user has left.
    local function IsReady()
        if repo.IsDemo() or not sync.IsSharing() or not repo.Store() then
            return false
        end
        if guildName ~= repo.GuildName() then
            guildName = repo.GuildName()
            StartOver()
        end
        return true
    end

    -- Availability ---------------------------------------------------------------------------------

    --- Other members who can store events right now.
    function sync.Available()
        if repo.IsDemo() then return 5 end
        local count, now = 0, clock.Now()
        for _, member in pairs(members) do
            if now - member.heardAt <= AWAY_SECONDS then count = count + 1 end
        end
        return count
    end

    --- isOpen, available members, reason when nothing can be sent at all
    function sync.Status()
        local count = sync.Available()
        local reason = not repo.IsDemo() and messages.BlockReason() or nil
        return count >= GuildBoard.REQUIRED_COPIES and not reason, count, reason
    end

    local function PublishStatus()
        local isOpen, count, reason = sync.Status()
        local shown = tostring(isOpen) .. count .. tostring(reason)
        if shown ~= wasShown then
            wasShown = shown
            bus.Publish(ns.Events.HUNT_STATUS_CHANGED, isOpen)
        end
    end

    -- A message on the guild channel proves that its sender is a member.
    local function Hear(sender)
        local key = identity.Canonical(sender)
        if identity.LooselySame(key, OwnKey()) then return nil end -- the game also delivers the user's own messages
        local member = members[key]
        if not member then
            member = { key = key, name = sender, pullAfter = 0, pullPause = PULL_PAUSE }
            members[key] = member
        end
        member.heardAt = clock.Now()
        repo.Store().seen[key] = calendar.Now()
        PublishStatus()
        return member
    end

    local function SayHello(isFirst)
        local total = repo.Summary()
        lastHelloAt = clock.Now()
        messages.Guild(WireFormat.Encode("HI", isFirst and 1 or 0, total.count, total.sum, greeting()))
    end

    --- Once after login, and every minute.
    function sync.Tick()
        if not IsReady() then return end
        if not lastHelloAt or clock.Now() - lastHelloAt >= HELLO_SECONDS then
            if not messages.BlockReason() then SayHello(not lastHelloAt) end
        end
        PublishStatus()
    end

    -- Short-lived messages, which nobody stores --------------------------------------------------------

    --- Tells every member something. Returns whether it was accepted. In the demo nothing leaves the computer.
    function sync.Broadcast(kind, ...)
        if repo.IsDemo() then return true end
        return IsReady() and messages.Guild(WireFormat.Encode(kind, ...))
    end

    --- fn(fields, member) for messages of other members. member: { key, name }
    function sync.HandleLive(kind, fn)
        messages.Handle(kind, function(fields, sender, channel)
            local member = channel == "GUILD" and IsReady() and Hear(sender)
            if member then fn(fields, member) end
        end)
    end

    --- fn() returns fields to add to the user's signs of life, or nothing.
    function sync.SetGreeting(fn) greeting = fn end

    --- fn(fields, member) gets the added fields of every sign of life, which may be missing.
    function sync.OnGreeting(fn) onGreeting = fn end

    --- An extra condition that new events of a kind must meet. fn(event) returns a reason against it, or nil.
    function sync.SetLiveCheck(kind, fn)
        liveChecks[kind] = fn
    end

    local function Check(event)
        local reason, detail = repo.Board().Check(event)
        if not reason and liveChecks[event.kind] then reason = liveChecks[event.kind](event) end
        return reason, detail
    end

    -- Live events ------------------------------------------------------------------------------------

    local function Store(event, source)
        local result = repo.Add(event, source)
        if result == "conflict" then log.Trace("guild event %s: two members have different content", event.id) end
        if result == "new" or result == "waiting" then bus.Publish(ns.Events.GUILD_DATA_CHANGED) end
        return result
    end

    local function Finish(id, isStored)
        local entry = pending[id]
        pending[id] = nil
        isStored = isStored and not repo.IsDemo()
        if isStored and Store(entry.event) == "new" then
            bus.Publish(ns.Events.GUILD_EVENT_STORED, entry.event, entry.isOwn == true)
        end
        if entry.onDone then entry.onDone(isStored, entry.count, entry.event) end
    end

    -- An answer may arrive before the event it belongs to, so the entry may have no event yet.
    local function Entry(id)
        if not pending[id] then
            local entry = { stored = {}, count = 0 }
            pending[id] = entry
            clock.After(STORE_SECONDS, function()
                if pending[id] == entry then Finish(id, false) end
            end)
        end
        return pending[id]
    end

    local function CountCopy(id, authorKey, memberKey)
        local entry = Entry(id)
        if memberKey ~= authorKey and not entry.stored[memberKey] then
            entry.stored[memberKey] = true
            entry.count = entry.count + 1
        end
        if entry.event and entry.count >= GuildBoard.REQUIRED_COPIES then Finish(id, true) end
    end

    local function EncodeEvent(event)
        return WireFormat.Encode("EV", event.time, event.number, event.kind, unpack(GuildBoard.Fields(event)))
    end

    --- Creates an event of the user and sends it. fields: plain values in the order of GuildBoard's schema.
    --- onDone(isStored, copies, event) is optional and called once. Returns false, reason, detail when the rules do not allow it.
    function sync.Send(kind, fields, onDone)
        local board = repo.Board()
        if not board then return false, "noguild" end
        if not repo.IsDemo() and not sync.IsSharing() then return false, "off" end
        number = number % 9999 + 1
        local event = GuildBoard.NewEvent(kind, units.OwnFullName(), OwnKey(), calendar.Now(), number, fields)
        if not event then return false, "invalid" end
        local reason, detail = Check(event)
        if reason then return false, reason, detail end
        if repo.IsDemo() then
            Store(event)
            bus.Publish(ns.Events.GUILD_EVENT_STORED, event, true)
            return true
        end
        if not IsReady() or not (sync.Status()) then return false, "closed", sync.Available() end
        local entry = Entry(event.id)
        entry.event, entry.isOwn, entry.onDone = event, true, onDone
        if not messages.Guild(EncodeEvent(event)) then
            pending[event.id] = nil
            return false, "closed", sync.Available()
        end
        return true
    end

    --- Why an event could not be sent. reasons: texts of the caller's own rules.
    local function Explain(reason, reasons)
        if reason == "noguild" then return "You need to be in a guild for this." end
        if reason == "off" then return "Guild sharing is off. You can turn it on in the Guild Vendetta tab." end
        if reason == "closed" then
            local _, count, blocked = sync.Status()
            if blocked then return "Guild features are paused: " .. blocked .. "." end
            return string.format("Not enough guildmates online (%d of %d). Try again later.", count, GuildBoard.REQUIRED_COPIES)
        end
        return reasons[reason] or "That didn't work. Please try again."
    end

    --- Like Send, and says why when it fails. Returns whether it was sent.
    function sync.Try(kind, fields, say, reasons)
        local isSent, reason = sync.Send(kind, fields, function(isStored, copies)
            if not isStored then
                say(string.format("Not enough guildmates online to record this (%d of %d). Try again later.", copies, GuildBoard.REQUIRED_COPIES))
            end
        end)
        if not isSent then say(Explain(reason, reasons)) end
        return isSent
    end

    local function Answer(id, event)
        local entry = pending[id]
        if entry and entry.count < GuildBoard.REQUIRED_COPIES then
            messages.Guild(WireFormat.Encode("OK", event.author, event.time, event.number))
            CountCopy(id, event.authorKey, OwnKey())
        end
    end

    local function ReadEvent(author, time, count, kind, fields)
        local at = time and time:match("^%d%d%d%d%d%d%d%d%d%d$") -- a server time has 10 digits
        return GuildBoard.NewEvent(kind, author, identity.Canonical(author), tonumber(at), WireFormat.ReadNumber(count, 9999), fields)
    end

    messages.Handle("EV", function(fields, sender, channel)
        if channel ~= "GUILD" or not IsReady() or not Hear(sender) then return end
        local event = ReadEvent(sender, fields[1], fields[2], fields[3], { unpack(fields, 4) })
        if not event or math.abs(event.time - calendar.Now()) > MAX_CLOCK_DIFFERENCE or repo.Event(event.id) then return end
        local reason = Check(event)
        if reason then
            log.Trace("guild event %s not accepted: %s", event.id, reason)
            return
        end
        local entry = Entry(event.id)
        if entry.event then return end -- the first version stays
        entry.event = event
        if entry.count >= GuildBoard.REQUIRED_COPIES then
            Finish(event.id, true)
        else
            clock.After(math.random() * ANSWER_DELAY, function()
                if pending[event.id] == entry then Answer(event.id, event) end
            end)
        end
    end)

    messages.Handle("OK", function(fields, sender, channel)
        if channel ~= "GUILD" or not IsReady() then return end
        local member, author = Hear(sender), fields[1]
        if not member or not author or not fields[2] or not fields[3] then return end
        local authorKey = identity.Canonical(author)
        local id = string.format("%s:%s:%s", authorKey, fields[2], fields[3])
        if not repo.Event(id) then CountCopy(id, authorKey, member.key) end
    end)

    -- Catching up ----------------------------------------------------------------------------------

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

    messages.Handle("HI", function(fields, sender, channel)
        if channel ~= "GUILD" or not IsReady() then return end
        local member = Hear(sender)
        local count, sum = WireFormat.ReadNumber(fields[2], 99999), tonumber(fields[3] and fields[3]:match("^%d+$"))
        if not member or not count or not sum then return end
        onGreeting({ fields[4], fields[5], fields[6] }, member)
        -- A newcomer learns who is here from everybody's next sign of life.
        if fields[1] == "1" and lastHelloAt and clock.Now() - lastHelloAt > 20 then
            clock.After(math.random() * 10, function()
                if IsReady() and (not lastHelloAt or clock.Now() - lastHelloAt > 20) then SayHello(false) end
            end)
        end
        local total = repo.Summary()
        if total.count == count and total.sum == sum then
            member.pullPause = PULL_PAUSE
        elseif count > 0 and clock.Now() >= member.pullAfter and clock.Now() - (lastPullAt or 0) >= PULL_GAP then
            -- Waits longer after every attempt. New events reset the wait.
            lastPullAt = clock.Now()
            member.pullAfter = clock.Now() + member.pullPause
            member.pullPause = math.min(MAX_PULL_PAUSE, member.pullPause * 2)
            clock.After(2 + math.random() * 6, function() messages.Whisper(member.name, WireFormat.Encode("PULL")) end)
        end
    end)

    -- Whispers are only accepted from players heard on the guild channel this session.
    local function MemberOf(sender, channel)
        return channel == "WHISPER" and IsReady() and members[identity.Canonical(sender)] or nil
    end

    --- fn(fields, member) for whispers of guild members.
    function sync.HandleWhisper(kind, fn)
        messages.Handle(kind, function(fields, sender, channel)
            local member = MemberOf(sender, channel)
            if member then fn(fields, member) end
        end)
    end

    function sync.Whisper(member, kind, ...)
        return not repo.IsDemo() and messages.Whisper(member.name, WireFormat.Encode(kind, ...))
    end

    --- Other members who are available now: { key, name }
    function sync.Members()
        local list, now = {}, clock.Now()
        for _, member in pairs(members) do
            if now - member.heardAt <= AWAY_SECONDS then list[#list + 1] = member end
        end
        return list
    end

    local function IsAllowed(key)
        local now = clock.Now()
        if answeredPull[key] and now - answeredPull[key] < 60 then return false end
        answeredPull[key] = now
        return true
    end

    messages.Handle("PULL", function(_, sender, channel)
        if not MemberOf(sender, channel) or not IsAllowed(sender) then return end
        local parts = {}
        local function Flush()
            if #parts > 0 then QueueBulk(sender, WireFormat.Encode("DAYS", table.concat(parts, ","))) end
            parts = {}
        end
        for day, part in pairs(select(2, repo.Summary())) do
            parts[#parts + 1] = string.format("%d:%d:%d", day, part.count, part.sum)
            if #parts == DAYS_PER_MESSAGE then Flush() end
        end
        Flush()
    end)

    messages.Handle("DAYS", function(fields, sender, channel)
        local member = MemberOf(sender, channel)
        if not member then return end
        local _, days = repo.Summary()
        for day, count, sum in (fields[1] or ""):gmatch("(%d+):(%d+):(%d+)") do
            day = tonumber(day)
            local own = days[day]
            local isSame = own and own.count == tonumber(count) and own.sum == tonumber(sum)
            if not isSame and #tostring(day) <= 6 and day * 86400 <= calendar.Now() then
                QueueBulk(sender, WireFormat.Encode("GET", day))
            end
        end
    end)

    messages.Handle("GET", function(fields, sender, channel)
        local day = WireFormat.ReadNumber(fields[1], 99999)
        if not day or not MemberOf(sender, channel) or not IsAllowed(sender .. day) then return end
        for _, event in ipairs(repo.EventsOfDay(day)) do
            QueueBulk(sender, WireFormat.Encode("RE", event.author, event.time, event.number, event.kind, unpack(GuildBoard.Fields(event))))
        end
    end)

    messages.Handle("RE", function(fields, sender, channel)
        local member = MemberOf(sender, channel)
        if not member then return end
        local event = ReadEvent(fields[1] or "", fields[2], fields[3], fields[4], { unpack(fields, 5) })
        if event and repo.IsKept(event) and event.time <= calendar.Now() + MAX_CLOCK_DIFFERENCE then
            local result = Store(event, member.key)
            if result == "new" or result == "waiting" then member.pullPause = PULL_PAUSE end
        end
    end)

    bus.Subscribe(ns.Events.SETTING_CHANGED, function(setting)
        if setting == "shareGuild" then
            StartOver()
            sync.Tick()
            PublishStatus()
        end
    end)
    bus.Subscribe(ns.Events.LOGGING_STATE_CHANGED, PublishStatus)

    return sync
end
