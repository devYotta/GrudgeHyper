-- GrudgeHyper UI/Tabs/VengeanceRivals.lua
-- One view for two sections: the Blood Debt ledger and the Hall of Nemeses. A rival list on the left,
-- the dossier of the selected rival on the right.
local _, ns = ...

local Theme, Shared, SCORE = ns.Theme, ns.VengeanceUI, ns.VengeanceRules.NEMESIS.SCORE

local MODES = {
    debts = {
        header = "Blood Debt Ledger (personal)", scroll = "DebtScroll", buttonPrefix = "Show: ",
        filters = {
            { value = "ACTIVE", label = "Active" }, { value = "ALL", label = "All records" },
            { value = "AVENGED", label = "Avenged" }, { value = "PARDONED", label = "Pardoned" },
        },
        empty = "No Blood Debts match this filter.\n\nDebts come only from recap-confirmed evidence: a player must be the clear primary source of your death in the open world. [Possible] candidates are context only and never create a debt or a penalty.",
    },
    nemeses = {
        header = "Hall of Nemeses (personal)", scroll = "NemesisScroll", buttonPrefix = "Rank by: ",
        filters = {
            { value = "SCORE", label = "Top score" }, { value = "ACTIVE", label = "Active debts" },
            { value = "DEATHS", label = "Most deaths" }, { value = "REVENGE", label = "Most revenge" },
            { value = "RECENT", label = "Recent" },
        },
        empty = "No rivals recorded yet.\n\nRivals appear after confirmed honorable kills or recap-attributed deaths, plus Grudge List players with existing kill / death tallies. Nearby enemies are never added automatically.",
    },
}

