-- GrudgeHyper UI/Tabs/EncountersTab.lua
-- "PvP History": players seen, recorded kills and fights.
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
        tooltip:AddLine(Theme.LevelAndClass(entry.level, entry.class), 1, 1, 1)
        tooltip:AddLine(string.format("%s%s|r, named in %s", tier.color, tier.label, ns.Util.CountOf(count, "death recap")), 0.9, 0.9, 0.9)
        tooltip:AddLine("Your record: " .. ns.Util.Record(tally.kills, tally.deaths), 0.92, 0.76, 0.36)
        tooltip:AddLine("How you noticed them: " .. Theme.Source(entry.lastSource), 0.55, 0.85, 1.0)
        tooltip:AddLine("Zone: " .. Theme.ZoneName(entry.zone), 0.8, 0.8, 0.8)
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
            tooltip:SetText("Clear this list")
            tooltip:AddLine("Blizzard's damage meter keeps its own data.", 0.9, 0.85, 0.75)
        end)
    end

    function tab.Build(parent)
        panel = widgets.CreateTabPanel(parent)
        -- Headers end 12px before the button on their row, so the rule never runs underneath it.
        widgets.CreateSectionHeader(panel, 0, 0, 682, "Enemies You've Come Across")
        addButton = widgets.CreateButton(panel, 134, "Add to Grudge List", function()
            local entry = view.encounterKey and players.Encounters()[view.encounterKey]
            if entry then dialogs.GrudgeNote(entry) end
        end)
        addButton:SetPoint("TOPRIGHT", panel, "TOPLEFT", 828, 0)
        encounterList = widgets.CreateList(panel, "EncounterScroll", 0, -30, 828, 210, 24, SelectEncounter, FillEncounterTooltip)

        widgets.CreateSectionHeader(panel, 0, -252, 408, "Your PvP Kills")
        killList = widgets.CreateList(panel, "KillScroll", 0, -280, 408, 182, 24)
        widgets.CreateSectionHeader(panel, 420, -252, 378, "Recent Fights")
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
                "%s%s %s[%s]|r  |cffe8b85a%dK / %dD|r  |cffc4b28e%s  |  %s  |  %s %s|r",
                identity.Display(key, entry.name, entry.realm),
                grudges.Find(key, entry.name, entry.realm) and " |cffff6655[GRUDGE]|r" or "",
                tier.color, tier.label, tally.kills, tally.deaths,
                Theme.LevelAndClass(entry.level, entry.class), Theme.ZoneName(entry.zone),
                Theme.Source(entry.lastSource), Theme.Ago(now - (entry.lastSeen or now))))
        end)
        addButton:SetEnabled(view.encounterKey ~= nil and players.Encounters()[view.encounterKey] ~= nil)

        local kills = CollectKills()
        killList.Set(kills, function(row, kill)
            local victim = identity.Display(kill.victim, kill.victim)
            local count = players.Tally(victim).kills
            row.text:SetText(string.format("|cffa3e635%s|r%s  |cffc4b28e(%s)  %s|r",
                victim, count > 1 and string.format(" (x%d)", count) or "",
                Theme.ZoneName(kill.zone), Theme.ClockShort(kill.timestamp)))
        end)

        local combats, supported = sessions.List()
        sessionList.Set(combats, function(row, session)
            local sources = session.sourceCount or 0
            row.text:SetText(tostring(session.name):gsub("^Combat %((.+)%)$", "Fight in %1")
                .. (session.duration and string.format(" (%.0fs)", session.duration) or "")
                .. (sources > 0 and "  |cffc4b28e" .. ns.Util.CountOf(sources, "fighter") .. "|r" or ""))
        end)

        local lifetime, paused = servers.Stats(), environment.PauseReason()
        panel.statusText:SetText((paused and ("|cffff8844Tracking paused (" .. paused .. ")|r  ") or "") .. string.format(
            "Ruleset: %s  |  Lifetime record: %s  |  Listed: %s, %s, %s",
            servers.ActiveKey(), ns.Util.Record(lifetime.totalKills, lifetime.totalDeaths),
            ns.Util.CountOf(#encounters, "enemy", "enemies"), ns.Util.CountOf(#kills, "kill"),
            ns.Util.CountOf(supported and #combats or 0, "fight")))
    end

    return tab
end
