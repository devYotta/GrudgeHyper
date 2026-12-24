-- GrudgeHyper UI/Tabs/GrudgeTab.lua
-- "Grudge List": searchable, filterable list of tracked players and the dossier of the selected one.
local _, ns = ...

local L = ns.L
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
    local panel, list, dossier, classIcon, editButton, actions

    --- text of the choice for everything, filter field, menu width, function returning the other choices
    local function AddFilter(x, allText, key, menuWidth, choices)
        local all = { value = "ALL", label = allText }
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
        Shared.CreateHeading(widgets, panel, 352, 0, 476, L("DOSSIER"))
        local inset = Shared.CreatePanel(widgets, panel, 352, -32, 476, 430)
        local function Line(template, y)
            return widgets.CreateText(inset, template, "TOPLEFT", inset, "TOPLEFT", 16, y, 444)
        end
        dossier = {
            name = Line("GameFontNormalLarge", -16), title = Line("GameFontHighlight", -44),
            record = Line("GameFontHighlightSmall", -68), meta = Line("GameFontDisableSmall", -90),
        }
        classIcon = Shared.CreateClassIcon(inset, 16, -16)
        Shared.CreateHeading(widgets, inset, 14, -120, 448, L("WHAT THEY DID"))
        dossier.note = widgets.CreateWrappedText(inset, "GameFontHighlight", 16, -152, 444)
        Shared.CreateHeading(widgets, inset, 14, -232, 448, L("NOTE HISTORY"))
        dossier.history = widgets.CreateWrappedText(inset, "GameFontHighlightSmall", 16, -264, 444)

        editButton = widgets.CreateButton(inset, 90, L("Edit Note"), function()
            local entry = grudges.Find(view.grudgeKey)
            if entry then dialogs.GrudgeNote(entry) end
        end, 20)
        editButton:SetPoint("TOPRIGHT", inset, "TOPRIGHT", -14, -115)

        actions = Shared.CreateDossierActions(widgets, inset, 448, deps, function() return (grudges.Find(view.grudgeKey)) end, {
            onClick = function()
                if view.grudgeKey then grudges.Remove(view.grudgeKey) end
            end,
            tip = function() return L("Forgives this player and takes them off your Grudge List, with their notes.") end,
        })
        actions:SetPoint("BOTTOMLEFT", inset, "BOTTOMLEFT", 14, 12)
    end

    function tab.Build(parent)
        panel = widgets.CreateTabPanel(parent)
        Shared.CreateHeading(widgets, panel, 0, 0, 340, L("YOUR GRUDGES"))
        local search = widgets.CreateSearchBox(panel, 340, function(text)
            filters.search = text
            if list then tab.Refresh() end
        end)
        search:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -32)
        AddFilter(0, L("All classes"), "class", 160, function()
            return AsOptions(queries.FilterOptions(grudges.All()), Theme.ClassName)
        end)
        AddFilter(116, L("All zones"), "zone", 220, function()
            return AsOptions((select(2, queries.FilterOptions(grudges.All()))))
        end)
        AddFilter(232, L("All titles"), "titleId", 180, TitleOptions)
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
        dossier.name:SetText(L("Nobody selected"))
        Shared.ShowClassIcon(classIcon, dossier.name, nil)
        dossier.title:SetText("")
        dossier.record:SetText("")
        dossier.meta:SetText("")
        dossier.note:SetText(L("To start a grudge, target an enemy player and type %s \"reason\". You can also add players from PvP History and Death Recaps.", ns.ADD_COMMAND))
        dossier.history:SetText("")
    end

    local function NoteHistory(entry)
        local lines, notes = {}, type(entry.notes) == "table" and entry.notes or {}
        for i = #notes, math.max(1, #notes - HISTORY_LINES + 1), -1 do
            lines[#lines + 1] = string.format("|cffc4b28e%s|r  %s", Theme.Clock(notes[i].timestamp), notes[i].text or "")
        end
        return #lines > 0 and table.concat(lines, "\n") or L("|cff888888No notes yet.|r")
    end

    local function ShowDossier(entry, counts)
        editButton:SetEnabled(entry ~= nil)
        actions.Update(entry ~= nil)
        if not entry then
            ShowNoSelection()
            return
        end
        local key = identity.DisplayKey(entry)
        local tier, count = queries.Title(key, counts)
        local tally = players.Tally(key)
        dossier.name:SetText("|cffffc864" .. identity.Display(key, entry.name, entry.realm) .. "|r")
        Shared.ShowClassIcon(classIcon, dossier.name, entry.class)
        dossier.title:SetText(L("%s%s|r, named in %s", tier.color, tier.label, ns.Util.CountOf(count, "death recap")))
        dossier.record:SetText(L("Your record: %s", Theme.ColoredRecord(tally.kills, tally.deaths)))
        dossier.meta:SetText(L("%s%s  |  Last zone: %s  |  Added %s", Theme.LevelAndClass(entry.level, entry.class),
            entry.guild and ("  <" .. entry.guild .. ">") or "", Theme.ZoneName(entry.zone), Theme.Clock(entry.addedAt)))
        dossier.note:SetText((entry.note and entry.note ~= "") and entry.note or L("|cff888888No reason given.|r"))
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
            row.text:SetText(string.format("%s %s[%s]|r  |cffe8b85a%s|r",
                identity.Display(key, entry.name, entry.realm), tier.color, tier.label, Theme.Tally(tally.kills, tally.deaths)))
        end)
        ShowDossier(selected, counts)
        panel.statusText:SetText(L("Ruleset: %s  |  Showing %d of %d grudges",
            servers.ActiveKey(), #items, total))
    end

    return tab
end
