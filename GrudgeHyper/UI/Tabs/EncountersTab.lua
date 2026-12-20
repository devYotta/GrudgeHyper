-- GrudgeHyper UI/Tabs/EncountersTab.lua
-- "PvP History". Left: the enemies seen recently. Right: the recorded kills. Both one page at a time.
local _, ns = ...

local Theme = ns.Theme
local ROWS_PER_PAGE, ROW_HEIGHT, WIDTH = 6, 58, 408
local AGE_SECONDS = 30 -- how often the tab is renewed while it is open, for the ages and expired enemies
local DAY = 86400

--- deps: widgets, dialogs, view, players, queries, grudges, rivals, journal, servers, identity, environment,
--- settings, clock
function ns.CreateEncountersTab(deps)
    local widgets, dialogs, view = deps.widgets, deps.dialogs, deps.view
    local Shared = ns.VengeanceUI -- loaded after this file, so looked up here
    local players, queries, grudges, rivals = deps.players, deps.queries, deps.grudges, deps.rivals
    local journal, servers, identity = deps.journal, deps.servers, deps.identity
    local environment, settings, clock = deps.environment, deps.settings, deps.clock
    local tab = { id = "encounters" }
    local panel, addButton, enemyList, killList

    -- Name and age, level, class and guild with the record, then the place and one remark.
    local function CreateRow(parent, index, onClick, onEnter)
        local row = widgets.CreateSelectButton(parent, WIDTH - 8, ROW_HEIGHT, onClick, onEnter)
        row:SetPoint("TOPLEFT", parent, "TOPLEFT", 4, -4 - (index - 1) * (ROW_HEIGHT + 2))
        row.text:Hide()
        local function Pair(template, point, y, leftWidth, rightWidth)
            local left = widgets.CreateText(row, template, point .. "LEFT", row, point .. "LEFT", 12, y, leftWidth)
            local right = widgets.CreateText(row, "GameFontHighlightSmall", point .. "RIGHT", row, point .. "RIGHT", -10, y, rightWidth)
            right:SetJustifyH("RIGHT")
            return left, right
        end
        row.name, row.age = Pair("GameFontNormal", "TOP", -7, 300, 70)
        row.profile, row.record = Pair("GameFontHighlightSmall", "TOP", -24, 290, 82)
        row.place, row.remark = Pair("GameFontDisableSmall", "BOTTOM", 7, 250, 122)
        local line = row:CreateTexture(nil, "BORDER")
        line:SetHeight(1)
        line:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 8, -1)
        line:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -8, -1)
        line:SetColorTexture(0.62, 0.45, 0.18, 0.35)
        return row
    end

    -- Two summary lines above a paged list. fill(row, item) writes everything.
    local function CreatePagedList(x, fill, onClick, onEnter)
        local list, items, page = {}, {}, 1
        list.summary = widgets.CreateText(panel, "GameFontHighlightSmall", "TOPLEFT", panel, "TOPLEFT", x + 4, -32, WIDTH - 8)
        list.detail = widgets.CreateText(panel, "GameFontDisableSmall", "TOPLEFT", panel, "TOPLEFT", x + 4, -47, WIDTH - 8)
        local inset = Shared.CreatePanel(widgets, panel, x, -64, WIDTH, 398)
        list.empty = widgets.CreateWrappedText(inset, "GameFontDisableSmall", 14, -14, WIDTH - 28)
        local rows = {}
        for i = 1, ROWS_PER_PAGE do rows[i] = CreateRow(inset, i, onClick, onEnter) end

        local function Show()
            local pages = math.max(1, math.ceil(#items / ROWS_PER_PAGE))
            page = math.min(page, pages)
            for i, row in ipairs(rows) do
                row.item = items[(page - 1) * ROWS_PER_PAGE + i]
                row:SetShown(row.item ~= nil)
                if row.item then fill(row, row.item) end
            end
            list.empty:SetShown(#items == 0)
            list.pager:SetShown(#items > 0)
            list.pager.Set(page, pages)
        end
        list.pager = widgets.CreatePager(inset, 190, function(target)
            page = target
            Show()
        end)
        list.pager:SetPoint("BOTTOM", inset, "BOTTOM", 0, 6)
        inset:EnableMouseWheel(true)
        inset:SetScript("OnMouseWheel", function(_, delta) list.pager.Turn(delta > 0 and -1 or 1) end)
        function list.Set(newItems)
            items = newItems
            Show()
        end
        return list
    end

    local function Profile(level, class, guild)
        return string.format("Level %s %s%s|r%s", tostring(level or "?"), Theme.ClassColor(class),
            Theme.ClassName(class) or "(class unknown)", guild and ("  |cff40e659<" .. guild .. ">|r") or "")
    end

    local function ShortRecord(tally)
        return string.format("|cffe8b85a%dK / %dD|r", tally.kills, tally.deaths)
    end

    -- Enemies ------------------------------------------------------------------------------------------

    local function EnemyLevel(entry) return entry.isSkull and "??" or entry.level end

    local function ActiveDebts(entry)
        local rival = rivals.Find(identity.DisplayKey(entry), entry.name, entry.realm)
        return rival and rival.activeCount or 0, rival and rival.activeValue or 0
    end

    local function FillEnemy(row, item)
        local entry = item.entry
        local key = identity.DisplayKey(entry)
        local tier = queries.Title(key)
        row:SetSelected(view.encounterKey == item.storageKey)
        row.name:SetText(string.format("%s%s  %s[%s]|r", identity.Display(key, entry.name, entry.realm),
            item.isGrudge and " |cffff6655[GRUDGE]|r" or "", tier.color, tier.label))
        row.age:SetText(Theme.Ago(clock.Now() - (entry.lastSeen or clock.Now())))
        row.profile:SetText(Profile(EnemyLevel(entry), entry.class, entry.guild))
        row.record:SetText(ShortRecord(players.Tally(key)))
        row.place:SetText(Theme.ZoneName(entry.zone))
        row.remark:SetText(item.debts > 0 and "|cffff6655" .. (item.debts == 1 and "Blood Debt" or item.debts .. " Blood Debts") .. "|r"
            or "|cff9c907a" .. Theme.Source(entry.lastSource) .. "|r")
    end

    local function FillEnemyTooltip(row, tooltip)
        local entry = row.item.entry
        local key = identity.DisplayKey(entry)
        local tier, count = queries.Title(key)
        local tally = players.Tally(key)
        tooltip:SetText(identity.Display(key, entry.name, entry.realm))
        tooltip:AddLine(Theme.LevelAndClass(EnemyLevel(entry), entry.class), 1, 1, 1)
        if entry.guild then tooltip:AddLine("Guild: <" .. entry.guild .. ">", 0.25, 0.9, 0.35) end
        tooltip:AddLine(string.format("%s%s|r, named in %s", tier.color, tier.label, ns.Util.CountOf(count, "death recap")), 0.9, 0.9, 0.9)
        tooltip:AddLine("Your record: " .. ns.Util.Record(tally.kills, tally.deaths), 0.92, 0.76, 0.36)
        if tally.lastKillAt then tooltip:AddLine("You last killed them: " .. Theme.Clock(tally.lastKillAt), 0.64, 0.90, 0.21) end
        if tally.lastDeathAt then tooltip:AddLine("They last killed you: " .. Theme.Clock(tally.lastDeathAt), 1, 0.45, 0.35) end
        local debts, value = ActiveDebts(entry)
        if debts > 0 then
            tooltip:AddLine(string.format("Bounty: %d VP (%s)", value, ns.Util.CountOf(debts, "open Blood Debt")), 1, 0.45, 0.35)
        end
        local grudge = grudges.Find(key, entry.name, entry.realm)
        if grudge and grudge.note and grudge.note ~= "" then
            tooltip:AddLine("Reason: " .. grudge.note, 1, 0.85, 0.35, true)
        end
        tooltip:AddLine("How you noticed them: " .. Theme.Source(entry.lastSource), 0.55, 0.85, 1.0)
        tooltip:AddLine("Zone: " .. Theme.ZoneName(entry.zone), 0.8, 0.8, 0.8)
        if entry.layerId then tooltip:AddLine("Layer ID: " .. entry.layerId, 0.8, 0.8, 0.8) end
        tooltip:AddLine("Last seen: " .. Theme.Clock(entry.lastSeen), 0.7, 0.7, 0.7)
    end

    local function CollectEnemies() -- most recently seen first
        local items = {}
        for storageKey, entry in pairs(players.Encounters()) do
            if type(entry) == "table" and entry.isPlayer ~= false then
                items[#items + 1] = {
                    storageKey = storageKey, entry = entry, debts = (ActiveDebts(entry)),
                    isGrudge = grudges.Find(identity.DisplayKey(entry), entry.name, entry.realm) ~= nil,
                }
            end
        end
        table.sort(items, function(a, b)
            local seenA, seenB = a.entry.lastSeen or 0, b.entry.lastSeen or 0
            if seenA ~= seenB then return seenA > seenB end
            return a.storageKey < b.storageKey
        end)
        return items
    end

    local function ShowEnemies()
        local items, listed, owing = CollectEnemies(), 0, 0
        for _, item in ipairs(items) do
            if item.isGrudge then listed = listed + 1 end
            if item.debts > 0 then owing = owing + 1 end
        end
        local memory = string.format("%g min", settings.Number("historyRetentionSeconds") / 60)
        enemyList.summary:SetText(string.format("%s seen in the last %s", ns.Util.CountOf(#items, "enemy", "enemies"), memory))
        enemyList.detail:SetText(string.format("On your Grudge List: %d  |  Owing you a Blood Debt: %d", listed, owing))
        enemyList.empty:SetText("Nobody around right now. Target an enemy player or move your mouse over one, and they show up here for "
            .. memory .. ". You can change that time in Settings.")
        enemyList.Set(items)
        addButton:SetEnabled(view.encounterKey ~= nil and players.Encounters()[view.encounterKey] ~= nil)
        return #items
    end

    -- Kills --------------------------------------------------------------------------------------------

    local function Remark(event)
        if not event then return "" end
        local label = event.revenge and "|cffff6655Revenge|r" or event.comeback and "|cffa3e635Comeback|r" or ""
        local points = (tonumber(event.vp) or 0) > 0 and "|cffe8b85a+" .. event.vp .. " VP|r" or ""
        return label .. (label ~= "" and points ~= "" and "  " or "") .. points
    end

    local function FillKill(row, item)
        local kill = item.kill
        local tally = players.Tally(item.victim)
        row.name:SetText("|cffa3e635" .. item.victim .. "|r")
        row.age:SetText(kill.timestamp and Theme.Ago(clock.Now() - kill.timestamp) or "")
        row.profile:SetText(Profile(kill.level, kill.class, kill.guild))
        row.record:SetText(ShortRecord(tally))
        row.place:SetText(Theme.ZoneName(kill.zone))
        row.remark:SetText(Remark(item.event))
    end

    local function FillKillTooltip(row, tooltip)
        local kill, event = row.item.kill, row.item.event
        local tally = players.Tally(row.item.victim)
        tooltip:SetText(row.item.victim)
        tooltip:AddLine(Theme.LevelAndClass(kill.level, kill.class), 1, 1, 1)
        if kill.guild then tooltip:AddLine("Guild: <" .. kill.guild .. ">", 0.25, 0.9, 0.35) end
        tooltip:AddLine("Killed: " .. Theme.Clock(kill.timestamp), 0.9, 0.9, 0.9)
        tooltip:AddLine("Zone: " .. Theme.ZoneName(kill.zone), 0.8, 0.8, 0.8)
        local gap = tonumber(kill.levelGap)
        if gap and gap ~= 0 then
            tooltip:AddLine(string.format("%s%s %s you", gap >= ns.KillRules.SKULL_LEVEL_GAP and "At least " or "",
                ns.Util.CountOf(math.abs(gap), "level"), gap > 0 and "above" or "below"), 0.8, 0.8, 0.8)
        end
        tooltip:AddLine("Your record: " .. ns.Util.Record(tally.kills, tally.deaths), 0.92, 0.76, 0.36)
        if event and (tonumber(event.settled) or 0) > 0 then
            tooltip:AddLine("Settled " .. ns.Util.CountOf(event.settled, "Blood Debt"), 1, 0.45, 0.35)
        end
        if event and (tonumber(event.vp) or 0) > 0 then
            tooltip:AddLine("Vengeance Points: +" .. event.vp, 0.91, 0.72, 0.35)
        end
        if kill.characterFullName then
            tooltip:AddLine("Your character: " .. servers.CharacterLabel(kill.characterFullName), 0.7, 0.7, 0.7)
        end
    end

    local function CollectKills() -- newest first
        local items, kills, events = {}, journal.Kills(), rivals.KillEvents()
        for i = #kills, 1, -1 do
            local kill = kills[i]
            if type(kill) == "table" and kill.isPlayer ~= false then
                items[#items + 1] = { kill = kill, victim = identity.Display(kill.victim, kill.victim),
                    event = kill.vhEventId and events[kill.vhEventId] }
            end
        end
        return items
    end

    -- Counts names; Best() is the most frequent one, the first counted when tied.
    local function NewCounter()
        local counts, order = {}, {}
        local function Add(name)
            if not counts[name] then order[#order + 1] = name end
            counts[name] = (counts[name] or 0) + 1
        end
        local function Best()
            local best
            for _, name in ipairs(order) do
                if not best or counts[name] > counts[best] then best = name end
            end
            return best, best and counts[best] or 0
        end
        return Add, Best
    end

    local function ShowKills()
        local items, now = CollectKills(), clock.Now()
        local today, week = 0, 0
        local addVictim, bestVictim = NewCounter()
        local addZone, bestZone = NewCounter()
        for _, item in ipairs(items) do
            local at = tonumber(item.kill.timestamp) or 0
            if clock.DayKey(at) == clock.DayKey(now) then today = today + 1 end
            if now - at < 7 * DAY then week = week + 1 end
            addVictim(item.victim)
            local zone = item.kill.zone
            if type(zone) == "string" and ns.ChronicleText.IsKnownZone(zone) then
                addZone((zone:gsub(" / .*$", ""))) -- "Zone / Subzone"
            end
        end
        local zone, zoneKills = bestZone()
        local victim, victimKills = bestVictim()
        killList.summary:SetText(string.format("Today: %d  |  Last 7 days: %d%s", today, week,
            zone and string.format("  |  Best zone: %s (%d)", zone, zoneKills) or ""))
        killList.detail:SetText(victimKills > 1 and string.format("Most killed: %s (%d)", victim, victimKills)
            or #items > 0 and "Nobody killed twice yet" or "")
        killList.empty:SetText("No PvP kills yet. Your first one will show up here.")
        killList.Set(items)
        return #items
    end

    -- Tab ----------------------------------------------------------------------------------------------

    function tab.Build(parent)
        panel = widgets.CreateTabPanel(parent)
        -- The heading ends 12px before the button on its row, so the rule never runs underneath it.
        Shared.CreateHeading(widgets, panel, 0, 0, WIDTH - 146, "ENEMIES ENCOUNTERED")
        addButton = widgets.CreateButton(panel, 134, "Add to Grudge List", function()
            local entry = view.encounterKey and players.Encounters()[view.encounterKey]
            if entry then dialogs.GrudgeNote(entry) end
        end)
        addButton:SetPoint("TOPRIGHT", panel, "TOPLEFT", WIDTH, 2)
        enemyList = CreatePagedList(0, FillEnemy, function(row)
            view.encounterKey = row.item.storageKey
            tab.Refresh()
        end, FillEnemyTooltip)

        Shared.CreateHeading(widgets, panel, 420, 0, WIDTH, "YOUR PVP KILLS")
        killList = CreatePagedList(420, FillKill, nil, FillKillTooltip)

        local elapsed = 0
        panel:SetScript("OnUpdate", function(_, delta)
            elapsed = elapsed + delta
            if elapsed >= AGE_SECONDS then
                elapsed = 0
                tab.Refresh()
            end
        end)
        return panel
    end

    function tab.Refresh()
        players.PruneEncounters()
        local enemies, kills = ShowEnemies(), ShowKills()
        local lifetime, paused = servers.Stats(), environment.PauseReason()
        panel.statusText:SetText((paused and ("|cffff8844Tracking paused (" .. paused .. ")|r  ") or "") .. string.format(
            "Ruleset: %s  |  Lifetime record: %s  |  Listed: %s, %s",
            servers.ActiveKey(), ns.Util.Record(lifetime.totalKills, lifetime.totalDeaths),
            ns.Util.CountOf(enemies, "enemy", "enemies"), ns.Util.CountOf(kills, "kill")))
    end

    return tab
end
