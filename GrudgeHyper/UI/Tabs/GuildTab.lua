-- GrudgeHyper UI/Tabs/GuildTab.lua
-- "Guild": hunting status and its pages: bounties with the monthly leaderboard, calls for help, rewards, and for
-- officers a page to manage them. Without a guild, or while sharing is off, it explains what the tab is for.
local _, ns = ...

local Theme = ns.Theme
local COPIES = ns.GuildBoard.REQUIRED_COPIES
local OPEN_COLOR, CLOSED_COLOR = "|cffa3e635", "|cffff6655"
local PAGES = { "board", "assist", "rewards", "manage" }

local INTRO = "Hunt the same enemies as your guildmates.\n\n"
    .. "|cffffc864Most Wanted|r   Nominate enemy players, up to 3 each week. Whoever kills one earns guild points.\n\n"
    .. "|cffffc864Calls for Help|r   When an enemy kills you, call your guild. Helpers earn points for avenging you.\n\n"
    .. "|cffffc864Leaderboard|r   A new race every month. Guild points are separate from your Vengeance Points.\n\n"
    .. "|cffffc864Rewards|r   Your guild master can promise gold to the first three places, and pays it themselves."
local PRIVACY = "While this is on, guildmates with GrudgeHyper see your nominations, your kills from the list with their zone and time, "
    .. "and your guild points. When you call for help or help somebody, they also see where you died and where you saw the enemy. "
    .. "If you report a player, your officers and guild master see your name. Your grudges, notes and other deaths stay private."

