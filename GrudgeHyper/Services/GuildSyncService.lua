-- GrudgeHyper Services/GuildSyncService.lua
-- Sends the guild's events to every member who is online: an event goes to the guild and counts once 3 other members
-- answered that they stored it. Whoever was away gets it later, see Services/GuildHistoryService.lua. Every member also
-- sends a sign of life every few minutes, with a checksum of what they have.
-- The game only delivers guild messages from guild members and attaches the sender's name, so that is trusted.
local _, ns = ...

local L = ns.L
local GuildBoard, WireFormat = ns.GuildBoard, ns.WireFormat
local HELLO_SECONDS, MAX_HELLO_SECONDS = 120, 300 -- between two signs of life, in a small and in a big guild
local SMALL_GUILD, BIG_GUILD = 20, 60        -- members with the addon who are online
local NEWCOMER_ANSWERS = 10                  -- about as many members greet a newcomer at once
local STORE_SECONDS = 30
local ANSWER_DELAY = 3                       -- answers are spread, so most members can stay silent
local MAX_CLOCK_DIFFERENCE = 120
local ECHO_SECONDS, RETRY_SECONDS = 10, 20   -- the game delivers the user's own guild messages to them as well
local FULL_GREETING_EVERY = 5                -- points are only sent when they changed, and with every fifth sign of life

