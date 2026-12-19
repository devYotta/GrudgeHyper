-- GrudgeHyper UI/Tabs/GrudgeTab.lua
-- "Grudge List": searchable, filterable list of tracked players and the dossier of the selected one.
local _, ns = ...

local Theme = ns.Theme
local HISTORY_LINES = 5

--- deps: widgets, dialogs, view, players, queries, grudges, servers, identity
function ns.CreateGrudgeTab(deps)
    local widgets, dialogs, view = deps.widgets, deps.dialogs, deps.view
    local players, queries, grudges = deps.players, deps.queries, deps.grudges
    local servers, identity = deps.servers, deps.identity
    local tab = { id = "grudge" }
    local filters = { class = "ALL", zone = "ALL", titleId = "ALL", search = "" }
    local panel, list, dossier, editButton, removeButton

    -- Button captions stay short so a long zone or class name cannot overflow the button.
    local function ShortLabel(label)
        label = label:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        return ns.Util.Truncate(label, 9)
    end

    --- caption "Class", filter field, menu width, function returning the choices after "All ..."
    local function AddFilter(x, caption, plural, field, menuWidth, choices)
        local button = widgets.CreateButton(panel, 108, caption .. ": All")
        button:SetPoint("TOPLEFT", panel, "TOPLEFT", x, -58)
        local menu = widgets.CreateDropdown(button, menuWidth)
        button:SetScript("OnClick", function()
            local options = choices()
            table.insert(options, 1, { value = "ALL", label = "All " .. plural })
            menu.Open(options, filters[field], function(value, label)
                filters[field] = value
                button:SetText(caption .. ": " .. (value == "ALL" and "All" or ShortLabel(label)))
                tab.Refresh()
            end)
        end)
    end

    local function AsOptions(values)
        local options = {}
        for i, value in ipairs(values) do options[i] = { value = value, label = value } end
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
        widgets.CreateSectionHeader(panel, 352, 0, 476, "Grudge Dossier")
        local inset = widgets.CreateInset(panel, 352, -28, 476, 434)
        local function Line(template, y)
            return widgets.CreateText(inset, template, "TOPLEFT", inset, "TOPLEFT", 16, y, 444)
        end
        dossier = {
            name = Line("GameFontNormalLarge", -16), title = Line("GameFontHighlight", -44),
            record = Line("GameFontHighlightSmall", -68), meta = Line("GameFontDisableSmall", -90),
        }
        Line("GameFontNormal", -124):SetText("|cfff0d394Current Grudge Note|r")
        dossier.note = widgets.CreateWrappedText(inset, "GameFontHighlight", 16, -148, 444)
        Line("GameFontNormal", -236):SetText("|cfff0d394Recent Note Log|r")
        dossier.history = widgets.CreateWrappedText(inset, "GameFontHighlightSmall", 16, -260, 444)

        editButton = widgets.CreateButton(inset, 130, "Edit Note", function()
            local entry = grudges.Find(view.grudgeKey)
            if entry then dialogs.GrudgeNote(entry) end
        end)
        editButton:SetPoint("BOTTOMLEFT", inset, "BOTTOMLEFT", 16, 16)
        removeButton = widgets.CreateButton(inset, 150, "Remove Grudge", function()
            if view.grudgeKey then grudges.Remove(view.grudgeKey) end
        end)
        removeButton:SetPoint("LEFT", editButton, "RIGHT", 12, 0)
    end

    function tab.Build(parent)
        panel = widgets.CreateTabPanel(parent)
        widgets.CreateSectionHeader(panel, 0, 0, 340, "Tracked Grudge Players")
        local search = widgets.CreateSearchBox(panel, 340, function(text)
            filters.search = text
            if list then tab.Refresh() end
        end)
        search:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -28)
        AddFilter(0, "Class", "Classes", "class", 160, function()
            return AsOptions((queries.FilterOptions(grudges.All())))
        end)
        AddFilter(116, "Zone", "Zones", "zone", 220, function()
            return AsOptions((select(2, queries.FilterOptions(grudges.All()))))
        end)
        AddFilter(232, "Title", "Titles", "titleId", 180, TitleOptions)
        BuildDossier()
        list = widgets.CreateList(panel, "GrudgeListScroll", 0, -92, 340, 370, 24, function(row)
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
        dossier.name:SetText("No grudged player selected")
        dossier.title:SetText("")
        dossier.record:SetText("")
        dossier.meta:SetText("")
        dossier.note:SetText("Select a player on the left, add one from PvP History or Death Recaps, or target a player and run /grudge \"reason\".")
        dossier.history:SetText("")
    end

    local function NoteHistory(entry)
        local lines, notes = {}, type(entry.notes) == "table" and entry.notes or {}
        for i = #notes, math.max(1, #notes - HISTORY_LINES + 1), -1 do
            lines[#lines + 1] = string.format("- [%s] %s", Theme.Clock(notes[i].timestamp), notes[i].text or "")
        end
        return #lines > 0 and table.concat(lines, "\n") or "|cff888888No historical note entries.|r"
    end

    local function ShowDossier(entry, counts)
        editButton:SetEnabled(entry ~= nil)
        removeButton:SetEnabled(entry ~= nil)
        if not entry then
            ShowNoSelection()
            return
        end
        local key = identity.DisplayKey(entry)
        local tier, count = queries.Title(key, counts)
        local tally = players.Tally(key)
        dossier.name:SetText("|cffffc864" .. identity.Display(key, entry.name, entry.realm) .. "|r")
        dossier.title:SetText(string.format("Grudge Title: %s%s|r (%d death recap(s))", tier.color, tier.label, count))
        dossier.record:SetText(string.format("Record vs You: |cffa3e635%d PvP Kill(s)|r / |cffff6655%d Death(s)|r", tally.kills, tally.deaths))
        dossier.meta:SetText(string.format("Level %s %s  |  Last Zone: %s  |  Added: %s", tostring(entry.level or "?"),
            entry.class or "Unknown", entry.zone or "Unknown zone", Theme.Clock(entry.addedAt)))
        dossier.note:SetText((entry.note and entry.note ~= "") and entry.note or "|cff888888No grudge note recorded.|r")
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
            row.text:SetText(string.format("%s %s[%s]|r |cffe8b85a[%dK/%dD]|r",
                identity.Display(key, entry.name, entry.realm), tier.color, tier.label, tally.kills, tally.deaths))
        end)
        ShowDossier(selected, counts)
        panel.statusText:SetText(string.format("Server: %s | Showing %d of %d Grudge List entry(ies)",
            servers.ActiveKey(), #items, total))
    end

    return tab
end
