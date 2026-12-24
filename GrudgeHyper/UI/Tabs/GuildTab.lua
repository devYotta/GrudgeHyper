-- GrudgeHyper UI/Tabs/GuildTab.lua
-- "Guild Vendetta" and its pages: overview, The Hunt, leaderboard, rallies and guilds the user met. Rewards, and for
-- officers the reports, and for the guild master the settings, are reached from the leaderboard. Without a guild only the guilds are shown, to find one. While sharing is off, it
-- explains what the tab is for.
local _, ns = ...

local L = ns.L
local Shared = ns.VengeanceUI

local PAGES = {
    { id = "overview", label = L("Overview"), tip = L("Your guild's hunt at a glance.") },
    { id = "board", label = L("The Hunt"), tip = L("Enemy players your guild hunts, and your nominations.") },
    { id = "scores", label = L("Leaderboard"), tip = L("This month's race for guild points, with its rewards.") },
    { id = "assist", label = L("Rally"), tip = L("Guildmates who were killed and want the killer dead.") },
    { id = "guilds", label = L("Guild Scout"), tip = L("Guilds of your faction whose members use GrudgeHyper: how well they avenge their own, and who is recruiting.") },
}
-- The leaderboard's own small bar, at the top of these pages. Reports is for officers and the guild master, Settings
-- for the guild master only.
local LEADERBOARD_PAGES = {
    { id = "scores", label = L("Leaderboard"), tip = L("This month's race for guild points.") },
    { id = "rewards", label = L("Rewards"), tip = L("Gold your guild master promised to the best three.") },
    { id = "reports", label = L("Reports"), tip = L("Players your guild reported, their kills, and bans. For officers and the guild master.") },
    { id = "settings", label = L("Settings"), tip = L("Next month's rewards, last month's results and recruiting. Only for the guild master.") },
}
local IN_LEADERBOARD = { scores = true, rewards = true, reports = true, settings = true }

local BAR_WIDTH, CONTENT_TOP, CONTENT_HEIGHT = 828, -(Shared.NAV_HEIGHT + 8), 410
local SUB_HEIGHT, SUB_BUTTON_WIDTH = 40, 130
local FINDER_HEIGHT = 84

local INTRO = L("Hunt the same enemies as your guildmates.\n\n"
    .. "|cffffc864The Hunt|r   Nominate enemy players, up to 3 each week. Whoever kills one earns guild points.\n\n"
    .. "|cffffc864Rally|r   When an enemy kills you, rally your guild. Helpers earn points for avenging you.\n\n"
    .. "|cffffc864Leaderboard|r   A new race every month. Guild points are separate from your Vengeance Points.\n\n"
    .. "|cffffc864Rewards|r   Your guild master can promise gold to the first three places, and pays it themselves.")
local RULE = L("Nobody can fully prove a kill in an addon. Your officers see who witnessed each one, and can cancel it.")
local PRIVACY = L("While this is on, guildmates with GrudgeHyper see your nominations, your kills from the list with their zone and time, "
    .. "who was in your group or saw the enemy, your guild points, and your Vengeance Points and number of achievements if you show your profile. When you rally your guild or help somebody, they also see where you died and where you saw the enemy. "
    .. "Players of other guilds you meet see your guild's name, its active members, and its record of rallies and rewards. "
    .. "If you report a player, your officers and guild master see your name. Your grudges, notes and other deaths stay private.")

