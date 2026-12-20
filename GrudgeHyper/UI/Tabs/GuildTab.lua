-- GrudgeHyper UI/Tabs/GuildTab.lua
-- "Guild Vendetta" and its pages: overview, bounties, leaderboard, calls for help, rewards, guilds the user met, and for
-- officers a page to manage it all. Without a guild only the guilds are shown, to find one. While sharing is off, it
-- explains what the tab is for.
local _, ns = ...

local PAGES = { "overview", "board", "scores", "assist", "rewards", "guilds", "manage" }

local INTRO = "Hunt the same enemies as your guildmates.\n\n"
    .. "|cffffc864Most Wanted|r   Nominate enemy players, up to 3 each week. Whoever kills one earns guild points.\n\n"
    .. "|cffffc864Calls for Help|r   When an enemy kills you, call your guild. Helpers earn points for avenging you.\n\n"
    .. "|cffffc864Leaderboard|r   A new race every month. Guild points are separate from your Vengeance Points.\n\n"
    .. "|cffffc864Rewards|r   Your guild master can promise gold to the first three places, and pays it themselves."
local RULE = string.format("Missing %d calls for help within 24 hours without helping once costs %d guild points.", ns.GuildBoard.MISSED_CALLS,
    ns.GuildBoard.POINTS.MISSED)
local PRIVACY = "While this is on, guildmates with GrudgeHyper see your nominations, your kills from the list with their zone and time, "
    .. "your guild points and penalties, and your Vengeance Points and number of achievements if you show your profile. When you call for help or help somebody, they also see where you died and where you saw the enemy. "
    .. "Players of other guilds you meet see your guild's name, its active members, and its record of calls and rewards. "
    .. "If you report a player, your officers and guild master see your name. Your grudges, notes and other deaths stay private."

--- deps: widgets, dialogs, view, wanted, assist, moderation, rewards, summaries, overview, guildRepo, guildSync, calendar, settings
function ns.CreateGuildTab(deps)
    local widgets, wanted, repo = deps.widgets, deps.wanted, deps.guildRepo
    local assist, view = deps.assist, deps.view
    local moderation, rewards = deps.moderation, deps.rewards
    local sync, calendar, settings = deps.guildSync, deps.calendar, deps.settings
    local guildList, manage, leaderboard = ns.CreateGuildList(deps), ns.CreateGuildManage(deps), ns.CreateGuildLeaderboard(deps)
    local sections = {
        overview = ns.CreateGuildOverview(deps), board = ns.CreateGuildBounties(deps), scores = leaderboard, assist = ns.CreateGuildAssistance(deps),
        rewards = ns.CreateGuildRewards(deps), guilds = guildList, manage = manage,
    }
    local tab = { id = "guild" }
    local panel, board, intro, finder
    local pageButtons = {}
    local shownGuild -- guild or demo the pages were drawn for

    local function BuildPages()
        local x = 0
        for _, pageId in ipairs(PAGES) do
            local width = pageId == "assist" and 130 or 110 -- "Calls for Help" is the longest label
            local button = widgets.CreateSelectButton(board, width, 26, function()
                view.guildPage = pageId
                tab.Refresh()
            end)
            button:SetPoint("TOPLEFT", board, "TOPLEFT", x, 0)
            x = x + width + 6
            pageButtons[pageId] = button
        end
        board.leave = widgets.CreateButton(board, 120, "Close Example", function() wanted.ToggleDemo() end, 18)
        board.leave:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", 0, 0)
    end

    local function BuildIntro()
        intro = CreateFrame("Frame", nil, panel)
        intro:SetAllPoints()
        widgets.CreateSectionHeader(intro, 0, 0, 828, "Hunt With Your Guild")
        local pane = widgets.CreateInset(intro, 0, -28, 828, 400)
        widgets.CreateWrappedText(pane, "GameFontHighlight", 24, -24, 780):SetText(INTRO)
        widgets.CreateWrappedText(pane, "GameFontHighlightSmall", 24, -184, 780):SetText("|cffff9955" .. RULE .. "|r")
        widgets.CreateWrappedText(pane, "GameFontDisable", 24, -214, 780):SetText(PRIVACY)
        widgets.CreateWrappedText(pane, "GameFontNormal", 24, -314, 780)
            :SetText("Guild sharing is off. Turn it on to take part. You can turn it off again in Settings.")
        local turnOn = widgets.CreateButton(pane, 200, "Turn On Guild Sharing", function() settings.Set("shareGuild", true) end)
        turnOn:SetPoint("BOTTOMLEFT", pane, "BOTTOMLEFT", 24, 22)
        widgets.CreateButton(pane, 150, "Show an Example", wanted.ToggleDemo):SetPoint("LEFT", turnOn, "RIGHT", 12, 0)
    end

    -- Above the list of guilds, for players without one.
    local function BuildFinder()
        finder = CreateFrame("Frame", nil, panel)
        finder:SetAllPoints()
        local pane = widgets.CreateInset(finder, 0, 0, 828, 84)
        widgets.CreateText(pane, "GameFontNormalLarge", "TOPLEFT", pane, "TOPLEFT", 16, -14, 560):SetText("Find a Guild")
        widgets.CreateWrappedText(pane, "GameFontHighlightSmall", 16, -38, 590)
            :SetText("You're not in a guild. These are the guilds of players you met. Recruiting ones can be whispered with one click.")
        widgets.CreateButton(pane, 180, "Show a Guild Example", wanted.ToggleDemo):SetPoint("RIGHT", pane, "RIGHT", -16, 0)
    end

    function tab.Build(parent)
        panel = widgets.CreateTabPanel(parent)
        board = CreateFrame("Frame", nil, panel)
        board:SetAllPoints()
        BuildPages()
        for pageId, section in pairs(sections) do section.Build(pageId == "guilds" and panel or board) end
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

    local function Counted(label, count) return count > 0 and string.format("%s (%d)", label, count) or label end

    local function ShowPage(summary)
        local mayReview = moderation.MayReview()
        if view.guildPage == "manage" and not mayReview then view.guildPage = "overview" end
        local reports = mayReview and ns.Util.Count(moderation.Reports(summary.month))
            + ns.Util.Count(moderation.Reports(calendar.MonthBefore(summary.month))) or 0
        local labels = {
            overview = "Overview", board = "Bounties", scores = "Leaderboard", assist = Counted("Calls for Help", #assist.Calls()),
            rewards = Counted("Rewards", rewards.Question() and 1 or 0), guilds = "Guilds",
            manage = Counted("Manage", reports + (rewards.ToApprove() and 1 or 0)),
        }
        for pageId, button in pairs(pageButtons) do
            button:SetSelected(pageId == view.guildPage)
            button.text:SetText(labels[pageId])
        end
        pageButtons.manage:SetShown(mayReview)
        for pageId, section in pairs(sections) do
            section.SetShown(pageId == view.guildPage)
            if pageId == view.guildPage then section.Refresh() end
        end
        KeepTimersRunning()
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
        local summary = wanted.Summary()
        local isOn = repo.IsDemo() or settings.Get("shareGuild") == true
        local isShown = summary ~= nil and isOn
        board:SetShown(isShown)
        intro:SetShown(summary ~= nil and not isOn)
        finder:SetShown(summary == nil)
        if not isShown then
            guildList.SetFinder(true)
            guildList.SetShown(summary == nil)
            if not summary then guildList.Refresh() end
            panel.statusText:SetText(not summary and "Guilds are removed 90 days after you last met a member." or "")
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
