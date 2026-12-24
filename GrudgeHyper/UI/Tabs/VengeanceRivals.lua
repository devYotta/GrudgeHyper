-- GrudgeHyper UI/Tabs/VengeanceRivals.lua
-- One view for two sections: the Blood Debt ledger and the Hall of Nemeses. A rival list on the left,
-- the dossier of the selected rival on the right.
local _, ns = ...

local L = ns.L
local Theme, Shared, SCORE = ns.Theme, ns.VengeanceUI, ns.VengeanceRules.NEMESIS.SCORE

local MODES = {
    debts = {
        header = L("Blood Debts"), scroll = "DebtScroll", filterCaption = L("Show:"),
        filters = {
            { value = "ACTIVE", label = L("Open") }, { value = "ALL", label = L("All") },
            { value = "AVENGED", label = L("Avenged") }, { value = "PARDONED", label = L("Pardoned") },
        },
        empty = L("No Blood Debts here.\n\nA player owes you one when they kill you in the open world and the death recap makes it clear who did it. Players who were only nearby are never blamed."),
    },
    nemeses = {
        header = L("Hall of Nemeses"), scroll = "NemesisScroll", filterCaption = L("Sort by:"),
        filters = {
            { value = "SCORE", label = L("Worst first") }, { value = "ACTIVE", label = L("Open debts") },
            { value = "DEATHS", label = L("Most deaths") }, { value = "REVENGE", label = L("Most revenge") },
            { value = "RECENT", label = L("Most recent") },
        },
        empty = L("No rivals here.\n\nAnyone you kill, or who kills you, ends up on this list. So do the players on your Grudge List once there is blood between you."),
    },
}

