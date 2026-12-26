-- GrudgeHyper Services/AssistService.lua
-- Calls for assistance: a killed player asks the guild for help against their killer. Calls, helpers and sightings
-- live only during the session. The rallies of a pact use the same code with their own terms (Services/PactRally.lua).
-- The kill that ends a call is a guild event and follows GuildBoard's rules.
-- A sighting is the position of the member who saw the enemy.
local _, ns = ...

local L = ns.L
local AssistCall, GuildBoard = ns.AssistCall, ns.GuildBoard
local TICK_SECONDS = 5
local SIGHTING_SECONDS = 10       -- between two sightings of one enemy by the user
local PLATE_SECONDS = 20          -- the same for nameplates, and only when nobody else reported the enemy meanwhile
local RESEND_SECONDS = 60         -- a running rally is sent again for members who just logged in
local MAX_HELPERS, MAX_CALLS = 40, 30
local CLOCK_TOLERANCE = 120

-- rallied, heard, unheard, again, tooLate and paused are messages. event is published after every change, resetOn may end a session.
-- pause: seconds between two calls of one player. label comes first in the chat line for a call. hasPoints: kills for a caller are stored and pay guild points.
local GUILD_TERMS = {
    logName = "guild rally", rallied = L("You rallied your guild."), unheard = L("You rallied your guild, but no guildmate with GrudgeHyper seems to be online."),
    heard = function(count) return L.Count(count, "%d guildmate with GrudgeHyper can see it.", "%d guildmates with GrudgeHyper can see it.") end,
    again = L("You can rally your guild again in %s."), tooLate = L("You can rally your guild during the 5 minutes after an enemy player killed you."),
    paused = L("Guild features are paused right now."), command = "/ghyper assist",
    event = ns.Events.ASSIST_CHANGED, resetOn = { ns.Events.GUILD_DATA_CHANGED, ns.Events.HUNT_STATUS_CHANGED }, setting = "shareGuild",
    hasPoints = true, pause = AssistCall.PAUSE_SECONDS,
}

