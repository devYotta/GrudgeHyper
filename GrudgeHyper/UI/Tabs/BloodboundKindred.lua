-- GrudgeHyper UI/Tabs/BloodboundKindred.lua
-- The "Kindred" page of the Bloodbound tab: players nearby on the left, their death warnings on the right.
local _, ns = ...

local Theme, AssistText, Shared = ns.Theme, ns.AssistText, ns.VengeanceUI

local ABOUT = "Kindred are players of your faction near you who use GrudgeHyper too. You find each other by yourselves: "
    .. "whoever you see is asked with a hidden message, and both of you are added.\n\n"
    .. "When an enemy player kills you, your Kindred learn who did it and where. When one of them dies on your map and layer, you are warned."
local EMPTY = {
    off = "Kindred is off. Nobody can add you, and you get no warnings.\n\nTurn it on below to take part.",
    paused = "Kindred is paused: %s.",
    resting = "Nobody is added while you are in a city or an inn.\n\nGo out into the world to meet Kindred.",
    ready = "Nobody yet. Players appear here once you see them, by hovering, targeting, grouping or friendly nameplates.",
}
local PRIVACY = "Your Kindred see your name, class and level, and after a death who killed you, when, and where, with your layer. "
    .. "Nothing is sent while this is off."
local BOXES = {
    { key = "shareKindred", x = 0, width = 236, label = "Kindred: warn each other nearby" },
    { key = "kindredWindow", x = 290, width = 170, label = "Open a window for warnings" },
    { key = "kindredSound", x = 510, width = 150, label = "Play a sound" },
}

