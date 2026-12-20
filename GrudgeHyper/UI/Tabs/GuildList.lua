-- GrudgeHyper UI/Tabs/GuildList.lua
-- The "Guilds" page of the Guild Vendetta tab: guilds of players the user met. Players without a guild see it as their
-- whole tab, to find one.
local _, ns = ...

local Theme = ns.Theme
local ORDERS = {
    { value = "met", label = "Last met" }, { value = "active", label = "Active members" },
    { value = "calls", label = "Calls avenged" }, { value = "rewards", label = "Rewards paid" }, { value = "name", label = "Name" },
}
local BACKED = 3
local TOP, FINDER_TOP = -40, -100 -- below the page buttons, or below the introduction of "Find a Guild"

--- deps: widgets, summaries, calendar, view
function ns.CreateGuildList(deps)
    local widgets, summaries, calendar, view = deps.widgets, deps.summaries, deps.calendar, deps.view
    local section = {}
    local page, list, empty, detail, scan, order
    local leftHeader, rightHeader
    local orderBy, selected = "met", nil

    function section.Build(parent)
        page = CreateFrame("Frame", nil, parent)
        page:SetAllPoints()
        leftHeader = widgets.CreateSectionHeader(page, 0, TOP, 400, "Guilds You Met")
        order = widgets.CreateDropdown(page, {
            width = 400, caption = "Sort by:", label = ORDERS[1].label, options = ORDERS,
            current = function() return orderBy end,
            onSelect = function(value)
                orderBy = value
                section.Refresh()
            end,
        })
        list = widgets.CreateList(page, "GuildMetScroll", 0, TOP - 58, 400, 326, 40, function(row)
            view.guildMet = row.item.name
            section.Refresh()
        end)
        empty = widgets.CreateWrappedText(list.inset, "GameFontDisable", 20, -20, 350)
        empty:SetText("No guilds yet. They appear when you hover over or target players of your faction who share their guild with GrudgeHyper.")
        scan = widgets.CreateButton(page, 200, "Look for Guilds Nearby", function()
            summaries.Scan()
            section.Refresh()
        end)
        scan:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -434)

        rightHeader = widgets.CreateSectionHeader(page, 416, TOP, 412, "Details")
        local pane = widgets.CreateInset(page, 416, TOP - 28, 412, 390)
        detail = { pane = pane, lines = {} }
        detail.name = widgets.CreateText(pane, "GameFontNormalLarge", "TOPLEFT", pane, "TOPLEFT", 16, -16, 380)
        for i = 1, 4 do
            local y = -48 - (i - 1) * 44
            detail.lines[i] = { label = widgets.CreateText(pane, "GameFontNormalSmall", "TOPLEFT", pane, "TOPLEFT", 16, y, 380) }
            detail.lines[i].text = widgets.CreateText(pane, "GameFontHighlight", "TOPLEFT", pane, "TOPLEFT", 16, y - 16, 380)
        end
        detail.note = widgets.CreateWrappedText(pane, "GameFontDisableSmall", 16, -232, 380)
        detail.contact = widgets.CreateButton(pane, 260, "", function()
            if selected then summaries.Contact(selected) end
        end)
        detail.contact:SetPoint("BOTTOMLEFT", pane, "BOTTOMLEFT", 16, 16)
        section.SetFinder(false)
        return page
    end

    --- Makes room for the introduction above the list, for players without a guild.
    function section.SetFinder(isFinder)
        local top = isFinder and FINDER_TOP or TOP
        local function Place(frame, x, y)
            frame:ClearAllPoints()
            frame:SetPoint("TOPLEFT", page, "TOPLEFT", x, y)
        end
        Place(leftHeader, 0, top)
        Place(order, 0, top - 28)
        Place(list.inset, 0, top - 58)
        list.inset:SetHeight(366 + top)
        Place(rightHeader, 416, top)
        Place(detail.pane, 416, top - 28)
        detail.pane:SetHeight(430 + top)
    end

    local function FillRow(now)
        return function(row, entry)
            if not row.detail then
                row.text:ClearAllPoints()
                row.text:SetPoint("TOPLEFT", row, "TOPLEFT", 12, -6)
                row.text:SetWidth(260)
                row.detail = widgets.CreateText(row, "GameFontDisableSmall", "TOPLEFT", row, "TOPLEFT", 12, -23, 260)
                row.state = widgets.CreateText(row, "GameFontHighlightSmall", "RIGHT", row, "RIGHT", -10, 0, 90)
                row.state:SetJustifyH("RIGHT")
            end
            row:SetSelected(selected ~= nil and entry.name == selected.name)
            row.text:SetText((entry.isOld and "|cff8a8172" or "|cffffc864") .. entry.name .. "|r")
            row.detail:SetText(string.format("%s, met %s", ns.Util.CountOf(entry.summary.active, "active member"), Theme.Ago(now - entry.at)))
            row.state:SetText(entry.summary.isRecruiting and not entry.isOld and "|cffa3e635Recruiting|r" or "")
        end
    end

    -- "8 of 10 (80%)"
    local function Share(part, whole, missing)
        if whole == 0 then return "|cff9c907a" .. missing .. "|r" end
        return string.format("%d of %d (%d%%)", part, whole, math.floor(part / whole * 100 + 0.5))
    end

    local function ShowDetail(now)
        local entry = selected
        local summary = entry and entry.summary
        detail.name:SetText(entry and entry.name or "No guild selected")
        local lines = entry and {
            { "Active members", string.format("%d in the last 30 days", summary.active) },
            { "Calls for help avenged", Share(summary.avenged, summary.finished, "No calls in the last 30 days") },
            { "Rewards paid, say the winners", Share(summary.paid, summary.rewards, "No rewards in the last 12 months")
                .. (summary.unanswered > 0 and string.format("|cff9c907a, %d without an answer|r", summary.unanswered) or "") },
            { "Last met", string.format("%s, %s of this guild so far", Theme.Ago(now - entry.at), ns.Util.CountOf(entry.met, "member")) },
        } or {}
        for i, line in ipairs(detail.lines) do
            line.label:SetText(lines[i] and lines[i][1] or "")
            line.text:SetText(lines[i] and lines[i][2] or "")
        end
        detail.note:SetText(not entry and "Pick a guild to see its numbers."
            or entry.isOld and "These numbers are more than 30 days old."
            or entry.backedBy >= BACKED and string.format("%d members reported about the same this week.", entry.backedBy)
            or string.format("Reported by %s. GrudgeHyper can't check these numbers.", ns.Util.CountOf(math.max(1, entry.backedBy), "member")))
        local canContact = entry ~= nil and summary.isRecruiting and not entry.isOld
        detail.contact:SetShown(canContact)
        if canContact then detail.contact:SetText("Whisper " .. ns.Util.Truncate(entry.contact, 26)) end
    end

    function section.Refresh()
        local guilds, now = summaries.List(orderBy), calendar.Now()
        selected = nil
        for _, entry in ipairs(guilds) do
            if entry.name == view.guildMet then selected = entry end
        end
        selected = selected or guilds[1]
        list.Set(guilds, FillRow(now))
        empty:SetShown(#guilds == 0)
        scan:SetEnabled(not summaries.IsScanning())
        scan:SetText(summaries.IsScanning() and "Looking..." or "Look for Guilds Nearby")
        ShowDetail(now)
    end

    function section.SetShown(isShown) page:SetShown(isShown) end

    return section
end
