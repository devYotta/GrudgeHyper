-- GrudgeHyper UI/Tabs/EncountersTab.lua
-- "PvP History": inspected players, recorded kills and combat sessions.
local _, ns = ...

local Theme = ns.Theme

--- deps: widgets, dialogs, view, players, queries, grudges, journal, sessions, servers, identity, environment, clock
function ns.CreateEncountersTab(deps)
    local widgets, dialogs, view = deps.widgets, deps.dialogs, deps.view
    local players, queries, grudges, identity = deps.players, deps.queries, deps.grudges, deps.identity
    local journal, sessions, servers = deps.journal, deps.sessions, deps.servers
    local environment, clock = deps.environment, deps.clock
    local tab = { id = "encounters" }
    local panel, addButton, encounterList, killList, sessionList

    local function SelectEncounter(row)
        view.encounterKey = row.item.storageKey
        tab.Refresh()
    end

    local function FillEncounterTooltip(row, tooltip)
        local entry = row.item.entry
        local key = identity.DisplayKey(entry)
        local tier, count = queries.Title(key)
        local tally = players.Tally(key)
        tooltip:SetText(identity.Display(key, entry.name, entry.realm))
        tooltip:AddLine(string.format("Level %s %s", tostring(entry.level or "?"), entry.class or "Unknown"), 1, 1, 1)
        tooltip:AddLine(string.format("Title: %s%s|r (%d death recap(s))", tier.color, tier.label, count), 0.9, 0.9, 0.9)
        tooltip:AddLine(string.format("Record vs You: %d PvP Kill(s) / %d Death(s)", tally.kills, tally.deaths), 0.92, 0.76, 0.36)
        tooltip:AddLine("Interaction: " .. (entry.lastSource or "Manual"), 0.55, 0.85, 1.0)
        tooltip:AddLine("Zone: " .. (entry.zone or "Unknown zone"), 0.8, 0.8, 0.8)
        if entry.guild then tooltip:AddLine("Guild: <" .. entry.guild .. ">", 0.25, 0.9, 0.35) end
        if entry.layerId then tooltip:AddLine("Layer ID: " .. entry.layerId, 0.8, 0.8, 0.8) end
        tooltip:AddLine("Last seen: " .. Theme.Clock(entry.lastSeen), 0.7, 0.7, 0.7)
    end

    local function CreateClearSessionsButton()
        local button = CreateFrame("Button", nil, panel, "BackdropTemplate")
        button:SetSize(22, 20)
        button:SetPoint("TOPRIGHT", panel, "TOPLEFT", 828, -252)
        button:RegisterForClicks("LeftButtonUp")
        widgets.ApplyBackdrop(button, { edge = 10, inset = 2, bg = { 0.14, 0.06, 0.05, 0.92 }, border = { 0.76, 0.42, 0.20, 0.85 } })
        local icon = button:CreateTexture(nil, "ARTWORK")
        icon:SetSize(12, 12)
        icon:SetPoint("CENTER", button, "CENTER", 0, 0)
        icon:SetTexture("Interface\\Buttons\\UI-StopButton")
        icon:SetVertexColor(1.0, 0.45, 0.35, 0.95)
        button:SetScript("OnClick", sessions.Clear)
        widgets.AddTooltip(button, "ANCHOR_TOP", function(_, tooltip)
            tooltip:SetText("Clear Addon Combat Sessions")
            tooltip:AddLine("Remove listed addon combat sessions", 0.9, 0.85, 0.75)
        end)
    end

    function tab.Build(parent)
        panel = widgets.CreateTabPanel(parent)
        -- Headers end 12px before the button on their row, so the rule never runs underneath it.
        widgets.CreateSectionHeader(panel, 0, 0, 682, "Manually Inspected Players (Target & Debounced Mouseover)")
        addButton = widgets.CreateButton(panel, 134, "Add to Grudge", function()
            local entry = view.encounterKey and players.Encounters()[view.encounterKey]
            if entry then dialogs.GrudgeNote(entry) end
        end)
        addButton:SetPoint("TOPRIGHT", panel, "TOPLEFT", 828, 0)
        encounterList = widgets.CreateList(panel, "EncounterScroll", 0, -30, 828, 210, 24, SelectEncounter, FillEncounterTooltip)

        widgets.CreateSectionHeader(panel, 0, -252, 408, "Recorded PvP Kills (Honor Gain / PvP Kills)")
        killList = widgets.CreateList(panel, "KillScroll", 0, -280, 408, 182, 24)
        widgets.CreateSectionHeader(panel, 420, -252, 378, "Combat Sessions (PvE & PvP, Read-Only)")
        CreateClearSessionsButton()
        sessionList = widgets.CreateList(panel, "SessionScroll", 420, -280, 408, 182, 24)
        return panel
    end

    local function CollectEncounters()
        local items = {}
        for storageKey, entry in pairs(players.Encounters()) do
            if type(entry) == "table" and entry.isPlayer ~= false then
                items[#items + 1] = { storageKey = storageKey, entry = entry }
            end
        end
        table.sort(items, function(a, b) return (a.entry.lastSeen or 0) > (b.entry.lastSeen or 0) end)
        return items
    end

    local function CollectKills() -- newest first
        local items, kills = {}, journal.Kills()
        for i = #kills, 1, -1 do
            local kill = kills[i]
            if type(kill) == "table" and kill.isPlayer ~= false then items[#items + 1] = kill end
        end
        return items
    end

    function tab.Refresh()
        players.PruneEncounters()
        local now, counts = clock.Now(), players.DeathCounts()

        local encounters = CollectEncounters()
        encounterList.Set(encounters, function(row, item)
            local entry = item.entry
            local key = identity.DisplayKey(entry)
            local tier, tally = queries.Title(key, counts), players.Tally(key)
            row:SetSelected(view.encounterKey == item.storageKey)
            row.text:SetText(string.format(
                "%s%s %s[%s]|r |cffe8b85a[%dK/%dD]|r  |cffc4b28eLv %s  %s  (%s)  %s  %ds ago|r",
                identity.Display(key, entry.name, entry.realm),
                grudges.Find(key, entry.name, entry.realm) and " |cffff6655[GRUDGE]|r" or "",
                tier.color, tier.label, tally.kills, tally.deaths,
                tostring(entry.level or "?"), entry.class or "Unknown", entry.lastSource or "Manual",
                entry.zone or "Unknown zone", math.max(0, now - (entry.lastSeen or now))))
        end)
        addButton:SetEnabled(view.encounterKey ~= nil and players.Encounters()[view.encounterKey] ~= nil)

        local kills = CollectKills()
        killList.Set(kills, function(row, kill)
            local victim = identity.Display(kill.victim, kill.victim)
            local count = players.Tally(victim).kills
            row.text:SetText(string.format("|cffa3e635%s|r%s  |cffc4b28e(%s)  %s|r",
                victim, count > 1 and string.format(" (x%d)", count) or "",
                tostring(kill.zone or "?"), Theme.ClockShort(kill.timestamp)))
        end)

        local combats, supported = sessions.List()
        sessionList.Set(combats, function(row, session)
            local sources = session.sourceCount or 0
            row.text:SetText(tostring(session.name)
                .. (session.duration and string.format(" (%.0fs)", session.duration) or "")
                .. (sources > 0 and string.format("  |cffc4b28e[%d sources]|r", sources) or ""))
        end)

        local lifetime, paused = servers.Stats(), environment.PauseReason()
        panel.statusText:SetText((paused and ("|cffff8844Logging paused (" .. paused .. ")|r  ") or "") .. string.format(
            "Server: %s | Lifetime: %d PvP Kills / %d Deaths | Inspected: %d | PvP Kills: %d | Sessions: %d",
            servers.ActiveKey(), lifetime.totalKills, lifetime.totalDeaths, #encounters, #kills,
            supported and #combats or 0))
    end

    return tab
end