--- mode: "debts" | "nemeses". deps: widgets, dialogs, rivals, vengeance, identity. nav: { Refresh() }
function ns.CreateVengeanceRivals(mode, deps, nav)
    local widgets, dialogs, rivals = deps.widgets, deps.dialogs, deps.rivals
    local vengeance, identity = deps.vengeance, deps.identity
    local config = MODES[mode]
    local filter, search = config.filters[1], ""
    local selectedKey, selectedItem
    local filterButton, list, emptyText, dossier, pardonButton, grudgeButton
    local section = {}

    local function NameOf(item)
        return identity.Display(item.displayKey, item.name, item.realm)
    end

    function section.Select(rivalKey)
        selectedKey = rivalKey
    end

    local function ConfirmPardon()
        local item = selectedItem
        if not item or item.legacy or item.activeCount < 1 then
            return
        end
        dialogs.Confirm({
            title = "Pardon Blood Debt(s)",
            message = string.format("Forgive %d active Blood Debt(s) against %s? You will earn no Vengeance Points. The debts are kept in your history as PARDONED and can no longer be avenged.",
                item.activeCount, NameOf(item)),
            confirmLabel = "Pardon",
            onConfirm = function() vengeance.Pardon(item.key) end,
        })
    end

    local function BuildDossier(parent)
        widgets.CreateSectionHeader(parent, 352, 0, 476, "Rival Dossier")
        local inset = widgets.CreateInset(parent, 352, -28, 476, 396)
        local function Line(template, y)
            return widgets.CreateText(inset, template, "TOPLEFT", inset, "TOPLEFT", 16, y, 444)
        end
        dossier = {
            name = Line("GameFontNormalLarge", -14), status = Line("GameFontHighlight", -42),
            record = Line("GameFontHighlightSmall", -64), debt = Line("GameFontHighlightSmall", -84),
            streak = Line("GameFontHighlightSmall", -104), meta = Line("GameFontDisableSmall", -124),
            score = Line("GameFontDisableSmall", -144),
        }
        Line("GameFontNormal", -172):SetText("|cfff0d394Timeline (confirmed events only)|r")
        dossier.timeline = widgets.CreateWrappedText(inset, "GameFontHighlightSmall", 16, -196, 444, 146)

        pardonButton = widgets.CreateButton(inset, 170, "Pardon Blood Debt(s)", ConfirmPardon)
        pardonButton:SetPoint("BOTTOMLEFT", inset, "BOTTOMLEFT", 16, 16)
        widgets.AddTooltip(pardonButton, "ANCHOR_TOP", function(_, tooltip)
            tooltip:SetText("Pardon")
            tooltip:AddLine("Forgives every active Blood Debt against this rival. No VP is awarded; the debts stay in your history as PARDONED and can no longer be avenged.", 0.9, 0.85, 0.75, true)
        end)
        grudgeButton = widgets.CreateButton(inset, 150, "Add to Grudge List", function()
            if selectedItem then dialogs.GrudgeNote(selectedItem) end
        end)
        grudgeButton:SetPoint("LEFT", pardonButton, "RIGHT", 12, 0)
    end

    function section.Build(parent)
        widgets.CreateSectionHeader(parent, 0, 0, 340, config.header)
        filterButton = widgets.CreateButton(parent, 172, "")
        filterButton:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -28)
        local menu = widgets.CreateDropdown(filterButton)
        filterButton:SetScript("OnClick", function()
            menu.Open(config.filters, filter.value, function(value, label)
                filter = { value = value, label = label }
                nav.Refresh()
            end)
        end)
        local searchBox = widgets.CreateSearchBox(parent, 160, function(text)
            search = text
            if list then nav.Refresh() end
        end)
        searchBox:SetPoint("TOPLEFT", parent, "TOPLEFT", 180, -28)
        BuildDossier(parent)
        list = widgets.CreateList(parent, config.scroll, 0, -62, 340, 362, 24, function(row)
            selectedKey = row.item.key
            nav.Refresh()
        end, Shared.CreateRivalTooltip(identity))
        emptyText = widgets.CreateWrappedText(list.inset, "GameFontDisableSmall", 16, -16, 290, 220)
        emptyText:SetText(config.empty)
    end

    local function FillRow(row, item, index)
        local name, status = NameOf(item), Theme.StatusTag(item.status)
        row:SetSelected(item == selectedItem)
        if mode == "debts" then
            row.text:SetText(string.format("%s%s |cffc4b28e%dD/%dR %dVP|r",
                name, status, item.deaths, item.revengeKills, item.activeValue))
        else
            row.text:SetText(string.format("|cffc4b28e#%d|r %s%s |cffc4b28e%d (%dD/%dK)|r",
                index, name, status, item.score, item.deaths, item.kills))
        end
    end

    local function Timeline(item)
        if item.legacy then
            return "|cff9ca3afPre-Vengeance record taken from your Grudge List tallies. New confirmed events will appear here.|r"
        end
        local lines = {}
        for i, entry in ipairs(rivals.Chronicle(6, item.key)) do
            lines[i] = string.format("|cffc4b28e%s|r  %s", date("%Y-%m-%d", entry.t), entry.text)
        end
        return #lines > 0 and table.concat(lines, "\n") or "|cff9ca3afNo chronicle entries kept for this rival.|r"
    end

    local function ShowDossier(item)
        pardonButton:SetEnabled(item ~= nil and not item.legacy and item.activeCount > 0)
        grudgeButton:SetEnabled(item ~= nil)
        if not item then
            for _, text in pairs(dossier) do text:SetText("") end
            dossier.name:SetText("No rival selected")
            return
        end
        dossier.name:SetText("|cffffc864" .. NameOf(item) .. "|r")
        dossier.status:SetText(string.format("Status: %s   |   Title: %s",
            item.status ~= "" and ((Theme.STATUS_COLORS[item.status] or "") .. item.status .. "|r") or "none", item.titleLabel))
        dossier.record:SetText(string.format("You: |cffa3e635%d confirmed kill(s)|r  /  |cffff6655%d confirmed death(s)|r   |   Level %s %s",
            item.kills, item.deaths, tostring(item.level or "?"), tostring(item.class or "Unknown")))
        dossier.debt:SetText(string.format("Blood Debt: |cffff6655%d VP|r outstanding (%d active, %d settled, %d pardoned)",
            item.activeValue, item.activeCount, item.settled, item.pardoned))
        dossier.streak:SetText(string.format("Revenge kills: %d   |   Revenge streak: %d (best %d)",
            item.revengeKills, item.streak, item.bestStreak))
        dossier.meta:SetText(string.format("First clash: %s   |   Last: %s (%s)",
            item.firstZone and Shared.ZoneOrUnknown(item.firstZone) or "unknown",
            Shared.ClockOrNever(item.lastAt), Shared.ZoneOrUnknown(item.zone)))
        dossier.score:SetText(string.format("Nemesis Score %d = deaths %d x%d + revenge %d x%d + active debts %d x%d",
            item.score, item.deaths, SCORE.DEATH, item.revengeKills, SCORE.REVENGE, item.activeCount, SCORE.ACTIVE_DEBT))
        dossier.timeline:SetText(Timeline(item))
    end

    function section.Refresh()
        filterButton:SetText(config.buttonPrefix .. filter.label .. "  v")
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
