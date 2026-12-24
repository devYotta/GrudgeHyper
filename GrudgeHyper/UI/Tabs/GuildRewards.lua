-- GrudgeHyper UI/Tabs/GuildRewards.lua
-- The "Rewards" page of the Guild Vendetta tab: this and next month's amounts, the user's own reward and the history.
local _, ns = ...

local L = ns.L
local Theme, Shared = ns.Theme, ns.VengeanceUI
local TOP = -48 -- below the leaderboard's own buttons
local ANSWERS = { paid = L("|cffa3e635Says paid|r"), unpaid = L("|cffff9955Says not paid yet|r") }
local INFO = L("Your guild master sets and pays these rewards. GrudgeHyper only shows who won, and what the winners answered "
    .. "when asked if they were paid. It never handles gold.")

--- deps: widgets, rewards, calendar
function ns.CreateGuildRewards(deps)
    local widgets, rewards, calendar = deps.widgets, deps.rewards, deps.calendar
    local section = {}
    local page, list, empty, months, own

    function section.Build(parent)
        page = CreateFrame("Frame", nil, parent)
        page:SetAllPoints()
        Shared.CreateHeading(widgets, page, 0, TOP, 400, L("MONTHLY REWARDS"))
        local pane = Shared.CreatePanel(widgets, page, 0, TOP - 32, 400, 150)
        months = {}
        for i = 1, 2 do
            local y = -14 - (i - 1) * 44
            months[i] = { name = widgets.CreateText(pane, "GameFontNormal", "TOPLEFT", pane, "TOPLEFT", 16, y, 368) }
            months[i].text = widgets.CreateText(pane, "GameFontHighlightSmall", "TOPLEFT", pane, "TOPLEFT", 16, y - 19, 368)
        end
        widgets.CreateWrappedText(pane, "GameFontDisableSmall", 16, -98, 368):SetText(INFO)

        Shared.CreateHeading(widgets, page, 0, TOP - 196, 400, L("YOUR REWARD"))
        own = Shared.CreatePanel(widgets, page, 0, TOP - 228, 400, 128)
        own.text = widgets.CreateWrappedText(own, "GameFontHighlight", 16, -16, 368)
        own.yes = widgets.CreateButton(own, 150, L("Yes, I Was Paid"), function() section.Answer(true) end)
        own.yes:SetPoint("BOTTOMLEFT", own, "BOTTOMLEFT", 16, 16)
        own.no = widgets.CreateButton(own, 110, L("Not Yet"), function() section.Answer(false) end)
        own.no:SetPoint("LEFT", own.yes, "RIGHT", 10, 0)

        Shared.CreateHeading(widgets, page, 416, TOP, 412, L("HISTORY"))
        list = Shared.CreateList(widgets, page, "GuildRewardScroll", 416, TOP - 32, 412, 324, 40)
        empty = widgets.CreateWrappedText(list.inset, "GameFontDisable", 20, -20, 360)
        empty:SetText(L("No rewards yet. Winners appear here once your guild master approves a month."))
        return page
    end

    function section.Answer(isPaid)
        local question = rewards.Question()
        if question then rewards.Answer(question, isPaid) end
        section.Refresh()
    end

    local function FillRow(row, entry)
        if not row.detail then
            row.text:ClearAllPoints()
            row.text:SetPoint("TOPLEFT", row, "TOPLEFT", 12, -6)
            row.text:SetWidth(270)
            row.detail = widgets.CreateText(row, "GameFontDisableSmall", "TOPLEFT", row, "TOPLEFT", 12, -23, 270)
            row.gold = widgets.CreateText(row, "GameFontNormalSmall", "TOPRIGHT", row, "TOPRIGHT", -10, -6, 80)
            row.answer = widgets.CreateText(row, "GameFontHighlightSmall", "TOPRIGHT", row, "TOPRIGHT", -10, -23, 130)
            row.gold:SetJustifyH("RIGHT")
            row.answer:SetJustifyH("RIGHT")
        end
        row:SetSelected(entry.isOwn)
        row.text:SetText(string.format("|cffc4b28e%s|r  %s", Theme.Ordinal(entry.place), entry.name))
        row.detail:SetText(Theme.MonthName(entry.month))
        row.gold:SetText(L("%dg", entry.gold))
        row.answer:SetText(ANSWERS[entry.answer] or L("|cff9c907aNo answer yet|r"))
    end

    local function ShowMonth(line, month, missing)
        local plan = rewards.Plan(month)
        line.name:SetText(Theme.MonthName(month))
        line.text:SetText(plan and rewards.PlanText(plan) or "|cff9c907a" .. missing .. "|r")
    end

    function section.Refresh()
        local month = calendar.Month(calendar.Now())
        ShowMonth(months[1], month, L("No rewards this month."))
        ShowMonth(months[2], calendar.MonthAfter(month), L("Not set yet."))
        local history, question = rewards.History(), rewards.Question()
        list.Set(history, FillRow)
        empty:SetShown(#history == 0)
        own.text:SetText(question and L("You finished %s in %s and won |cffffc864%dg|r. Your guild master pays this reward.\n\nHave you been paid?",
            Theme.Ordinal(question.place), Theme.MonthName(question.month), question.gold)
            or L("No reward is waiting for you. The first three places win, with at least %d guild points.", rewards.MIN_POINTS))
        own.yes:SetShown(question ~= nil)
        own.no:SetShown(question ~= nil and question.answer ~= "unpaid")
    end

    function section.SetShown(isShown) page:SetShown(isShown) end

    return section
end