--- mode: "debts" | "nemeses". deps: widgets, dialogs, view, rivals, vengeance, identity, grudges, wanted, nominations,
--- pactTargets, pactNaming. nav: { Refresh() }
function ns.CreateVengeanceRivals(mode, deps, nav)
    local widgets, dialogs, rivals = deps.widgets, deps.dialogs, deps.rivals
    local vengeance, identity = deps.vengeance, deps.identity
    local config = MODES[mode]
    local filter, search = config.filters[1], ""
    local selectedKey, selectedItem
    local filterField, list, emptyText, dossier, classIcon, noteButton, actions
    local section = {}

    local function NameOf(item)
        return identity.Display(item.displayKey, item.name, item.realm)
    end

    function section.Select(rivalKey)
        selectedKey = rivalKey
    end

    local function CanPardon()
        return selectedItem ~= nil and not selectedItem.legacy and selectedItem.activeCount > 0
    end

    local function ConfirmPardon()
        local item = selectedItem
        if not CanPardon() then return end
        dialogs.Confirm({
            title = L("Pardon this rival?"),
            message = L("You let %s walk and forgive %s. This earns no Vengeance Points, and a pardoned debt can't be avenged later.",
                NameOf(item), ns.Util.CountOf(item.activeCount, "Blood Debt")),
            confirmLabel = L("Pardon"),
            onConfirm = function() vengeance.Pardon(item.key) end,
        })
    end

    local function BuildDossier(parent)
        Shared.CreateHeading(widgets, parent, 352, 0, 476, L("Dossier"))
        local inset = Shared.CreatePanel(widgets, parent, 352, -32, 476, 378)
        local function Line(template, y)
            return widgets.CreateText(inset, template, "TOPLEFT", inset, "TOPLEFT", 16, y, 444)
        end
        dossier = {
            name = Line("GameFontNormalLarge", -14), status = Line("GameFontHighlight", -42),
            record = Line("GameFontHighlightSmall", -64), debt = Line("GameFontHighlightSmall", -84),
            streak = Line("GameFontHighlightSmall", -104), meta = Line("GameFontDisableSmall", -124),
            score = Line("GameFontDisableSmall", -144),
        }
        classIcon = Shared.CreateClassIcon(inset, 16, -14)
        Shared.CreateHeading(widgets, inset, 14, -170, 448, L("History"))
        dossier.timeline = widgets.CreateWrappedText(inset, "GameFontHighlightSmall", 16, -200, 444, 108)

        noteButton = widgets.CreateButton(inset, 136, L("Add to Grudge List"), function()
            if selectedItem then dialogs.GrudgeNote(selectedItem) end
        end, 20)
        noteButton:SetPoint("TOPRIGHT", inset, "TOPRIGHT", -14, -165)
        actions = Shared.CreateDossierActions(widgets, inset, 448, deps, function() return selectedItem end, {
            onClick = ConfirmPardon,
            tip = function()
                return CanPardon() and L("Forgives everything this rival owes you. It earns no VP, and pardoned debts can't be avenged later.")
                    or L("This rival has no open Blood Debt.")
            end,
        })
        actions:SetPoint("BOTTOMLEFT", inset, "BOTTOMLEFT", 14, 12)
    end

    function section.Build(parent)
        Shared.CreateHeading(widgets, parent, 0, 0, 340, config.header)
        filterField = widgets.CreateDropdown(parent, {
            width = 172, height = 22, caption = config.filterCaption, options = config.filters,
            current = function() return filter.value end,
            onSelect = function(value, label)
                filter = { value = value, label = label }
                nav.Refresh()
            end,
        })
        filterField:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -34)
        local searchBox = widgets.CreateSearchBox(parent, 160, function(text)
            search = text
            if list then nav.Refresh() end
        end)
        searchBox:SetPoint("TOPLEFT", parent, "TOPLEFT", 180, -34)
        BuildDossier(parent)
        list = widgets.CreateList(parent, config.scroll, 0, -66, 340, 344, 34, function(row)
            selectedKey = row.item.key
            nav.Refresh()
        end, Shared.CreateRivalTooltip(identity))
        Shared.AddPanelArt(list.inset, 340, 344)
        emptyText = widgets.CreateWrappedText(list.inset, "GameFontDisableSmall", 16, -16, 290, 220)
        emptyText:SetText(config.empty)
    end

    local function FillRow(row, item, index)
        local name, status = NameOf(item), Theme.StatusTag(item.status)
        row:SetSelected(item == selectedItem)
        if mode == "debts" then
            row.text:SetText(L("%s%s  |cffff765c%d VP|r  |cffc4b28e%dK / %dD|r",
                name, status, item.activeValue, item.kills, item.deaths))
        else
            row.text:SetText(string.format("|cffc4b28e#%d|r %s%s  |cffc4b28e%s|r",
                index, name, status, Theme.Tally(item.kills, item.deaths)))
        end
    end

    local function Timeline(item)
        if item.legacy then
            return L("|cff9ca3afThis record comes from your Grudge List. New fights will be listed here.|r")
        end
        local lines = {}
        for i, entry in ipairs(rivals.Chronicle(6, item.key)) do
            lines[i] = string.format("|cffc4b28e%s|r  %s", date("%Y-%m-%d", entry.t), entry.text)
        end
        return #lines > 0 and table.concat(lines, "\n") or L("|cff9ca3afNothing written about this rival.|r")
    end

    local function ShowDossier(item)
        local isListed = item ~= nil and deps.grudges.Find(item.displayKey, item.name, item.realm) ~= nil
        noteButton:SetText(isListed and L("Edit Note") or L("Add to Grudge List"))
        noteButton:SetWidth(isListed and 90 or 136)
        noteButton:SetEnabled(item ~= nil)
        actions.Update(CanPardon())
        if not item then
            for _, text in pairs(dossier) do text:SetText("") end
            dossier.name:SetText(L("Nobody selected"))
            Shared.ShowClassIcon(classIcon, dossier.name, nil)
            return
        end
        dossier.name:SetText("|cffffc864" .. NameOf(item) .. "|r")
        Shared.ShowClassIcon(classIcon, dossier.name, item.class)
        dossier.status:SetText(L("Status: %s   |   Title: %s",
            (Theme.STATUS_COLORS[item.status] or "|r") .. Theme.Status(item.status) .. "|r", item.titleLabel))
        dossier.record:SetText(L("Your record: %s   |   %s",
            Theme.ColoredRecord(item.kills, item.deaths), Theme.LevelAndClass(item.level, item.class)))
        dossier.debt:SetText(L("Bounty: |cffff6655%d VP|r   |   Blood Debts: %d open, %d settled, %d pardoned",
            item.activeValue, item.activeCount, item.settled, item.pardoned))
        dossier.streak:SetText(L("Revenge kills: %d   |   Streak: %d (best %d)",
            item.revengeKills, item.streak, item.bestStreak))
        dossier.meta:SetText(L("First fight: %s   |   Last fight: %s (%s)",
            item.firstZone and Shared.ZoneOrUnknown(item.firstZone) or L("unknown zone"),
            Shared.ClockOrNever(item.lastAt), Shared.ZoneOrUnknown(item.zone)))
        dossier.score:SetText(L("Nemesis score: %d  (deaths %d x %d, revenge kills %d x %d, open debts %d x %d)",
            item.score, item.deaths, SCORE.DEATH, item.revengeKills, SCORE.REVENGE, item.activeCount, SCORE.ACTIVE_DEBT))
        dossier.timeline:SetText(Timeline(item))
    end

    function section.Refresh()
        filterField.SetLabel(filter.label)
        local items = (mode == "debts" and rivals.Debts or rivals.Nemeses)(filter.value, search)
        selectedItem = items[1]
        for _, item in ipairs(items) do
            if item.key == selectedKey then selectedItem = item break end
        end
        selectedKey = selectedItem and selectedItem.key or nil
        list.Set(items, FillRow)
        emptyText:SetShown(#items == 0)
        ShowDossier(selectedItem)
    end

    return section
end
