-- GrudgeHyper Services/GuildOverviewService.lua
-- The numbers on the "Overview" page of the Guild Vendetta tab. Members add their Vengeance Points and achievements to their
-- regular sign of life, unless they turned profile sharing off. Nobody can verify these, so nothing is won with them.
local _, ns = ...

local L = ns.L
local Profile, GuildBoard = ns.Profile, ns.GuildBoard
local HOUR, DAY = 3600, 86400
local KEEP_SECONDS = 30 * DAY
local PERIODS = { { L("Last Hour"), HOUR }, { L("24 Hours"), DAY }, { L("7 Days"), 7 * DAY }, { L("30 Days"), 30 * DAY } }

--- deps: guildSync, guildRepo, guildRoster, profiles, wanted, assist, rallyHistory, rewards, identity, units, settings, calendar, bus
function ns.CreateGuildOverviewService(deps)
    local sync, repo, roster, profiles = deps.guildSync, deps.guildRepo, deps.guildRoster, deps.profiles
    local wanted, assist, rewards, calendar = deps.wanted, deps.assist, deps.rewards, deps.calendar
    local identity, units, settings = deps.identity, deps.units, deps.settings
    local overview = {}

    -- Vengeance Points -------------------------------------------------------------------------------

    sync.SetGreeting(function()
        local own = settings.Get("shareProfile") == true and profiles.Own()
        if own then return Profile.SummaryFields(own) end
    end)

    sync.OnGreeting(function(fields, member)
        local standings, summary = repo.Store().standings, Profile.ReadSummary(fields[1], fields[2], fields[3])
        local old = standings[member.key]
        if summary then deps.bus.Publish(ns.Events.VERSION_HEARD, member.name, summary.version) end
        standings[member.key] = summary and { name = member.name, points = summary.points, unlocked = summary.unlocked, at = calendar.Now() } or nil
        if (old and old.points) ~= (summary and summary.points) or (old and old.unlocked) ~= (summary and summary.unlocked) then
            deps.bus.Publish(ns.Events.GUILD_STANDINGS_CHANGED)
        end
    end)

    --- Members with the most Vengeance Points: { name, points, unlocked, isOwn }, and how many members are known.
    function overview.Top(count)
        local list, now, ownKey = {}, calendar.Now(), identity.Canonical(units.OwnFullName())
        local standings = repo.IsDemo() and ns.GuildDemo.Standings(now) or repo.Store().standings
        for key, entry in pairs(standings) do
            if key ~= ownKey and now - entry.at <= KEEP_SECONDS and (repo.IsDemo() or roster.IsMember(key) ~= false) then
                list[#list + 1] = entry
            end
        end
        local own = profiles.Own()
        if own then list[#list + 1] = { name = units.OwnFullName(), points = own.points, unlocked = own.unlocked, isOwn = true } end
        table.sort(list, function(a, b)
            if a.points ~= b.points then return a.points > b.points end
            if a.unlocked ~= b.unlocked then return a.unlocked > b.unlocked end
            return a.name < b.name
        end)
        local known = #list
        for i = known, count + 1, -1 do list[i] = nil end
        return list, known
    end

    -- Calls for help ---------------------------------------------------------------------------------

    --- For each period: { label, count, accepted, avenged }. Only calls this addon saw, without canceled ones.
    function overview.Calls()
        local now, result = calendar.Now(), {}
        local calls = repo.IsDemo() and ns.GuildDemo.Calls(now) or repo.Store().calls
        for i, period in ipairs(PERIODS) do
            local entry = { label = period[1], count = 0, accepted = 0, avenged = 0 }
            for _, call in pairs(calls) do
                if now - call.at <= period[2] then
                    entry.count = entry.count + 1
                    if call.isAccepted then entry.accepted = entry.accepted + 1 end
                    if call.isAvenged then entry.avenged = entry.avenged + 1 end
                end
            end
            result[i] = entry
        end
        return result
    end

    -- This month -------------------------------------------------------------------------------------

    --- { kills, hunters, bounties, open, zone, zoneKills, active, online, users, plan }. zone is nil without kills.
    function overview.Guild(summary)
        local result = { kills = 0, hunters = 0, bounties = 0, open = #summary.list, zoneKills = 0 }
        local hunters, zones = {}, {}
        for _, kill in ipairs(repo.Board().Kills(summary.month)) do
            result.kills = result.kills + 1
            if kill.isBounty then result.bounties = result.bounties + 1 end
            if not hunters[kill.byKey] then hunters[kill.byKey], result.hunters = true, result.hunters + 1 end
            if kill.zone ~= "" then zones[kill.zone] = (zones[kill.zone] or 0) + 1 end
        end
        for zone, count in pairs(zones) do
            if count > result.zoneKills or count == result.zoneKills and zone < result.zone then result.zone, result.zoneKills = zone, count end
        end
        result.active, result.online, result.plan = rewards.ActiveMembers(), sync.Available(), rewards.Plan(summary.month)
        result.users = rewards.AddonMembers()
        return result
    end

    --- { kills, bounties, answered, ahead = { name, points }, isFirst, left, wait, told, helped }. told and helped: rallies of others in the
    --- last 30 days, and how many of them the user answered. Canceled ones only count when the user was quick enough.
    function overview.Own(summary)
        local score = summary.place and summary.ranking[summary.place] or {}
        local ahead = summary.place and summary.ranking[summary.place - 1]
        local told, helped = 0, 0
        for _, rally in ipairs(deps.rallyHistory.List()) do
            if not rally.isOwn and (rally.isAnswered or rally.result ~= "canceled" and deps.rallyHistory.IsOver(rally)) then
                told, helped = told + 1, helped + (rally.isAnswered and 1 or 0)
            end
        end
        return {
            kills = score.kills or 0, bounties = score.bounties or 0, answered = score.answered or 0,
            ahead = ahead and { name = ahead.name, points = ahead.points - score.points } or nil, isFirst = summary.place == 1,
            left = math.max(0, GuildBoard.NOMINATIONS_PER_WEEK - #summary.nominations), wait = assist.WaitLeft(),
            told = told, helped = helped,
        }
    end

    function overview.Summary() return wanted.Summary() end

    --- The guild tabard's images, or nil: the example guild has none.
    function overview.Tabard()
        if repo.IsDemo() then return nil end
        return roster.TabardFiles()
    end

    return overview
end
