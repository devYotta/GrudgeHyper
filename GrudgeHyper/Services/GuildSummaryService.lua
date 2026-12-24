-- GrudgeHyper Services/GuildSummaryService.lua
-- Tells players the user meets about the user's guild, and collects what they tell about theirs. It follows the
-- exchange of profiles: whoever sent a profile gets the summary. A received summary only counts when the game shows
-- the sender as a member of that guild. Summaries of other guilds are never passed on.
local _, ns = ...

local L = ns.L
local GuildSummary, WireFormat = ns.GuildSummary, ns.WireFormat
local SEND_AGAIN_SECONDS = 600
local MAX_WAITING = 5        -- messages; summaries only use free capacity
local MAX_REMEMBERED = 500   -- players
local CALL_SECONDS = 30 * 86400
local SCAN_SECONDS, SCAN_STEP = 30, 1.5

--- deps: messages, guildRepo, guildSync, guildHistory, encounteredGuilds, profiles, rewards, moderation, groupActions, identity, units,
---       settings, calendar, clock, bus, log
function ns.CreateGuildSummaryService(deps)
    local messages, repo, sync, guilds = deps.messages, deps.guildRepo, deps.guildSync, deps.encounteredGuilds
    local profiles, rewards, moderation = deps.profiles, deps.rewards, deps.moderation
    local identity, units, settings = deps.identity, deps.units, deps.settings
    local calendar, clock, bus, log = deps.calendar, deps.clock, deps.bus, deps.log
    local guildOf, remembered = {}, 0 -- canonical player name -> guild the game showed
    local sentAt = {}
    local scan -- { endsAt, asked }
    local summaries = {}

    local function Say(text)
        log.Print((repo.IsDemo() and L("|cff9c907a(Demo)|r ") or "") .. text)
    end

    -- The user's guild -------------------------------------------------------------------------------

    --- Numbers of the user's guild as this member knows them, or nil without a guild or without guild sharing.
    function summaries.Own()
        local store = repo.Store()
        if not store or not (repo.IsDemo() or sync.IsSharing()) then return nil end
        local summary = {
            active = rewards.ActiveMembers(), avenged = 0, finished = 0, paid = 0, unanswered = 0, rewards = 0,
            isRecruiting = repo.Board().IsRecruiting(),
        }
        for _, call in pairs(store.calls) do
            local age = calendar.Now() - call.at
            if age <= CALL_SECONDS and (call.isOver or age > ns.AssistCall.CALL_SECONDS) then
                summary.finished = summary.finished + 1
                if call.isAvenged then summary.avenged = summary.avenged + 1 end
            end
        end
        for _, entry in ipairs(rewards.History()) do
            summary.rewards = summary.rewards + 1
            if entry.answer == "paid" then summary.paid = summary.paid + 1 end
            if not entry.answer then summary.unanswered = summary.unanswered + 1 end
        end
        return summary
    end

    -- Remembers calls for help, whether somebody accepted, and how they ended. Canceled ones do not count.
    bus.Subscribe(ns.Events.ASSIST_CHANGED, function(call)
        if not call or repo.IsDemo() or not repo.Store() then return end
        local calls = repo.Store().calls
        if call.result == "canceled" then
            calls[call.id] = nil
            return
        end
        local entry = calls[call.id] or { at = call.at }
        calls[call.id] = entry
        if next(call.helpers) then entry.isAccepted = true end
        if call.result then entry.isOver, entry.isAvenged = true, call.result == "killed" end
    end)

    sync.SetLiveCheck("RECRUIT", function(event) return not moderation.IsMaster(event.authorKey) and "rank" or nil end)
    deps.guildHistory.SetAuthority("RECRUIT", function(key) return moderation.IsMaster(key) end)

    --- Only the guild master.
    function summaries.SetRecruiting(isOn)
        return sync.Try("RECRUIT", { isOn and 1 or 0 }, Say, { rank = L("Only the guild master can do that."), unlisted = L("Nothing to change.") })
    end

    bus.Subscribe(ns.Events.GUILD_EVENT_STORED, function(event, isOwn)
        if event.kind == "RECRUIT" and isOwn then
            Say(event.isOn == 1 and L("Your guild is now shown as recruiting to players your guildmates meet.")
                or L("Your guild is no longer shown as recruiting."))
        end
    end)

    -- Exchange ---------------------------------------------------------------------------------------

    local function Remember(unit)
        if not units.IsPlayer(unit) or not units.IsOwnFaction(unit) then return end
        local name, guild = units.FullName(unit), units.Guild(unit)
        if not name then return end
        local key = identity.Canonical(name)
        if guildOf[key] == nil then remembered = remembered + 1 end
        if remembered > MAX_REMEMBERED then guildOf, remembered = {}, 1 end
        guildOf[key] = guild or false
    end

    -- The guild the game shows for a player: seen earlier, or visible now. Nil when not known.
    local function GuildOf(key)
        if not guildOf[key] then
            for _, unit in ipairs(units.VisibleFriends()) do
                if identity.Canonical(units.FullName(unit) or "") == key then Remember(unit) end
            end
        end
        return guildOf[key] or nil
    end

    bus.Subscribe(ns.Events.MOUSEOVER_SETTLED, function() Remember("mouseover") end, 10)
    bus.Subscribe(ns.Events.TARGET_CHANGED, function() Remember("target") end, 10)

    bus.Subscribe(ns.Events.PROFILE_RECEIVED, function(entry)
        if entry.isOwn or repo.IsDemo() or messages.Waiting() >= MAX_WAITING or settings.Get("shareProfile") ~= true then return end
        local key, now, own = identity.Canonical(entry.displayName), clock.Now(), summaries.Own()
        if not own or GuildOf(key) == repo.GuildName() or now - (sentAt[key] or -SEND_AGAIN_SECONDS) < SEND_AGAIN_SECONDS then return end
        for other, at in pairs(sentAt) do
            if now - at >= SEND_AGAIN_SECONDS then sentAt[other] = nil end
        end
        sentAt[key] = now
        messages.Whisper(entry.displayName, WireFormat.Encode("GUILD", GuildSummary.Fields(repo.GuildName(), own)))
    end)

    messages.Handle("GUILD", function(fields, sender, channel)
        local guild, summary = GuildSummary.Read(fields)
        if channel ~= "WHISPER" or not guild or settings.Get("shareProfile") ~= true then return end
        local key = identity.Canonical(sender)
        if GuildOf(key) ~= guild or guild == units.Guild("player") then
            log.Trace("guild summary from %s ignored: the game shows another guild", sender)
            return
        end
        guilds.Add(guild, key, sender, summary)
        bus.Publish(ns.Events.GUILDS_MET_CHANGED)
    end)

    -- The list ---------------------------------------------------------------------------------------

    local ORDER = {
        name = function(entry) return entry.name:lower() end,
        met = function(entry) return -entry.at end,
        active = function(entry) return -entry.summary.active end,
        calls = function(entry) return entry.summary.finished > 0 and -entry.summary.avenged / entry.summary.finished or 1 end,
        rewards = function(entry) return entry.summary.rewards > 0 and -entry.summary.paid / entry.summary.rewards or 1 end,
    }

    --- Guilds the user met. order: "met", "active", "calls", "rewards" or "name"
    function summaries.List(order)
        local list = {}
        if repo.IsDemo() then
            for name, guild in pairs(ns.GuildDemo.Guilds(calendar.Now())) do list[#list + 1] = guilds.Describe(name, guild) end
        else
            list = guilds.List()
        end
        local value = ORDER[order]
        table.sort(list, function(a, b)
            if value(a) ~= value(b) then return value(a) < value(b) end
            return a.name < b.name
        end)
        return list
    end

    --- Opens an empty whisper to the member who told about the guild. Only from a click.
    function summaries.Contact(entry)
        if repo.IsDemo() then
            Say(L("In a real list, this would open a whisper to %s.", entry.contact))
        elseif not deps.groupActions.OpenWhisper(entry.contact) then
            Say(L("The chat didn't open. You can whisper %s yourself.", entry.contact))
        end
    end

    -- Looking for guilds -------------------------------------------------------------------------------

    --- Seconds until the search ends, or nil when there is none.
    function summaries.ScanSecondsLeft() return scan and math.max(0, scan.endsAt - clock.Now()) end

    -- Asks one player at a time, whoever is visible at that moment.
    local function ScanStep()
        if not scan then return end
        if clock.Now() >= scan.endsAt then
            Say(scan.asked > 0 and L("Asked %s nearby. Guilds they share appear in your list.", ns.Util.CountOf(scan.asked, "player"))
                or L("Nobody new is close enough. Friendly nameplates help, because they show who is around you."))
            scan = nil
            bus.Publish(ns.Events.GUILDS_MET_CHANGED)
            return
        end
        for _, unit in ipairs(units.VisibleFriends()) do
            Remember(unit)
            if profiles.Ask(unit) then
                scan.asked = scan.asked + 1
                break
            end
        end
        clock.After(math.max(0.1, math.min(SCAN_STEP, scan.endsAt - clock.Now())), ScanStep) -- ends on time
    end

    --- Asks the players around the user for half a minute. Only from a click.
    function summaries.Scan()
        local blocked = messages.BlockReason()
        if scan then return end
        if repo.IsDemo() then
            Say(L("In a real list, this would ask the players around you about their guilds."))
        elseif settings.Get("shareProfile") ~= true then
            Say(L("Turn on profile sharing in Settings first. Players only answer those who share as well."))
        elseif blocked then
            Say(L("You can't look for guilds now: %s.", blocked))
        elseif units.InCombat() then
            Say(L("You can't look for guilds during combat."))
        else
            scan = { endsAt = clock.Now() + SCAN_SECONDS, asked = 0 }
            ScanStep()
            bus.Publish(ns.Events.GUILDS_MET_CHANGED)
        end
    end

    bus.Subscribe(ns.Events.DATA_RESET, function() guildOf, remembered, sentAt, scan = {}, 0, {}, nil end)

    return summaries
end
