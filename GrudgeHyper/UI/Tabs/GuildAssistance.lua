-- GrudgeHyper UI/Tabs/GuildAssistance.lua
-- The "Rally" page of the Guild Vendetta tab, and of a pact in the Bloodbound tab: rallies on the
-- left, active or past ones, and the selected one on the right.
local _, ns = ...

local AssistText, Shared = ns.AssistText, ns.VengeanceUI
local BUTTONS = 3

local GUILD = {
    viewKey = "guildCall", scroll = "GuildCallScroll", callLabel = "Rally Your Guild", whom = "your guild",
    windowText = "Open a window after you were killed, and when a guildmate on your map needs help",
    lines = {
        "When an enemy player kills you, you can rally your guild.",
        "Killing the enemy earns helpers guild points, like a kill from The Hunt does.",
        string.format("Missing %d rallies within 24 hours without helping once costs %d points.", ns.GuildBoard.MISSED_CALLS, ns.GuildBoard.POINTS.MISSED),
    },
}

local VIEWS = { { value = "active", label = "Active Rallies" }, { value = "past", label = "Rally History" } }
local RESULTS = { killed = "|cffa3e635%s killed the enemy|r", canceled = "|cff9c907aCanceled by the caller|r", expired = "|cffff6655Nobody got the enemy in time|r" }

