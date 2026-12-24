-- GrudgeHyper Services/AssistService.lua
-- Calls for assistance: a killed player asks the guild for help against their killer. Calls, helpers and sightings
-- live only during the session. The rallies of a pact use the same code with their own terms (Services/PactRally.lua).
-- The kill that ends a call is a guild event and follows GuildBoard's rules.
-- A sighting is the position of the member who saw the enemy.
local _, ns = ...

local AssistCall, GuildBoard = ns.AssistCall, ns.GuildBoard
local TICK_SECONDS = 5
local SIGHTING_SECONDS = 10       -- between two sightings of one enemy by the user
local PLATE_SECONDS = 20          -- the same for nameplates, and only when nobody else reported the enemy meanwhile
local RESEND_SECONDS = 60         -- a running rally is sent again for members who just logged in
local MAX_HELPERS, MAX_CALLS = 40, 30
local CLOCK_TOLERANCE = 120

-- whom, mate and paused are words for messages. event is published after every change, resetOn may end a session.
-- pause: seconds between two calls of one player. label comes first in the chat line for a call. hasPoints: kills for a caller are stored and pay guild points.
local GUILD_TERMS = {
    whom = "your guild", mate = "guildmate", paused = "Guild features are paused right now.", command = "/ghyper assist",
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
    local ticking, wasDemo, guildName = false, false, nil
    local resentAt = {}       -- call ID -> when the user sent their part of it again
    local session = 0         -- grows with every reset, so old timers do nothing
    local assist = {}
    local Tick, DemoHelp      -- completed below

    local function OwnKey() return identity.Canonical(units.OwnFullName()) end
    local function Changed(call, isNew) bus.Publish(terms.event, call, isNew == true) end

    local function Say(text)
        log.Print((repo.IsDemo() and "|cff9c907a(Demo)|r " or "") .. text)
    end

    local function IsActive(call) return call.endedAt == nil and call.endsAt > calendar.Now() end

    local function ActiveCall(id)
        local call = id and calls[id]
        return call and IsActive(call) and call or nil
    end

    local function StartOver()
        calls, offer, lastSightingAt, session = {}, nil, {}, session + 1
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
        local store = not repo.IsDemo() and repo.Store()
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

    --- Whether the user is on the caller's map. Where the game gave the caller no position, the zone's name decides.
    function assist.IsOnSameMap(call)
        if call.position then return call.position.mapId == worldMap.CurrentId() end
        return call.zone ~= "" and call.zone == ns.Util.Truncate(deps.environment.Zone() or "", 40)
    end

    assist.PAUSE_SECONDS = terms.pause

    -- State changes, for messages of others and for the user's own clicks ------------------------------

    local function StartTicking()
        if not ticking then
            ticking = true
            clock.After(TICK_SECONDS, function() Tick() end)
        end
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
        call.killer = how == "killed" and (name == "You" and units.OwnFullName() or name) or nil
        if how == "killed" then
            Say(string.format("%s killed %s. %s rally is over.", name, call.enemy, role == "own" and "Your" or call.caller .. "'s"))
        elseif role == "own" then
            Say("You canceled your rally.")
        elseif role == "helping" then
            Say(string.format("%s canceled the rally.", call.caller))
        end
        Changed(call)
    end

    local function AddHelper(call, key, name)
        if call.helpers[key] or key == call.callerKey or ns.Util.Count(call.helpers) >= MAX_HELPERS then return end
        call.helpers[key] = { name = name, at = calendar.Now() }
        if assist.Role(call) == "own" then
            Say(string.format("%s is coming to help you. You can invite them to your group now.", name))
            -- The helper's five minutes to join do not matter while there is no room.
            if group.IsFull() then sync.Broadcast("FULL", call.id, name) end
        end
        Changed(call)
    end

    local function RemoveHelper(call, key, reason)
        local helper = call.helpers[key]
        if not helper then return end
        call.helpers[key] = nil
        if assist.Role(call) == "own" then
            Say(string.format(reason == "late" and "%s didn't join your group in time and is no longer helping."
                or "%s is no longer helping you.", helper.name))
        end
        Changed(call)
    end

    local function AddSighting(call, position, name)
        call.sighting = { position = position, at = calendar.Now(), by = name }
        Changed(call)
    end

    -- Messages -------------------------------------------------------------------------------------

    -- Whether the user may repeat their message about a call now.
    local function MayResend(call)
        if clock.Now() - (resentAt[call.id] or -RESEND_SECONDS) < RESEND_SECONDS then return false end
        resentAt[call.id] = clock.Now()
        return true
    end

    -- Members who log in later hear of a running rally from its caller, and of the helpers from themselves.
    sync.OnArrival(function()
        local call = assist.Own()
        if call and not repo.IsDemo() and MayResend(call) then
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
        if not call or calls[call.id] or call.at > now + CLOCK_TOLERANCE or call.endsAt <= now or #assist.Calls() >= MAX_CALLS
            or call.at - (repo.Store().calledAt[member.key] or 0) < terms.pause then
            return
        end
        for _, old in ipairs(assist.Calls()) do
            if old.callerKey == call.callerKey then End(old, "canceled") end -- the message that it was over got lost
        end
        Say(string.format("%s%s needs help against %s in %s. Type %s to see the rally.", terms.label or "", call.caller, call.enemy,
            ns.Theme.ZoneName(call.zone), terms.command))
        AddCall(call)
    end)

    sync.HandleLive("HELP", function(fields, member)
        local call = ActiveCall(fields[1])
        if call then AddHelper(call, member.key, member.name) end
    end)

    sync.HandleLive("LEAVE", function(fields, member)
        local call = ActiveCall(fields[1])
        if call then RemoveHelper(call, member.key, fields[2]) end
    end)

    sync.HandleLive("FULL", function(fields, member)
        local call = ActiveCall(fields[1])
        local own = call and call.helpers[OwnKey()]
        if own and member.key == call.callerKey and fields[2] and identity.Canonical(fields[2]) == OwnKey() then
            own.isDone = true
            Say(string.format("%s's group is full, so you can help without joining it.", call.caller))
            Changed(call)
        end
    end)

    sync.HandleLive("SEEN", function(fields, member)
        local call, position = ActiveCall(fields[1]), AssistCall.ReadPosition(fields[2], fields[3], fields[4])
        if call and position and (member.key == call.callerKey or call.helpers[member.key]) then
            AddSighting(call, position, member.name)
        end
    end)

    sync.HandleLive("DONE", function(fields, member)
        local call = ActiveCall(fields[1])
        if not call then return end
        local isHelper = call.helpers[member.key] ~= nil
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
                Say(string.format("%s says they killed %s. Cancel your rally if you don't need more help.", member.name, call.enemy))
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
        if not repo.Store() or not (repo.IsDemo() or sync.IsSharing())
            or clock.Now() - (death.timestamp or 0) >= AssistCall.OFFER_SECONDS or assist.Own() then
            return
        end
        local killer, others = AssistCall.KillerOf(death, identity.Canonical)
        local isNew = not offer or offer.deathId ~= death.id
        if not killer or (not isNew and offer.isUsed) then return end
        offer = {
            deathId = death.id, at = isNew and calendar.Now() or offer.at, zone = death.zone, others = others,
            killer = {
                name = identity.Spaced(identity.DisplayKey(killer), killer.name, killer.realm),
                class = killer.class, level = tonumber(killer.level) or 0,
            },
            position = (not isNew and offer.position) or worldMap.OwnPosition(),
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
            Say("Your rally is already out.")
            return
        elseif assist.WaitLeft() > 0 then
            Say(string.format("You can rally %s again in %s.", terms.whom, ns.AssistText.Duration(assist.WaitLeft())))
            return
        elseif not assist.Offer() then
            Say(string.format("You can rally %s during the 5 minutes after an enemy player killed you.", terms.whom))
            return
        end
        local killer = offer.killer
        local call = AssistCall.Read(units.OwnFullName(), OwnKey(), AssistCall.Fields({
            at = now, enemy = killer.name, class = killer.class, level = killer.level, others = offer.others,
            zone = offer.zone or "", position = offer.position,
        }))
        if not call or not sync.Broadcast("CALL", AssistCall.Fields(call)) then
            Say("Your rally couldn't be sent. " .. terms.paused)
            return
        end
        offer.isUsed = true
        local count = sync.Available()
        Say(count > 0 and string.format("You rallied %s. %s with GrudgeHyper can see it.", terms.whom, ns.Util.CountOf(count, terms.mate))
            or string.format("You rallied %s, but no %s with GrudgeHyper seems to be online.", terms.whom, terms.mate))
        AddCall(call)
        if repo.IsDemo() then DemoHelp(call) end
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
        if not ActiveCall(call.id) or assist.Role(call) ~= "open" then return end
        if helping then
            Say(string.format("You're already helping %s. Stop that first.", helping.caller))
        elseif not sync.Broadcast("HELP", call.id) then
            Say("Your answer couldn't be sent. " .. terms.paused)
        else
            Say(string.format("You're helping %s. Join their group within %d minutes.", call.caller, AssistCall.JOIN_SECONDS / 60))
            AddHelper(call, OwnKey(), units.OwnFullName())
        end
    end

    local function StopHelping(call, reason)
        sync.Broadcast("LEAVE", call.id, reason)
        Say(reason == "late" and string.format("You didn't join %s's group within %d minutes, so you're no longer helping.",
            call.caller, AssistCall.JOIN_SECONDS / 60) or string.format("You're no longer helping %s.", call.caller))
        RemoveHelper(call, OwnKey(), reason)
    end

    function assist.Stop()
        local call = assist.Helping()
        if call then StopHelping(call, "stopped") end
    end

    local function RunGroupAction(action, name, failure)
        if repo.IsDemo() then
            Say(string.format("In a real rally, the game would now contact %s.", name))
        elseif not action(name) then
            Say(failure)
        end
    end

    --- Both only from a click.
    function assist.AskToJoin(call)
        RunGroupAction(group.AskToJoin, call.caller, "The game didn't send your request. Try whispering them instead.")
    end
    function assist.Invite(name)
        RunGroupAction(group.Invite, name, "The game didn't send the invitation. Try inviting them by hand.")
    end

    -- Ends the time limit once the helper is in the group, and the help when time is up.
    local function CheckJoined(call)
        local own = call.helpers[OwnKey()]
        if not own or own.isDone then return end
        if units.IsGroupedWith(call.caller) then
            own.isDone = true
            if units.IsMemberInSameWorld(call.caller) == false then
                Say(string.format("You and %s are in different copies of the world. If the game offers to bring you together, accept it.", call.caller))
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
                    Say(string.format("%s rally has ended after 20 minutes.", role == "own" and "Your" or call.caller .. "'s"))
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
        local failure = "This kill couldn't be recorded. No guild points awarded."
        local isSent = sync.Send("AID", wanted.AddGroup({
            call.enemy, call.caller, units.OwnLevel() or 0, tonumber(record.level) or call.level, record.zone or "", call.id,
        }), function(isStored, copies)
            if not isStored then Say(sync.MissingText(copies) .. " No guild points awarded.") end
        end)
        if not isSent then Say(failure) end
    end

    -- Runs before WantedService: a Most Wanted kill pays more, so it is sent as that instead.
    bus.Subscribe(ns.Events.KILL_RECORDED, function(record)
        local victim = identity.Canonical(record.victim)
        for _, call in ipairs(assist.Calls()) do
            local role = assist.Role(call)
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
            Say(points > 0 and string.format("%s for avenging %s.", ns.Util.CountOf(points, "guild point"), event.caller)
                or kill and kill.isRepeated and string.format("You avenged %s again. Helping the same guildmate pays once a day.", event.caller)
                or string.format("You avenged %s, but this kill is worth no guild points.", event.caller))
        end
    end)

    -- Demo -----------------------------------------------------------------------------------------

    local function Later(seconds, call, fn)
        local current = session
        clock.After(seconds, function()
            if session == current and repo.IsDemo() and ActiveCall(call.id) then fn() end
        end)
    end

    -- A made-up place near the user.
    local function Near(offset)
        local own = worldMap.OwnPosition()
        return own and { mapId = own.mapId, x = math.min(1000, own.x + offset), y = math.min(1000, own.y + offset) } or nil
    end

    local function ShowSighting(seconds, call, offset, name)
        Later(seconds, call, function()
            local position = Near(offset)
            if position then AddSighting(call, position, name) end
        end)
    end

    -- Somebody answers the user's own call and wins.
    function DemoHelp(call)
        local name = ns.GuildDemo.HELPER
        Later(5, call, function() AddHelper(call, identity.Canonical(name), name) end)
        ShowSighting(15, call, 15, name)
        Later(60, call, function() End(call, "killed", name) end)
    end

    local function StartDemo()
        if not repo.IsDemo() then wanted.ToggleDemo() end
        StartOver()
    end

    --- /ghyper assist demo: a made-up guildmate calls for help near the user.
    function assist.RunDemo()
        StartDemo()
        local caller, enemy = ns.GuildDemo.CALLER, ns.GuildDemo.KILLER
        local call = AssistCall.Read(caller, identity.Canonical(caller), AssistCall.Fields({
            at = calendar.Now(), enemy = enemy.name, class = enemy.class, level = enemy.level, others = 1,
            zone = environment.Zone(), position = Near(20),
        }))
        Say(string.format("%s needs help against %s in %s.", caller, enemy.name, ns.Theme.ZoneName(call.zone)))
        AddCall(call)
        ShowSighting(20, call, 30, caller)
    end

    --- /ghyper assist death: pretends that the user was just killed.
    function assist.RunDemoDeath()
        StartDemo()
        offer = {
            deathId = "demo", at = calendar.Now(), zone = environment.Zone(), others = 1, position = worldMap.OwnPosition(),
            killer = ns.GuildDemo.KILLER,
        }
        Changed(nil, true)
    end

    -- A change of guild, sharing or demo ends everything.
    local function CheckSession()
        if wasDemo ~= repo.IsDemo() or guildName ~= repo.GuildName() then
            wasDemo, guildName = repo.IsDemo(), repo.GuildName()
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
