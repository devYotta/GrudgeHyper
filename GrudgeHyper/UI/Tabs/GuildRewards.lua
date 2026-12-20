-- GrudgeHyper UI/Tabs/GuildRewards.lua
-- The "Rewards" page of the Guild Vendetta tab: this and next month's amounts, the user's own reward and the history.
local _, ns = ...

local Theme = ns.Theme
local ANSWERS = { paid = "|cffa3e635Says paid|r", unpaid = "|cffff9955Says not paid yet|r" }
local INFO = "Your guild master sets and pays these rewards. GrudgeHyper only shows who won, and what the winners answered "
    .. "when asked if they were paid. It never handles gold."

--- deps: widgets, rewards, calendar
function ns.CreateGuildRewards(deps)
    local widgets, rewards, calendar = deps.widgets, deps.rewards, deps.calendar
    local section = {}
    local page, list, empty, months, own

    function section.Build(parent)
        page = CreateFrame("Frame", nil, parent)
        page:SetAllPoints()
        widgets.CreateSectionHeader(page, 0, -40, 400, "Monthly Rewards")
        local pane = widgets.CreateInset(page, 0, -68, 400, 180)
        months = {}
        for i = 1, 2 do
            local y = -14 - (i - 1) * 44
            months[i] = { name = widgets.CreateText(pane, "GameFontNormal", "TOPLEFT", pane, "TOPLEFT", 16, y, 368) }
            months[i].text = widgets.CreateText(pane, "GameFontHighlightSmall", "TOPLEFT", pane, "TOPLEFT", 16, y - 19, 368)
        end
        widgets.CreateWrappedText(pane, "GameFontDisableSmall", 16, -102, 368):SetText(INFO)

        widgets.CreateSectionHeader(page, 0, -262, 400, "Your Reward")
        own = widgets.CreateInset(page, 0, -290, 400, 168)
        own.text = widgets.CreateWrappedText(own, "GameFontHighlight", 16, -16, 368)
        own.yes = widgets.CreateButton(own, 150, "Yes, I Was Paid", function() section.Answer(true) end)
        own.yes:SetPoint("BOTTOMLEFT", own, "BOTTOMLEFT", 16, 16)
        own.no = widgets.CreateButton(own, 110, "Not Yet", function() section.Answer(false) end)
        own.no:SetPoint("LEFT", own.yes, "RIGHT", 10, 0)

        widgets.CreateSectionHeader(page, 416, -40, 412, "History")
        list = widgets.CreateList(page, "GuildRewardScroll", 416, -68, 412, 390, 40)
        empty = widgets.CreateWrappedText(list.inset, "GameFontDisable", 20, -20, 360)
        empty:SetText("No rewards yet. Winners appear here once your guild master approves a month.")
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
        row.gold:SetText(entry.gold .. "g")
        row.answer:SetText(ANSWERS[entry.answer] or "|cff9c907aNo answer yet|r")
    end

    local function ShowMonth(line, month, missing)
        local plan = rewards.Plan(month)
        line.name:SetText(Theme.MonthName(month))
        line.text:SetText(plan and rewards.PlanText(plan) or "|cff9c907a" .. missing .. "|r")
    end

    function section.Refresh()
        local month = calendar.Month(calendar.Now())
        ShowMonth(months[1], month, "No rewards this month.")
        ShowMonth(months[2], calendar.MonthAfter(month), "Not set yet.")
        local history, question = rewards.History(), rewards.Question()
        list.Set(history, FillRow)
        empty:SetShown(#history == 0)
        own.text:SetText(question and string.format("You finished %s in %s and won |cffffc864%dg|r. Your guild master pays this reward.\n\nHave you been paid?",
            Theme.Ordinal(question.place), Theme.MonthName(question.month), question.gold)
            or string.format("No reward is waiting for you. The first three places win, with at least %d guild points.", rewards.MIN_POINTS))
        own.yes:SetShown(question ~= nil)
        own.no:SetShown(question ~= nil and question.answer ~= "unpaid")
    end

    function section.SetShown(isShown) page:SetShown(isShown) end

    return section
end
