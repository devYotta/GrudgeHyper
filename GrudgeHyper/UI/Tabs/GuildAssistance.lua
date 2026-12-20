-- GrudgeHyper UI/Tabs/GuildAssistance.lua
-- The "Rally" page of the Guild Vendetta tab: active rallies on the left, the selected one on the right.
local _, ns = ...

local AssistText, Shared = ns.AssistText, ns.VengeanceUI
local BUTTONS = 3

--- deps: widgets, assist, calendar, settings, view
function ns.CreateGuildAssistance(deps)
    local widgets, assist, calendar = deps.widgets, deps.assist, deps.calendar
    local settings, view = deps.settings, deps.view
    local section = {}
    local page, list, empty, detail, callButton, callHint, windowBox
    local actions = {}

    function section.Build(parent)
        page = CreateFrame("Frame", nil, parent)
        page:SetAllPoints()
        Shared.CreateHeading(widgets, page, 0, 0, 400, "ACTIVE RALLIES")
        list = Shared.CreateList(widgets, page, "GuildCallScroll", 0, -32, 400, 306, 40, function(row)
            view.guildCall = row.item.id
            section.Refresh()
        end)
        empty = widgets.CreateWrappedText(list.inset, "GameFontDisable", 20, -20, 350)
        empty:SetText("Nobody needs help right now.")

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

        callButton = widgets.CreateButton(page, 150, "Rally Your Guild", function()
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
            :SetText("Open a window after you were killed, and when a guildmate on your map needs help")
        return page
    end

    local function FillRow(now)
        return function(row, call)
            if not row.detail then
                row.text:ClearAllPoints()
                row.text:SetPoint("TOPLEFT", row, "TOPLEFT", 12, -6)
                row.text:SetWidth(280)
                row.detail = widgets.CreateText(row, "GameFontDisableSmall", "TOPLEFT", row, "TOPLEFT", 12, -23, 280)
                row.left = widgets.CreateText(row, "GameFontHighlightSmall", "RIGHT", row, "RIGHT", -10, 0, 60)
                row.left:SetJustifyH("RIGHT")
            end
            row:SetSelected(call.id == view.guildCall)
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
            texts[1] = "When an enemy player kills you, you can rally your guild."
            texts[3] = "Killing the enemy earns helpers guild points, like a kill from The Hunt does."
            texts[5] = string.format("Missing %d rallies within 24 hours without helping once costs %d points.", ns.GuildBoard.MISSED_CALLS,
                ns.GuildBoard.POINTS.MISSED)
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
            if call.id == view.guildCall then selected = call end
        end
        selected = selected or calls[1]
        view.guildCall = selected and selected.id or nil
        list.Set(calls, FillRow(now))
        empty:SetShown(#calls == 0)
        ShowDetail(selected, now)
        local offer = assist.Offer()
        callButton:SetEnabled(offer ~= nil)
        callHint:SetText(offer and string.format("%s killed you. %s left to rally your guild.", offer.killer.name, AssistText.Timer(offer.left))
            or assist.WaitLeft() > 0 and string.format("|cff9c907aYou can rally again in %s.|r", AssistText.Duration(assist.WaitLeft()))
            or "|cff9c907aFor 5 minutes after an enemy player killed you, once every 2 hours.|r")
        windowBox:SetChecked(settings.Get("assistWindow") == true)
    end

    function section.SetShown(isShown) page:SetShown(isShown) end

    return section
end