--- deps: messages, guildRepo, calendar, identity, units, settings, clock, bus, log
function ns.CreateGuildSyncService(deps)
    local messages, repo, calendar = deps.messages, deps.guildRepo, deps.calendar
    local identity, units, settings = deps.identity, deps.units, deps.settings
    local clock, bus, log = deps.clock, deps.bus, deps.log
    local members = {}  -- canonical name -> { key, name, heardAt, rules }
    local pending = {}  -- event ID -> { event, stored, count, isOwn, onDone }
    local number, guildName, lastHelloAt, wasShown = 0, nil, nil, nil
    local echoAt, unheard, isRetrying = nil, 0, false -- unheard: signs of life in a row that never came back
    local lastGreeting, greetingsLeft = nil, 0
    local wasToldRules = false
    local awaySeconds = 2 * HELLO_SECONDS + 40
    local liveChecks = {} -- kind -> fn(event)
    local greeting, onGreeting, onHello, onStartOver, onArrival = function() end, function() end, function() end, function() end, function() end
    local sync = {}

    local function OwnKey() return identity.Canonical(units.OwnFullName()) end

    function sync.IsSharing()
        return settings.Get("shareGuild") == true
    end

    -- An event for the log: what it is and whose.
    local function About(event) return event.kind .. " of " .. log.Name(event.author) .. " (" .. event.time .. ":" .. event.number .. ")" end

    -- Own nominations and kills on their way are reported as not stored.
    local function StartOver()
        local dropped = pending
        members, pending, lastHelloAt, echoAt, unheard, lastGreeting = {}, {}, nil, nil, 0, nil
        onStartOver()
        for _, entry in pairs(dropped) do
            if entry.onDone then entry.onDone(false, 0, entry.event) end
        end
    end

    -- Forgets the members of a guild the user has left.
    local function IsReady()
        local reason = not sync.IsSharing() and "sharing is off" or not repo.Store() and "not in a guild, or the guild is not known yet" or nil
        log.State("guild ready", "guild sharing: %s", reason or "ready")
        if reason then return false end
        if guildName ~= repo.GuildName() then
            guildName = repo.GuildName()
            StartOver()
        end
        return true
    end

    sync.IsReady = IsReady

    -- Availability ---------------------------------------------------------------------------------

    -- Longer in a big guild, so its members don't receive more messages than those of a small one.
    local function HelloSeconds(count)
        local share = math.max(0, math.min(1, (count - SMALL_GUILD) / (BIG_GUILD - SMALL_GUILD)))
        return HELLO_SECONDS + math.floor(share * (MAX_HELLO_SECONDS - HELLO_SECONDS) / 60 + 0.5) * 60
    end

    -- A member is available until two signs of life are missing.
    local function IsAvailable(member, now)
        return now - member.heardAt <= awaySeconds
    end

    --- Other members who can store events right now.
    function sync.Available()
        local count, now = 0, clock.Now()
        for _, member in pairs(members) do
            if IsAvailable(member, now) then count = count + 1 end
        end
        return count
    end

    --- Whether a member, by canonical name, is available now.
    function sync.IsAvailable(key) return members[key] ~= nil and IsAvailable(members[key], clock.Now()) end

    --- Whether the user's own guild messages don't come back, as far as the addon can tell.
    function sync.IsUnheard() return unheard >= 2 end

    --- Whether some guildmates use a version with newer rules.
    function sync.IsOutdated()
        for key, member in pairs(members) do
            if sync.IsAvailable(key) and (member.rules or 0) > GuildBoard.RULES_VERSION then return true end
        end
        return false
    end

    --- isOpen, available members, reason when nothing can be sent at all
    function sync.Status()
        local count = sync.Available()
        local reason = messages.BlockReason()
        return count >= GuildBoard.REQUIRED_COPIES and not reason, count, reason
    end

    --- Why an event was not stored, as a sentence. copies: members who did store it.
    function sync.MissingText(copies)
        if sync.IsUnheard() then
            return L("The game doesn't seem to deliver your guild messages right now, so nobody can record this. Some players have this problem.")
        end
        return L("Not enough guildmates online to record this (%d of %d).", copies, GuildBoard.REQUIRED_COPIES)
    end

    local function PublishStatus()
        local isOpen, count, reason = sync.Status()
        local shown = tostring(isOpen) .. count .. tostring(reason) .. tostring(sync.IsUnheard()) .. tostring(sync.IsOutdated())
        if shown ~= wasShown then
            wasShown = shown
            log.State("guild status", "guild: %d members available (%d needed), paused=%s, own messages come back=%s, newer rules seen=%s", count,
                GuildBoard.REQUIRED_COPIES, reason and log.Text(reason) or "no", not sync.IsUnheard(), sync.IsOutdated())
            bus.Publish(ns.Events.HUNT_STATUS_CHANGED, isOpen)
        end
    end

    -- A message on the guild channel proves that its sender is a member.
    local function Hear(sender)
        local key = identity.Canonical(sender)
        if identity.LooselySame(key, OwnKey()) then
            echoAt, unheard = clock.Now(), 0 -- the user's own message arrived
            return nil
        end
        local member = members[key]
        if not member then
            member = { key = key, name = sender }
            log.Trace("guild: %s has the addon", log.Name(sender))
            members[key] = member
        end
        member.heardAt = clock.Now()
        local store = repo.Store()
        store.seen[key], store.known[key] = calendar.Now(), store.known[key] or calendar.Now()
        PublishStatus()
        return member
    end

    -- Points and version, or nothing while everybody knows them already.
    local function GreetingFields(isFull)
        local fields = { greeting() }
        local text = table.concat(fields, ";")
        if not isFull and text == lastGreeting and greetingsLeft > 0 then
            greetingsLeft = greetingsLeft - 1
            return "="
        end
        lastGreeting, greetingsLeft = text, FULL_GREETING_EVERY - 1
        return unpack(fields)
    end

    -- isFirst: the user just arrived. isFull: somebody else did.
    local function SayHello(isFirst, isFull)
        local total, sentAt = repo.Summary(), clock.Now()
        lastHelloAt = sentAt
        messages.Guild(WireFormat.Encode("HI", isFirst and 1 or 0, total.count, GuildBoard.Digest(total), GuildBoard.RULES_VERSION,
            GreetingFields(isFirst or isFull)), function(status)
            if status ~= "sent" then return end
            sentAt = clock.Now()
            clock.After(ECHO_SECONDS, function()
                if echoAt and echoAt >= sentAt or not lastHelloAt or messages.BlockReason() then return end
                unheard = unheard + 1
                log.Trace("guild: the user's own greeting did not come back (%d in a row)", unheard)
                PublishStatus()
                if unheard == 1 and not isRetrying then
                    isRetrying = true
                    clock.After(RETRY_SECONDS, function()
                        isRetrying = false
                        if unheard == 1 and IsReady() and not messages.BlockReason() then SayHello(false, true) end
                    end)
                end
            end)
        end)
    end

    --- Once after login, and every minute.
    function sync.Tick()
        if not IsReady() then return end
        local pause = HelloSeconds(sync.Available())
        awaySeconds = 2 * pause + 40
        if not lastHelloAt or clock.Now() - lastHelloAt >= pause then
            if not messages.BlockReason() then SayHello(not lastHelloAt) end
        end
        PublishStatus()
    end

    -- Short-lived messages, which nobody stores --------------------------------------------------------

    --- Tells every member something. Returns whether it was accepted.
    function sync.Broadcast(kind, ...)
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

    --- fn(member, count, digest) runs with every sign of life of a member with the same rules.
    function sync.OnHello(fn) onHello = fn end

    --- fn(member) runs when a member just logged in.
    function sync.OnArrival(fn) onArrival = fn end

    --- fn() runs when the user changed the guild or the setting.
    function sync.OnStartOver(fn) onStartOver = fn end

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

    local function Store(event)
        local result = repo.Add(event)
        if result == "conflict" then log.Trace("guild event %s: two members have different content", About(event)) end
        if result == "new" then bus.Publish(ns.Events.GUILD_DATA_CHANGED) end
        return result
    end

    local function Finish(id, isStored)
        local entry = pending[id]
        pending[id] = nil
        log.Trace("guild event %s: %s, copies=%d of %d", entry.event and About(entry.event) or "that never arrived", isStored and "stored" or "not stored in time",
            entry.count, GuildBoard.REQUIRED_COPIES)
        if isStored and Store(entry.event) == "new" then
            bus.Publish(ns.Events.GUILD_EVENT_STORED, entry.event, entry.isOwn == true)
        end
        -- Others stored something that didn't reach the user. It will come later.
        if not isStored and (entry.count > 0 or entry.isOwn) and IsReady() then repo.Store().heard[id] = calendar.Now() end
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
    local function SendEvent(kind, fields, onDone)
        local board = repo.Board()
        if not board then return false, "noguild" end
        if not sync.IsSharing() then return false, "off" end
        number = number % 9999 + 1
        local event = GuildBoard.NewEvent(kind, units.OwnFullName(), OwnKey(), calendar.Now(), number, fields)
        if not event then return false, "invalid" end
        local reason, detail = Check(event)
        if reason then return false, reason, detail end
        if not IsReady() or not (sync.Status()) then return false, "closed", sync.Available() end
        local entry = Entry(event.id)
        entry.event, entry.isOwn, entry.onDone = event, true, onDone
        if not messages.Guild(EncodeEvent(event)) then
            pending[event.id] = nil
            return false, "closed", sync.Available()
        end
        return true
    end

    function sync.Send(kind, fields, onDone)
        local isSent, reason, detail = SendEvent(kind, fields, onDone)
        log.Trace("guild event %s of the user: %s", kind, isSent and "sent" or "not sent, reason=" .. tostring(reason))
        return isSent, reason, detail
    end

    --- Why an event could not be sent. reasons: texts of the caller's own rules.
    local function Explain(reason, reasons)
        if reason == "noguild" then return L("You need to be in a guild for this.") end
        if reason == "off" then return L("Guild sharing is off. You can turn it on in the Guild Vendetta tab.") end
        if reason == "closed" then
            local _, count, blocked = sync.Status()
            if blocked then return L("Guild features are paused: %s.", blocked) end
            return L("%s Try again later.", sync.MissingText(count))
        end
        return reasons[reason] or L("That didn't work. Please try again.")
    end

    --- Like Send, and says why when it fails. Returns whether it was sent.
    function sync.Try(kind, fields, say, reasons)
        local isSent, reason = sync.Send(kind, fields, function(isStored, copies)
            if not isStored then say(L("%s Try again later.", sync.MissingText(copies))) end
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

    function sync.ReadEvent(author, time, count, kind, fields)
        local at = time and time:match("^%d%d%d%d%d%d%d%d%d%d$") -- a server time has 10 digits
        return GuildBoard.NewEvent(kind, author, identity.Canonical(author), tonumber(at), WireFormat.ReadNumber(count, 9999), fields)
    end

    messages.Handle("EV", function(fields, sender, channel)
        if channel ~= "GUILD" or not IsReady() or not Hear(sender) then return end
        local event = sync.ReadEvent(sender, fields[1], fields[2], fields[3], { unpack(fields, 4) })
        if event and repo.Event(event.id) then return end
        local difference = event and event.time - calendar.Now() or 0
        local reason = not event and "not readable" or math.abs(difference) > MAX_CLOCK_DIFFERENCE and "its time is " .. difference .. " seconds away" or Check(event)
        if reason then
            log.Trace("guild event %s not accepted: %s", event and About(event) or "of " .. log.Name(sender), reason)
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
        if identity.LooselySame(authorKey, OwnKey()) then echoAt, unheard = clock.Now(), 0 end -- an answer to the user's own message
        if not repo.Event(id) then CountCopy(id, authorKey, member.key) end
    end)

    -- Signs of life --------------------------------------------------------------------------------

    messages.Handle("HI", function(fields, sender, channel)
        if channel ~= "GUILD" or not IsReady() then return end
        local member = Hear(sender)
        local count, digest = WireFormat.ReadNumber(fields[2], 99999), GuildBoard.ReadDigest(fields[3])
        if not member or not count or not digest then return end
        local rules, total = WireFormat.ReadNumber(fields[4], 9999) or 0, repo.Summary()
        if member.rules ~= rules then log.Trace("guild: %s uses rules %d, the user %d", log.Name(sender), rules, GuildBoard.RULES_VERSION) end
        member.rules = rules
        log.State("guild data " .. member.key, "guild: data of %s: %s", log.Name(sender),
            (count == total.count and digest == GuildBoard.Digest(total)) and "the same" or string.format("different, %d events, the user has %d", count, total.count))
        if fields[5] ~= "=" then onGreeting({ fields[5], fields[6], fields[7] }, member) end
        if member.rules > GuildBoard.RULES_VERSION and not wasToldRules then
            wasToldRules = true
            log.Print(L("Some of your guildmates use a newer version of GrudgeHyper with other rules. Please update, or your leaderboard will differ from theirs."))
        end
        if fields[1] == "1" then onArrival(member) end
        -- A newcomer learns who is here at once from some members, and from everybody else's next sign of life.
        if fields[1] == "1" and lastHelloAt and clock.Now() - lastHelloAt > 20 and math.random() <= NEWCOMER_ANSWERS / math.max(1, sync.Available()) then
            clock.After(math.random() * 10, function()
                if IsReady() and (not lastHelloAt or clock.Now() - lastHelloAt > 20) then SayHello(false, true) end
            end)
        end
        if member.rules == GuildBoard.RULES_VERSION then onHello(member, count, digest) end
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
        return messages.Whisper(member.name, WireFormat.Encode(kind, ...))
    end

    --- A member heard this session by canonical name: { key, name }, or nil.
    function sync.Member(key) return members[key] end

    --- Other members who are available now: { key, name }
    function sync.Members()
        local list, now = {}, clock.Now()
        for _, member in pairs(members) do
            if IsAvailable(member, now) then list[#list + 1] = member end
        end
        return list
    end

    messages.AddAcquaintance(function(name) return members[identity.Canonical(name)] ~= nil end)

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
