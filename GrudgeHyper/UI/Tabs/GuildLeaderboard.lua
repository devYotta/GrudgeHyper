-- GrudgeHyper UI/Tabs/GuildLeaderboard.lua
-- The "Leaderboard" page of the Guild Vendetta tab: the scores of a month, and reporting a player.
local _, ns = ...

local Theme, GuildBoard = ns.Theme, ns.GuildBoard
-- Columns after the name: field of a score, title, left edge, width
local COLUMNS = {
    { "points", "Points", 270, 90 }, { "answered", "Calls Avenged", 375, 120 },
    { "bounties", "Most Wanted Killed", 510, 140 }, { "penalties", "Penalties", 665, 110 },
}

--- deps: widgets, dialogs, wanted, moderation, calendar
function ns.CreateGuildLeaderboard(deps)
    local widgets, dialogs, wanted, moderation = deps.widgets, deps.dialogs, deps.wanted, deps.moderation
    local calendar = deps.calendar
    local section = {}
    local page, list, months, empty, report, hint
    local month       -- nil: the current one
    local scoreKey, reported -- selected player, and their score when they can be reported

    local function ThisMonth() return calendar.Month(calendar.Now()) end

    local function ScoreTooltip(row, tooltip)
        local score = row.item
        tooltip:SetText(score.name, 1.00, 0.78, 0.39)
        tooltip:AddLine(ns.Util.CountOf(math.max(0, score.points), "guild point"), 0.9, 0.9, 0.9)
        tooltip:AddLine("Calls for help avenged: " .. score.answered, 0.9, 0.9, 0.9)
        tooltip:AddLine("Most Wanted killed: " .. score.bounties, 0.9, 0.9, 0.9)
        tooltip:AddLine("Helped with kills of others: " .. score.assists, 0.9, 0.9, 0.9)
        if score.penalties > 0 then
            tooltip:AddLine(string.format("%s. Each one costs %d points, for missing %d calls for help within 24 hours without helping once.",
                ns.Util.CountOf(score.penalties, "penalty", "penalties"), GuildBoard.POINTS.MISSED, GuildBoard.MISSED_CALLS), 1, 0.45, 0.35, true)
        end
    end

    local function ConfirmReport(reason)
        local score, reportMonth = reported, month or ThisMonth()
        if not score then return end
        dialogs.Confirm({
            title = string.format("Report %s?", score.name),
            message = string.format("Reason: %s.\n\nYour officers and guild master will see this report with your name. It changes nothing until they review it.",
                GuildBoard.REASONS[reason]),
            confirmLabel = "Send Report",
            onConfirm = function() moderation.Report(score, reportMonth, reason) end,
        })
    end

    function section.Build(parent)
        page = CreateFrame("Frame", nil, parent)
        page:SetAllPoints()
        widgets.CreateSectionHeader(page, 0, -40, 828, "Leaderboard")
        months = widgets.CreateDropdown(page, {
            width = 312, caption = "Month:",
            options = function()
                local current = ThisMonth()
                local previous = calendar.MonthBefore(current)
                return { { value = current, label = Theme.MonthName(current) }, { value = previous, label = Theme.MonthName(previous) } }
            end,
            current = function() return month or ThisMonth() end,
            onSelect = function(value)
                month = value ~= ThisMonth() and value or nil
                section.Refresh()
            end,
        })
        months:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -68)
        widgets.CreateText(page, "GameFontNormalSmall", "TOPLEFT", page, "TOPLEFT", 16, -104, 200):SetText("Player")
        for _, column in ipairs(COLUMNS) do
            local title = widgets.CreateText(page, "GameFontNormalSmall", "TOPLEFT", page, "TOPLEFT", 4 + column[3], -104, column[4])
            title:SetJustifyH("CENTER")
            title:SetText(column[2])
        end
        list = widgets.CreateList(page, "GuildScoreScroll", 0, -120, 828, 306, 24, function(row)
            scoreKey = row.item.key ~= scoreKey and row.item.key or nil
            section.Refresh()
        end, ScoreTooltip)
        empty = widgets.CreateWrappedText(list.inset, "GameFontDisable", 20, -20, 700)

        report = widgets.CreateDropdown(page, {
            width = 312, caption = "Report:",
            options = function()
                local options = {}
                for i, text in ipairs(GuildBoard.REASONS) do options[i] = { value = i, label = text } end
                return options
            end,
            current = function() return nil end,
            onSelect = function(reason)
                section.Refresh()
                ConfirmReport(reason)
            end,
        })
        report:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -434)
        hint = widgets.CreateText(page, "GameFontDisableSmall", "TOPLEFT", page, "TOPLEFT", 4, -440, 500)
        hint:SetText("Something looks wrong? Click a player to report them.")
        return page
    end

    local function FillScore(summary)
        return function(row, score, place)
            if not row.cells then
                row.cells = {}
                row.text:SetWidth(240)
                for i, column in ipairs(COLUMNS) do
                    row.cells[i] = widgets.CreateText(row, i == 1 and "GameFontNormalSmall" or "GameFontHighlightSmall", "LEFT", row, "LEFT", column[3], 0, column[4])
                    row.cells[i]:SetJustifyH("CENTER")
                end
            end
            row:SetSelected(score.key == (scoreKey or summary.ownKey))
            row.text:SetText(string.format("|cffc4b28e%d.|r  %s", place, score.name))
            for i, column in ipairs(COLUMNS) do
                local value = math.max(0, score[column[1]]) -- penalties can push the real score below zero
                row.cells[i]:SetText(column[1] == "penalties" and value > 0 and "|cffff6655" .. value .. "|r" or tostring(value))
            end
        end
    end

    function section.Refresh()
        local summary = wanted.Summary(month)
        if not summary then return end
        reported = nil
        for _, score in ipairs(summary.ranking) do
            if score.key == scoreKey and score.key ~= summary.ownKey then reported = score end
        end
        months.SetLabel(Theme.MonthName(month or summary.month))
        list.Set(summary.ranking, FillScore(summary))
        empty:SetShown(#summary.ranking == 0)
        empty:SetText(month and "Nobody scored in this month." or "Nobody has scored yet this month. Be the first.")
        report:SetShown(reported ~= nil)
        report.SetLabel(reported and reported.name or "")
        hint:SetShown(reported == nil and #summary.ranking > 0)
    end

    --- Another guild, or the demo: start again.
    function section.Reset() month, scoreKey, reported = nil, nil, nil end

    function section.SetShown(isShown) page:SetShown(isShown) end

    return section
end