--- deps: widgets, assist, rallyHistory, calendar, settings, view. words: what differs between a guild and a pact.
function ns.CreateGuildAssistance(deps, words)
    words = words or GUILD
    local widgets, assist, calendar = deps.widgets, deps.assist, deps.calendar
    local settings, view = deps.settings, deps.view
    local section = {}
    local page, list, empty, detail, callButton, callHint, windowBox, viewField
    local isHistory, pastId = false, nil -- whether past rallies are shown, and the selected one
    local actions = {}

    function section.Build(parent)
        page = CreateFrame("Frame", nil, parent)
        page:SetAllPoints()
        Shared.CreateHeading(widgets, page, 0, 0, 400, "RALLIES")
        viewField = widgets.CreateDropdown(page, {
            width = 160, label = VIEWS[1].label, options = VIEWS,
            current = function() return isHistory and "past" or "active" end,
            onSelect = function(value)
                isHistory = value == "past"
                section.Refresh()
            end,
        })
        viewField:SetPoint("TOPRIGHT", page, "TOPLEFT", 400, 6)
        page:SetScript("OnHide", function() -- the next visit is about who needs help now
            isHistory = false
            viewField.SetLabel(VIEWS[1].label)
        end)
        list = Shared.CreateList(widgets, page, words.scroll, 0, -32, 400, 306, 40, function(row)
            if isHistory then pastId = row.item.id else view[words.viewKey] = row.item.id end
            section.Refresh()
        end)
        empty = widgets.CreateWrappedText(list.inset, "GameFontDisable", 20, -20, 350)

        Shared.CreateHeading(widgets, page, 416, 0, 412, "DETAILS")
        local pane = Shared.CreatePanel(widgets, page, 416, -32, 412, 306)
        detail = { pane = pane, lines = {} }
        detail.title = widgets.CreateText(pane, "GameFontNormalLarge", "TOPLEFT", pane, "TOPLEFT", 16, -16, 380)
        for i = 1, 5 do
            detail.lines[i] = widgets.CreateWrappedText(pane, i == 1 and "GameFontHighlight" or "GameFontHighlightSmall", 16, -20 - i * 28, 380)
        end
        detail.buttons = {}
        for i = 1, BUTTONS do
            local button = widgets.CreateButton(pane, 118, "", function()
                if actions[i] then actions[i].run() end
                section.Refresh()
            end)
            button:SetPoint("BOTTOMLEFT", pane, "BOTTOMLEFT", 16 + (i - 1) * 128, 16)
            detail.buttons[i] = button
        end

        callButton = widgets.CreateButton(page, 150, words.callLabel, function()
            assist.CallForHelp()
            section.Refresh()
        end)
        callButton:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -350)
        callHint = widgets.CreateText(page, "GameFontHighlightSmall", "LEFT", callButton, "RIGHT", 12, 0, 380)
        windowBox = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
        windowBox:SetPoint("TOPLEFT", page, "TOPLEFT", -4, -380)
        windowBox:SetSize(24, 24)
        if windowBox.Text then windowBox.Text:SetText("") end
        windowBox:SetScript("OnClick", function(self) settings.Set("assistWindow", self:GetChecked() == true) end)
        widgets.CreateText(page, "GameFontHighlightSmall", "LEFT", windowBox, "RIGHT", 4, 0, 500)
            :SetText(words.windowText)
        return page
    end

    local function PrepareRow(row)
        if row.detail then return end
        row.text:ClearAllPoints()
        row.text:SetPoint("TOPLEFT", row, "TOPLEFT", 12, -6)
        row.text:SetWidth(270)
        row.detail = widgets.CreateText(row, "GameFontDisableSmall", "TOPLEFT", row, "TOPLEFT", 12, -23, 270)
        row.left = widgets.CreateText(row, "GameFontHighlightSmall", "RIGHT", row, "RIGHT", -10, 0, 76)
        row.left:SetJustifyH("RIGHT")
    end

    local function FillPast(now)
        return function(row, entry)
            PrepareRow(row)
            row:SetSelected(entry.id == pastId)
            row.text:SetText(string.format("%s |cffc4b28evs|r %s", entry.isOwn and "You" or entry.caller, entry.enemy))
            row.detail:SetText(string.format("%s, %s", ns.Theme.ZoneName(entry.zone), entry.result == "killed" and "enemy killed"
                or entry.result == "canceled" and "canceled" or "enemy got away"))
            row.left:SetText(ns.Theme.Ago(now - entry.at))
        end
    end

    local function ShowPast(now)
        local past, chosen = {}, nil
        for _, entry in ipairs(deps.rallyHistory.List()) do
            if entry.result then past[#past + 1] = entry end -- the others are still active
            if entry.result and entry.id == pastId then chosen = entry end
        end
        chosen = chosen or past[1]
        pastId = chosen and chosen.id
        list.Set(past, FillPast(now))
        empty:SetText("No rallies in the last 30 days. Every rally you are told about is kept here.")
        empty:SetShown(#past == 0)
        actions = {}
        detail.title:SetText(not chosen and "No rally selected" or chosen.isOwn and "Your rally" or chosen.caller)
        local texts = chosen and {
            "Enemy: " .. AssistText.EnemyOf(chosen), string.format("In %s, %s", ns.Theme.ZoneName(chosen.zone), ns.Theme.Clock(chosen.at)),
            #chosen.helpers > 0 and "Helpers: " .. table.concat(chosen.helpers, ", ") or "Nobody answered.",
            string.format(RESULTS[chosen.result], chosen.killer or "Somebody"),
            chosen.isOwn and "" or chosen.isAnswered and "|cffa3e635You answered this rally.|r" or "|cff9c907aYou didn't answer this rally.|r",
        } or {}
        for i, line in ipairs(detail.lines) do line:SetText(texts[i] or "") end
        for _, button in ipairs(detail.buttons) do button:Hide() end
    end

    local function FillRow(now)
        return function(row, call)
            PrepareRow(row)
            row:SetSelected(call.id == view[words.viewKey])
            row.text:SetText(string.format("%s |cffc4b28evs|r %s", assist.Role(call) == "own" and "You" or call.caller, call.enemy))
            row.detail:SetText(string.format("%s, %s", ns.Theme.ZoneName(call.zone), ns.Util.CountOf(ns.Util.Count(call.helpers), "helper")))
            row.left:SetText(AssistText.Timer(call.endsAt - now))
        end
    end

    local function ShowDetail(call, now)
        actions = call and AssistText.Actions(assist, call) or {}
        local texts = {}
        if call then
            texts = { "Enemy: " .. AssistText.EnemyOf(call), AssistText.Death(call, now), AssistText.Sighting(call, now),
                AssistText.Status(assist, call), "Ends in " .. AssistText.Timer(call.endsAt - now) }
        else
            texts[1], texts[3], texts[5] = words.lines[1], words.lines[2], words.lines[3]
        end
        detail.title:SetText(not call and "No rally selected" or assist.Role(call) == "own" and "Your rally" or call.caller)
        for i, line in ipairs(detail.lines) do line:SetText(texts[i] or "") end
        for i, button in ipairs(detail.buttons) do
            button:SetShown(actions[i] ~= nil)
            if actions[i] then button:SetText(actions[i].label) end
        end
    end

    function section.Refresh()
        local calls, now, selected = assist.Calls(), calendar.Now(), nil
        for _, call in ipairs(calls) do
            if call.id == view[words.viewKey] then selected = call end
        end
        selected = selected or calls[1]
        view[words.viewKey] = selected and selected.id or nil
        if isHistory then
            ShowPast(now)
        else
            list.Set(calls, FillRow(now))
            empty:SetText("Nobody needs help right now.")
            empty:SetShown(#calls == 0)
            ShowDetail(selected, now)
        end
        local offer = assist.Offer()
        callButton:SetEnabled(offer ~= nil)
        callHint:SetText(offer and string.format("%s killed you. %s left to rally %s.", offer.killer.name, AssistText.Timer(offer.left), words.whom)
            or assist.WaitLeft() > 0 and string.format("|cff9c907aYou can rally again in %s.|r", AssistText.Duration(assist.WaitLeft()))
            or string.format("|cff9c907aFor 5 minutes after an enemy player killed you, once every %s.|r", AssistText.Duration(assist.PAUSE_SECONDS)))
        windowBox:SetChecked(settings.Get("assistWindow") == true)
    end

    function section.SetShown(isShown) page:SetShown(isShown) end

    return section
end
