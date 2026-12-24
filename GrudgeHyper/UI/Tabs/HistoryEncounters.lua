-- GrudgeHyper UI/Tabs/HistoryEncounters.lua
-- The Encounters page of the PvP History. Left: the enemies seen recently, one page at a time. Right: the players of the
-- Grudge List the user saw last, however long ago.
local _, ns = ...

local Theme, Shared = ns.Theme, ns.VengeanceUI

local ROWS_PER_PAGE, ROW_HEIGHT, LEFT_WIDTH = 5, 66, 512
local BUTTON_WIDTH, BUTTON_SIZE = 156, { height = 46, icon = 26 }
local TEXT_WIDTHS = { name = 370, profile = 305, place = 290 }
local TEXT_WIDTH_WITH_BUTTON = 276
local LAST_SEEN_ROWS, LAST_SEEN_HEIGHT, RIGHT_X, RIGHT_WIDTH = 5, 72, 524, 304

--- deps: widgets, dialogs, view, players, queries, grudges, rivals, wanted, pactTargets, servers, identity, units, environment, settings, clock
function ns.CreateHistoryEncounters(deps)
    local widgets, view = deps.widgets, deps.view
    local players, queries, grudges, identity, clock = deps.players, deps.queries, deps.grudges, deps.identity, deps.clock
    local page = {}
    local frame, rows, pager, empty, seenRows, seenEmpty
    local items, number, summary = {}, 1, { "", "" }

    -- Enemies ------------------------------------------------------------------------------------------

    local function EnemyLevel(entry) return entry.isSkull and "??" or entry.level end

    -- How many levels an enemy is above or below the user, or "".
    local function LevelGap(entry)
        local level, own = tonumber(entry.level), deps.units.OwnLevel()
        if entry.isSkull or not level or not own or level == own then return "" end
        return string.format(" %s(%+d)|r", level > own and "|cffff6655" or "|cff9c907a", level - own)
    end

    local function Profile(entry, gap)
        return string.format("Level %s%s %s%s|r%s", tostring(EnemyLevel(entry) or "?"), gap, Theme.ClassColor(entry.class),
            Theme.ClassName(entry.class) or "(class unknown)", entry.guild and ("  |cff40e659<" .. entry.guild .. ">|r") or "")
    end

    local function ShortRecord(tally) return string.format("|cffe8b85a%dK / %dD|r", tally.kills, tally.deaths) end

    -- "They killed you 2h ago", or nil when there was no fight.
    local function LastFight(tally)
        local killAt, deathAt = tonumber(tally.lastKillAt) or 0, tonumber(tally.lastDeathAt) or 0
        if killAt == 0 and deathAt == 0 then return nil end
        return (deathAt > killAt and "killed you " or "you killed them ") .. Theme.Ago(clock.Now() - math.max(killAt, deathAt))
    end

    -- The most recently seen first. While the mouse is over an enemy they all keep their place, so that a click never hits
    -- somebody else.
    local function CollectEnemies()
        local list, places = {}, {}
        for _, row in ipairs(rows) do
            if row.IsOver() then
                for i, item in ipairs(items) do places[item.storageKey] = i end
            end
        end
        for storageKey, entry in pairs(players.Encounters()) do
            if type(entry) == "table" and entry.isPlayer ~= false then
                local key = identity.DisplayKey(entry)
                local rival = deps.rivals.Find(key, entry.name, entry.realm)
                list[#list + 1] = {
                    storageKey = storageKey, entry = entry, key = key, debts = rival and rival.activeCount or 0, bounty = rival and rival.activeValue or 0,
                    grudge = grudges.Find(key, entry.name, entry.realm), hunted = deps.wanted.FindOpen(key, entry.name, entry.realm),
                    pactTarget = deps.pactTargets.FindOpen(key, entry.name, entry.realm),
                }
            end
        end
        table.sort(list, function(a, b)
            local placeA, placeB = places[a.storageKey] or math.huge, places[b.storageKey] or math.huge
            if placeA ~= placeB then return placeA < placeB end
            local seenA, seenB = a.entry.lastSeen or 0, b.entry.lastSeen or 0
            if seenA ~= seenB then return seenA > seenB end
            return a.storageKey < b.storageKey
        end)
        return list
    end

    local function FillEnemyTooltip(row, tooltip)
        local item = row.item
        local entry, key = item.entry, item.key
        local tier, count = queries.Title(key)
        local tally = players.Tally(key)
        tooltip:SetText(identity.Display(key, entry.name, entry.realm))
        tooltip:AddLine(Theme.LevelAndClass(EnemyLevel(entry), entry.class), 1, 1, 1)
        if entry.guild then tooltip:AddLine("Guild: <" .. entry.guild .. ">", 0.25, 0.9, 0.35) end
        if item.hunted then tooltip:AddLine("On your guild's Hunt", 0.36, 0.90, 0.52) end
        if item.pactTarget then tooltip:AddLine("Target of your pact", 0.72, 0.50, 1.00) end
        tooltip:AddLine(string.format("%s%s|r, named in %s", tier.color, tier.label, ns.Util.CountOf(count, "death recap")), 0.9, 0.9, 0.9)
        tooltip:AddLine("Your record: " .. ns.Util.Record(tally.kills, tally.deaths), 0.92, 0.76, 0.36)
        if tally.lastKillAt then tooltip:AddLine("You last killed them: " .. Theme.Clock(tally.lastKillAt), 0.64, 0.90, 0.21) end
        if tally.lastDeathAt then tooltip:AddLine("They last killed you: " .. Theme.Clock(tally.lastDeathAt), 1, 0.45, 0.35) end
        if item.debts > 0 then
            tooltip:AddLine(string.format("Bounty: %d VP (%s)", item.bounty, ns.Util.CountOf(item.debts, "open Blood Debt")), 1, 0.45, 0.35)
        end
        if item.grudge and item.grudge.note and item.grudge.note ~= "" then
            tooltip:AddLine("Reason: " .. item.grudge.note, 1, 0.85, 0.35, true)
        end
        tooltip:AddLine("How you noticed them: " .. Theme.Source(entry.lastSource), 0.55, 0.85, 1.0)
        tooltip:AddLine("Zone: " .. Theme.ZoneName(entry.zone), 0.8, 0.8, 0.8)
        if entry.layerId then tooltip:AddLine("Layer ID: " .. entry.layerId, 0.8, 0.8, 0.8) end
        if entry.firstSeen then tooltip:AddLine("First seen: " .. Theme.Clock(entry.firstSeen), 0.7, 0.7, 0.7) end
        tooltip:AddLine("Last seen: " .. Theme.Clock(entry.lastSeen), 0.7, 0.7, 0.7)
    end

    -- The button only shows while the mouse is over an enemy who can be added. It takes the place of the texts on the right.
    local function AddGrudgeButton(row)
        local group = Shared.CreateButtonGroup(widgets, row, BUTTON_WIDTH, { {
            label = "Add to Grudge", icon = ns.Icons.RECAPS.grudge, onClick = function() deps.dialogs.GrudgeNote(row.item.entry) end,
            tip = function() return "Puts this player on your Grudge List. You can write down the reason." end,
        } }, nil, BUTTON_SIZE)
        local button = group.buttons[1]
        group:SetPoint("RIGHT", row, "RIGHT", -8, 0)
        group:Hide()
        function row.IsOver() return row.item ~= nil and row:IsVisible() and (row:IsMouseOver() or button:IsMouseOver()) end
        function row.UpdateButton()
            local isShown = row.IsOver() and row.item.canAdd == true
            group:SetShown(isShown)
            for _, text in ipairs({ row.age, row.record, row.remark }) do text:SetShown(not isShown) end
            for name, width in pairs(TEXT_WIDTHS) do row[name]:SetWidth(isShown and TEXT_WIDTH_WITH_BUTTON or width) end
        end
        button:HookScript("OnLeave", row.UpdateButton)
        row:HookScript("OnEnter", row.UpdateButton)
        row:HookScript("OnLeave", row.UpdateButton)
    end

    local function CreateIcon(row, size)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(size, size)
        row.icon:SetPoint("LEFT", row, "LEFT", 10, 0)
    end

    -- Name, tags and age; level, class, guild and the record; the place, the last fight and one remark.
    local function CreateEnemyRow(parent, index)
        local row = widgets.CreateSelectButton(parent, LEFT_WIDTH - 8, ROW_HEIGHT, nil, FillEnemyTooltip)
        row:SetPoint("TOPLEFT", parent, "TOPLEFT", 4, -4 - (index - 1) * (ROW_HEIGHT + 2))
        row.text:Hide()
        CreateIcon(row, 36)
        local function Right(point, y, width)
            local text = widgets.CreateText(row, "GameFontHighlightSmall", point, row, point, -10, y, width)
            text:SetJustifyH("RIGHT")
            return text
        end
        row.name, row.age = widgets.CreateText(row, "GameFontNormal", "TOPLEFT", row, "TOPLEFT", 58, -8, TEXT_WIDTHS.name), Right("TOPRIGHT", -9, 62)
        row.profile, row.record = widgets.CreateText(row, "GameFontHighlightSmall", "LEFT", row, "LEFT", 58, 0, TEXT_WIDTHS.profile), Right("RIGHT", 0, 110)
        row.place, row.remark = widgets.CreateText(row, "GameFontDisableSmall", "BOTTOMLEFT", row, "BOTTOMLEFT", 58, 8, TEXT_WIDTHS.place), Right("BOTTOMRIGHT", 8, 140)
        Shared.AddRowLine(row)
        AddGrudgeButton(row)
        return row
    end

    local function FillEnemy(row, item)
        local entry, key = item.entry, item.key
        local tier, tally = queries.Title(key), players.Tally(key)
        item.canAdd = not item.grudge and (grudges.CanAdd(entry))
        ns.Icons.ApplyClass(row.icon, entry.class)
        row.name:SetText(string.format("%s%s%s%s  %s[%s]|r", identity.Display(key, entry.name, entry.realm),
            item.grudge and " |cffff6655[GRUDGE]|r" or "", item.hunted and " |cff5ce685[THE HUNT]|r" or "",
            item.pactTarget and " |cffb880ff[PACT]|r" or "", tier.color, tier.label))
        row.age:SetText(Theme.Ago(clock.Now() - (entry.lastSeen or clock.Now())))
        row.profile:SetText(Profile(entry, LevelGap(entry)))
        row.record:SetText(ShortRecord(tally))
        local fight = LastFight(tally)
        row.place:SetText(Theme.ZoneName(entry.zone) .. (fight and "  |  " .. fight or ""))
        row.remark:SetText(item.debts > 0 and string.format("|cffff6655%s, %d VP|r", ns.Util.CountOf(item.debts, "Blood Debt"), item.bounty)
            or "|cff9c907a" .. Theme.Source(entry.lastSource) .. "|r")
    end

    local function ShowEnemies()
        local pages = math.max(1, math.ceil(#items / ROWS_PER_PAGE))
        number = math.min(number, pages)
        for i, row in ipairs(rows) do
            row.item = items[(number - 1) * ROWS_PER_PAGE + i]
            row:SetShown(row.item ~= nil)
            if row.item then FillEnemy(row, row.item) end
            row.UpdateButton()
        end
        empty:SetShown(#items == 0)
        pager:SetShown(#items > 0)
        pager.Set(number, pages)
    end

    local function BuildEnemies()
        Shared.CreateHeading(widgets, frame, 0, 0, LEFT_WIDTH, "ENEMIES ENCOUNTERED")
        local inset = Shared.CreatePanel(widgets, frame, 0, -32, LEFT_WIDTH, 378)
        empty = widgets.CreateWrappedText(inset, "GameFontDisableSmall", 14, -14, LEFT_WIDTH - 28)
        rows = {}
        for i = 1, ROWS_PER_PAGE do rows[i] = CreateEnemyRow(inset, i) end
        pager = widgets.CreatePager(inset, 190, function(target)
            number = target
            ShowEnemies()
        end)
        pager:SetPoint("BOTTOM", inset, "BOTTOM", 0, 5)
        inset:EnableMouseWheel(true)
        inset:SetScript("OnMouseWheel", function(_, delta) pager.Turn(delta > 0 and -1 or 1) end)
    end

    -- Last seen grudges --------------------------------------------------------------------------------

    local function FillSeenTooltip(row, tooltip)
        local entry, key = row.item.entry, identity.DisplayKey(row.item.entry)
        local tally = players.Tally(key)
        tooltip:SetText(identity.Display(key, entry.name, entry.realm))
        tooltip:AddLine("Last seen: " .. Theme.Clock(row.item.at), 0.9, 0.9, 0.9)
        tooltip:AddLine("Zone: " .. Theme.ZoneName(row.item.zone), 0.8, 0.8, 0.8)
        tooltip:AddLine("Your record: " .. ns.Util.Record(tally.kills, tally.deaths), 0.92, 0.76, 0.36)
        if entry.note and entry.note ~= "" then tooltip:AddLine("Reason: " .. entry.note, 1, 0.85, 0.35, true) end
        tooltip:AddLine("Click to open their dossier.", 0.6, 0.6, 0.6)
    end

    local function CreateSeenRow(parent, index)
        local row = widgets.CreateSelectButton(parent, RIGHT_WIDTH - 8, LAST_SEEN_HEIGHT, function(self)
            view.grudgeKey = self.item.key
            view.ShowTab("grudge")
        end, FillSeenTooltip)
        row:SetPoint("TOPLEFT", parent, "TOPLEFT", 4, -4 - (index - 1) * (LAST_SEEN_HEIGHT + 2))
        row.text:Hide()
        CreateIcon(row, 32)
        row.name = widgets.CreateText(row, "GameFontNormal", "TOPLEFT", row, "TOPLEFT", 52, -8, 168)
        row.age = widgets.CreateText(row, "GameFontHighlightSmall", "TOPRIGHT", row, "TOPRIGHT", -10, -9, 62)
        row.age:SetJustifyH("RIGHT")
        row.profile = widgets.CreateText(row, "GameFontHighlightSmall", "TOPLEFT", row, "TOPLEFT", 52, -25, 234)
        row.place = widgets.CreateText(row, "GameFontDisableSmall", "TOPLEFT", row, "TOPLEFT", 52, -40, 234)
        row.note = widgets.CreateText(row, "GameFontDisableSmall", "TOPLEFT", row, "TOPLEFT", 52, -54, 234)
        Shared.AddRowLine(row)
        return row
    end

    local function ShowLastSeen()
        local seen = grudges.LastSeen(LAST_SEEN_ROWS)
        for i, row in ipairs(seenRows) do
            local item = seen[i]
            row.item = item
            row:SetShown(item ~= nil)
            if item then
                local entry, key = item.entry, identity.DisplayKey(item.entry)
                ns.Icons.ApplyClass(row.icon, entry.class)
                row.name:SetText(identity.Display(key, entry.name, entry.realm))
                row.age:SetText(Theme.Ago(clock.Now() - item.at))
                row.profile:SetText(Profile(entry, ""))
                row.place:SetText(Theme.ZoneName(item.zone) .. "  " .. ShortRecord(players.Tally(key)))
                row.note:SetText(entry.note and entry.note ~= "" and "|cffd8ccb0\"" .. entry.note .. "\"|r" or "")
            end
        end
        seenEmpty:SetShown(#seen == 0)
    end

    local function BuildLastSeen()
        Shared.CreateHeading(widgets, frame, RIGHT_X, 0, RIGHT_WIDTH, "LAST SEEN GRUDGES")
        local inset = Shared.CreatePanel(widgets, frame, RIGHT_X, -32, RIGHT_WIDTH, 378)
        seenEmpty = widgets.CreateWrappedText(inset, "GameFontDisableSmall", 14, -14, RIGHT_WIDTH - 28)
        seenEmpty:SetText("Your Grudge List is empty. The players on it you saw last will show up here, however long ago it was.")
        seenRows = {}
        for i = 1, LAST_SEEN_ROWS do seenRows[i] = CreateSeenRow(inset, i) end
    end

    -- Page ---------------------------------------------------------------------------------------------

    function page.Build(parent)
        frame = CreateFrame("Frame", nil, parent)
        frame:SetAllPoints()
        BuildEnemies()
        BuildLastSeen()
    end

    function page.SetShown(isShown) frame:SetShown(isShown) end

    function page.Refresh()
        players.PruneEncounters()
        items = CollectEnemies()
        local listed, owing = 0, 0
        for _, item in ipairs(items) do
            if item.grudge then listed = listed + 1 end
            if item.debts > 0 then owing = owing + 1 end
        end
        local memory = string.format("%g min", deps.settings.Number("historyRetentionSeconds") / 60)
        summary = { string.format("%s seen in the last %s", ns.Util.CountOf(#items, "enemy", "enemies"), memory),
            string.format("On your Grudge List: %d  |  Owing you a Blood Debt: %d", listed, owing) }
        empty:SetText("Nobody around right now. Enemy players show up here when you see their nameplate, target them or move your mouse over them. They stay for "
            .. memory .. ". You can change that time in Settings.")
        ShowEnemies()
        ShowLastSeen()
    end

    --- Two lines about the enemies in the list.
    function page.Summary() return summary[1], summary[2] end

    function page.StatusLine()
        local lifetime, paused = deps.servers.Stats(), deps.environment.PauseReason()
        return (paused and ("|cffff8844Tracking paused (" .. paused .. ")|r  ") or "") .. string.format("Ruleset: %s  |  Lifetime record: %s",
            deps.servers.ActiveKey(), ns.Util.Record(lifetime.totalKills, lifetime.totalDeaths))
    end

    return page
end