--- deps: widgets, kindred, pact, pactInvite, groupActions, profilePanel, assistMapPins, clock, calendar, settings, log
function ns.CreateBloodboundKindred(deps)
    local widgets, kindred, clock, calendar = deps.widgets, deps.kindred, deps.clock, deps.calendar
    local settings = deps.settings
    local section, boxes = {}, {}
    local page, list, count, empty, warnings, noWarnings, example, tryWarning
    local chosenKin, menu -- key of the player the user clicked, and the menu of a right click
    local clicked, selected -- warning the user clicked, and the one shown as selected: that one, or the newest

    local function BuildBoxes()
        for _, item in ipairs(BOXES) do
            local box = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
            box:SetPoint("TOPLEFT", page, "TOPLEFT", item.x - 4, -388)
            box:SetSize(24, 24)
            if box.Text then box.Text:SetText("") end
            widgets.CreateText(page, "GameFontHighlightSmall", "LEFT", box, "RIGHT", 4, 0, item.width):SetText(item.label)
            box:SetScript("OnClick", function(self) settings.Set(item.key, self:GetChecked() == true) end)
            boxes[item.key] = box
        end
        widgets.AddTooltip(boxes.shareKindred, "ANCHOR_RIGHT", function(_, tooltip)
            tooltip:SetText("Kindred", 1.00, 0.78, 0.39)
            tooltip:AddLine(PRIVACY, 0.9, 0.9, 0.9, true)
        end)
    end

    -- Every action needs a click in the menu. The user writes the whisper.
    local function OpenMenu(entry)
        local isDemo = kindred.Status() == "demo"
        local function Act(action, failure)
            return function()
                if isDemo then
                    deps.log.Printf("|cff9c907a(Demo)|r With a real player, the game would now contact %s.", entry.name)
                elseif action(entry.name) == false and failure then
                    deps.log.Print(failure)
                end
            end
        end
        local canInvite = deps.pact.IsDemo() == isDemo and deps.pact.CanInvite() and not deps.pact.IsTaken(entry.key)
        menu.Open({
            { label = "|cffffc864" .. entry.name .. "|r", isOff = true },
            { label = "Invite to Group", run = Act(deps.groupActions.Invite, "The game didn't send the invitation. Try inviting them by hand.") },
            { label = canInvite and "Invite to Pact" or "|cff8a8172Invite to Pact|r", isOff = not canInvite,
                run = function() deps.pactInvite.Invite(entry.name, entry.class) end },
            { label = "Whisper", run = Act(deps.groupActions.OpenWhisper, "The chat couldn't be opened.") },
            { label = entry.profile and "View GrudgeHyper Profile" or "|cff8a8172No profile received|r", isOff = entry.profile == nil,
                run = function() deps.profilePanel.Show(entry.profile, isDemo) end },
        })
    end

    function section.Build(parent)
        page = CreateFrame("Frame", nil, parent)
        page:SetAllPoints()
        Shared.CreateHeading(widgets, page, 0, 0, 400, "KINDRED NEARBY")
        count = widgets.CreateText(page, "GameFontDisableSmall", "TOPRIGHT", page, "TOPLEFT", 396, -1, 160)
        count:SetJustifyH("RIGHT")
        list = Shared.CreateList(widgets, page, "KindredScroll", 0, -32, 400, 300, 40, function(row, button)
            chosenKin = row.item.key
            section.Refresh()
            if button == "RightButton" then OpenMenu(row.item) end
        end)
        menu = widgets.CreateContextMenu(page, 200)
        empty = widgets.CreateWrappedText(list.inset, "GameFontDisable", 20, -20, 350)

        Shared.CreateHeading(widgets, page, 416, 0, 412, "DEATH WARNINGS")
        warnings = Shared.CreateList(widgets, page, "KindredWarningScroll", 416, -32, 412, 300, 56, function(row)
            clicked = row.item.id
            section.Refresh()
            deps.assistMapPins.ShowDeath(row.item)
        end)
        noWarnings = widgets.CreateWrappedText(warnings.inset, "GameFontDisable", 20, -20, 360)
        noWarnings:SetText("No warnings yet.\n\n" .. ABOUT)

        widgets.CreateWrappedText(page, "GameFontDisableSmall", 418, -342, 400)
            :SetText("Click a warning to see the place on the map. New ones are marked there for 5 minutes, and a right click removes the marker.")
        example = widgets.CreateButton(page, 150, "Show an Example", function() kindred.ToggleDemo() end)
        example:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -342)
        tryWarning = widgets.CreateButton(page, 150, "Try a Warning", kindred.RunDemoWarning)
        tryWarning:SetPoint("LEFT", example, "RIGHT", 10, 0)
        widgets.CreateWrappedText(page, "GameFontDisableSmall", 2, -368, 400)
            :SetText("Right-click a player to invite, whisper or inspect them.")
        BuildBoxes()
        return page
    end

    local function FillKindred(now)
        return function(row, entry)
            if not row.class then
                row.class = Shared.CreateClassIcon(row, 10, -12)
                row.detail = widgets.CreateText(row, "GameFontDisableSmall", "RIGHT", row, "RIGHT", -10, 0, 170)
                row.detail:SetJustifyH("RIGHT")
                row.text:SetWidth(170)
                row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            end
            Shared.ShowClassIcon(row.class, row.text, entry.class)
            row:SetSelected(entry.key == chosenKin)
            row.text:SetText(string.format("%s |cff9c907a%s|r", entry.name, (entry.level or 0) > 0 and entry.level or ""))
            row.detail:SetText("Seen " .. Theme.Ago(math.max(0, now - entry.seenAt)))
        end
    end

    local function FillWarning(now)
        return function(row, warning)
            if not row.lines then
                row.text:ClearAllPoints()
                row.text:SetPoint("TOPLEFT", row, "TOPLEFT", 12, -7)
                row.lines = {}
                for i = 1, 2 do
                    row.lines[i] = widgets.CreateText(row, i == 1 and "GameFontHighlightSmall" or "GameFontDisableSmall", "TOPLEFT", row,
                        "TOPLEFT", 12, -7 - i * 15, 350)
                end
            end
            row:SetSelected(warning.id == selected)
            row.text:SetText(string.format("|cfff0d394%s|r was killed", warning.caller))
            row.lines[1]:SetText("By " .. AssistText.EnemyOf(warning))
            row.lines[2]:SetText(AssistText.Death(warning, now) .. (warning.isUnsure and ", maybe another layer" or ""))
        end
    end

    function section.Refresh()
        local status, reason = kindred.Status()
        local players, received = kindred.List(), kindred.Warnings()
        list.Set(players, FillKindred(clock.Now()))
        count:SetText(string.format("%d of %d", #players, ns.Kindred.MAX))
        empty:SetText(#players == 0 and (status == "paused" and string.format(EMPTY.paused, reason) or EMPTY[status]) or "")
        local chosen
        for _, warning in ipairs(received) do
            if warning.id == clicked then chosen = warning end
        end
        chosen = chosen or received[1]
        selected = chosen and chosen.id or nil
        warnings.Set(received, FillWarning(calendar.Now()))
        noWarnings:SetShown(#received == 0)
        example:SetText(status == "demo" and "Close Example" or "Show an Example")
        tryWarning:SetShown(status == "demo")
        for key, box in pairs(boxes) do box:SetChecked(settings.Get(key) == true) end
    end

    function section.StatusLine()
        local status, reason = kindred.Status()
        if status == "demo" then return "This is an example. Nothing here is saved or sent." end
        if status == "off" then return "Kindred is off." end
        if status == "paused" then return "Kindred is paused: " .. reason .. "." end
        return "Players leave the list an hour after you last saw them, or when they turn up on another map or layer."
    end

    function section.SetShown(isShown) page:SetShown(isShown) end

    return section
end