--- deps: widgets, dialogs, view, wanted, nominations, assist, rallyHistory, moderation, rewards, summaries, overview, guildRepo, guildSync, guildHistory, calendar, settings
function ns.CreateGuildTab(deps)
    local widgets, wanted, repo = deps.widgets, deps.wanted, deps.guildRepo
    local assist, view = deps.assist, deps.view
    local moderation, rewards = deps.moderation, deps.rewards
    local sync, calendar, settings = deps.guildSync, deps.calendar, deps.settings
    local tab = { id = "guild" }
    local nav = {} -- what the pages may ask of the tab; completed below
    local guildList, manage, leaderboard = ns.CreateGuildList(deps), ns.CreateGuildManage(deps, nav), ns.CreateGuildLeaderboard(deps)
    local sections = {
        overview = ns.CreateGuildOverview(deps, nav), board = ns.CreateGuildBounties(deps), scores = leaderboard, assist = ns.CreateGuildAssistance(deps),
        rewards = ns.CreateGuildRewards(deps), guilds = guildList, reports = manage.reports, settings = manage.settings,
    }
    local panel, board, bar, subBar, content, listHost, intro, finder
    local pageButtons, subButtons = {}, {}
    local shownGuild -- guild or demo the pages were drawn for

    local function BuildPages()
        bar = Shared.CreatePanel(widgets, board, 0, 0, BAR_WIDTH, Shared.NAV_HEIGHT)
        local width = (BAR_WIDTH - 16 - (#PAGES - 1) * Shared.NAV_GAP) / #PAGES
        for i, page in ipairs(PAGES) do
            local item = { label = page.label, tip = page.tip, icon = ns.Icons.GUILD_PAGES[page.id] }
            pageButtons[page.id] = Shared.CreateNavButton(widgets, bar, width, item, function() nav.ShowPage(page.id) end,
                function() return view.guildPage == page.id or page.id == "scores" and IN_LEADERBOARD[view.guildPage] == true end)
            pageButtons[page.id]:SetPoint("LEFT", bar, "LEFT", 8 + (i - 1) * (width + Shared.NAV_GAP), 0)
        end
        content = CreateFrame("Frame", nil, board)
        content:SetPoint("TOPLEFT", board, "TOPLEFT", 0, CONTENT_TOP)
        content:SetSize(BAR_WIDTH, CONTENT_HEIGHT)
        subBar = Shared.CreatePanel(widgets, content, 0, 0, 16 + #LEADERBOARD_PAGES * SUB_BUTTON_WIDTH + (#LEADERBOARD_PAGES - 1) * Shared.SUB_GAP, SUB_HEIGHT)
        subBar:SetFrameLevel(content:GetFrameLevel() + 10)
        for i, page in ipairs(LEADERBOARD_PAGES) do
            local item = { label = page.label, tip = page.tip, icon = ns.Icons.GUILD_PAGES[page.id] }
            subButtons[page.id] = Shared.CreateSubButton(widgets, subBar, SUB_BUTTON_WIDTH, item, function() nav.ShowPage(page.id) end)
            subButtons[page.id]:SetPoint("LEFT", subBar, "LEFT", 8 + (i - 1) * (SUB_BUTTON_WIDTH + Shared.SUB_GAP), 0)
        end
        board.leave = widgets.CreateButton(board, 120, L("Close Example"), function() wanted.ToggleDemo() end, 18)
        board.leave:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", 0, 0)
    end

    local function BuildIntro()
        intro = CreateFrame("Frame", nil, panel)
        intro:SetAllPoints()
        Shared.CreateHeading(widgets, intro, 0, 0, 828, L("HUNT WITH YOUR GUILD"))
        local pane = Shared.CreatePanel(widgets, intro, 0, -32, 828, 400)
        widgets.CreateWrappedText(pane, "GameFontHighlight", 24, -24, 780):SetText(INTRO)
        widgets.CreateWrappedText(pane, "GameFontHighlightSmall", 24, -184, 780):SetText("|cffff9955" .. RULE .. "|r")
        widgets.CreateWrappedText(pane, "GameFontDisable", 24, -214, 780):SetText(PRIVACY)
        widgets.CreateWrappedText(pane, "GameFontNormal", 24, -314, 780)
            :SetText(L("Guild sharing is off. Turn it on to take part. You can turn it off again in Settings."))
        local turnOn = widgets.CreateButton(pane, 200, L("Turn On Guild Sharing"), function() settings.Set("shareGuild", true) end)
        turnOn:SetPoint("BOTTOMLEFT", pane, "BOTTOMLEFT", 24, 22)
        widgets.CreateButton(pane, 150, L("Show an Example"), wanted.ToggleDemo):SetPoint("LEFT", turnOn, "RIGHT", 12, 0)
    end

    -- Above the list of guilds, for players without one.
    local function BuildFinder()
        finder = CreateFrame("Frame", nil, panel)
        finder:SetAllPoints()
        local pane = Shared.CreatePanel(widgets, finder, 0, 0, 828, FINDER_HEIGHT)
        widgets.CreateText(pane, "GameFontNormalLarge", "TOPLEFT", pane, "TOPLEFT", 16, -14, 560):SetText(L("Find a Guild"))
        widgets.CreateWrappedText(pane, "GameFontHighlightSmall", 16, -38, 590)
            :SetText(L("You're not in a guild. These are guilds you met whose members use GrudgeHyper. Recruiting ones can be whispered with one click."))
        widgets.CreateButton(pane, 180, L("Show a Guild Example"), wanted.ToggleDemo):SetPoint("RIGHT", pane, "RIGHT", -16, 0)
    end

    function tab.Build(parent)
        panel = widgets.CreateTabPanel(parent)
        board = CreateFrame("Frame", nil, panel)
        board:SetAllPoints()
        BuildPages()
        listHost = CreateFrame("Frame", nil, panel)
        for pageId, section in pairs(sections) do section.Build(pageId == "guilds" and listHost or content) end
        BuildFinder()
        BuildIntro()
        return panel
    end

    -- Refresh --------------------------------------------------------------------------------------

    -- While the user looks at the calls, their timers run.
    local function KeepTimersRunning()
        if not board.ticker then
            board.ticker = CreateFrame("Frame", nil, board)
            local elapsed = 0
            board.ticker:SetScript("OnUpdate", function(_, delta)
                elapsed = elapsed + delta
                if elapsed >= 1 then
                    elapsed = 0
                    sections.assist.Refresh()
                end
            end)
        end
        board.ticker:SetShown(view.guildPage == "assist")
    end

    local function ShowPage(summary)
        local isMaster, mayReview = moderation.IsMaster(), moderation.MayReview()
        if view.guildPage == "reports" and not mayReview or view.guildPage == "settings" and not isMaster then view.guildPage = "scores" end
        local reports = mayReview and ns.Util.Count(moderation.Reports(summary.month))
            + ns.Util.Count(moderation.Reports(calendar.MonthBefore(summary.month))) or 0
        local counts = { assist = #assist.Calls(), rewards = rewards.Question() and 1 or 0, reports = reports, settings = isMaster and rewards.ToApprove() and 1 or 0 }
        counts.scores = counts.rewards + counts.reports + counts.settings -- shown on the main button, so they are not missed
        for _, page in ipairs(PAGES) do
            local button = pageButtons[page.id]
            Shared.StyleNavButton(widgets, button, page.id == view.guildPage or page.id == "scores" and IN_LEADERBOARD[view.guildPage] == true)
            Shared.SetNavCount(widgets, button, page.label, counts[page.id] or 0)
        end
        subBar:SetShown(IN_LEADERBOARD[view.guildPage] == true)
        local shown = 2 + (mayReview and 1 or 0) + (isMaster and 1 or 0)
        subBar:SetWidth(16 + shown * SUB_BUTTON_WIDTH + (shown - 1) * Shared.SUB_GAP)
        for _, page in ipairs(LEADERBOARD_PAGES) do
            local button = subButtons[page.id]
            Shared.StyleSubButton(button, page.id == view.guildPage)
            Shared.SetNavCount(widgets, button, page.label, page.id ~= "scores" and counts[page.id] or 0)
        end
        subButtons.reports:SetShown(mayReview)
        subButtons.settings:SetShown(isMaster)
        for pageId, section in pairs(sections) do
            section.SetShown(pageId == view.guildPage)
            if pageId == view.guildPage then section.Refresh() end
        end
        KeepTimersRunning()
    end

    local function StatusLine(summary)
        if repo.IsDemo() then
            return L("This is an example. Nothing here is saved or sent.")
        end
        local ban = moderation.OwnBan(summary.month)
        if ban then
            return L("You were taken off the leaderboard. Reason: %s.", ns.GuildBoard.REASONS[ban.reason])
        end
        if sync.IsOutdated() then return L("Some guildmates use newer rules. Please update GrudgeHyper, or your scores will differ.") end
        if sync.IsUnheard() then return L("The game doesn't seem to deliver your guild messages right now. Some players have this problem.") end
        local waiting = deps.guildHistory.Waiting()
        if waiting > 0 then
            return L.Count(waiting, "%d entry from while you were away. %d guildmates must confirm it.",
                "%d entries from while you were away. %d guildmates must confirm them.", ns.GuildBoard.REQUIRED_COPIES)
        end
        return L("Points reset on the 1st of each month, nominations at the weekly reset.")
    end

    function nav.ShowPage(pageId)
        view.guildPage = pageId
        tab.Refresh()
    end

    function tab.Refresh()
        local summary = wanted.Summary()
        local isOn = repo.IsDemo() or settings.Get("shareGuild") == true
        local isShown = summary ~= nil and isOn
        board:SetShown(isShown)
        intro:SetShown(summary ~= nil and not isOn)
        finder:SetShown(summary == nil)
        -- The guilds sit below the page buttons, or below the introduction of "Find a Guild".
        listHost:ClearAllPoints()
        listHost:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, summary == nil and -(FINDER_HEIGHT + 12) or CONTENT_TOP)
        listHost:SetSize(BAR_WIDTH, summary == nil and CONTENT_HEIGHT - CONTENT_TOP - FINDER_HEIGHT - 12 or CONTENT_HEIGHT)
        if not isShown then
            guildList.SetFinder(true)
            guildList.SetShown(summary == nil)
            if not summary then guildList.Refresh() end
            panel.statusText:SetText(not summary and L("Guilds are removed 90 days after you last met a member.") or "")
            return
        end
        local guild = tostring(repo.GuildName()) .. tostring(repo.IsDemoMaster())
        if guild ~= shownGuild then
            shownGuild = guild
            leaderboard.Reset()
            manage.Reset()
        end
        board.leave:SetShown(repo.IsDemo())
        guildList.SetFinder(false)
        ShowPage(summary)
        panel.statusText:SetText(string.format("%s  |  %s", repo.GuildName(), StatusLine(summary)))
    end

    return tab
end
