-- GrudgeHyper Services/PactService.lua
-- Founding a pact, invitations, roles and leaving, from the user's side. The rules are in Domain/PactBoard.lua, sending
-- and storing in Services/PactSyncService.lua. Nobody is ever added without clicking Accept.
local _, ns = ...

local L = ns.L
local PactBoard, GuildBoard, WireFormat = ns.PactBoard, ns.GuildBoard, ns.WireFormat
local MUTE_SECONDS = 600       -- after a refusal, that player cannot ask again for this long
local TICK_SECONDS = 5
local NO = {
    busy = L("%s is already in a pact, or was just asked to join one."), no = L("%s declined."),
    off = L("%s doesn't accept pact invitations."), full = L("The pact of %s is full."), cancel = L("%s took the invitation back."),
    offline = L("%s isn't online, or the name is wrong."),
}

--- deps: pactRepo, pactSync, identity, units, messages, settings, calendar, clock, bus, log
function ns.CreatePactService(deps)
    local repo, sync, units = deps.pactRepo, deps.pactSync, deps.units
    local messages, settings = deps.messages, deps.settings
    local calendar, clock, bus = deps.calendar, deps.clock, deps.bus
    local founding      -- { id, at, name, invited = { key -> { name, class, at, answer } } } while the user looks for co-founders
    local outgoing = {} -- key -> { name, id, at }: invitations to an existing pact
    local question      -- { kind, id, from, count, at }: what another player asked the user
    local muted = {}
    local claims = {}   -- pact ID -> { [player] = true }: who says that the user belongs to a pact the user doesn't know
    local removedAt = {} -- when the founder removed players
    local endAskedAt    -- the founder asked to disband
    local session, ticking = 0, false
    local pact = {}
    local Tick

    local Say = sync.Say
    local function Changed() bus.Publish(ns.Events.PACT_CHANGED, "invitations") end
    local function OwnClass() return units.Metadata("player") or "" end

    local function StartTicking()
        if not ticking then
            ticking = true
            clock.After(TICK_SECONDS, function() Tick() end)
        end
    end

    -- Questions ------------------------------------------------------------------------------------

    function pact.IsDemo() return repo.IsDemo() end
    function pact.Has() return repo.Pact() ~= nil end
    pact.Members, pact.Member, pact.Own, pact.IsLeader, pact.IsOnline = sync.Members, sync.Member, sync.Own, sync.IsLeader, sync.IsOnline

    --- When a member was heard last, or nil.
    function pact.LastSeen(key)
        local current = repo.Pact()
        return current and current.lastSeen[key]
    end

    --- The pact's name, known to its members only, or nil.
    function pact.Name() return repo.Pact() and repo.Pact().name end
    function pact.Tag() return repo.Pact() and PactBoard.Tag(repo.Pact().id) end

    --- The founder gives the pact another name.
    function pact.Rename(text)
        local name = PactBoard.ReadPactName(text)
        if not name then
            Say(pact.NAME_RULE)
        elseif name ~= pact.Name() then
            sync.SetName(name)
            Say(L("Your pact is now called |cffcfa6ff%s|r.", name))
        end
    end
    pact.NAME_RULE = L("A pact's name has %d to %d letters.", PactBoard.MIN_NAME, PactBoard.MAX_NAME)

    --- Whether a player is in the pact already, or was asked.
    function pact.IsTaken(key)
        return sync.Member(key) ~= nil or outgoing[key] ~= nil or founding ~= nil and founding.invited[key] ~= nil
    end

    --- The pact the user is founding: { name, left, invited = { { name, class, answer } } }, or nil.
    function pact.Founding()
        if not founding then return nil end
        local list = {}
        for key, entry in pairs(founding.invited) do
            list[#list + 1] = { key = key, name = entry.name, class = entry.class, answer = entry.answer, at = entry.at }
        end
        table.sort(list, function(a, b)
            if a.at ~= b.at then return a.at < b.at end
            return a.key < b.key
        end)
        return { name = founding.name, left = math.max(0, founding.at + PactBoard.INVITE_SECONDS - clock.Now()), invited = list }
    end

    --- Name of the player whose pact the user agreed to join, until it begins.
    function pact.WaitingFor() return not repo.Pact() and sync.IsJoining() and question and question.from or nil end

    --- What another player asked and the user has not answered: { kind, from, count, left }. kind: C (found a pact
    --- together), M (join one), R (return to one), D (disband), K (remove a member, whose name is count then).
    function pact.Question()
        if not question or question.isAnswered then return nil end
        return { kind = question.kind, from = question.from, count = question.count,
            left = math.max(0, question.at + PactBoard.INVITE_SECONDS - clock.Now()) }
    end

    messages.AddAcquaintance(function(name)
        local key = repo.Canonical(name)
        return not repo.IsDemo() and (pact.IsTaken(key) or question ~= nil and repo.Canonical(question.from) == key)
    end)

    -- Inviting -------------------------------------------------------------------------------------

    local function CountOutgoing()
        local count = 0
        for _ in pairs(outgoing) do count = count + 1 end
        return count
    end

    --- Whether the user may invite somebody now, or why not.
    function pact.CanInvite()
        if not repo.Pact() then
            if sync.IsJoining() then return false, L("You already agreed to join a pact.") end
            if founding and ns.Util.Count(founding.invited) >= PactBoard.CO_FOUNDERS then
                return false, L("You already asked two players. Wait for their answers, or cancel.")
            end
            return true
        end
        if not sync.IsLeader(sync.Own()) then return false, L("Only the founder and co-founders can invite players.") end
        if #sync.Members() + CountOutgoing() >= PactBoard.MAX then
            return false, L("A pact has room for %d players.", PactBoard.MAX)
        end
        return true
    end

    local function Refused(key, reason)
        local entry = founding and founding.invited[key] or outgoing[key]
        if not entry then return end
        if founding then founding.invited[key] = nil end
        outgoing[key] = nil
        Say(L.Format(NO[reason] or NO.no, entry.name))
        Changed()
    end

    -- The entry is known before, so an answer that the player is offline finds it.
    local function SendInvitation(entry, key, id, kind, count)
        local isAccepted = sync.Send(entry.name, "INV", id, kind, count, OwnClass())
        if not isAccepted then
            Say(L("The invitation couldn't be sent: %s.", messages.BlockReason() or L("too many messages are waiting")))
            return false
        end
        StartTicking()
        if pact.IsTaken(key) then Say(kind == "C" and L("You asked %s to found a pact with you.", entry.name) or L("You asked %s to join your pact.", entry.name)) end
        return true
    end

    --- Invites a player. Without a pact, they are asked to be a co-founder, and the first invitation needs the name of
    --- the new pact. Only from a click. Returns whether the invitation is on its way.
    function pact.Invite(name, class, pactName)
        local isAllowed, why = pact.CanInvite()
        local key = repo.Canonical(name)
        pactName = PactBoard.ReadPactName(pactName)
        if not isAllowed or not repo.Pact() and not founding and not pactName then
            Say(why or pact.NAME_RULE)
            return false
        elseif not GuildBoard.ReadName(name) or key == repo.OwnKey() then
            Say(L("Enter the full name of another player."))
            return false
        elseif pact.IsTaken(key) then
            Say(L("%s was already asked, or is in your pact.", name))
            return false
        end
        local entry = { name = name, class = class, at = clock.Now() }
        if repo.Pact() then
            entry.id = repo.Pact().id
            outgoing[key] = entry
            if not SendInvitation(entry, key, entry.id, "M", #sync.Members()) then outgoing[key] = nil end
        else
            founding = founding or {
                id = string.format("%d-%d", calendar.Now(), math.random(1000, 9999)), at = clock.Now(), name = pactName, invited = {},
            }
            founding.invited[key] = entry
            if not SendInvitation(entry, key, founding.id, "C", 1) then
                founding.invited[key] = nil
                if not next(founding.invited) then founding = nil end
            end
        end
        if repo.IsDemo() then pact.DemoAnswer(key) end
        Changed()
        return pact.IsTaken(key)
    end
    sync.OnOffline(function(key) Refused(key, "offline") end)

    function pact.CancelFounding(text)
        if not founding then return end
        for _, entry in pairs(founding.invited) do sync.Send(entry.name, "NO", founding.id, "cancel") end
        founding = nil
        Say(text or L("You stopped founding a pact."))
        Changed()
    end

    -- Both co-founders accepted.
    local function Found()
        local now, list = calendar.Now(), {}
        local ownName = units.OwnFullName()
        list[1] = { key = repo.OwnKey(), name = ownName, class = OwnClass(), role = "F", joinedAt = now, at = now }
        for key, entry in pairs(founding.invited) do
            list[#list + 1] = { key = key, name = entry.name, class = entry.class or "UNKNOWN", role = "C", joinedAt = now, at = now }
        end
        local id, name = founding.id, founding.name
        founding = nil
        sync.Begin(id, list, name, now)
        for i = 2, #list do
            sync.Hear(list[i].name)
            sync.SendRecords(list[i].name)
        end
        Say(L("Your pact is founded. You can invite more players on the Members page."))
        bus.Publish(ns.Events.TOAST, name, L("You and two others stand together."), { 0.72, 0.50, 1.00 }, "pact")
    end

    -- sender: the name as the game writes it. The user may have typed it differently.
    local function Accepted(key, class, sender)
        local current, asked = repo.Pact(), founding and founding.invited[key] or outgoing[key]
        if not asked then return end
        asked.name = sender or asked.name
        asked.class = class ~= "UNKNOWN" and class or asked.class
        if founding and founding.invited[key] then
            local entry, ready = founding.invited[key], 0
            entry.answer = "yes"
            for _, other in pairs(founding.invited) do if other.answer == "yes" then ready = ready + 1 end end
            Say(L("%s accepted.", entry.name))
            if ready >= PactBoard.CO_FOUNDERS then Found() else Changed() end
        elseif current and outgoing[key] then
            local entry = outgoing[key]
            outgoing[key] = nil
            if #sync.Members() >= PactBoard.MAX or not sync.IsLeader(sync.Own()) then
                sync.Send(entry.name, "NO", current.id, "full")
                return
            end
            sync.Write({ { key = key, name = entry.name, class = entry.class or "UNKNOWN", role = "M" } })
            sync.Hear(entry.name)
            sync.SendRecords(entry.name)
        end
    end

    -- An answer belongs to an invitation of the user.
    local function IsAsked(key, id)
        return founding and founding.id == id and founding.invited[key] ~= nil or outgoing[key] ~= nil and outgoing[key].id == id
    end

    sync.HandleAnybody("YES", function(fields, sender)
        local key = repo.Canonical(sender)
        if IsAsked(key, fields[1]) then Accepted(key, GuildBoard.ReadClass(fields[2]), sender) else sync.Send(sender, "NO", fields[1] or "", "cancel") end
    end)

    sync.HandleAnybody("NO", function(fields, sender)
        local key, reason = repo.Canonical(sender), fields[2]
        if IsAsked(key, fields[1]) then
            Refused(key, reason)
        elseif question and question.id == fields[1] and repo.Canonical(question.from) == key and not repo.Pact() then
            Say(L.Format(NO[reason] or NO.cancel, question.from))
            question = nil
            sync.Expect(nil)
            Changed()
        end
    end)

    -- Being asked ----------------------------------------------------------------------------------

    local ASKED = {
        C = L("%s asks you to found a pact together."), M = L("%s invites you to their pact."),
        R = L("%s says that you belong to their pact."), D = L("%s wants to disband your pact."),
        K = L("%s wants to remove another player from your pact and needs a co-founder to agree."),
    }

    local function Ask(kind, id, from, count)
        question = { kind = kind, id = id, from = from, count = count, at = clock.Now() }
        StartTicking()
        Say(L("%s You can answer in the window or in the Bloodbound tab.", L.Format(ASKED[kind], from)))
        Changed()
    end

    local function IsMuted(key) return muted[key] ~= nil and clock.Now() - muted[key] < MUTE_SECONDS end

    sync.HandleAnybody("INV", function(fields, sender)
        local id, kind, count = fields[1], fields[2], WireFormat.ReadNumber(fields[3], PactBoard.MAX)
        local key = repo.Canonical(sender)
        if not id or not id:find("^%d+%-%d+$") or #id > 20 or (kind ~= "C" and kind ~= "M") or not count or IsMuted(key) then return end
        if settings.Get("pactInvites") ~= true then
            sync.Send(sender, "NO", id, "off")
        elseif repo.Pact() or founding or sync.IsJoining() or pact.Question() then
            sync.Send(sender, "NO", id, "busy")
        else
            Ask(kind, id, sender, count)
        end
    end)

    -- Somebody says that the user belongs to a pact the user's data doesn't know. A stranger alone is not believed: it takes
    -- a second member, or a player the user has something to do with.
    local function IsBelieved(id, from)
        if settings.Get("pactInvites") ~= true then return false end
        if ns.Util.Count(claims) >= 20 and not claims[id] then claims = {} end
        claims[id] = claims[id] or {}
        claims[id][repo.Canonical(from)] = true
        return ns.Util.Count(claims[id]) >= 2 or messages.IsAcquainted(from)
    end

    bus.Subscribe(ns.Events.PACT_ASKED, function(request)
        if request.kind == "E" then
            -- A co-founder agrees to disband, as the founder asked.
            if endAskedAt and clock.Now() - endAskedAt < PactBoard.INVITE_SECONDS then
                endAskedAt = nil
                sync.ClaimEnd()
            end
        elseif not repo.Pact() and not founding and not pact.Question() and not IsMuted(repo.Canonical(request.from))
            and IsBelieved(request.id, request.from) then
            Ask("R", request.id, request.from, 0)
        end
    end)

    sync.Handle("ASK", function(fields, member)
        if member.role ~= "F" or not sync.IsLeader(sync.Own()) or pact.Question() or IsMuted(member.key) then return end
        local other = fields[1] == "K" and fields[2] and sync.Member(repo.Canonical(fields[2]))
        if fields[1] == "D" then
            Ask("D", repo.Pact().id, member.name, 0)
        elseif other and pact.CanRemove(other) then
            Ask("K", repo.Pact().id, member.name, other.name)
        end
    end)

    --- The user's answer. Only from a click.
    function pact.Answer(isYes)
        local asked = question
        if not pact.Question() then return end
        if repo.IsDemo() then
            question = nil
            Say(isYes and L("In a real invitation, you would join now.") or L("In a real invitation, they would learn that you declined."))
            Changed()
            return
        end
        asked.isAnswered = true
        if not isYes then
            muted[repo.Canonical(asked.from)] = clock.Now()
            question = nil
            if asked.kind == "R" then
                repo.Remember(asked.id, "left")
                sync.Send(asked.from, "OUT", asked.id)
            else
                sync.Send(asked.from, "NO", asked.id, "no")
            end
        elseif asked.kind == "D" then
            question = nil
            sync.ClaimEnd()
        elseif asked.kind == "K" then
            question = nil
            local member = sync.Member(repo.Canonical(asked.count))
            if member then pact.Remove(member) end
        else
            asked.at = clock.Now()
            sync.Expect(asked.id, asked.from)
            local isSent
            if asked.kind == "R" then
                isSent = sync.Send(asked.from, "GET", "R")
            else
                isSent = sync.Send(asked.from, "YES", asked.id, OwnClass())
            end
            if isSent then
                Say(L("You accepted. Waiting for %s...", asked.from))
                StartTicking()
            else
                question = nil
                sync.Expect(nil)
                Say(L("Your answer couldn't be sent. Ask them to invite you again."))
            end
        end
        Changed()
    end

    -- Roles ----------------------------------------------------------------------------------------

    --- Whether the user may remove this member.
    function pact.CanRemove(member)
        local own = sync.Own()
        if not own or not member or member.key == own.key then return false end
        return own.role == "F" or own.role == "C" and member.role == "M"
    end

    -- Asks the co-founders to remove a member, after the founder removed several others.
    local function AskRemoval(member)
        local count = 0
        for _, other in ipairs(member.role == "M" and pact.CoFounders() or {}) do
            if sync.IsOnline(other.key) and sync.Send(other.name, "ASK", "K", member.name) then count = count + 1 end
        end
        Say(L("You removed %d players within an hour.", PactBoard.FREE_REMOVALS) .. " " .. (count > 0
            and L("Your co-founders were asked: %s goes as soon as one of them agrees.", member.name)
            or member.role == "M" and L("A co-founder must agree to the next one, but none is online.")
            or L("Wait a while before you remove a co-founder.")))
    end

    --- The founder removes a few players per hour alone. After that a co-founder must agree.
    function pact.Remove(member)
        if not pact.CanRemove(member) then return end
        local now = clock.Now()
        for i = #removedAt, 1, -1 do if now - removedAt[i] >= PactBoard.REMOVAL_SECONDS then table.remove(removedAt, i) end end
        if sync.Own().role == "F" and not repo.IsDemo() then
            if #removedAt >= PactBoard.FREE_REMOVALS then
                AskRemoval(member)
                return
            end
            removedAt[#removedAt + 1] = now
        end
        sync.Write({ { key = member.key, name = member.name, class = member.class, role = member.role:lower(), joinedAt = member.joinedAt } })
    end

    function pact.CanPromote(member)
        local own = sync.Own()
        return own ~= nil and own.role == "F" and member ~= nil and member.role == "M"
    end

    function pact.CoFounders()
        local list = {}
        for _, member in ipairs(sync.Members()) do if member.role == "C" then list[#list + 1] = member end end
        return list
    end

    --- Makes a member a co-founder. replaced: the co-founder who becomes a member, needed while there are two.
    function pact.Promote(member, replaced)
        if not pact.CanPromote(member) or #pact.CoFounders() >= PactBoard.CO_FOUNDERS and not replaced then return end
        local changes = { { key = member.key, name = member.name, class = member.class, role = "C", joinedAt = member.joinedAt } }
        if replaced then
            changes[2] = { key = replaced.key, name = replaced.name, class = replaced.class, role = "M", joinedAt = replaced.joinedAt }
        end
        sync.Write(changes)
    end

    --- Whether the pact ends when one player goes.
    function pact.IsLastThree() return #sync.Members() <= PactBoard.MIN end

    function pact.Leave() sync.Leave() end

    --- The founder asks the co-founders to disband. It ends as soon as one of them agrees.
    function pact.AskDisband()
        local own, count = sync.Own(), 0
        if not own or own.role ~= "F" then return end
        if repo.IsDemo() then
            sync.ClaimEnd()
            return
        end
        for _, member in ipairs(pact.CoFounders()) do
            if sync.IsOnline(member.key) and sync.Send(member.name, "ASK", "D") then count = count + 1 end
        end
        if count == 0 then
            Say(L("No co-founder is online. One of them must agree to disband the pact."))
            return
        end
        endAskedAt = clock.Now()
        Say(L("Your co-founders were asked. The pact ends as soon as one of them agrees."))
    end

    function Tick()
        ticking = false
        local now = clock.Now()
        if founding and now - founding.at >= PactBoard.INVITE_SECONDS then
            pact.CancelFounding(L("Not enough players accepted within 10 minutes, so the pact wasn't founded."))
        end
        for key, entry in pairs(outgoing) do
            if now - entry.at >= PactBoard.INVITE_SECONDS then Refused(key, "no") end
        end
        if question and now - question.at >= PactBoard.INVITE_SECONDS then
            if question.isAnswered and not repo.Pact() then Say(L("The pact wasn't founded in time.")) end
            question = nil
            Changed()
        end
        if founding or question or next(outgoing) then StartTicking() end
    end

    bus.Subscribe(ns.Events.PACT_CHANGED, function(what)
        if what == "members" and question and question.isAnswered then question = nil end
        if what == "ended" then outgoing, question, endAskedAt, removedAt = {}, nil, nil, {} end
    end, 20)

    bus.Subscribe(ns.Events.DATA_RESET, function()
        founding, outgoing, question, muted, endAskedAt, claims = nil, {}, nil, {}, nil, {}
    end)

    -- Example --------------------------------------------------------------------------------------

    --- Runs fn later, unless the example was closed or started again.
    function pact.Later(seconds, fn)
        local current = session
        clock.After(seconds, function()
            if session == current and repo.IsDemo() then fn() end
        end)
    end

    -- A real player's answer tells their class. For a typed name, the example makes one up.
    function pact.DemoAnswer(key)
        pact.Later(4, function()
            local asked = founding and founding.invited[key] or outgoing[key]
            Accepted(key, asked and asked.class or ns.PactDemo.CLASSES[#key % #ns.PactDemo.CLASSES + 1])
        end)
    end

    local function StartOver()
        session = session + 1
        founding, outgoing, question = nil, {}, nil
    end

    --- Starts or ends the example. Nothing in it is saved or sent.
    function pact.ToggleDemo()
        local isOn = not repo.IsDemo()
        StartOver()
        repo.SetDemo(isOn, isOn and ns.PactDemo.Create(repo, units.OwnFullName(), OwnClass(), calendar.Now()) or nil)
        Changed()
        bus.Publish(ns.Events.PACT_CHANGED, isOn and "members" or "ended")
        return isOn
    end

    --- Example of founding: two made-up players accept after a few seconds.
    function pact.RunDemoFounding()
        StartOver()
        repo.SetDemo(true, nil)
        bus.Publish(ns.Events.PACT_CHANGED, "ended")
        for _, player in ipairs(ns.PactDemo.CO_FOUNDERS) do pact.Invite(player.name, player.class, ns.PactDemo.NAME) end
    end

    --- Example of being invited.
    function pact.RunDemoInvitation()
        StartOver()
        repo.SetDemo(true, nil)
        bus.Publish(ns.Events.PACT_CHANGED, "ended")
        Ask("M", "1-1", ns.PactDemo.CO_FOUNDERS[1].name, 7)
    end

    return pact
end