--- deps: terms (optional), guildSync, guildRepo, wanted, calendar, identity, units, worldMap, groupActions, environment, clock, bus, log
function ns.CreateAssistService(deps)
    local sync, repo, wanted, calendar = deps.guildSync, deps.guildRepo, deps.wanted, deps.calendar
    local identity, units, worldMap, group = deps.identity, deps.units, deps.worldMap, deps.groupActions
    local environment, clock, bus, log = deps.environment, deps.clock, deps.bus, deps.log
    local terms = deps.terms or GUILD_TERMS
    local calls = {}          -- call ID -> call
    local offer               -- { deathId, killer, others, position, zone, at }: the user died and may call
    local lastSightingAt = {}
    local ticking, guildName = false, nil
    local resentAt = {}       -- call ID -> when the user sent their part of it again
    local assist = {}
    local Tick                -- completed below

    local function OwnKey() return identity.Canonical(units.OwnFullName()) end
    local function Changed(call, isNew) bus.Publish(terms.event, call, isNew == true) end

    local function Say(text)
        log.Print(text)
    end

    local function Note(fmt, ...) log.Trace(terms.logName .. ": " .. fmt, ...) end

    local function IsActive(call) return call.endedAt == nil and call.endsAt > calendar.Now() end

    local function ActiveCall(id)
        local call = id and calls[id]
        return call and IsActive(call) and call or nil
    end

    local function StartOver()
        if next(calls) or offer then Note("all rallies of this session dropped") end
        calls, offer, lastSightingAt = {}, nil, {}
        Changed()
    end

    -- Questions ------------------------------------------------------------------------------------

    --- Active calls, the user's own first, then the newest.
    function assist.Calls()
        local list, ownKey = {}, OwnKey()
        for _, call in pairs(calls) do
            if IsActive(call) then list[#list + 1] = call end
        end
        table.sort(list, function(a, b)
            if (a.callerKey == ownKey) ~= (b.callerKey == ownKey) then return a.callerKey == ownKey end
            if a.at ~= b.at then return a.at > b.at end
            return a.id < b.id
        end)
        return list
    end

    --- "own", "helping" or "open"
    function assist.Role(call)
        if call.callerKey == OwnKey() then return "own" end
        return call.helpers[OwnKey()] and "helping" or "open"
    end

    local function Find(role)
        for _, call in ipairs(assist.Calls()) do
            if assist.Role(call) == role then return call end
        end
        return nil
    end
    --- The call the user made, or is helping with, or nil.
    function assist.Own() return Find("own") end
    function assist.Helping() return Find("helping") end
    function assist.IsActive(call) return calls[call.id] == call and IsActive(call) end

    --- Seconds until the user may call again, 0 when they may.
    function assist.WaitLeft()
        local store = repo.Store()
        return store and math.max(0, (store.calledAt[OwnKey()] or 0) + terms.pause - calendar.Now()) or 0
    end

    --- The user's recent death, while calling for help is possible: { killer, others, left }
    function assist.Offer()
        local left = offer and not offer.isUsed and offer.at + AssistCall.OFFER_SECONDS - calendar.Now() or 0
        if left <= 0 or assist.Own() or assist.WaitLeft() > 0 then return nil end
        return { killer = offer.killer, others = offer.others, left = left }
    end

    --- Helpers in the order they accepted: { name, at, isGrouped }
    function assist.Helpers(call)
        local list = {}
        for key, helper in pairs(call.helpers) do
            list[#list + 1] = { key = key, name = helper.name, at = helper.at, isGrouped = units.IsGroupedWith(helper.name) }
        end
        table.sort(list, function(a, b)
            if a.at ~= b.at then return a.at < b.at end
            return a.key < b.key
        end)
        return list
    end

    --- Seconds the user has left to join the caller's group, or nil when there is no limit (any more).
    function assist.JoinTimeLeft(call)
        local own = call.helpers[OwnKey()]
        if not own or own.isDone then return nil end
        return math.max(0, own.at + AssistCall.JOIN_SECONDS - calendar.Now())
    end

    --- Whether the user is on the caller's map. Where the game gave the caller no position, the zone decides.
    function assist.IsOnSameMap(call)
        if call.position then return call.position.mapId == worldMap.CurrentId() end
        return AssistCall.IsSameZone(call, deps.environment.Zone(), worldMap.CurrentZoneId())
    end

    assist.PAUSE_SECONDS = terms.pause

    -- State changes, for messages of others and for the user's own clicks ------------------------------

    local function StartTicking()
        if not ticking then
            ticking = true
            clock.After(TICK_SECONDS, function() Tick() end)
        end
    end

    local function NoteCall(call)
        Note("%s calls for help against %s in %s, exact place=%s, same map=%s", log.Name(call.caller), log.Name(call.enemy), call.zone, call.position and "yes" or "no",
            assist.IsOnSameMap(call))
    end

    local function AddCall(call)
        calls[call.id], repo.Store().calledAt[call.callerKey] = call, call.at
        StartTicking()
        Changed(call, true)
    end

    local function End(call, how, name)
        if not IsActive(call) then return end
        local role = assist.Role(call)
        call.endedAt, call.result = calendar.Now(), how
        Note("the rally of %s ended: %s%s, own part=%s", log.Name(call.caller), how, how == "killed" and " by " .. log.Name(name == "You" and units.OwnFullName() or name) or "", role)
        call.killer = how == "killed" and (name == "You" and units.OwnFullName() or name) or nil
        if how == "killed" then
            Say((name == "You" and L("You killed %s.", call.enemy) or L("%s killed %s.", name, call.enemy)) .. " "
                .. (role == "own" and L("Your rally is over.") or L("%s's rally is over.", call.caller)))
        elseif role == "own" then
            Say(L("You canceled your rally."))
        elseif role == "helping" then
            Say(L("%s canceled the rally.", call.caller))
        end
        Changed(call)
    end

    local function AddHelper(call, key, name)
        if call.helpers[key] or key == call.callerKey or ns.Util.Count(call.helpers) >= MAX_HELPERS then
            return Note("%s not added as a helper: %s", log.Name(name), call.helpers[key] and "already helping" or key == call.callerKey and "the caller" or "too many helpers")
        end
        Note("%s helps %s, helpers before=%d", log.Name(name), log.Name(call.caller), ns.Util.Count(call.helpers))
        call.helpers[key] = { name = name, at = calendar.Now() }
        if assist.Role(call) == "own" then
            Say(L("%s is coming to help you. You can invite them to your group now.", name))
            -- The helper's five minutes to join do not matter while there is no room.
            if group.IsFull() then sync.Broadcast("FULL", call.id, name) end
        end
        Changed(call)
    end

    local function RemoveHelper(call, key, reason)
        local helper = call.helpers[key]
        if not helper then return end
        call.helpers[key] = nil
        Note("%s no longer helps %s: %s", log.Name(helper.name), log.Name(call.caller), reason == "late" and "did not join the group in time" or "stopped")
        if assist.Role(call) == "own" then
            Say(L.Format(reason == "late" and L("%s didn't join your group in time and is no longer helping.")
                or L("%s is no longer helping you."), helper.name))
        end
        Changed(call)
    end

    local function AddSighting(call, position, name)
        call.sighting = { position = position, at = calendar.Now(), by = name }
        Note("%s saw the enemy, near the user's map=%s", log.Name(name), position.mapId == worldMap.CurrentId())
        Changed(call)
    end

    -- Messages -------------------------------------------------------------------------------------

    -- The running rally a message is about, or nil.
    local function CallOf(fields, member, kind)
        local call = ActiveCall(fields[1])
        if not call then Note("%s of %s ignored: the user does not know this rally, or it is over", kind, log.Name(member.name)) end
        return call
    end

    -- Whether the user may repeat their message about a call now.
    local function MayResend(call)
        if clock.Now() - (resentAt[call.id] or -RESEND_SECONDS) < RESEND_SECONDS then return false end
        resentAt[call.id] = clock.Now()
        return true
    end

    -- Members who log in later hear of a running rally from its caller, and of the helpers from themselves.
    sync.OnArrival(function()
        local call = assist.Own()
        if call and MayResend(call) then
            clock.After(3 + math.random() * 5, function()
                if ActiveCall(call.id) then sync.Broadcast("CALL", AssistCall.Fields(call)) end
            end)
        end
    end)

    sync.HandleLive("CALL", function(fields, member)
        local call, now = AssistCall.Read(member.name, member.key, unpack(fields)), calendar.Now()
        local known = call and ActiveCall(call.id)
        if known and known.helpers[OwnKey()] and MayResend(known) then
            clock.After(1 + math.random() * 4, function()
                if ActiveCall(known.id) and known.helpers[OwnKey()] then sync.Broadcast("HELP", known.id) end
            end)
        end
        local reason
        if not call then
            reason = "not readable"
        elseif calls[call.id] then
            reason = "known already"
        elseif call.at > now + CLOCK_TOLERANCE then
            reason = "it is " .. call.at - now .. " seconds in the future"
        elseif call.endsAt <= now then
            reason = "it ended " .. now - call.endsAt .. " seconds ago"
        elseif #assist.Calls() >= MAX_CALLS then
            reason = "too many rallies"
        elseif call.at - (repo.Store().calledAt[member.key] or 0) < terms.pause then
            reason = "the last one of this player was " .. call.at - (repo.Store().calledAt[member.key] or 0) .. " seconds before, " .. terms.pause .. " needed"
        end
        if reason then return Note("the call of %s was ignored: %s", log.Name(member.name), reason) end
        for _, old in ipairs(assist.Calls()) do
            if old.callerKey == call.callerKey then End(old, "canceled") end -- the message that it was over got lost
        end
        call.zone = worldMap.Name(call.zoneId) or call.zone -- in the user's language
        NoteCall(call)
        Say(L("%s%s needs help against %s in %s. Type %s to see the rally.", terms.label or "", call.caller, call.enemy,
            ns.Theme.ZoneName(call.zone, call.position), terms.command))
        AddCall(call)
    end)

    sync.HandleLive("HELP", function(fields, member)
        local call = CallOf(fields, member, "answer")
        if call then AddHelper(call, member.key, member.name) end
    end)

    sync.HandleLive("LEAVE", function(fields, member)
        local call = CallOf(fields, member, "withdrawal")
        if call then RemoveHelper(call, member.key, fields[2]) end
    end)

    sync.HandleLive("FULL", function(fields, member)
        local call = ActiveCall(fields[1])
        local own = call and call.helpers[OwnKey()]
        if own and member.key == call.callerKey and fields[2] and identity.Canonical(fields[2]) == OwnKey() then
            own.isDone = true
            Say(L("%s's group is full, so you can help without joining it.", call.caller))
            Changed(call)
        end
    end)

    sync.HandleLive("SEEN", function(fields, member)
        local call, position = CallOf(fields, member, "sighting"), AssistCall.ReadPosition(fields[2], fields[3], fields[4])
        if not call then return end
        if position and (member.key == call.callerKey or call.helpers[member.key]) then
            AddSighting(call, position, member.name)
        else
            Note("sighting of %s ignored: %s", log.Name(member.name), position and "not a helper as far as the user knows" or "no readable place")
        end
    end)

    sync.HandleLive("DONE", function(fields, member)
        local call = CallOf(fields, member, "end")
        if not call then return end
        local isHelper = call.helpers[member.key] ~= nil
        Note("%s says that the rally of %s is over: %s, helper=%s, in the user's group=%s", log.Name(member.name), log.Name(call.caller),
            fields[2] == "killed" and "killed" or "canceled", isHelper, units.IsGroupedWith(member.name))
        if fields[2] == "killed" and member.key == call.callerKey then
            End(call, "killed", GuildBoard.ReadName(fields[3]) or member.name)
        elseif fields[2] == "killed" and isHelper and not terms.hasPoints then
            End(call, "killed", member.name)
        elseif fields[2] == "killed" and isHelper and assist.Role(call) == "own" then
            -- A helper alone can't end a guild's rally: the caller agrees, by being in their group, or the kill is stored.
            if units.IsGroupedWith(member.name) then
                sync.Broadcast("DONE", call.id, "killed", member.name)
                End(call, "killed", member.name)
            else
                Say(L("%s says they killed %s. Cancel your rally if you don't need more help.", member.name, call.enemy))
            end
        elseif fields[2] == "canceled" and member.key == call.callerKey then
            End(call, "canceled", member.name)
        end
    end)

    if terms.hasPoints then
        -- Every member who saw the call checks that a kill belongs to it before storing the kill.
        sync.SetLiveCheck("AID", function(event)
            local call = calls[event.callId]
            local isValid = call and call.helpers[event.authorKey] and call.enemy:lower() == event.enemy:lower()
                and identity.Canonical(event.caller) == call.callerKey and event.time <= call.endsAt
                and (not call.endedAt or event.time <= call.endedAt + AssistCall.KEEP_SECONDS)
            if not isValid then
                Note("the kill of %s does not belong to a rally: rally known=%s, helper=%s", log.Name(event.author), call ~= nil, call and call.helpers[event.authorKey] ~= nil)
            end
            return not isValid and "nocall" or nil
        end)

        -- A bounty kill can avenge a call as well. Members who know the call check that the killer was helping.
        sync.SetLiveCheck("KILL", function(event)
            local call = calls[event.callId]
            local isWrong = call and not (call.helpers[event.authorKey] and call.enemy:lower() == event.enemy:lower()
                and event.time <= (call.endedAt or call.endsAt) + AssistCall.KEEP_SECONDS)
            return isWrong and "nocall" or nil
        end)
    end

    -- Calling for help ----------------------------------------------------------------------------------

    local function OnDeath(death)
        local killer, others = AssistCall.KillerOf(death, identity.Canonical)
        local isNew = not offer or offer.deathId ~= death.id
        local reason = not repo.Store() and "not in a guild or pact" or not sync.IsSharing() and "sharing is off"
            or clock.Now() - (death.timestamp or 0) >= AssistCall.OFFER_SECONDS and "the death is too long ago" or assist.Own() and "the user's own rally is still running"
            or not killer and "no killer known yet" or not isNew and offer.isUsed and "already called for this death" or nil
        if reason then return Note("not offered after this death: %s", reason) end
        Note("offered after this death: killer=%s, others=%s, wait left=%d", log.Name(identity.DisplayKey(killer)), others, assist.WaitLeft())
        offer = {
            deathId = death.id, at = isNew and calendar.Now() or offer.at, zone = death.zone, others = others,
            killer = {
                name = identity.Spaced(identity.DisplayKey(killer), killer.name, killer.realm),
                class = killer.class, level = tonumber(killer.level) or 0,
            },
            position = (not isNew and offer.position) or worldMap.OwnPosition(),
            zoneId = not isNew and offer.zoneId or isNew and worldMap.CurrentZoneId() or nil,
        }
        Changed(nil, isNew)
        -- The wait may end while the offer still stands.
        local wait, current = assist.WaitLeft(), offer
        if isNew and wait > 0 and wait < AssistCall.OFFER_SECONDS then
            clock.After(wait + 1, function()
                if offer == current and assist.Offer() then Changed(nil, true) end
            end)
        end
    end
    bus.Subscribe(ns.Events.DEATH_RECORDED, OnDeath)
    bus.Subscribe(ns.Events.DEATH_IDENTIFIED, OnDeath)

    --- Sends the call for the user's last death.
    function assist.CallForHelp()
        local now = calendar.Now()
        if assist.Own() then
            Say(L("Your rally is already out."))
            return
        elseif assist.WaitLeft() > 0 then
            Say(L.Format(terms.again, ns.AssistText.Duration(assist.WaitLeft())))
            return
        elseif not assist.Offer() then
            Say(terms.tooLate)
            return
        end
        local killer = offer.killer
        local call = AssistCall.Read(units.OwnFullName(), OwnKey(), AssistCall.Fields({
            at = now, enemy = killer.name, class = killer.class, level = killer.level, others = offer.others,
            zone = offer.zone or "", position = offer.position, zoneId = offer.zoneId,
        }))
        if not call or not sync.Broadcast("CALL", AssistCall.Fields(call)) then
            Note("the call could not be sent: %s", call and "messages are not possible" or "its content is not valid")
            Say(L("Your rally couldn't be sent. %s", terms.paused))
            return
        end
        offer.isUsed = true
        local count = sync.Available()
        NoteCall(call)
        Note("players who should receive it=%d", count)
        Say(count > 0 and terms.rallied .. " " .. terms.heard(count) or terms.unheard)
        AddCall(call)
    end

    function assist.DismissOffer()
        offer = nil
        Changed()
    end

    function assist.Cancel()
        local call = assist.Own()
        if call then
            sync.Broadcast("DONE", call.id, "canceled")
            End(call, "canceled")
        end
    end

    -- Helping --------------------------------------------------------------------------------------

    function assist.Accept(call)
        local helping = assist.Helping()
        if not ActiveCall(call.id) or assist.Role(call) ~= "open" then return Note("accepting did nothing: rally running=%s, own part=%s", IsActive(call), assist.Role(call)) end
        if helping then
            Say(L("You're already helping %s. Stop that first.", helping.caller))
        elseif not sync.Broadcast("HELP", call.id) then
            Say(L("Your answer couldn't be sent. %s", terms.paused))
        else
            Say(L("You're helping %s. Join their group within %d minutes.", call.caller, AssistCall.JOIN_SECONDS / 60))
            AddHelper(call, OwnKey(), units.OwnFullName())
        end
    end

    local function StopHelping(call, reason)
        sync.Broadcast("LEAVE", call.id, reason)
        Say(reason == "late" and L("You didn't join %s's group within %d minutes, so you're no longer helping.",
            call.caller, AssistCall.JOIN_SECONDS / 60) or L("You're no longer helping %s.", call.caller))
        RemoveHelper(call, OwnKey(), reason)
    end

    function assist.Stop()
        local call = assist.Helping()
        if call then StopHelping(call, "stopped") end
    end

    local function RunGroupAction(action, name, failure)
        local isDone = action(name)
        Note("asked the game to contact %s: %s", log.Name(name), isDone and "accepted" or "refused")
        if not isDone then Say(failure) end
    end

    --- Both only from a click.
    function assist.AskToJoin(call)
        RunGroupAction(group.AskToJoin, call.caller, L("The game didn't send your request. Try whispering them instead."))
    end
    function assist.Invite(name)
        RunGroupAction(group.Invite, name, L("The game didn't send the invitation. Try inviting them by hand."))
    end

    -- Ends the time limit once the helper is in the group, and the help when time is up.
    local function CheckJoined(call)
        local own = call.helpers[OwnKey()]
        if not own or own.isDone then return end
        if units.IsGroupedWith(call.caller) then
            own.isDone = true
            if units.IsMemberInSameWorld(call.caller) == false then
                Say(L("You and %s are in different copies of the world. If the game offers to bring you together, accept it.", call.caller))
            end
            Changed(call)
        elseif calendar.Now() - own.at >= AssistCall.JOIN_SECONDS then
            StopHelping(call, "late")
        end
    end

    function Tick()
        ticking = false
        local now = calendar.Now()
        for id, call in pairs(calls) do
            if IsActive(call) then
                CheckJoined(call)
            elseif not call.endedAt then
                call.endedAt, call.result = call.endsAt, "expired"
                local role = assist.Role(call)
                if role ~= "open" then
                    Say(role == "own" and L("Your rally has ended after 20 minutes.") or L("%s's rally has ended after 20 minutes.", call.caller))
                end
                Changed(call)
            elseif now - call.endedAt > AssistCall.KEEP_SECONDS then
                calls[id] = nil
            end
        end
        if next(calls) then StartTicking() end
    end

    -- Sightings --------------------------------------------------------------------------------------

    local function Look(unit, isPlate)
        if not next(calls) or not units.IsPlayer(unit) then return end
        local name, now = units.FullName(unit), clock.Now()
        for _, call in ipairs(name and assist.Calls() or {}) do
            local role = assist.Role(call)
            if role == "helping" and name == call.caller and not call.helpers[OwnKey()].isDone then
                call.helpers[OwnKey()].isDone = true -- already there
                Changed(call)
            elseif role ~= "open" and name:lower() == call.enemy:lower() and not units.IsDead(unit)
                and now - (lastSightingAt[call.id] or 0) >= (isPlate and PLATE_SECONDS or SIGHTING_SECONDS)
                and not (isPlate and call.sighting and calendar.Now() - call.sighting.at < PLATE_SECONDS) then
                local position = worldMap.OwnPosition()
                if not position then log.State(terms.logName, "%s: the enemy is in view, but the game gives no position here", terms.logName) end
                if position then
                    lastSightingAt[call.id] = now
                    sync.Broadcast("SEEN", call.id, AssistCall.PositionFields(position))
                    AddSighting(call, position, units.OwnFullName())
                end
            end
        end
    end
    bus.Subscribe(ns.Events.ENEMY_SEEN, function(unit) Look(unit, true) end)
    bus.Subscribe(ns.Events.TARGET_CHANGED, function() Look("target") end)
    bus.Subscribe(ns.Events.MOUSEOVER_SETTLED, function() Look("mouseover") end)

    -- Kills ----------------------------------------------------------------------------------------

    local function SendKill(call, record)
        local failure = L("This kill couldn't be recorded. No guild points awarded.")
        local isSent = sync.Send("AID", wanted.AddGroup({
            call.enemy, call.caller, units.OwnLevel() or 0, tonumber(record.level) or call.level, record.zone or "", call.id,
        }), function(isStored, copies)
            if not isStored then Say(L("%s No guild points awarded.", sync.MissingText(copies))) end
        end)
        if not isSent then Say(failure) end
    end

    -- Runs before WantedService: a Most Wanted kill pays more, so it is sent as that instead.
    bus.Subscribe(ns.Events.KILL_RECORDED, function(record)
        local victim = identity.Canonical(record.victim)
        for _, call in ipairs(assist.Calls()) do
            local role = assist.Role(call)
            Note("own kill of %s, enemy of a running rally=%s, own part=%s", log.Name(record.victim), identity.Canonical(call.enemy) == victim, role)
            if role ~= "open" and identity.Canonical(call.enemy) == victim then
                if role == "helping" and terms.hasPoints then
                    if wanted.Find(record.victim) then wanted.AnswerCall(call.id) else SendKill(call, record) end
                end
                sync.Broadcast("DONE", call.id, "killed")
                End(call, "killed", "You")
            end
        end
    end, 10)

    -- A stored kill ends the rally for everybody.
    bus.Subscribe(ns.Events.GUILD_EVENT_STORED, function(event, isOwn)
        if not terms.hasPoints or event.kind ~= "AID" and event.kind ~= "KILL" then return end
        local call, board = ActiveCall(event.callId), repo.Board()
        if call and call.helpers[event.authorKey] and board.Kill(event.id) then End(call, "killed", isOwn and "You" or event.author) end
        if isOwn and event.kind == "AID" then
            local points, kill = board.PointsOf(event.id), board.Kill(event.id)
            Say(points > 0 and L("%s for avenging %s.", ns.Util.CountOf(points, "guild point"), event.caller)
                or kill and kill.isRepeated and L("You avenged %s again. Helping the same guildmate pays once a day.", event.caller)
                or L("You avenged %s, but this kill is worth no guild points.", event.caller))
        end
    end)

    -- A change of guild or sharing ends everything.
    local function CheckSession()
        if guildName ~= repo.GuildName() then
            guildName = repo.GuildName()
            StartOver()
        end
    end
    bus.SubscribeMany(terms.resetOn, CheckSession)
    bus.Subscribe(ns.Events.DATA_RESET, StartOver)
    bus.Subscribe(ns.Events.SETTING_CHANGED, function(setting)
        if setting == terms.setting then StartOver() end
    end)

    return assist
end
