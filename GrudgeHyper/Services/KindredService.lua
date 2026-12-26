-- GrudgeHyper Services/KindredService.lua
-- Kindred: players of the user's faction who were seen nearby and use the addon as well. They warn each other when an
-- enemy player kills one of them. Everything is sent as a hidden message to one player, and lives only during the session.
local _, ns = ...

local L = ns.L
local WireFormat, DeathWarning, GuildBoard, AssistCall = ns.WireFormat, ns.DeathWarning, ns.GuildBoard, ns.AssistCall
local MAX_KINDRED, KEEP_SECONDS = 15, 3600
local REPLACE_SECONDS = 600       -- a full list lets go of a player who was not seen for this long
local ASK_AGAIN_SECONDS = 600
local ANSWER_SECONDS = 120        -- an answer belongs to a question that is not older than this
local REPLY_AGAIN_SECONDS = 60
local MAX_WAITING = 5             -- while this many messages wait, nobody new is asked
local DEATH_SECONDS = 60          -- the killer must be known within this time after the death
local MAX_WARNINGS = 20
local CLOCK_SLACK = 10
local PROFILE_SECONDS = 600       -- until somebody who did not answer is asked for their profile again

ns.Kindred = { MAX = MAX_KINDRED }

--- deps: messages, questions, profiles, players, guildRoster, pactRepo, identity, units, worldMap, environment, settings, sounds, calendar,
---       clock, bus, log
function ns.CreateKindredService(deps)
    local messages, players, identity, units = deps.messages, deps.players, deps.identity, deps.units
    local worldMap, environment, questions = deps.worldMap, deps.environment, deps.questions
    local settings, sounds, calendar, clock = deps.settings, deps.sounds, deps.calendar, deps.clock
    local bus, log = deps.bus, deps.log
    local kin, warnings = {}, {}      -- canonical name -> player; newest warning first
    local asked, replied = {}, {}     -- canonical name -> time
    local warnedAt, heardAt = {}, {}  -- canonical name -> time of the last warning sent and accepted
    local lastDeath                   -- { id, at, zone, mapId, position, isSent }
    local kindred = {}

    local function Changed() bus.Publish(ns.Events.KINDRED_CHANGED) end
    local function Say(text) log.Print(text) end

    local function IsOn() return settings.Get("shareKindred") == true end

    -- Removes old times, so the tables stay small during a long session.
    local function IsDue(times, key, seconds)
        local now = clock.Now()
        if times[key] and now - times[key] < seconds then return false end
        for other, at in pairs(times) do
            if now - at >= KEEP_SECONDS then times[other] = nil end
        end
        times[key] = now
        return true
    end

    --- "off", "paused" with the reason, "resting", or "ready"
    function kindred.Status()
        if not IsOn() then return "off" end
        local reason = messages.BlockReason()
        if reason then return "paused", reason end
        return environment.IsResting() and "resting" or "ready"
    end

    --- Players on the list, the most recently seen first: { key, name, class, level, seenAt, profile }. profile is their rank
    --- and achievements, kept as long as they are on the list, or nil when they did not answer or don't share it.
    function kindred.List()
        local list = {}
        for _, entry in pairs(kin) do list[#list + 1] = entry end
        table.sort(list, function(a, b)
            if a.seenAt ~= b.seenAt then return a.seenAt > b.seenAt end
            return a.key < b.key
        end)
        return list
    end

    --- Warnings of this session, the newest first.
    function kindred.Warnings() return warnings end

    --- Warnings that are recent enough for the map.
    function kindred.Active()
        local list, now = {}, calendar.Now()
        for _, warning in ipairs(kindred.Warnings()) do
            if now - warning.at < DeathWarning.SHOWN_SECONDS then list[#list + 1] = warning end
        end
        return list
    end

    -- The list ---------------------------------------------------------------------------------------

    -- The player who has to go when somebody new comes, or nil. isFull is true when there is no free place.
    local function Oldest()
        local list = kindred.List()
        if #list < MAX_KINDRED then return nil, false end
        local last = list[#list]
        return clock.Now() - last.seenAt >= REPLACE_SECONDS and last or nil, true
    end

    -- Both sides forget each other.
    local function Remove(key, isTold)
        local entry = kin[key]
        if not entry then return end
        log.Trace("kindred: %s removed, last seen %d seconds ago", log.Name(entry.name), clock.Now() - entry.seenAt)
        kin[key], asked[key] = nil, nil
        if isTold then messages.Whisper(entry.name, WireFormat.Encode("KINBYE")) end
        Changed()
    end

    -- Several new players at once would fill the queue, so those who could not be asked have their turn later.
    local function AskProfile(entry)
        if entry.profile and entry.profile.achievements or entry.askedAt and clock.Now() - entry.askedAt < PROFILE_SECONDS then return end
        if deps.profiles.AskPlayer(entry.name) then entry.askedAt = clock.Now() end
    end
    bus.Subscribe(ns.Events.PROFILE_RECEIVED, function(profile)
        local entry = kin[identity.Canonical(profile.displayName)]
        if entry and entry.profile ~= profile then
            entry.profile = profile
            Changed()
        end
    end)

    -- isSeen: the user's own game shows this player. They may take the place of somebody not seen for long, and they
    -- learn the exact place when the user dies.
    local function Add(name, class, level, isSeen)
        local key = identity.Canonical(name)
        local entry = kin[key]
        if not entry then
            local oldest, isFull = Oldest()
            if isFull and not (oldest and isSeen) then
                log.Trace("kindred: no room for %s, the list is full", log.Name(name))
                return false
            end
            if isFull then Remove(oldest.key, true) end
            entry = { key = key, name = name }
            kin[key] = entry
            log.Trace("kindred: %s added, seen by the user=%s", log.Name(name), isSeen)
        end
        entry.isSeen = entry.isSeen or isSeen
        entry.class, entry.level, entry.seenAt = class or entry.class, level or entry.level, clock.Now()
        Changed()
        return true
    end

    local function Clear(isTold)
        for key in pairs(kin) do Remove(key, isTold) end
        warnings, asked, replied, warnedAt, heardAt, lastDeath = {}, {}, {}, {}, {}, nil
        Changed()
    end

    -- Meeting ----------------------------------------------------------------------------------------

    local function OwnFields()
        local class = units.Metadata("player")
        return class or "", units.OwnLevel() or 0
    end

    local function Meet(unit)
        local status, why = kindred.Status()
        log.State("kindred", "kindred: %s%s", status, why and " (" .. log.Text(why) .. ")" or "")
        if status ~= "ready" or not units.IsPlayer(unit) or not units.IsOwnFaction(unit) or units.IsSelf(unit)
            or not units.IsNearby(unit) then
            return
        end
        local name = units.FullName(unit)
        if not name then return end
        local key = identity.Canonical(name)
        local class, level = units.Metadata(unit)
        local isListed = kin[key] ~= nil
        if isListed then Add(name, class, level, true) end
        local oldest, isFull = Oldest()
        if units.InCombat() or messages.Waiting() >= MAX_WAITING or not isListed and isFull and not oldest then return end
        if (isListed or questions.MayAsk(name)) and IsDue(asked, key, ASK_AGAIN_SECONDS)
            and messages.Whisper(name, WireFormat.Encode("KIN", 1, OwnFields())) then
            log.Detail("kindred: asked %s, already listed=%s", log.Name(name), isListed)
            questions.Asked(name)
        end
    end

    messages.Handle("KIN", function(fields, sender, channel)
        local isQuestion, class, level = fields[1] == "1", GuildBoard.ReadClass(fields[2]), WireFormat.ReadNumber(fields[3], 99)
        local key = identity.Canonical(sender)
        local reason = (channel ~= "WHISPER" or not level or not GuildBoard.ReadName(sender)) and "not readable" or kindred.Status() ~= "ready" and "status " .. kindred.Status()
            or key == identity.Canonical(units.OwnFullName()) and "from the user" or players.FindEncounter(sender) and "known as an enemy"
            or not isQuestion and not (asked[key] and clock.Now() - asked[key] <= ANSWER_SECONDS) and "an answer, but the user did not ask lately" or nil
        if reason then return log.Trace("kindred: greeting of %s ignored, %s", log.Name(sender), reason) end
        if isQuestion then
            if Add(sender, class, level, false) and IsDue(replied, key, REPLY_AGAIN_SECONDS) then
                messages.Whisper(sender, WireFormat.Encode("KIN", 0, OwnFields()))
            end
        else
            if not Add(sender, class, level, true) then messages.Whisper(sender, WireFormat.Encode("KINBYE")) end
        end
    end)

    messages.Handle("KINBYE", function(_, sender, channel)
        if channel == "WHISPER" then Remove(identity.Canonical(sender), false) end
    end)

    --- Runs every few seconds: looks around, and lets go of players who were not seen for an hour.
    function kindred.Tick()
        local now, isStale = clock.Now(), next(kin) ~= nil or #warnings > 0
        for key, entry in pairs(kin) do
            if now - entry.seenAt >= KEEP_SECONDS then Remove(key, false) end
        end
        for _, entry in pairs(kin) do AskProfile(entry) end
        if kindred.Status() == "ready" then
            for _, unit in ipairs(units.VisibleFriends()) do Meet(unit) end
        end
        if isStale then Changed() end -- the shown times
    end

    bus.Subscribe(ns.Events.MOUSEOVER_SETTLED, function() Meet("mouseover") end)
    bus.Subscribe(ns.Events.TARGET_CHANGED, function() Meet("target") end)

    messages.AddAcquaintance(function(name)
        return kin[identity.Canonical(name)] ~= nil or units.IsGroupedWith(name)
    end)

    -- Whether a player may learn where exactly the user is. Anybody can ask to be Kindred from far away, so it takes more
    -- than being on the list.
    local function MayKnowPlace(entry)
        local pact = deps.pactRepo.Pact()
        return entry.isSeen or units.IsGroupedWith(entry.name) or deps.guildRoster.IsMember(entry.key) == true
            or pact ~= nil and pact.records[entry.key] ~= nil
    end

    -- Warning others -----------------------------------------------------------------------------------

    local function Warn(killer, others)
        local now, count = clock.Now(), 0
        local function Text(isExact)
            return WireFormat.Encode("WARN", DeathWarning.Fields({
                at = lastDeath.at, enemy = identity.Spaced(identity.DisplayKey(killer), killer.name, killer.realm), class = killer.class,
                level = tonumber(killer.level) or 0, others = others, zone = ns.Util.Truncate(lastDeath.zone or "", 40),
                mapId = isExact and lastDeath.mapId or nil, position = isExact and lastDeath.position or nil,
                zoneId = lastDeath.zoneId,
            }))
        end
        for _, entry in ipairs(kindred.List()) do
            if now - (warnedAt[entry.key] or -DeathWarning.PAUSE_SECONDS) >= DeathWarning.PAUSE_SECONDS
                and messages.Whisper(entry.name, Text(MayKnowPlace(entry))) then
                warnedAt[entry.key] = now
                count = count + 1
            end
        end
        log.Trace("kindred: killed by %s, warned %d of %d", log.Name(identity.DisplayKey(killer)), count, #kindred.List())
        if count > 0 then
            Say(L.Count(count, "%d Kindred nearby is being warned about your killer.", "%d Kindred nearby are being warned about your killer."))
        end
    end

    -- The place is read right away: the killer may be known only after the user released their spirit.
    local function OnDeath(death)
        if not IsOn() or messages.BlockReason() or clock.Now() - (death.timestamp or 0) >= DEATH_SECONDS then return end
        if not lastDeath or lastDeath.id ~= death.id then
            lastDeath = {
                id = death.id, at = calendar.Now(), zone = death.zone, mapId = worldMap.CurrentId(),
                position = worldMap.OwnPosition(), zoneId = worldMap.CurrentZoneId(),
            }
        end
        local killer, others = AssistCall.KillerOf(death, identity.Canonical)
        if killer and not lastDeath.isSent then
            lastDeath.isSent = true
            Warn(killer, others)
        end
    end
    bus.Subscribe(ns.Events.DEATH_RECORDED, OnDeath)
    bus.Subscribe(ns.Events.DEATH_IDENTIFIED, OnDeath)

    -- Being warned -------------------------------------------------------------------------------------

    local function ShowWarning(warning)
        local list = kindred.Warnings()
        table.insert(list, 1, warning)
        list[MAX_WARNINGS + 1] = nil
        Say(L("|cffff6655Kindred warning:|r %s was killed by %s in %s.", warning.caller, ns.AssistText.EnemyOf(warning),
            ns.Theme.ZoneName(warning.zone)))
        if settings.Get("kindredSound") == true then sounds.Alert("kindred") end
        Changed()
        bus.Publish(ns.Events.KINDRED_WARNING, warning)
    end

    messages.Handle("WARN", function(fields, sender, channel)
        local key, now = identity.Canonical(sender), clock.Now()
        local warning = DeathWarning.Read(sender, key, fields)
        local reason = (channel ~= "WHISPER" or not warning) and "not readable" or not kin[key] and "not on the user's list"
            or not IsOn() and "turned off" or messages.BlockReason() and "paused"
            or math.abs(calendar.Now() - warning.at) > DeathWarning.CLOCK_TOLERANCE and "it is " .. calendar.Now() - warning.at .. " seconds old"
            or now - (heardAt[key] or -DeathWarning.PAUSE_SECONDS) < DeathWarning.PAUSE_SECONDS - CLOCK_SLACK and "the last one came a short time ago" or nil
        if reason then return log.Trace("kindred: warning of %s ignored, %s", log.Name(sender), reason) end
        heardAt[key] = now
        -- Dropped without an answer: an answer would tell the sender on which map the user is.
        if not DeathWarning.IsHere(warning, worldMap.CurrentId(), environment.Zone(), worldMap.CurrentZoneId()) then
            log.Trace("kindred: warning of %s not shown, another map (map told=%s, zone=%s)", log.Name(sender), warning.mapId, warning.zone)
            return
        end
        log.Trace("kindred: %s was killed by %s, exact place=%s", log.Name(sender), log.Name(warning.enemy), warning.position and "yes" or "no")
        warning.zone = worldMap.Name(warning.zoneId) or warning.zone -- in the user's language
        warning.isGrudge = players.FindGrudge(warning.enemy) ~= nil
        ShowWarning(warning)
    end)

    -- Watching a corpse ----------------------------------------------------------------------------------

    -- The user sees a killer near the place they were warned about, and tells the player who was killed there.
    local function Look(unit)
        if #warnings == 0 or not IsOn() or not units.IsPlayer(unit) or units.IsDead(unit) or messages.BlockReason() then return end
        local name = units.FullName(unit)
        local key, position = name and identity.Canonical(name), nil
        for _, warning in ipairs(key and kindred.Active() or {}) do
            local caller = kin[warning.callerKey]
            if identity.Canonical(warning.enemy) == key and caller and MayKnowPlace(caller) and clock.Now() - (warning.reportedAt or -DeathWarning.SAW_SECONDS) >= DeathWarning.SAW_SECONDS then
                position = position or worldMap.OwnPosition()
                if worldMap.IsNear(warning.position, position, DeathWarning.SAW_YARDS)
                    and messages.Whisper(warning.caller, WireFormat.Encode("KINSAW", warning.enemy, AssistCall.PositionFields(position))) then
                    warning.reportedAt = clock.Now()
                end
            end
        end
    end
    bus.Subscribe(ns.Events.ENEMY_SEEN, Look)
    bus.Subscribe(ns.Events.TARGET_CHANGED, function() Look("target") end)
    bus.Subscribe(ns.Events.MOUSEOVER_SETTLED, function() Look("mouseover") end)

    messages.Handle("KINSAW", function(fields, sender, channel)
        if channel ~= "WHISPER" or not kin[identity.Canonical(sender)] or not IsOn() then return end
        local enemy, position = GuildBoard.ReadName(fields[1]), AssistCall.ReadPosition(fields[2], fields[3], fields[4])
        if enemy and position then bus.Publish(ns.Events.KINDRED_SAW, { enemy = enemy, position = position, by = sender }) end
    end)

    -- Settings -------------------------------------------------------------------------------------------

    bus.Subscribe(ns.Events.SETTING_CHANGED, function(setting)
        if setting == "shareKindred" and not IsOn() then Clear(true) end
        if setting == "shareProfile" then
            for _, entry in pairs(kin) do entry.profile, entry.askedAt = nil, nil end
        end
    end)
    bus.Subscribe(ns.Events.DATA_RESET, function() Clear(false) end)

    --- Tells the user once what Kindred shares.
    function kindred.ShowNotice()
        if IsOn() and not settings.Get("kindredNoticeShown") and not messages.BlockReason() then
            settings.Set("kindredNoticeShown", true)
            log.Print(L("Kindred is on: players of your faction near you who use GrudgeHyper are warned when an enemy player kills you, and you are warned when they die. They see who killed you and in which zone. Those you met, your guild and your pact see the exact place, and tell you when they see your killer near your corpse. You can turn this off in the Bloodbound tab."))
        end
    end

    return kindred
end
