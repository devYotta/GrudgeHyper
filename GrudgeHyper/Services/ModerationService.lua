-- GrudgeHyper Services/ModerationService.lua
-- Reports, canceled kills and leaderboard bans. Every member's addon checks the sender's rank in the guild list:
-- officers and the guild master see reports, cancel kills and ban; nobody bans the guild master. Anybody else's change
-- is rejected. Reports are whispered to them and change nothing by themselves.
local _, ns = ...

local GuildBoard, WireFormat = ns.GuildBoard, ns.WireFormat
local MAX_REPORTS = 300
local RESEND_SECONDS = 120

--- deps: guildSync, guildRepo, guildRoster, calendar, identity, units, clock, bus, log
function ns.CreateModerationService(deps)
    local sync, repo, roster, calendar = deps.guildSync, deps.guildRepo, deps.guildRoster, deps.calendar
    local identity, units, clock, bus, log = deps.identity, deps.units, deps.clock, deps.bus, deps.log
    local sentAt = {} -- report and reviewer -> when it was sent
    local moderation = {}

    local REFUSED = {
        rank = "Your guild rank doesn't allow that.",
        approved = "The results of that month are already approved.",
        unlisted = "That has already been changed.",
        banned = "They're already banned for that month.",
    }

    local function OwnKey() return identity.Canonical(units.OwnFullName()) end

    local function Say(text)
        log.Print((repo.IsDemo() and "|cff9c907a(Demo)|r " or "") .. text)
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

    --- Whether a member may see reports, cancel kills and ban: officers, the rank directly below, and the guild master.
    function moderation.MayReview(key)
        if repo.IsDemo() then return moderation.IsMaster(key) end
        return HasRank(key or OwnKey(), 1)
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
            Say(string.format("You already reported %s for %s.", score.name, ns.Theme.MonthName(month)))
            return
        end
        store.ownReports[id] = { month = month, playerKey = score.key, player = score.name, reason = reason, received = {} }
        if moderation.MayReview() then AddReport(ownKey, units.OwnFullName(), month, score.key, score.name, reason) end
        Say(string.format("You reported %s. Your officers and guild master will see it, with your name.", score.name))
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
            Say(string.format("%s reported %s. You can review it in the Guild Vendetta tab, under Leaderboard and Reports.", member.name, player))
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

    --- Hides the reports about a player on this computer.
    function moderation.CloseReports(playerKey, month)
        for _, report in pairs(repo.Store().reports) do
            if report.playerKey == playerKey and report.month == month then report.isClosed = true end
        end
        bus.Publish(ns.Events.GUILD_DATA_CHANGED)
    end

    -- Decisions --------------------------------------------------------------------------------------

    function moderation.CancelKill(kill) sync.Try("VOID", { kill.id }, Say, REFUSED) end

    --- isOpen: until it is lifted, otherwise only for the month.
    function moderation.Ban(score, month, isOpen, reason)
        sync.Try("BAN", { score.key, score.name, month, isOpen and 1 or 0, reason }, Say, REFUSED)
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
            Say(string.format("%s canceled %s kill of %s. It no longer counts for guild points.", isOwn and "You" or event.author,
                kill.byKey == OwnKey() and "your" or kill.by .. "'s", kill.entry.enemy))
        elseif event.kind == "BAN" and event.playerKey == OwnKey() then
            Say(string.format("Your guild master took you off the leaderboard %s. Reason: %s.",
                event.isOpen == 1 and "until further notice" or "for " .. ns.Theme.MonthName(event.month), GuildBoard.REASONS[event.reason]))
        elseif event.kind == "BAN" and isOwn then
            Say(string.format("%s is no longer ranked. Their points are hidden, not deleted.", event.player))
        elseif event.kind == "UNBAN" and (isOwn or event.playerKey == OwnKey()) then
            Say(isOwn and string.format("%s is ranked again.", event.player) or "Your guild master put you back on the leaderboard.")
        end
    end)

    --- Every minute.
    function moderation.Tick()
        if repo.GuildName() and sync.IsSharing() then roster.Request() end
        Deliver()
    end

    return moderation
end
