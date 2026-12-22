-- GrudgeHyper UI/Tabs/GrudgeTab.lua
-- "Grudge List": searchable, filterable list of tracked players and the dossier of the selected one.
local _, ns = ...

local Theme = ns.Theme
local HISTORY_LINES = 5

--- deps: widgets, dialogs, view, players, queries, grudges, wanted, nominations, pactTargets, pactNaming, servers, identity
function ns.CreateGrudgeTab(deps)
    local widgets, dialogs, view = deps.widgets, deps.dialogs, deps.view
    local Shared = ns.VengeanceUI -- loaded after this file, so looked up here
    local players, queries, grudges = deps.players, deps.queries, deps.grudges
    local servers, identity = deps.servers, deps.identity
    local tab = { id = "grudge" }
    local filters = { class = "ALL", zone = "ALL", titleId = "ALL", search = "" }
    local panel, list, dossier, classIcon, editButton, removeButton, nominateButton, pactButton

    --- plural "Classes", filter field, menu width, function returning the choices after "All ..."
    local function AddFilter(x, plural, key, menuWidth, choices)
        local all = { value = "ALL", label = "All " .. plural:lower() }
        widgets.CreateDropdown(panel, {
            width = 108, menuWidth = menuWidth, label = all.label,
            options = function()
                local options = choices()
                table.insert(options, 1, all)
                return options
            end,
            current = function() return filters[key] end,
            onSelect = function(value)
                filters[key] = value
                tab.Refresh()
            end,
        }):SetPoint("TOPLEFT", panel, "TOPLEFT", x, -62)
    end

    local function AsOptions(values, label)
        local options = {}
        for i, value in ipairs(values) do options[i] = { value = value, label = label and label(value) or value } end
        return options
    end

    local function TitleOptions()
        local options = {}
        for i, tier in ipairs(ns.Titles.TIERS) do
            options[i] = { value = tier.id, label = tier.color .. tier.label .. "|r" }
        end
        return options
    end

    local function BuildDossier()
        Shared.CreateHeading(widgets, panel, 352, 0, 476, "DOSSIER")
        local inset = Shared.CreatePanel(widgets, panel, 352, -32, 476, 430)
        local function Line(template, y)
            return widgets.CreateText(inset, template, "TOPLEFT", inset, "TOPLEFT", 16, y, 444)
        end
        dossier = {
            name = Line("GameFontNormalLarge", -16), title = Line("GameFontHighlight", -44),
            record = Line("GameFontHighlightSmall", -68), meta = Line("GameFontDisableSmall", -90),
        }
        classIcon = Shared.CreateClassIcon(inset, 16, -16)
        Shared.CreateHeading(widgets, inset, 14, -120, 448, "WHAT THEY DID")
        dossier.note = widgets.CreateWrappedText(inset, "GameFontHighlight", 16, -152, 444)
        Shared.CreateHeading(widgets, inset, 14, -232, 448, "NOTE HISTORY")
        dossier.history = widgets.CreateWrappedText(inset, "GameFontHighlightSmall", 16, -264, 444)

        editButton = widgets.CreateButton(inset, 130, "Edit Note", function()
            local entry = grudges.Find(view.grudgeKey)
            if entry then dialogs.GrudgeNote(entry) end
        end)
        editButton:SetPoint("BOTTOMLEFT", inset, "BOTTOMLEFT", 16, 16)
        removeButton = widgets.CreateButton(inset, 150, "Forgive and Remove", function()
            if view.grudgeKey then grudges.Remove(view.grudgeKey) end
        end)
        removeButton:SetPoint("LEFT", editButton, "RIGHT", 12, 0)
        nominateButton = widgets.CreateButton(inset, 140, "Nominate in Guild", function()
            local entry = grudges.Find(view.grudgeKey)
            if entry then deps.nominations.Ask(deps.wanted.GrudgeEnemy(entry)) end
        end)
        nominateButton:SetPoint("LEFT", removeButton, "RIGHT", 12, 0)
        widgets.AddTooltip(nominateButton, "ANCHOR_TOP", function(_, tooltip)
            local entry = grudges.Find(view.grudgeKey)
            local isOpen, why = deps.wanted.CanNominate(entry and deps.wanted.GrudgeEnemy(entry), true)
            tooltip:SetText("Nominate in Guild", 1.00, 0.78, 0.39)
            tooltip:AddLine(isOpen and "Puts this player on your guild's Hunt. You'll be asked first, because a nomination is final."
                or why or "Pick a player first.", 0.9, 0.9, 0.9, true)
        end)
        pactButton = widgets.CreateButton(inset, 140, "Name in Pact", function()
            local entry = grudges.Find(view.grudgeKey)
            if entry then deps.pactNaming.Ask(deps.wanted.GrudgeEnemy(entry)) end
        end)
        pactButton:SetPoint("BOTTOMLEFT", nominateButton, "TOPLEFT", 0, 6)
        widgets.AddTooltip(pactButton, "ANCHOR_TOP", function(_, tooltip)
            local entry = grudges.Find(view.grudgeKey)
            local isOpen, why = deps.pactTargets.CanName(entry and deps.wanted.GrudgeEnemy(entry), view.pactSlot)
            tooltip:SetText("Name in Pact", 1.00, 0.78, 0.39)
            tooltip:AddLine(entry and (isOpen and "Makes this player a target of your pact. You can change it at any time." or why)
                or "Pick a player first.", 0.9, 0.9, 0.9, true)
        end)
    end

    function tab.Build(parent)
        panel = widgets.CreateTabPanel(parent)
        Shared.CreateHeading(widgets, panel, 0, 0, 340, "YOUR GRUDGES")
        local search = widgets.CreateSearchBox(panel, 340, function(text)
            filters.search = text
            if list then tab.Refresh() end
        end)
        search:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -32)
        AddFilter(0, "Classes", "class", 160, function()
            return AsOptions(queries.FilterOptions(grudges.All()), Theme.ClassName)
        end)
        AddFilter(116, "Zones", "zone", 220, function()
            return AsOptions((select(2, queries.FilterOptions(grudges.All()))))
        end)
        AddFilter(232, "Titles", "titleId", 180, TitleOptions)
        BuildDossier()
        list = Shared.CreateList(widgets, panel, "GrudgeListScroll", 0, -96, 340, 366, 24, function(row)
            view.grudgeKey = row.item.storageKey
            tab.Refresh()
        end)
        return panel
    end

    local function CollectGrudges(counts)
        local items, total = {}, 0
        for storageKey, entry in pairs(grudges.All()) do
            if type(entry) == "table" then
                total = total + 1
                if queries.Matches(entry, filters, counts) then
                    items[#items + 1] = { storageKey = storageKey, entry = entry, updatedAt = entry.updatedAt or entry.addedAt or 0 }
                end
            end
        end
        table.sort(items, function(a, b)
            if a.updatedAt ~= b.updatedAt then return a.updatedAt > b.updatedAt end
            return a.storageKey < b.storageKey
        end)
        return items, total
    end

    local function ShowNoSelection()
        dossier.name:SetText("Nobody selected")
        Shared.ShowClassIcon(classIcon, dossier.name, nil)
        dossier.title:SetText("")
        dossier.record:SetText("")
        dossier.meta:SetText("")
        dossier.note:SetText("To start a grudge, target an enemy player and type /grudge \"reason\". You can also add players from PvP History and Death Recaps.")
        dossier.history:SetText("")
    end

    local function NoteHistory(entry)
        local lines, notes = {}, type(entry.notes) == "table" and entry.notes or {}
        for i = #notes, math.max(1, #notes - HISTORY_LINES + 1), -1 do
            lines[#lines + 1] = string.format("|cffc4b28e%s|r  %s", Theme.Clock(notes[i].timestamp), notes[i].text or "")
        end
        return #lines > 0 and table.concat(lines, "\n") or "|cff888888No notes yet.|r"
    end

    local function ShowDossier(entry, counts)
        editButton:SetEnabled(entry ~= nil)
        removeButton:SetEnabled(entry ~= nil)
        nominateButton:SetEnabled(entry ~= nil and deps.wanted.CanNominate(deps.wanted.GrudgeEnemy(entry), true))
        pactButton:SetEnabled(entry ~= nil and (deps.pactTargets.CanName(deps.wanted.GrudgeEnemy(entry), view.pactSlot)))
        if not entry then
            ShowNoSelection()
            return
        end
        local key = identity.DisplayKey(entry)
        local tier, count = queries.Title(key, counts)
        local tally = players.Tally(key)
        dossier.name:SetText("|cffffc864" .. identity.Display(key, entry.name, entry.realm) .. "|r")
        Shared.ShowClassIcon(classIcon, dossier.name, entry.class)
        dossier.title:SetText(string.format("%s%s|r, named in %s", tier.color, tier.label, ns.Util.CountOf(count, "death recap")))
        dossier.record:SetText("Your record: " .. Theme.ColoredRecord(tally.kills, tally.deaths))
        dossier.meta:SetText(string.format("%s%s  |  Last zone: %s  |  Added %s", Theme.LevelAndClass(entry.level, entry.class),
            entry.guild and ("  <" .. entry.guild .. ">") or "", Theme.ZoneName(entry.zone), Theme.Clock(entry.addedAt)))
        dossier.note:SetText((entry.note and entry.note ~= "") and entry.note or "|cff888888No reason given.|r")
        dossier.history:SetText(NoteHistory(entry))
    end

    function tab.Refresh()
        local counts = players.DeathCounts()
        local items, total = CollectGrudges(counts)

        local selected, storageKey
        if view.grudgeKey then
            selected, storageKey = grudges.Find(view.grudgeKey)
        end
        if not selected and items[1] then
            selected, storageKey = items[1].entry, items[1].storageKey
        end
        view.grudgeKey = selected and storageKey or nil

        list.Set(items, function(row, item)
            local entry = item.entry
            local key = identity.DisplayKey(entry)
            local tier, tally = queries.Title(key, counts), players.Tally(key)
            row:SetSelected(item.entry == selected)
            row.text:SetText(string.format("%s %s[%s]|r  |cffe8b85a%dK / %dD|r",
                identity.Display(key, entry.name, entry.realm), tier.color, tier.label, tally.kills, tally.deaths))
        end)
        ShowDossier(selected, counts)
        panel.statusText:SetText(string.format("Ruleset: %s  |  Showing %d of %d grudges",
            servers.ActiveKey(), #items, total))
    end

    return tab
end
