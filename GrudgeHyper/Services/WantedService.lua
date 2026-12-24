-- GrudgeHyper Services/WantedService.lua
-- Most Wanted from the user's side: nominations, kills that pay a bounty, and the chat lines about both.
-- The rules are in Domain/GuildBoard.lua, sending and storing in Services/GuildSyncService.lua.
local _, ns = ...

local GuildBoard = ns.GuildBoard
local JOIN_DELAY = 3 -- until every member has stored the kill
local WITNESS_DELAY, WITNESS_SPREAD, WITNESSES = 5, 15, 2 -- two witnesses are enough, so the others stay silent

--- deps: guildRepo, guildSync, guildRoster, players, calendar, identity, units, clock, bus, log
function ns.CreateWantedService(deps)
    local repo, sync, calendar = deps.guildRepo, deps.guildSync, deps.calendar
    local identity, units, clock = deps.identity, deps.units, deps.clock
    local bus, log = deps.bus, deps.log
    local answeredCall -- ID of the call that the kill being recorded avenges
    local ownNominations = {} -- event ID -> enemy, for nominations stored this session
    local wanted = {}

    local function OwnKey() return identity.Canonical(units.OwnFullName()) end

    local function Say(text)
        log.Print((repo.IsDemo() and "|cff9c907a(Demo)|r " or "") .. text)
    end

    -- Why a nomination or kill did not work. subject: the enemy's name.
    local function Explain(reason, detail, subject)
        if reason == "noguild" then return "You need to be in a guild for this." end
        if reason == "off" then return "Guild sharing is off. You can turn it on in the Guild Vendetta tab." end
        if reason == "listed" then return string.format("%s is already on the list. %s nominated them.", subject, detail) end
        if reason == "killed" then return string.format("Your guild already killed %s this month. You can nominate them again next month.", subject) end
        if reason == "active" then return string.format("You can have one nomination at a time, and yours is %s.", detail) end
        if reason == "limit" then
            return string.format("You've used your %d nominations this week. You get new ones at the weekly reset.", GuildBoard.NOMINATIONS_PER_WEEK)
        end
        if reason == "unlisted" then return string.format("%s is no longer on The Hunt.", subject) end
        if reason == "closed" then
            local _, count, blocked = sync.Status()
            if blocked then return "Guild features are paused: " .. blocked .. "." end
            return sync.MissingText(count)
        end
        return "That didn't work. Please try again."
    end

    -- For an event that fewer than 3 members stored. Meanwhile somebody else may have been faster.
    local function ExplainFailure(event, copies, subject)
        local board = repo.Board()
        local reason, detail
        if board then reason, detail = board.Check(event) end
        if reason then return Explain(reason, detail, subject) end
        return sync.MissingText(copies)
    end

    --- Entry of the Most Wanted list for a player, or nil.
    function wanted.Find(key, name, realm)
        local board = repo.Board()
        if not board or not key or not (repo.IsDemo() or sync.IsSharing()) then return nil end
        local canonical = identity.Canonical(key, name, realm)
        for _, entry in ipairs(board.List(calendar.Now())) do
            if identity.Canonical(entry.enemy) == canonical then return entry end
        end
        return nil
    end

    --- Like Find, but only while kills count.
    function wanted.FindOpen(key, name, realm)
        return (sync.Status()) and wanted.Find(key, name, realm) or nil
    end

    --- Whether the user nominated this entry.
    function wanted.IsOwn(entry) return entry.byKey == OwnKey() end

    --- What the Guild Vendetta tab shows, or nil without a guild.
    function wanted.Summary(month)
        local board, now, key = repo.Board(), calendar.Now(), OwnKey()
        if not board then return nil end
        local current = calendar.Month(now)
        local ranking = board.Ranking(month or current)
        local summary = {
            list = board.List(now), own = board.OwnNomination(key, now), ownKey = key, now = now, month = current,
            nominations = board.Nominations(key, now), ranking = ranking, points = 0,
        }
        for place, score in ipairs(month == current and ranking or board.Ranking(current)) do
            if score.key == key then summary.place, summary.points = place, score.points end
        end
        return summary
    end

    -- Nominations ----------------------------------------------------------------------------------

    --- enemy: { name = "First Surname", class, level }
    local function Nominate(enemy)
        local isSent, reason, detail = sync.Send("NOMINATE", { enemy.name, enemy.class, enemy.level or 0 }, function(isStored, copies, event)
            if not isStored then Say(string.format("%s wasn't nominated. %s", enemy.name, ExplainFailure(event, copies, enemy.name))) end
        end)
        if not isSent then
            Say(Explain(reason, detail, enemy.name))
        elseif not repo.IsDemo() then
            Say(string.format("Asking your guildmates to record your nomination of %s...", enemy.name))
        end
        return isSent
    end

    --- Whether the user can nominate now: a free slot this week and no active nomination. When not, it also returns
    --- why, and says so in chat unless isQuiet. enemy: optional, to check that player too.
    function wanted.CanNominate(enemy, isQuiet)
        local board, now, key = repo.Board(), calendar.Now(), OwnKey()
        local reason, detail
        if not board then
            reason = "noguild"
        elseif not (repo.IsDemo() or sync.IsSharing()) then
            reason = "off"
        elseif board.OwnNomination(key, now) then
            reason, detail = "active", board.OwnNomination(key, now).enemy
        elseif board.Used(key, now) >= GuildBoard.NOMINATIONS_PER_WEEK then
            reason = "limit"
        elseif enemy and wanted.Find(enemy.name) then
            reason, detail = "listed", wanted.Find(enemy.name).by
        end
        if not reason then return true end
        local text = Explain(reason, detail, enemy and enemy.name)
        if not isQuiet then Say(text) end
        return false, text
    end

    --- Nominations the user has left this week.
    function wanted.NominationsLeft()
        local board = repo.Board()
        return math.max(0, GuildBoard.NOMINATIONS_PER_WEEK - (board and board.Used(OwnKey(), calendar.Now()) or 0))
    end

    --- The targeted enemy player as { name, class, level }, or nil after saying why not.
    function wanted.TargetEnemy()
        if not units.IsOpposingPlayer("target") then
            Say("Target a player of the enemy faction first.")
            return nil
        end
        local name = units.FullName("target")
        if not name then
            Say("The game hides who that is right now. Try again in a moment.")
            return nil
        end
        local class, level = units.Metadata("target")
        return { name = name, class = class, level = level }
    end

    --- A Grudge List entry as { name, class, level }.
    function wanted.GrudgeEnemy(entry)
        return { name = identity.Spaced(identity.DisplayKey(entry), entry.name, entry.realm), class = entry.class, level = tonumber(entry.level) }
    end

    --- Nominates a player. Final: a nomination can't be taken back. Ask the user first.
    wanted.Nominate = Nominate

    -- Nominations are final. Every addon refuses a withdrawal.
    sync.SetLiveCheck("WITHDRAW", function() return "final" end)

    -- Kills ----------------------------------------------------------------------------------------

    --- Adds the guildmates in the user's group to the fields of a kill. Only they can get points for helping.
    function wanted.AddGroup(fields)
        local keys = {}
        for _, name in ipairs(units.NearbyGroup()) do
            local key = identity.Canonical(name)
            if deps.guildRoster.IsMember(key) ~= false then keys[#keys + 1] = key end
        end
        fields[#fields + 1] = GuildBoard.WriteGroup(keys, fields)
        return fields
    end

    -- A guildmate's kill was stored. Whoever was in the group reports it, and so do a few others who saw the enemy
    -- shortly before. Officers see who can confirm a kill.
    local function ReportPart(event)
        local kill, ownKey = repo.Board().Kill(event.id), OwnKey()
        if not kill then return end
        if kill.group[ownKey] and kill.callerKey ~= ownKey then
            clock.After(JOIN_DELAY, function() sync.Send("JOINED", { event.id, units.OwnLevel() or 0 }) end)
            return
        end
        local seen = deps.players.FindEncounter(event.enemy)
        if not kill.group[ownKey] and (not seen or not seen.lastSeen or clock.Now() - seen.lastSeen > GuildBoard.WITNESS_SECONDS) then return end
        clock.After(WITNESS_DELAY + math.random() * WITNESS_SPREAD, function()
            local current = repo.Board() and repo.Board().Kill(event.id)
            if current and ns.Util.Count(current.witnesses) < WITNESSES then sync.Send("WITNESS", { event.id }) end
        end)
    end

    bus.Subscribe(ns.Events.KILL_RECORDED, function(record)
        local entry, callId = wanted.Find(record.victim), answeredCall or ""
        answeredCall = nil
        if not entry then return end
        local function Fail(text)
            Say(string.format("You killed %s from The Hunt. %s No guild points awarded.", entry.enemy, text))
        end
        local isSent, reason, detail = sync.Send("KILL", wanted.AddGroup({ entry.enemy, units.OwnLevel() or 0, tonumber(record.level) or 0,
            record.zone or "", callId }), function(isStored, copies, event)
            if not isStored then Fail(ExplainFailure(event, copies, entry.enemy)) end
        end)
        if not isSent then Fail(Explain(reason, detail, entry.enemy)) end
    end)

    --- The kill that is being recorded also avenges a call for help.
    function wanted.AnswerCall(callId) answeredCall = callId end

    local function PointsText(points) return ns.Util.CountOf(points, "guild point") end

    local function AnnounceKill(event, isOwn)
        local kill = repo.Board().Kill(event.id)
        if not kill then
            if isOwn then Say(string.format("Somebody else killed %s first. No guild points awarded.", event.enemy)) end
        elseif not isOwn then
            Say(string.format("%s killed %s from The Hunt.", event.author, event.enemy))
        elseif kill.isOwnTarget then
            Say(string.format("%s is off the list. You nominated them yourself this month, so you get no guild points.", event.enemy))
        elseif kill.points == 0 then
            Say(string.format("%s is off the list. They were too far below your level for guild points.", event.enemy))
        else
            Say(string.format("The Hunt pays %s for killing %s.", PointsText(kill.points), event.enemy))
        end
    end

    local function SayReturned(enemy, ignored)
        Say("Your nomination was returned. " .. Explain(ignored.reason, ignored.detail, enemy))
    end

    bus.Subscribe(ns.Events.GUILD_EVENT_STORED, function(event, isOwn)
        if (event.kind == "KILL" or event.kind == "AID") and not isOwn then ReportPart(event) end
        if event.kind == "KILL" then
            AnnounceKill(event, isOwn)
        elseif event.kind == "NOMINATE" then
            local ignored = repo.Board().ignored[event.id]
            if ignored then
                if isOwn then SayReturned(event.enemy, ignored) end
            elseif isOwn then
                ownNominations[event.id] = event.enemy
                Say(string.format("%s is now on your guild's Hunt.", event.enemy))
            else
                Say(string.format("%s put %s on The Hunt.", event.author, event.enemy))
            end
        elseif event.kind == "JOINED" and isOwn then
            local kill, points = repo.Board().Kill(event.killId), repo.Board().PointsOf(event.id)
            if kill and points > 0 then
                Say(string.format("%s for helping %s kill %s.", PointsText(points), kill.by, kill.entry.enemy))
            end
        end
    end)

    -- Two members may nominate at the same moment. The earlier one counts as soon as both are known.
    bus.Subscribe(ns.Events.GUILD_DATA_CHANGED, function()
        local board = repo.Board()
        for id, enemy in pairs(ownNominations) do
            local ignored = board and board.ignored[id]
            if ignored then
                ownNominations[id] = nil
                SayReturned(enemy, ignored)
            end
        end
    end)

    --- Starts or ends the demo. Nothing in it is saved or sent. isMaster: the user plays the guild master.
    function wanted.ToggleDemo(isMaster)
        isMaster = isMaster == true
        if repo.IsDemo() and (not isMaster or repo.IsDemoMaster()) then
            repo.SetDemo(nil)
        else
            local now = calendar.Now()
            local months = { current = calendar.Month(now) }
            months.last = calendar.MonthBefore(months.current)
            local events, reports = ns.GuildDemo.Create(units.OwnFullName(), identity.Canonical, now, calendar.MonthStart(now), months, isMaster)
            repo.SetDemo(events, reports, isMaster, ns.GuildDemo.Rallies(units.OwnFullName(), calendar.Now()))
        end
        ownNominations = {}
        bus.Publish(ns.Events.GUILD_DATA_CHANGED)
        return repo.IsDemo()
    end

    bus.Subscribe(ns.Events.DATA_RESET, function() ownNominations = {} end)

    return wanted
end
