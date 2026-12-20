-- GrudgeHyper Services/WantedService.lua
-- Most Wanted from the user's side: nominations, kills that pay a bounty, and the chat lines about both.
-- The rules are in Domain/GuildBoard.lua, sending and storing in Services/GuildSyncService.lua.
local _, ns = ...

local GuildBoard = ns.GuildBoard
local JOIN_DELAY = 3 -- until every member has stored the kill

--- deps: guildRepo, guildSync, calendar, identity, units, clock, bus, log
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
        if reason == "unlisted" then return string.format("%s is no longer on the Most Wanted list.", subject) end
        if reason == "closed" then
            local _, count, blocked = sync.Status()
            if blocked then return "Guild features are paused: " .. blocked .. "." end
            return string.format("Not enough guildmates online (%d of %d).", count, GuildBoard.REQUIRED_COPIES)
        end
        return "That didn't work. Please try again."
    end

    -- For an event that fewer than 3 members stored. Meanwhile somebody else may have been faster.
    local function ExplainFailure(event, copies, subject)
        local board = repo.Board()
        local reason, detail
        if board then reason, detail = board.Check(event) end
        if reason then return Explain(reason, detail, subject) end
        return string.format("Not enough guildmates online to record this (%d of %d).", copies, GuildBoard.REQUIRED_COPIES)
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
    end

    --- Nominates the targeted enemy player.
    function wanted.NominateTarget()
        if not units.IsOpposingPlayer("target") then
            Say("Target a player of the enemy faction first.")
            return
        end
        local name = units.FullName("target")
        if not name then
            Say("The game hides who that is right now. Try again in a moment.")
            return
        end
        local class, level = units.Metadata("target")
        Nominate({ name = name, class = class, level = level })
    end

    --- Nominates a player from the Grudge List.
    function wanted.NominateGrudge(entry)
        Nominate({
            name = identity.Spaced(identity.DisplayKey(entry), entry.name, entry.realm), class = entry.class, level = tonumber(entry.level),
        })
    end

    --- Takes the user's active nomination back. It still uses one of the three.
    function wanted.Withdraw()
        local board = repo.Board()
        local entry = board and board.OwnNomination(OwnKey(), calendar.Now())
        if not entry then
            Say("You have no nomination to withdraw.")
            return
        end
        local isSent, reason, detail = sync.Send("WITHDRAW", { entry.enemy }, function(isStored, copies, event)
            if not isStored then Say("Your nomination stays. " .. ExplainFailure(event, copies, entry.enemy)) end
        end)
        if not isSent then Say(Explain(reason, detail, entry.enemy)) end
    end

    -- Kills ----------------------------------------------------------------------------------------

    bus.Subscribe(ns.Events.KILL_RECORDED, function(record)
        local entry, callId = wanted.Find(record.victim), answeredCall or ""
        answeredCall = nil
        if not entry then return end
        local function Fail(text)
            Say(string.format("You killed %s from the Most Wanted list. %s No guild points awarded.", entry.enemy, text))
        end
        local isSent, reason, detail = sync.Send("KILL", { entry.enemy, units.OwnLevel() or 0, tonumber(record.level) or 0, record.zone, callId },
            function(isStored, copies, event)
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
            Say(string.format("%s killed %s from the Most Wanted list.", event.author, event.enemy))
            if units.IsGroupedWith(event.author) then
                clock.After(JOIN_DELAY, function() sync.Send("JOINED", { event.id, units.OwnLevel() or 0 }) end)
            end
        elseif kill.isOwnTarget then
            Say(string.format("%s is off the list. You nominated them yourself this month, so you get no guild points.", event.enemy))
        elseif kill.points == 0 then
            Say(string.format("%s is off the list. They were too far below your level for guild points.", event.enemy))
        else
            Say(string.format("Bounty paid: %s for killing %s.", PointsText(kill.points), event.enemy))
        end
    end

    local function SayReturned(enemy, ignored)
        Say("Your nomination was returned. " .. Explain(ignored.reason, ignored.detail, enemy))
    end

    bus.Subscribe(ns.Events.GUILD_EVENT_STORED, function(event, isOwn)
        if event.kind == "KILL" then
            AnnounceKill(event, isOwn)
        elseif event.kind == "NOMINATE" then
            local ignored = repo.Board().ignored[event.id]
            if ignored then
                if isOwn then SayReturned(event.enemy, ignored) end
            elseif isOwn then
                ownNominations[event.id] = event.enemy
                Say(string.format("%s is now on your guild's Most Wanted list.", event.enemy))
            else
                Say(string.format("%s put %s on the Most Wanted list.", event.author, event.enemy))
            end
        elseif event.kind == "WITHDRAW" and isOwn then
            Say(string.format("You withdrew your nomination of %s.", event.enemy))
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
            repo.SetDemo(events, reports, isMaster)
        end
        ownNominations = {}
        bus.Publish(ns.Events.GUILD_DATA_CHANGED)
        return repo.IsDemo()
    end

    bus.Subscribe(ns.Events.DATA_RESET, function() ownNominations = {} end)

    return wanted
end
