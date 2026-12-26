-- GrudgeHyper Services/PactSyncService.lua
-- Keeps the copies of all pact members the same. Every message is a hidden whisper to one member. Members greet each
-- other after logging in and every few minutes; a greeting carries short numbers that show whether something differs.
-- What concerns the leaders counts at once from the founder, otherwise when two members say the same.
local _, ns = ...

local L = ns.L
local WireFormat, PactBoard = ns.WireFormat, ns.PactBoard
local PREFIX = "PACT"
local GREET_SECONDS, ONLINE_SECONDS = 300, 660
local ASK_SECONDS, MAX_ASKED = 20, 2     -- so many members are asked for their copy at once
local OUTSIDER_SECONDS = 60
local MAX_VOTES = 200
local PROBE_SECONDS = 10                 -- between two members who are only asked whether they are online
local RECENT_SECONDS = 900               -- members heard so lately are probably still online
local LIST_SECONDS = 30                  -- a list of online members belongs to a question that is not older
local END_SECONDS = 600                  -- two members must agree within this time that the pact is over

--- deps: messages, pactRepo, guildRoster, units, calendar, clock, bus, log
function ns.CreatePactSyncService(deps)
    local messages, repo, units = deps.messages, deps.pactRepo, deps.units
    local calendar, clock, bus, log = deps.calendar, deps.clock, deps.bus, deps.log
    local heard = {}            -- member key -> time of their last message this session
    local greeted = false       -- everybody was greeted since logging in
    local greetedAt = 0
    local parts, votes, asked, told, ended = {}, {}, {}, {}, {}
    local joining               -- { id, from, name, namedAt }: the user accepted and waits for the list of members
    local probe                 -- { members } still to be asked whether they are online
    local listFrom              -- { key, at }: the member who was asked who else is online. false: nobody yet
    local removals = {}         -- times when the founder removed a player
    local onArrival = function() end
    local targetDigest = function() return 0 end
    local heldVersions = function() return 0, 0, 0, 0, 0 end
    local ownStats = function() return { kills = 0, told = 0, helped = 0 } end
    local onOffline = function() end
    local sync = {}
    local SendGreeting          -- completed below

    local function Changed(what) bus.Publish(ns.Events.PACT_CHANGED, what) end
    local function Say(text) log.Print(text) end
    sync.Say = Say

    -- Questions ------------------------------------------------------------------------------------

    --- Members, leaders first, or an empty list without a pact. Also when an empty co-founder's place is filled.
    function sync.Members()
        local pact = repo.Pact()
        if not pact then return {} end
        local list, _, filledAt = PactBoard.Members(pact.records, calendar.Now())
        return list, filledAt
    end

    function sync.Member(key)
        for _, member in ipairs(sync.Members()) do
            if member.key == key then return member end
        end
        return nil
    end

    function sync.Own() return sync.Member(repo.OwnKey()) end
    function sync.IsLeader(member) return member ~= nil and member.role ~= "M" end

    function sync.IsOnline(key)
        if key == repo.OwnKey() then return true end
        return heard[key] ~= nil and clock.Now() - heard[key] < ONLINE_SECONDS
    end

    --- Members other than the user who seem to be online.
    function sync.OnlineCount()
        local count = 0
        for _, member in ipairs(sync.Members()) do
            if member.key ~= repo.OwnKey() and sync.IsOnline(member.key) then count = count + 1 end
        end
        return count
    end

    -- Sending --------------------------------------------------------------------------------------

    --- Whispers one message to a player. Returns whether it was accepted.
    function sync.Send(name, kind, ...)
        local text, key = WireFormat.Encode(PREFIX .. kind, ...), repo.Canonical(name)
        return text ~= nil and messages.Whisper(name, text, function(status)
            if status == "offline" and heard[key] then
                heard[key] = nil
                log.Trace("pact: %s is offline", log.Name(name))
                Changed("online")
            end
            if status == "offline" then onOffline(key) end
        end)
    end
    --- fn(key): a message was for a player who is not online.
    function sync.OnOffline(fn) onOffline = fn end

    --- To every member who is online. False when nothing can be sent right now.
    function sync.Broadcast(kind, ...)
        if messages.BlockReason() or not repo.Pact() then return false end
        for _, member in ipairs(sync.Members()) do
            if member.key ~= repo.OwnKey() and sync.IsOnline(member.key) then sync.Send(member.name, kind, ...) end
        end
        return true
    end

    --- Marks a player as online who wrote outside of the pact's own messages.
    function sync.Hear(name)
        local key, pact = repo.Canonical(name), repo.Pact()
        local isNew = not sync.IsOnline(key)
        heard[key] = clock.Now()
        if isNew then log.Trace("pact: %s is online", log.Name(name)) end
        if pact and pact.records[key] then pact.lastSeen[key] = calendar.Now() end
        if isNew then Changed("online") end
    end

    --- fn(fields, member) for a message of another member.
    function sync.Handle(kind, fn)
        messages.Handle(PREFIX .. kind, function(fields, sender, channel)
            if channel ~= "WHISPER" then return end
            local member = sync.Member(repo.Canonical(sender))
            if not member or member.key == repo.OwnKey() or not sync.Own() then
                return log.Trace("pact: %s of %s ignored, %s", kind, log.Name(sender), repo.Pact() and "not a member as far as the user knows" or "the user has no pact")
            end
            sync.Hear(sender)
            fn(fields, member)
        end)
    end

    --- fn(fields, sender) for a message of anybody.
    function sync.HandleAnybody(kind, fn)
        messages.Handle(PREFIX .. kind, function(fields, sender, channel)
            if channel == "WHISPER" and ns.GuildBoard.ReadName(sender)
                and repo.Canonical(sender) ~= repo.OwnKey() then
                fn(fields, sender)
            end
        end)
    end

    -- Whether at least two members said the same.
    local function IsAgreed(text, member)
        if ns.Util.Count(votes) >= MAX_VOTES then votes = {} end
        votes[text] = votes[text] or {}
        votes[text][member.key] = true
        return ns.Util.Count(votes[text]) >= 2
    end

    --- Whether something counts that a member passed on: at once from the founder, or once two members said it.
    function sync.IsConfirmed(text, member) return member.role == "F" or IsAgreed(text, member) end

    messages.AddAcquaintance(function(name) return sync.Member(repo.Canonical(name)) ~= nil end)

    -- The pact ends ----------------------------------------------------------------------------------

    local function Forget()
        parts, votes, asked, told, ended, removals = {}, {}, {}, {}, {}, {}
        joining, probe, listFrom = nil, nil, nil
    end

    -- how: "left" or "over"
    local function Finish(how, text)
        local pact = repo.Pact()
        if not pact then return end
        log.Trace("pact: ended for the user (%s), members=%d", how, #sync.Members())
        repo.Remember(pact.id, how)
        repo.Save(nil)
        Forget()
        if text then Say(text) end
        Changed("ended")
    end

    -- After every change of the records: is the user still in, and are there enough players?
    local function Judge()
        if not repo.Pact() then return false end
        if not sync.Own() then
            Finish("left", L("You're no longer in your pact."))
            return false
        elseif #sync.Members() < PactBoard.MIN then
            Finish("over", L("Your pact has fewer than %d players and is disbanded.", PactBoard.MIN))
            return false
        end
        return true
    end

    --- One member says that the pact is over. It ends when two say so, one of them a leader.
    local function Claim(member)
        local now, count, hasLeader = clock.Now(), 0, false
        ended[member.key] = now
        for key, at in pairs(ended) do
            local other = sync.Member(key)
            if other and now - at < END_SECONDS then
                count, hasLeader = count + 1, hasLeader or sync.IsLeader(other)
            end
        end
        log.Trace("pact: %s says that it is over, agreeing=%d, a leader among them=%s", log.Name(member.name), count, hasLeader)
        if count >= 2 and hasLeader then Finish("over", L("Your pact is disbanded.")) end
    end

    --- The user agrees that the pact ends.
    function sync.ClaimEnd()
        local pact = repo.Pact()
        if pact and sync.Broadcast("END", pact.id) then Claim(sync.Own()) end
    end

    -- Records -----------------------------------------------------------------------------------------

    local function SendName(name)
        local pact = repo.Pact()
        if pact.name then sync.Send(name, "NAME", pact.id, pact.name, pact.namedAt) end
    end

    --- Sends records to one player; without a list, all of them and the pact's name, which comes first.
    function sync.SendRecords(name, list)
        local pact = repo.Pact()
        if not pact then return end
        if not list then SendName(name) end
        list = list or PactBoard.Kept(pact.records, calendar.Now())
        local packs, current = {}, {}
        for _, record in ipairs(list) do
            local text = PactBoard.WriteRecord(record)
            current[#current + 1] = text
            if #current > 5 or not WireFormat.Encode(PREFIX .. "MEN", pact.id, 99, 99, unpack(current)) then
                current[#current] = nil
                packs[#packs + 1], current = current, { text }
            end
        end
        if #current > 0 then packs[#packs + 1] = current end
        for i, pack in ipairs(packs) do sync.Send(name, "MEN", pact.id, i, #packs, unpack(pack)) end
    end

    local function Announce(before, after)
        local old, new = {}, {}
        for _, member in ipairs(before) do old[member.key] = member end
        for _, member in ipairs(after) do
            new[member.key] = true
            local previous, isOwn = old[member.key], member.key == repo.OwnKey()
            if not previous then
                if not isOwn then Say(L("%s joined your pact.", member.name)) end
            elseif previous.role ~= member.role and member.role ~= "M" then
                local isFounder = member.role == "F"
                Say(isOwn and (isFounder and L("You're now the founder of your pact.") or L("You're now a co-founder of your pact."))
                    or L.Format(isFounder and L("%s is now the founder of your pact.") or L("%s is now a co-founder of your pact."), member.name))
            end
        end
        for _, member in ipairs(before) do
            if not new[member.key] and member.key ~= repo.OwnKey() then Say(L("%s is no longer in your pact.", member.name)) end
        end
    end

    -- Takes over records and tells what changed.
    local function Merge(list)
        local pact, before, isNew = repo.Pact(), sync.Members(), false
        for _, record in ipairs(list) do
            if PactBoard.Wins(record, pact.records[record.key]) then
                log.Trace("pact: record of %s changed, role %s -> %s (small letters: left)", log.Name(record.name), pact.records[record.key] and pact.records[record.key].role or "none", record.role)
                pact.records[record.key], isNew = record, true
                if not PactBoard.IsActive(record) then pact.targets[record.key] = nil end
            end
        end
        if not isNew then return end
        Announce(before, sync.Members())
        if not Judge() then return end
        -- Somebody who joined just now is online. The greeting gives them the user's targets.
        for _, record in ipairs(list) do
            local isRecent = PactBoard.IsActive(record) and calendar.Now() - record.joinedAt <= PactBoard.CLOCK_TOLERANCE
            if isRecent and record.key ~= repo.OwnKey() and not sync.IsOnline(record.key) and sync.Member(record.key) then
                sync.Hear(record.name)
                SendGreeting(record, true)
            end
        end
        Changed("members")
    end

    --- The user's own change of one or more players. Everybody online gets it, also players it removes.
    function sync.Write(changes)
        local pact, now, list, names = repo.Pact(), calendar.Now(), {}, {}
        for i, change in ipairs(changes) do
            local known = pact.records[change.key]
            list[i] = {
                key = change.key, name = change.name, class = change.class, role = change.role,
                joinedAt = change.joinedAt or now, at = math.max(now, known and known.at + 1 or 0),
            }
            names[change.key] = change.name
        end
        for _, member in ipairs(sync.Members()) do names[member.key] = member.name end
        for key, name in pairs(names) do
            if key ~= repo.OwnKey() and sync.IsOnline(key) then sync.SendRecords(name, list) end
        end
        Merge(list)
    end

    --- The user leaves.
    function sync.Leave()
        local pact, own = repo.Pact(), sync.Own()
        if not own then return end
        local record = pact.records[own.key]
        local left = { key = own.key, name = own.name, class = own.class, role = own.role:lower(), joinedAt = own.joinedAt,
            at = math.max(calendar.Now(), record.at + 1) }
        for _, member in ipairs(sync.Members()) do
            if member.key ~= own.key and sync.IsOnline(member.key) then sync.SendRecords(member.name, { left }) end
        end
        Finish("left", L("You left your pact."))
    end

    --- Starts a pact with these records.
    function sync.Begin(id, list, name, namedAt)
        local pact = repo.New(id)
        pact.name, pact.namedAt = name, name and namedAt
        for _, record in ipairs(list) do pact.records[record.key] = record end
        Forget()
        repo.Forget(id)
        repo.Save(pact)
        greeted = true
        Changed("members")
    end

    --- The founder names the pact.
    function sync.SetName(name)
        local pact, own = repo.Pact(), sync.Own()
        if not own or own.role ~= "F" then return end
        pact.name, pact.namedAt = name, math.max(calendar.Now(), (pact.namedAt or 0) + 1)
        sync.Broadcast("NAME", pact.id, pact.name, pact.namedAt)
        Changed("members")
    end

    -- The name goes to members only. Like records, it counts at once from the founder, otherwise when two say the same.
    sync.HandleAnybody("NAME", function(fields, sender)
        local id, name, at = fields[1], PactBoard.ReadPactName(fields[2]), PactBoard.ReadTime(fields[3])
        local pact, key = repo.Pact(), repo.Canonical(sender)
        if not id or not name or not at or at > calendar.Now() + PactBoard.CLOCK_TOLERANCE then return end
        if not pact and sync.IsJoining() == id and joining.from == key then
            joining.name, joining.namedAt = name, at
            return
        end
        local member = pact and pact.id == id and sync.Member(key)
        if not member or name == pact.name and at == pact.namedAt or at < (pact.namedAt or 0) then return end
        if not pact.name or sync.IsConfirmed("NAME;" .. at .. ";" .. name, member) then
            if name ~= pact.name then Say(L("Your pact is now called |cffcfa6ff%s|r.", name)) end
            pact.name, pact.namedAt = name, at
            Changed("members")
        end
    end)

    --- The user accepted an invitation: the inviter sends the list of members next.
    function sync.Expect(id, from) joining = id and { id = id, from = repo.Canonical(from), at = clock.Now() } or nil end
    function sync.IsJoining()
        return joining ~= nil and clock.Now() - joining.at < PactBoard.INVITE_SECONDS and joining.id or nil
    end

    -- Whether a record from another member counts at once. Leaders decide about members, everybody about leaving, and
    -- the founder about everything.
    local function MayWrite(member, record, known)
        if member.role == "F" then return true end
        if record.key == member.key then return not PactBoard.IsActive(record) or record.role == member.role end
        local isPlain = record.role:upper() == "M" and (not known or known.role:upper() == "M")
        return member.role == "C" and isPlain
    end

    -- Whether a record takes another player out of the pact.
    local function IsRemoval(member, record)
        return record.key ~= member.key and not PactBoard.IsActive(record) and sync.Member(record.key) ~= nil
    end

    -- Whether the founder removes more players within an hour than they may alone.
    local function IsMassRemoval(member, list)
        if member.role ~= "F" then return false end
        local now, count = clock.Now(), 0
        for i = #removals, 1, -1 do
            if now - removals[i] >= PactBoard.REMOVAL_SECONDS then table.remove(removals, i) end
        end
        for _, record in ipairs(list) do if IsRemoval(member, record) then count = count + 1 end end
        return count > 0 and #removals + count > PactBoard.FREE_REMOVALS
    end

    local function Receive(sender, id, list)
        local pact, key = repo.Pact(), repo.Canonical(sender)
        if not pact and sync.IsJoining() == id and joining.from == key then
            local now, records = calendar.Now(), {}
            for _, record in ipairs(list) do records[record.key] = record end
            local own = records[repo.OwnKey()]
            if own and PactBoard.IsActive(own) and #PactBoard.Members(records, now) >= PactBoard.MIN then
                sync.Begin(id, list, joining.name, joining.namedAt)
                local name = repo.Pact().name
                local others = ns.Util.CountOf(#sync.Members() - 1, "other player")
                Say(name and L("You're now in the pact |cffcfa6ff%s|r with %s.", name, others) or L("You're now in a pact with %s.", others))
                sync.Greet(true)
            else
                log.Trace("pact: joining failed, the user is in the list=%s, records=%d", own ~= nil, #list)
            end
            return
        end
        local member = pact and pact.id == id and sync.Member(key)
        if not member then return end
        local accepted, needsConsent = {}, IsMassRemoval(member, list)
        for _, record in ipairs(list) do
            local known = pact.records[record.key]
            local text, isRemoval = PactBoard.WriteRecord(record), IsRemoval(member, record)
            if PactBoard.Wins(record, known) and (isRemoval and needsConsent and IsAgreed(text, member)
                or not (isRemoval and needsConsent) and (MayWrite(member, record, known) or IsAgreed(text, member))) then
                accepted[#accepted + 1] = record
                if isRemoval and member.role == "F" then removals[#removals + 1] = clock.Now() end
            end
        end
        log.Trace("pact: received %d records of %s, taken over=%d, needs a second member=%s", #list, log.Name(sender), #accepted, needsConsent)
        Merge(accepted)
    end

    sync.HandleAnybody("MEN", function(fields, sender)
        local id, part, count = fields[1], WireFormat.ReadNumber(fields[2], 99), WireFormat.ReadNumber(fields[3], 99)
        local key, now = repo.Canonical(sender), calendar.Now()
        if not id or not part or not count or part < 1 or part > count then return end
        if sync.Member(key) then sync.Hear(sender) end
        if part == 1 then parts[key] = { id = id, count = count, next = 1, list = {} } end
        local pack = parts[key]
        if not pack or pack.id ~= id or pack.count ~= count or pack.next ~= part then return end
        pack.next = part + 1
        for i = 4, #fields do
            local record = PactBoard.ReadRecord(fields[i], repo.Canonical, now)
            if record then pack.list[#pack.list + 1] = record end
        end
        if part == count then
            parts[key] = nil
            Receive(sender, id, pack.list)
        end
    end)

    -- Greetings ---------------------------------------------------------------------------------------

    function SendGreeting(member, isAnswerWanted)
        local pact, now = repo.Pact(), calendar.Now()
        local stats, versions = ownStats(), { heldVersions(member.key) }
        sync.Send(member.name, "HI", pact.id, PactBoard.RecordDigest(pact.records, now, pact.name), targetDigest(), isAnswerWanted and 1 or 0,
            versions[1], versions[2], versions[3], versions[4], versions[5], stats.points or "-", stats.kills, stats.told .. ":" .. stats.helped)
    end

    -- Who is probably online: members heard lately, and those whom the guild or the friends list shows.
    local function IsLikelyOnline(member)
        local seen = repo.Pact().lastSeen[member.key]
        return sync.IsOnline(member.key) or seen ~= nil and calendar.Now() - seen < RECENT_SECONDS
            or deps.guildRoster.IsOnline(member.key) == true or units.IsFriendOnline(member.name) == true
    end

    -- Members about whom nothing is known are asked one after the other. The first one who answers knows the others.
    local function Probe(current)
        if probe ~= current then return end
        if not messages.BlockReason() then
            local member
            repeat member = table.remove(current, 1) until not member or sync.Member(member.key) and not sync.IsOnline(member.key)
            if not member then
                probe = nil
                return
            end
            SendGreeting(member, true)
        end
        clock.After(PROBE_SECONDS, function() Probe(current) end)
    end

    --- Greets members. isStart: after logging in, nobody knows yet who is online. Later only those who are.
    function sync.Greet(isStart)
        if not repo.Pact() or messages.BlockReason() then return false end
        greetedAt = clock.Now()
        local unknown, seen = {}, repo.Pact().lastSeen
        for _, member in ipairs(sync.Members()) do
            if member.key ~= repo.OwnKey() then
                if sync.IsOnline(member.key) or isStart and IsLikelyOnline(member) then
                    SendGreeting(member, isStart)
                elseif isStart and deps.guildRoster.IsOnline(member.key) ~= false then
                    unknown[#unknown + 1] = member
                end
            end
        end
        if isStart then
            table.sort(unknown, function(a, b)
                local first, second = seen[a.key] or 0, seen[b.key] or 0
                if first ~= second then return first > second end
                return a.key < b.key
            end)
            probe, listFrom = unknown, false
            Probe(unknown)
        end
        return true
    end

    -- Tells a member who just logged in who else is online, and whether the user knows for sure.
    local function SendOnline(member)
        local names = {}
        local function Flush()
            sync.Send(member.name, "ON", probe == nil and greeted and 1 or 0, unpack(names))
            names = {}
        end
        for _, other in ipairs(sync.Members()) do
            if other.key ~= member.key and other.key ~= repo.OwnKey() and sync.IsOnline(other.key) then names[#names + 1] = other.name end
            if #names == 4 then Flush() end
        end
        Flush()
    end

    sync.Handle("ON", function(fields, member)
        if not listFrom or listFrom.key ~= member.key or clock.Now() - listFrom.at > LIST_SECONDS then return end
        for i = 2, #fields do
            local other = sync.Member(repo.Canonical(fields[i]))
            if other and other.key ~= repo.OwnKey() and not sync.IsOnline(other.key) then SendGreeting(other, true) end
        end
        if fields[1] == "1" then probe = nil end
    end)

    -- Asks for a copy, at most two members at once. what: R (records) or T (targets)
    local function Ask(member, what)
        local now = clock.Now()
        local recent = asked[what]
        if not recent or now - recent.at >= ASK_SECONDS then
            recent = { at = now, count = 0 }
            asked[what] = recent
        end
        log.Trace("pact: %s of %s differ from the user's, asking for them=%s", what == "R" and "members" or "targets", log.Name(member.name), recent.count < MAX_ASKED)
        if recent.count < MAX_ASKED then
            recent.count = recent.count + 1
            sync.Send(member.name, "GET", what)
        end
    end

    local onVersions = function() end
    sync.HandleAnybody("HI", function(fields, sender)
        local pact, key, id = repo.Pact(), repo.Canonical(sender), fields[1]
        local now = clock.Now()
        if not id or not id:find("^%d+%-%d+$") then return end
        if not pact or pact.id ~= id then
            if told[key] and now - told[key] < OUTSIDER_SECONDS then return end
            told[key] = now
            local how = repo.HowItEnded(id) or pact and "left"
            log.Trace("pact: greeting of %s is for a pact the user is not in, known end=%s", log.Name(sender), how)
            if how == "over" then
                sync.Send(sender, "END", id)
            elseif how then
                sync.Send(sender, "OUT", id)
            elseif sync.IsJoining() ~= id then
                bus.Publish(ns.Events.PACT_ASKED, { kind = "R", id = id, from = sender })
            end
            return
        end
        local member = sync.Member(key)
        if not member then
            log.Trace("pact: greeting of %s, who is no member as far as the user knows", log.Name(sender))
            -- Somebody who was removed while they were away.
            if pact.records[key] and not (told[key] and now - told[key] < OUTSIDER_SECONDS) then
                told[key] = now
                sync.SendRecords(sender)
            end
            return
        end
        sync.Hear(sender)
        if fields[4] == "1" then
            SendGreeting(member, false)
            onArrival(member)
        end
        if listFrom == false then
            listFrom = { key = key, at = now }
            sync.Send(sender, "GET", "O")
        end
        if WireFormat.ReadNumber(fields[2], 999999999) ~= PactBoard.RecordDigest(pact.records, calendar.Now(), pact.name) then Ask(member, "R") end
        pact.stats[key] = PactBoard.ReadStats(fields[10], fields[11], fields[12]) or pact.stats[key]
        onVersions(member, { unpack(fields, 5, 9) })
        if WireFormat.ReadNumber(fields[3], 999999999) ~= targetDigest() then Ask(member, "T") end
    end)

    local onAsked = function() end
    sync.Handle("GET", function(fields, member)
        if fields[1] == "R" then sync.SendRecords(member.name) elseif fields[1] == "T" then onAsked(member) elseif fields[1] == "O" then SendOnline(member) end
    end)

    sync.HandleAnybody("END", function(fields, sender)
        local pact, member = repo.Pact(), sync.Member(repo.Canonical(sender))
        if not pact or pact.id ~= fields[1] or not member then return end
        bus.Publish(ns.Events.PACT_ASKED, { kind = "E", id = pact.id, from = sender })
        Claim(member)
    end)

    -- A player who is no longer in this pact, but did not tell everybody.
    sync.Handle("OUT", function(fields, member)
        local pact = repo.Pact()
        if pact.id ~= fields[1] then return end
        local known = pact.records[member.key]
        Merge({ { key = member.key, name = member.name, class = member.class, role = member.role:lower(), joinedAt = member.joinedAt,
            at = math.max(calendar.Now(), known.at + 1) } })
    end)

    --- What PactTargetService adds to greetings: digest() of all targets, versions(memberKey) of the slots of one member
    --- that the user holds, onVersions(member, versions) and onAsked(member).
    function sync.Attach(links)
        targetDigest, heldVersions, onVersions, onAsked = links.digest, links.versions, links.onVersions, links.onAsked
    end

    --- fn(member) runs when a member just logged in.
    function sync.OnArrival(fn) onArrival = fn end

    --- fn() returns what the user tells about themselves: { points, kills, told, helped }.
    function sync.AttachStats(fn) ownStats = fn end

    --- Every minute.
    function sync.Tick()
        local pact = repo.Pact()
        if not pact or not Judge() then return end
        local silence = clock.Now() - greetedAt
        if not greeted or silence >= ONLINE_SECONDS then
            -- After logging in or a long time in a dungeon, nobody knows any more who is online.
            greeted = sync.Greet(true)
        elseif silence >= GREET_SECONDS then
            sync.Greet(false)
        end
        -- Roles that follow from the rules are written down by the player who got them, extra players by the founder. A new
        -- founder comes first: until then a new co-founder would look like a candidate for the founder's place.
        local own, _, beyond = sync.Own(), PactBoard.Members(pact.records, calendar.Now())
        local hasFounder = pact.records[sync.Members()[1].key].role == "F"
        if own.role ~= pact.records[own.key].role and (own.role == "F" or own.role == "C" and hasFounder) then
            sync.Write({ { key = own.key, name = own.name, class = own.class, role = own.role, joinedAt = own.joinedAt } })
        end
        if own.role == "F" and #beyond > 0 then
            local changes = {}
            for i, record in ipairs(beyond) do
                changes[i] = { key = record.key, name = record.name, class = record.class, role = "m", joinedAt = record.joinedAt }
            end
            sync.Write(changes)
        end
        Changed("online")
    end

    bus.Subscribe(ns.Events.DATA_RESET, function()
        Forget()
        heard = {}
        Changed("ended")
    end, 20)

    return sync
end
