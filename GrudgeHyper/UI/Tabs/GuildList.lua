-- GrudgeHyper UI/Tabs/GuildList.lua
-- The "Guild Scout" page of the Guild Vendetta tab: guilds of players the user met. Players without a guild see it as their
-- whole tab, to find one.
local _, ns = ...

local Theme, Shared = ns.Theme, ns.VengeanceUI
local ORDERS = {
    { value = "met", label = "Last met" }, { value = "active", label = "Active members" },
    { value = "calls", label = "Rallies avenged" }, { value = "rewards", label = "Rewards paid" }, { value = "name", label = "Name" },
}
local BACKED = 3
local HEIGHT, FINDER_HEIGHT = 410, 370 -- below the page buttons, or below the introduction of "Find a Guild"
local LIST_TOP, BUTTON_ROOM = -64, 34

--- deps: widgets, summaries, calendar, view
function ns.CreateGuildList(deps)
    local widgets, summaries, calendar, view = deps.widgets, deps.summaries, deps.calendar, deps.view
    local section = {}
    local page, list, empty, detail, scan, order
    local orderBy, selected = "met", nil

    -- Off while a search runs, with the time until it ends.
    local function ShowScan()
        local left = summaries.ScanSecondsLeft()
        scan:SetEnabled(left == nil)
        scan:SetText(left and string.format("Looking... %ds", math.ceil(left)) or "Look for Guilds Nearby")
    end

    function section.Build(parent)
        page = CreateFrame("Frame", nil, parent)
        page:SetAllPoints()
        local elapsed = 0
        page:SetScript("OnUpdate", function(_, delta)
            elapsed = elapsed + delta
            if elapsed < 0.25 then return end
            elapsed = 0
            if summaries.ScanSecondsLeft() then ShowScan() end
        end)
        Shared.CreateHeading(widgets, page, 0, 0, 400, "GUILDS YOU MET")
        order = widgets.CreateDropdown(page, {
            width = 400, caption = "Sort by:", label = ORDERS[1].label, options = ORDERS,
            current = function() return orderBy end,
            onSelect = function(value)
                orderBy = value
                section.Refresh()
            end,
        })
        order:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -32)
        list = Shared.CreateList(widgets, page, "GuildMetScroll", 0, LIST_TOP, 400, HEIGHT + LIST_TOP - BUTTON_ROOM, 40, function(row)
            view.guildMet = row.item.name
            section.Refresh()
        end)
        empty = widgets.CreateWrappedText(list.inset, "GameFontDisable", 20, -20, 350)
        empty:SetText("No guilds yet. Only guilds whose members use GrudgeHyper can be scouted. They appear when you hover over or target one of those members.")
        scan = widgets.CreateButton(page, 200, "Look for Guilds Nearby", function()
            summaries.Scan()
            section.Refresh()
        end)
        scan:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 0, 2)
        local why = widgets.CreateText(page, "GameFontHighlightSmall", "LEFT", scan, "RIGHT", 10, 0, 190)
        why:SetWordWrap(true)
        why:SetText("These guilds are here because their members use GrudgeHyper.")

        Shared.CreateHeading(widgets, page, 416, 0, 412, "DETAILS")
        local pane = Shared.CreatePanel(widgets, page, 416, -32, 412, HEIGHT - 32)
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
        local height = isFinder and FINDER_HEIGHT or HEIGHT
        list.inset:SetHeight(height + LIST_TOP - BUTTON_ROOM)
        detail.pane:SetHeight(height - 32)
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
            { "Active members with GrudgeHyper", string.format("%d in the last 30 days", summary.active) },
            { "Rallies avenged", Share(summary.avenged, summary.finished, "No rallies in the last 30 days") },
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
            or entry.backedBy > 1 and string.format("Reported by %d members. GrudgeHyper can't check these numbers.", entry.backedBy)
            or "Only one report so far, so take these numbers with care.")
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
        ShowScan()
        ShowDetail(now)
    end

    function section.SetShown(isShown) page:SetShown(isShown) end

    return section
end