--- deps: widgets, dialogs, view, wanted, assist, moderation, rewards, guildRepo, guildSync, calendar, settings
function ns.CreateGuildTab(deps)
    local widgets, wanted, repo = deps.widgets, deps.wanted, deps.guildRepo
    local assist, view = deps.assist, deps.view
    local moderation, rewards, dialogs = deps.moderation, deps.rewards, deps.dialogs
    local assistance, manage = ns.CreateGuildAssistance(deps), ns.CreateGuildManage(deps)
    local sections = { assist = assistance, rewards = ns.CreateGuildRewards(deps), manage = manage }
    local sync, calendar, settings = deps.guildSync, deps.calendar, deps.settings
    local tab = { id = "guild" }
    local panel, board, bounties, intro
    local pageButtons = {}
    local month -- nil: the current one
    local scoreKey, shownGuild -- selected player; guild or demo the pages were drawn for

    local function Short(duration)
        return (Theme.Ago(duration):gsub(" ago$", ""))
    end

    local function LevelAndClass(entry)
        return Theme.LevelAndClass(entry.level > 0 and entry.level or nil, entry.class ~= "UNKNOWN" and entry.class or nil)
    end

    -- Board ----------------------------------------------------------------------------------------

    local function BuildStatus()
        local pane = widgets.CreateInset(board, 0, 0, 828, 56)
        board.status = widgets.CreateText(pane, "GameFontNormal", "TOPLEFT", pane, "TOPLEFT", 14, -11, 520)
        board.statusDetail = widgets.CreateText(pane, "GameFontHighlightSmall", "TOPLEFT", pane, "TOPLEFT", 14, -32, 520)
        board.place = widgets.CreateText(pane, "GameFontNormal", "TOPRIGHT", pane, "TOPRIGHT", -14, -11, 260)
        board.left = widgets.CreateText(pane, "GameFontHighlightSmall", "TOPRIGHT", pane, "TOPRIGHT", -14, -32, 260)
        board.place:SetJustifyH("RIGHT")
        board.left:SetJustifyH("RIGHT")
    end

    local function BuildPages()
        for i, pageId in ipairs(PAGES) do
            local button = widgets.CreateSelectButton(board, 200, 26, function()
                view.guildPage = pageId
                tab.Refresh()
            end)
            button:SetPoint("TOPLEFT", board, "TOPLEFT", (i - 1) * 208, -64)
            pageButtons[pageId] = button
        end
        bounties = CreateFrame("Frame", nil, board)
        bounties:SetAllPoints()
    end

    local function WantedTooltip(row, tooltip)
        local entry = row.item
        tooltip:SetText(entry.enemy, 1.00, 0.78, 0.39)
        tooltip:AddLine(LevelAndClass(entry), 0.9, 0.9, 0.9)
        tooltip:AddLine("Nominated by " .. entry.by .. " on " .. Theme.Clock(entry.at), 0.9, 0.9, 0.9)
        tooltip:AddLine(string.format("The kill is worth %d guild points, and %d for group members.", ns.GuildBoard.POINTS.KILL,
            ns.GuildBoard.POINTS.JOINED), 0.64, 0.90, 0.21, true)
        tooltip:AddLine("Half if they are more than 5 levels below you, nothing beyond 10 levels. Nobody earns points for an enemy they nominated.", 0.7, 0.7, 0.7, true)
    end

    local function BuildWanted()
        widgets.CreateSectionHeader(bounties, 0, -100, 500, "Most Wanted")
        board.list = widgets.CreateList(bounties, "GuildWantedScroll", 0, -128, 500, 296, 40, nil, WantedTooltip)
        board.empty = widgets.CreateWrappedText(board.list.inset, "GameFontDisable", 20, -20, 450)
        board.empty:SetText("Nobody is wanted right now. Target an enemy player and nominate them, or pick somebody from your Grudge List.")
        board.nominate = widgets.CreateButton(bounties, 180, "Nominate Your Target", wanted.NominateTarget)
        board.nominate:SetPoint("TOPLEFT", board, "TOPLEFT", 0, -434)
        board.withdraw = widgets.CreateButton(bounties, 170, "Withdraw Nomination", wanted.Withdraw)
        board.withdraw:SetPoint("LEFT", board.nominate, "RIGHT", 10, 0)
        board.leave = widgets.CreateButton(bounties, 130, "Turn Off Sharing", function()
            if repo.IsDemo() then wanted.ToggleDemo() else settings.Set("shareGuild", false) end
        end)
        board.leave:SetPoint("LEFT", board.withdraw, "RIGHT", 10, 0)
    end

    local function ScoreTooltip(row, tooltip)
        local score = row.item
        tooltip:SetText(score.name, 1.00, 0.78, 0.39)
        tooltip:AddLine(ns.Util.CountOf(score.points, "guild point"), 0.9, 0.9, 0.9)
        tooltip:AddLine(ns.Util.CountOf(score.kills, "kill") .. ", " .. ns.Util.CountOf(score.assists, "assist"), 0.9, 0.9, 0.9)
    end

    local function ConfirmReport(reason)
        local score, reportMonth = board.reported, month or calendar.Month(calendar.Now())
        if not score then return end
        dialogs.Confirm({
            title = string.format("Report %s?", score.name),
            message = string.format("Reason: %s.\n\nYour officers and guild master will see this report with your name. It changes nothing until they review it.",
                ns.GuildBoard.REASONS[reason]),
            confirmLabel = "Send Report",
            onConfirm = function() moderation.Report(score, reportMonth, reason) end,
        })
    end

    local function BuildReport()
        board.report = widgets.CreateDropdown(bounties, {
            width = 312, caption = "Report:",
            options = function()
                local options = {}
                for i, text in ipairs(ns.GuildBoard.REASONS) do options[i] = { value = i, label = text } end
                return options
            end,
            current = function() return nil end,
            onSelect = function(reason)
                tab.Refresh()
                ConfirmReport(reason)
            end,
        })
        board.report:SetPoint("TOPLEFT", board, "TOPLEFT", 516, -434)
        board.reportHint = widgets.CreateText(bounties, "GameFontDisableSmall", "TOPLEFT", board, "TOPLEFT", 520, -440, 300)
        board.reportHint:SetText("Something looks wrong? Click a player to report them.")
    end

    local function BuildLeaderboard()
        widgets.CreateSectionHeader(bounties, 516, -100, 312, "Leaderboard")
        board.months = widgets.CreateDropdown(bounties, {
            width = 312, caption = "Month:",
            options = function()
                local current = calendar.Month(calendar.Now())
                local previous = calendar.MonthBefore(current)
                return { { value = current, label = Theme.MonthName(current) }, { value = previous, label = Theme.MonthName(previous) } }
            end,
            current = function() return month or calendar.Month(calendar.Now()) end,
            onSelect = function(value)
                month = value ~= calendar.Month(calendar.Now()) and value or nil
                tab.Refresh()
            end,
        })
        board.months:SetPoint("TOPLEFT", board, "TOPLEFT", 516, -128)
        board.scores = widgets.CreateList(bounties, "GuildScoreScroll", 516, -158, 312, 266, 24, function(row)
            scoreKey = row.item.key ~= scoreKey and row.item.key or nil
            tab.Refresh()
        end, ScoreTooltip)
        board.noScores = widgets.CreateWrappedText(board.scores.inset, "GameFontDisable", 20, -20, 264)
        BuildReport()
    end

    local function BuildIntro()
        intro = CreateFrame("Frame", nil, panel)
        intro:SetAllPoints()
        widgets.CreateSectionHeader(intro, 0, 0, 828, "Hunt With Your Guild")
        local pane = widgets.CreateInset(intro, 0, -28, 828, 380)
        widgets.CreateWrappedText(pane, "GameFontHighlight", 24, -24, 780):SetText(INTRO)
        widgets.CreateWrappedText(pane, "GameFontDisable", 24, -208, 780):SetText(PRIVACY)
        intro.hint = widgets.CreateWrappedText(pane, "GameFontNormal", 24, -290, 780)
        intro.turnOn = widgets.CreateButton(pane, 200, "Turn On Guild Sharing", function() settings.Set("shareGuild", true) end)
        intro.turnOn:SetPoint("BOTTOMLEFT", pane, "BOTTOMLEFT", 24, 22)
        widgets.CreateButton(pane, 150, "Show an Example", wanted.ToggleDemo):SetPoint("LEFT", intro.turnOn, "RIGHT", 12, 0)
    end

    function tab.Build(parent)
        panel = widgets.CreateTabPanel(parent)
        board = CreateFrame("Frame", nil, panel)
        board:SetAllPoints()
        BuildStatus()
        BuildPages()
        BuildWanted()
        BuildLeaderboard()
        for _, section in pairs(sections) do section.Build(board) end
        BuildIntro()
        return panel
    end

    -- Refresh --------------------------------------------------------------------------------------

    local function ShowStatus(summary)
        local isOpen, count, blocked = sync.Status()
        board.status:SetText(isOpen and OPEN_COLOR .. "Hunt Open|r" or CLOSED_COLOR .. "Hunt Closed|r")
        if blocked then
            board.statusDetail:SetText("Paused: " .. blocked .. ".")
        elseif isOpen then
            board.statusDetail:SetText(ns.Util.CountOf(count, "guildmate") .. " can record your kills.")
        else
            board.statusDetail:SetText(string.format("%d of %d guildmates online. Kills won't earn guild points.", count, COPIES))
        end
        board.place:SetText(moderation.OwnBan(summary.month) and "|cffff6655Not ranked this month|r"
            or summary.place and string.format("|cffffc864%s place|r, %s", Theme.Ordinal(summary.place),
            ns.Util.CountOf(summary.points, "point")) or "|cff9c907aNo points this month yet|r")
        board.left:SetText(string.format("Nominations left this week: %d of %d", summary.left, ns.GuildBoard.NOMINATIONS_PER_WEEK))
    end

    local function FillWanted(summary)
        return function(row, entry)
            if not row.detail then
                row.text:ClearAllPoints()
                row.text:SetPoint("TOPLEFT", row, "TOPLEFT", 12, -6)
                row.text:SetWidth(330)
                row.detail = widgets.CreateText(row, "GameFontDisableSmall", "TOPLEFT", row, "TOPLEFT", 12, -23, 350)
                row.ends = widgets.CreateText(row, "GameFontHighlightSmall", "RIGHT", row, "RIGHT", -10, 0, 90)
                row.ends:SetJustifyH("RIGHT")
            end
            local isOwn = entry.byKey == summary.ownKey
            row:SetSelected(isOwn)
            row.text:SetText(string.format("%s%s|r  |cffc4b28e%s|r", Theme.ClassColor(entry.class), entry.enemy, LevelAndClass(entry)))
            row.detail:SetText(string.format("Nominated by %s, %s", isOwn and "you" or entry.by, Theme.Ago(summary.now - entry.at)))
            row.ends:SetText(Short(entry.endsAt - summary.now) .. " left")
        end
    end

    local function FillScore(summary)
        return function(row, score, place)
            if not row.points then
                row.points = widgets.CreateText(row, "GameFontNormalSmall", "RIGHT", row, "RIGHT", -10, 0, 60)
                row.points:SetJustifyH("RIGHT")
                row.text:SetWidth(200)
            end
            row:SetSelected(score.key == (scoreKey or summary.ownKey))
            row.text:SetText(string.format("|cffc4b28e%d.|r  %s", place, score.name))
            row.points:SetText(tostring(score.points))
        end
    end

    -- While the user looks at the calls, their timers run.
    local function KeepTimersRunning()
        if not board.ticker then
            board.ticker = CreateFrame("Frame", nil, board)
            local elapsed = 0
            board.ticker:SetScript("OnUpdate", function(_, delta)
                elapsed = elapsed + delta
                if elapsed >= 1 then
                    elapsed = 0
                    assistance.Refresh()
                end
            end)
        end
        board.ticker:SetShown(view.guildPage == "assist")
    end

    local function Counted(label, count) return count > 0 and string.format("%s (%d)", label, count) or label end

    local function ShowPage(summary)
        local mayReview = moderation.MayReview()
        if view.guildPage == "manage" and not mayReview then view.guildPage = "board" end
        local reports = mayReview and ns.Util.Count(moderation.Reports(summary.month))
            + ns.Util.Count(moderation.Reports(calendar.MonthBefore(summary.month))) or 0
        local labels = {
            board = "Bounties & Leaderboard", assist = Counted("Calls for Help", #assist.Calls()),
            rewards = Counted("Rewards", rewards.Question() and 1 or 0),
            manage = Counted("Manage", reports + (rewards.ToApprove() and 1 or 0)),
        }
        for pageId, button in pairs(pageButtons) do
            button:SetSelected(pageId == view.guildPage)
            button.text:SetText(labels[pageId])
        end
        pageButtons.manage:SetShown(mayReview)
        bounties:SetShown(view.guildPage == "board")
        for pageId, section in pairs(sections) do
            section.SetShown(pageId == view.guildPage)
            if pageId == view.guildPage then section.Refresh() end
        end
        KeepTimersRunning()
    end

    local function ShowReport(summary)
        board.reported = nil
        for _, score in ipairs(summary.ranking) do
            if score.key == scoreKey and score.key ~= summary.ownKey then board.reported = score end
        end
        board.report:SetShown(board.reported ~= nil)
        board.report.SetLabel(board.reported and board.reported.name or "")
        board.reportHint:SetShown(board.reported == nil and #summary.ranking > 0)
    end

    local function StatusLine(summary)
        if repo.IsDemo() then
            return "This is an example. Nothing here is saved or sent."
        end
        local ban = moderation.OwnBan(summary.month)
        if ban then
            return string.format("Your guild master took you off the leaderboard. Reason: %s.", ns.GuildBoard.REASONS[ban.reason])
        end
        local waiting = repo.Waiting()
        if waiting > 0 then
            return string.format("%s from while you were away. A second guildmate must confirm %s.",
                ns.Util.CountOf(waiting, "entry", "entries"), waiting == 1 and "it" or "them")
        end
        return "Points reset on the 1st of each month, nominations at the weekly reset."
    end

    function tab.Refresh()
        local summary = wanted.Summary(month)
        local isOn = repo.IsDemo() or settings.Get("shareGuild") == true
        local isShown = summary ~= nil and isOn
        board:SetShown(isShown)
        intro:SetShown(not isShown)
        if not isShown then
            intro.turnOn:SetEnabled(not isOn)
            intro.hint:SetText(not summary and "You're not in a guild yet. Join one to use this tab."
                or "Guild sharing is off. Turn it on to take part.")
            panel.statusText:SetText("")
            return
        end
        local guild = tostring(repo.GuildName()) .. tostring(repo.IsDemoMaster())
        if guild ~= shownGuild then
            shownGuild, scoreKey = guild, nil
            manage.Reset()
        end
        ShowStatus(summary)
        ShowPage(summary)
        board.list.Set(summary.list, FillWanted(summary))
        board.empty:SetShown(#summary.list == 0)
        board.withdraw:SetEnabled(summary.own ~= nil)
        board.leave:SetText(repo.IsDemo() and "Close Example" or "Turn Off Sharing")
        board.months.SetLabel(Theme.MonthName(month or summary.month))
        board.scores.Set(summary.ranking, FillScore(summary))
        ShowReport(summary)
        board.noScores:SetShown(#summary.ranking == 0)
        board.noScores:SetText(month and "Nobody scored in this month." or "Nobody has scored yet this month. Be the first.")
        panel.statusText:SetText(string.format("%s  |  %s", repo.GuildName(), StatusLine(summary)))
    end

    return tab
end
