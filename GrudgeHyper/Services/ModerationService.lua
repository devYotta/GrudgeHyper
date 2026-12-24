-- GrudgeHyper Services/ModerationService.lua
-- Reports, canceled kills and leaderboard bans. Every member's addon checks the sender's rank in the guild list:
-- officers and the guild master see reports, cancel kills and ban; nobody bans the guild master. Anybody else's change
-- is rejected. Reports are whispered to them and change nothing by themselves.
local _, ns = ...

local L = ns.L
local GuildBoard, WireFormat = ns.GuildBoard, ns.WireFormat
local MAX_REPORTS = 300
local RESEND_SECONDS = 120
local REPEATED_KILLS = 3 -- a month, by the same helper for the same member

--- deps: guildSync, guildHistory, guildRepo, guildRoster, calendar, identity, units, clock, bus, log
function ns.CreateModerationService(deps)
    local sync, repo, roster, calendar = deps.guildSync, deps.guildRepo, deps.guildRoster, deps.calendar
    local history = deps.guildHistory
    local identity, units, clock, bus, log = deps.identity, deps.units, deps.clock, deps.bus, deps.log
    local sentAt = {} -- report and reviewer -> when it was sent
    local moderation = {}

    local REFUSED = {
        rank = L("Your guild rank doesn't allow that."),
        approved = L("The results of that month are already approved."),
        unlisted = L("That has already been changed."),
        banned = L("They're already banned for that month."),
    }

    local function OwnKey() return identity.Canonical(units.OwnFullName()) end

    local function Say(text)
        log.Print((repo.IsDemo() and L("|cff9c907a(Demo)|r ") or "") .. text)
    end

    -- Ranks ----------------------------------------------------------------------------------------

    local function HasRank(key, lowest)
        local rank = roster.RankOf(key)
        return rank ~= nil and rank <= lowest
    end

    --- key: canonical name, nil for the user.
    function moderation.IsMaster(key)
        if repo.IsDemo() then return repo.IsDemoMaster() and (key == nil or key == OwnKey()) end
        return HasRank(key or OwnKey(), 0)
    end

    --- The lowest guild rank that counts as officer, and its name if the game tells it.
    function moderation.OfficerRank()
        local board = repo.Board()
        local rank = board and board.OfficerRank() or 1
        return rank, roster.RankName(rank)
    end

    --- Whether a member may see reports, cancel kills and ban: the guild master and the officers. Officers are the rank
    --- directly below the guild master, unless the guild master chose another one.
    function moderation.MayReview(key)
        if repo.IsDemo() then return moderation.IsMaster(key) end
        return HasRank(key or OwnKey(), (moderation.OfficerRank()))
    end

    --- Whether the user may ban this player. Nobody bans the guild master, or themselves.
    function moderation.MayBan(playerKey)
        return moderation.MayReview() and playerKey ~= OwnKey() and not moderation.IsMaster(playerKey)
    end

    local function CheckBan(event)
        local isValid = moderation.MayReview(event.authorKey) and event.playerKey ~= event.authorKey
            and not moderation.IsMaster(event.playerKey) and identity.Canonical(event.player) == event.playerKey
        return not isValid and "rank" or nil
    end
    sync.SetLiveCheck("BAN", CheckBan)
    sync.SetLiveCheck("UNBAN", CheckBan)
    sync.SetLiveCheck("VOID", function(event) return not moderation.MayReview(event.authorKey) and "rank" or nil end)
    sync.SetLiveCheck("OFFICERS", function(event) return not moderation.IsMaster(event.authorKey) and "rank" or nil end)

    -- An old decision is only believed when it comes from somebody who could make it today.
    local function ReviewerSays(key) return moderation.MayReview(key) end
    local function CheckOldBan(event) return moderation.IsMaster(event.playerKey) and "rank" or nil end
    history.SetAuthority("BAN", ReviewerSays, CheckOldBan)
    history.SetAuthority("UNBAN", ReviewerSays)
    history.SetAuthority("VOID", ReviewerSays)
    history.SetAuthority("OFFICERS", function(key) return moderation.IsMaster(key) end)

    -- Reports --------------------------------------------------------------------------------------

    local function ReportId(byKey, playerKey, month) return byKey .. "/" .. playerKey .. "/" .. month end

    local function AddReport(byKey, by, month, playerKey, player, reason)
        local reports, id = repo.Store().reports, ReportId(byKey, playerKey, month)
        if reports[id] or ns.Util.Count(reports) >= MAX_REPORTS then return false end
        reports[id] = { by = by, month = month, playerKey = playerKey, player = player, reason = reason, at = calendar.Now() }
        bus.Publish(ns.Events.GUILD_DATA_CHANGED)
        return true
    end

    -- Brings the user's reports to every officer and the guild master, whenever they are online. Never to the
    -- reported player.
    local function Deliver()
        local store, now = repo.Store(), clock.Now()
        if repo.IsDemo() or not store or not sync.IsSharing() then return end
        for id, report in pairs(store.ownReports) do
            for _, member in ipairs(sync.Members()) do
                local key = id .. "/" .. member.key
                if not report.received[member.key] and member.key ~= report.playerKey and moderation.MayReview(member.key)
                    and now - (sentAt[key] or -RESEND_SECONDS) >= RESEND_SECONDS then
                    sentAt[key] = now
                    sync.Whisper(member, "REPORT", report.month, report.playerKey, report.player, report.reason)
                end
            end
        end
    end

    --- score: an entry of the leaderboard. reason: index in GuildBoard.REASONS
    function moderation.Report(score, month, reason)
        local store, ownKey = repo.Store(), OwnKey()
        if not store or score.key == ownKey then return end
        local id = ReportId(ownKey, score.key, month)
        if store.ownReports[id] then
            Say(L("You already reported %s for %s.", score.name, ns.Theme.MonthName(month)))
            return
        end
        store.ownReports[id] = { month = month, playerKey = score.key, player = score.name, reason = reason, received = {} }
        if moderation.MayReview() then AddReport(ownKey, units.OwnFullName(), month, score.key, score.name, reason) end
        Say(L("You reported %s. Your officers and guild master will see it, with your name.", score.name))
        Deliver()
    end

    sync.HandleWhisper("REPORT", function(fields, member)
        local month, playerKey, player = GuildBoard.ReadMonth(fields[1]), GuildBoard.ReadName(fields[2]), GuildBoard.ReadName(fields[3])
        local reason, current = WireFormat.ReadNumber(fields[4], #GuildBoard.REASONS), calendar.Month(calendar.Now())
        if not month or not playerKey or not player or not reason or reason < 1 or not moderation.MayReview()
            or playerKey == OwnKey() or identity.Canonical(player) ~= playerKey
            or (month ~= current and month ~= calendar.MonthBefore(current)) then
            return
        end
        if AddReport(member.key, member.name, month, playerKey, player, reason) then
            Say(L("%s reported %s. You can review it in the Guild Vendetta tab, under Leaderboard and Reports.", member.name, player))
        end
        sync.Whisper(member, "GOT", month, playerKey)
    end)

    sync.HandleWhisper("GOT", function(fields, member)
        local report = fields[1] and fields[2] and repo.Store().ownReports[ReportId(OwnKey(), fields[2], fields[1])]
        if report then report.received[member.key] = true end
    end)

    --- Open reports of a month: player key -> list of { by, reason, at }, oldest first.
    function moderation.Reports(month)
        local found, store = {}, repo.Store()
        for _, report in pairs(store and moderation.MayReview() and store.reports or {}) do
            if report.month == month and not report.isClosed then
                found[report.playerKey] = found[report.playerKey] or {}
                table.insert(found[report.playerKey], report)
            end
        end
        for _, list in pairs(found) do
            table.sort(list, function(a, b)
                if a.at ~= b.at then return a.at < b.at end
                return a.by < b.by
            end)
        end
        return found
    end

    local function Close(playerKey, month)
        local name
        for _, report in pairs(repo.Store().reports) do
            if report.playerKey == playerKey and report.month == month and not report.isClosed then report.isClosed, name = true, report.player end
        end
        if name then bus.Publish(ns.Events.GUILD_DATA_CHANGED) end
        return name
    end

    --- Hides the reports about a player, also for the other officers who are online.
    function moderation.CloseReports(playerKey, month)
        Close(playerKey, month)
        for _, member in ipairs(sync.Members()) do
            if member.key ~= playerKey and moderation.MayReview(member.key) then sync.Whisper(member, "HANDLED", month, playerKey) end
        end
    end

    sync.HandleWhisper("HANDLED", function(fields, member)
        local month, playerKey = GuildBoard.ReadMonth(fields[1]), GuildBoard.ReadName(fields[2])
        if not month or not playerKey or playerKey == member.key or not moderation.MayReview() or not moderation.MayReview(member.key) then return end
        local name = Close(playerKey, month)
        if name then Say(L("%s took care of the reports about %s.", member.name, name)) end
    end)

    -- Review ----------------------------------------------------------------------------------------

    local function IsLate(id)
        local store = repo.Store()
        return store.late[id] == true
    end

    --- What an officer should look at before points are worth gold. Returns the kills of a month with something unusual,
    --- the newest first: { kill, reasons = { "nobody", "pair", "late" }, count }. count: kills by the same helper for the
    --- same member. nobody: no witness. late: received later, so nobody here saw it being sent.
    function moderation.Review(month)
        local board = repo.Board()
        if not board then return {} end
        local list, helped, kills = {}, {}, board.Kills(month)
        for _, kill in ipairs(kills) do
            if kill.callerKey then
                local pair = kill.byKey .. ">" .. kill.callerKey
                helped[pair] = (helped[pair] or 0) + 1
            end
        end
        for _, kill in ipairs(kills) do
            local reasons, count = {}, kill.callerKey and helped[kill.byKey .. ">" .. kill.callerKey] or 0
            if not next(kill.witnesses) then reasons[#reasons + 1] = "nobody" end
            if count >= REPEATED_KILLS then reasons[#reasons + 1] = "pair" end
            if IsLate(kill.id) then reasons[#reasons + 1] = "late" end
            if #reasons > 0 then list[#list + 1] = { kill = kill, reasons = reasons, count = count } end
        end
        table.sort(list, function(a, b)
            if a.kill.time ~= b.kill.time then return a.kill.time > b.kill.time end
            return a.kill.id < b.kill.id
        end)
        return list
    end

    -- Decisions --------------------------------------------------------------------------------------

    function moderation.CancelKill(kill) sync.Try("VOID", { kill.id }, Say, REFUSED) end

    --- isOpen: until it is lifted, otherwise only for the month.
    function moderation.Ban(score, month, isOpen, reason)
        sync.Try("BAN", { score.key, score.name, month, isOpen and 1 or 0, reason }, Say, REFUSED)
    end

    --- For the guild master: every rank from the top down to this one counts as officer.
    function moderation.SetOfficerRank(rank)
        return sync.Try("OFFICERS", { rank }, Say, { rank = L("Only the guild master can do that."), unlisted = L("That is already set.") })
    end

    function moderation.LiftBan(score) sync.Try("UNBAN", { score.key, score.name }, Say, REFUSED) end

    --- The user's own ban for a month, or nil: { reason, isOpen, month }
    function moderation.OwnBan(month)
        local board = repo.Board()
        return board and board.BanOf(OwnKey(), month)
    end

    bus.Subscribe(ns.Events.GUILD_EVENT_STORED, function(event, isOwn)
        local board = repo.Board()
        if board.ignored[event.id] then return end
        if event.kind == "VOID" then
            local kill = board.Kill(event.killId)
            local isOwnKill = kill.byKey == OwnKey()
            Say((isOwn and (isOwnKill and L("You canceled your kill of %s.", kill.entry.enemy) or L("You canceled %s's kill of %s.", kill.by, kill.entry.enemy))
                or isOwnKill and L("%s canceled your kill of %s.", event.author, kill.entry.enemy)
                or L("%s canceled %s's kill of %s.", event.author, kill.by, kill.entry.enemy)) .. " " .. L("It no longer counts for guild points."))
        elseif event.kind == "BAN" and event.playerKey == OwnKey() then
            Say(L("%s took you off the leaderboard %s. Reason: %s.", event.author,
                event.isOpen == 1 and L("until further notice") or L("for %s", ns.Theme.MonthName(event.month)), GuildBoard.REASONS[event.reason]))
        elseif event.kind == "BAN" and isOwn then
            Say(L("%s is no longer ranked. Their points are hidden, not deleted.", event.player))
        elseif event.kind == "UNBAN" and (isOwn or event.playerKey == OwnKey()) then
            Say(isOwn and L("%s is ranked again.", event.player) or L("%s put you back on the leaderboard.", event.author))
        elseif event.kind == "OFFICERS" and (isOwn or moderation.MayReview()) then
            local rank, name = moderation.OfficerRank()
            Say(L("Officers in the Guild Vendetta tab are now all ranks from the top down to %s.", name or L("rank %s", rank + 1)))
        end
    end)

    --- Every minute.
    function moderation.Tick()
        if repo.GuildName() and sync.IsSharing() then roster.Request() end
        Deliver()
    end

    return moderation
end
