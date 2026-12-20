-- GrudgeHyper UI/Tabs/DeathsTab.lua
-- "Death Recaps". Left: the recorded deaths. Right: the selected death as a whole with its actions, and below it
-- either its suspects (player candidates) with the details of one of them, or its damage log.
local _, ns = ...

local Theme = ns.Theme

-- How a candidate relates to the death, strongest first.
local ROLES = {
    KILLER = { order = 1, label = "KILLER", color = "|cffff5544", rgb = { 1.00, 0.30, 0.24 }, tint = 0.20 },
    DAMAGE = { order = 2, label = "DAMAGED YOU", color = "|cffffa640", rgb = { 1.00, 0.62, 0.20 }, tint = 0.11 },
    NEARBY = { order = 3, label = "SEEN NEARBY", color = "|cff9c907a", rgb = { 0.55, 0.50, 0.42 }, tint = 0 },
}
-- The list of deaths shows one page at a time, so only these rows are ever filled in.
local DEATHS_PER_PAGE, DEATH_ROW_HEIGHT = 6, 58
local AGE_SECONDS = 30 -- how often "5m ago" is renewed while the tab is open
local MAX_LISTED = 4 -- spells and other sources named in the details

--- deps: widgets, dialogs, view, players, queries, grudges, journal, servers, identity, units, log, clock, deathRecap
function ns.CreateDeathsTab(deps)
    local widgets, dialogs, view = deps.widgets, deps.dialogs, deps.view
    local Shared = ns.VengeanceUI -- loaded after this file, so looked up here
    local players, queries, grudges, identity = deps.players, deps.queries, deps.grudges, deps.identity
    local journal, servers, units, log = deps.journal, deps.servers, deps.units, deps.log
    local clock, recap = deps.clock, deps.deathRecap
    local tab = { id = "deaths" }
    local panel, characterField, deathRows, deathPager, candidateList, detail, addButton
    local overview, suspectsView, logView, logList
    local shownDeaths, selectedDeath, selectedCandidate = {}, nil, nil

    local function SelectCharacter(fullName)
        view.deathCharacter = fullName
        view.deathId, view.candidateIndex = nil, nil
        tab.Refresh()
    end

    -- Players named by the recap that can still be put on the Grudge List.
    local function NewAttackers(death)
        local list = {}
        for _, candidate in ipairs(death and death.players or {}) do
            if candidate.recapConfirmed and grudges.CanAdd(candidate)
                and not grudges.Find(identity.DisplayKey(candidate), candidate.name, candidate.realm) then
                list[#list + 1] = candidate
            end
        end
        return list
    end

    -- Explains itself on mouseover, also while it is disabled. button.hint: text of the tooltip.
    local function CreateAction(parent, x, text, onClick)
        local button = widgets.CreateButton(parent, 144, text, onClick)
        button:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", x, 10)
        if type(button.SetMotionScriptsWhileDisabled) == "function" then button:SetMotionScriptsWhileDisabled(true) end
        widgets.AddTooltip(button, "ANCHOR_TOP", function(self, tooltip)
            tooltip:SetText(self:GetText())
            tooltip:AddLine(self.hint or "", 0.88, 0.84, 0.76, true)
        end)
        return button
    end

    -- Everything that is about the death itself, whoever is selected below.
    local function BuildOverview()
        Shared.CreateHeading(widgets, panel, 352, 0, 476, "THIS DEATH")
        local inset = Shared.CreatePanel(widgets, panel, 352, -32, 476, 112)
        overview = {
            zone = widgets.CreateText(inset, "GameFontNormal", "TOPLEFT", inset, "TOPLEFT", 14, -10, 290),
            time = widgets.CreateText(inset, "GameFontDisableSmall", "TOPRIGHT", inset, "TOPRIGHT", -14, -11, 150),
            blow = widgets.CreateText(inset, "GameFontHighlightSmall", "TOPLEFT", inset, "TOPLEFT", 14, -29, 448),
            damage = widgets.CreateText(inset, "GameFontHighlightSmall", "TOPLEFT", inset, "TOPLEFT", 14, -45, 448),
            others = widgets.CreateText(inset, "GameFontDisableSmall", "TOPLEFT", inset, "TOPLEFT", 14, -61, 448),
        }
        overview.time:SetJustifyH("RIGHT")
        overview.log = CreateAction(inset, 12, "Damage Log", function()
            view.damageLog = not view.damageLog
            tab.Refresh()
        end)
        overview.grudgeAll = CreateAction(inset, 166, "Grudge All Attackers", function()
            for _, candidate in ipairs(NewAttackers(selectedDeath)) do grudges.Add(candidate, "") end
            tab.Refresh()
        end)
        overview.blizzard = CreateAction(inset, 320, "Blizzard's Recap", function()
            if not recap.Open(selectedDeath) then
                log.Print("The game couldn't open its recap of this death.")
            end
        end)
    end

    -- About the selected suspect only. One fact per row, each inside the pane's width.
    local function BuildDetails()
        Shared.CreateHeading(widgets, suspectsView, 352, -322, 476, "SUSPECT DETAILS")
        local inset = Shared.CreatePanel(widgets, suspectsView, 352, -354, 476, 108)
        local function Line(index, template, width)
            return widgets.CreateText(inset, template, "TOPLEFT", inset, "TOPLEFT", 14, 8 - index * 18, width or 448)
        end
        detail = {
            title = Line(1, "GameFontNormal", 290),
            role = Line(2, "GameFontHighlightSmall"),
            profile = Line(3, "GameFontHighlightSmall"),
            damage = Line(4, "GameFontHighlightSmall"),
            origin = Line(5, "GameFontDisableSmall"),
        }
        addButton = widgets.CreateButton(inset, 146, "Add to Grudge List", function()
            if selectedCandidate then dialogs.GrudgeNote(selectedCandidate) end
        end, 22)
        addButton:SetPoint("TOPRIGHT", inset, "TOPRIGHT", -8, -6)
    end

    -- One row per hit: when, who, with what, and how much.
    local function DecorateHit(row)
        row.when = widgets.CreateText(row, "GameFontDisableSmall", "LEFT", row, "LEFT", 10, 0, 44)
        row.text:ClearAllPoints()
        row.text:SetPoint("LEFT", row, "LEFT", 58, 0)
        row.text:SetWidth(270)
        row.amount = widgets.CreateText(row, "GameFontHighlightSmall", "RIGHT", row, "RIGHT", -10, 0, 110)
        row.amount:SetJustifyH("RIGHT")
    end

    local function BuildDamageLog()
        Shared.CreateHeading(widgets, logView, 352, -152, 476, "DAMAGE LOG")
        logList = Shared.CreateList(widgets, logView, "DeathDamageScroll", 352, -184, 476, 278, 22)
        logView.empty = widgets.CreateText(logView, "GameFontDisableSmall", "TOPLEFT", logView, "TOPLEFT", 366, -198, 440)
        logView.empty:SetText("The game gave no damage details for this death.")
    end

    -- Adds the second line, the role badge and the role color to a pooled list row.
    local function DecorateRow(row)
        row.tint = row:CreateTexture(nil, "BACKGROUND", nil, -1)
        row.tint:SetAllPoints()
        row.stripe = row:CreateTexture(nil, "ARTWORK")
        row.stripe:SetSize(4, 34)
        row.stripe:SetPoint("RIGHT", row, "RIGHT", -1, 0)
        row.text:ClearAllPoints()
        row.text:SetPoint("TOPLEFT", row, "TOPLEFT", 10, -5)
        row.text:SetWidth(310)
        row.info = widgets.CreateText(row, "GameFontDisableSmall", "BOTTOMLEFT", row, "BOTTOMLEFT", 10, 5, 290)
        row.badge = widgets.CreateText(row, "GameFontHighlightSmall", "TOPRIGHT", row, "TOPRIGHT", -10, -5, 110)
        row.badge:SetJustifyH("RIGHT")
        row.effect = widgets.CreateText(row, "GameFontHighlightSmall", "BOTTOMRIGHT", row, "BOTTOMRIGHT", -10, 5, 130)
        row.effect:SetJustifyH("RIGHT")
    end

    local function SelectDeath(death)
        view.deathId, view.candidateIndex = death.id, nil
        tab.Refresh()
    end

    local function RefreshAges()
        local now = clock.Now()
        for _, row in ipairs(deathRows) do
            local diedAt = row.item and tonumber(row.item.timestamp)
            row.age:SetText(diedAt and Theme.Ago(now - diedAt) or "")
        end
    end

    -- Name and ruleset, the zone, the killing blow; on the right the age and the number of suspects.
    local function CreateDeathRow(parent, index)
        local row = widgets.CreateSelectButton(parent, 332, DEATH_ROW_HEIGHT, function(self) SelectDeath(self.item) end,
            function(self, tooltip)
                tooltip:SetText("Died on " .. Theme.Clock(self.item.timestamp))
            end)
        row:SetPoint("TOPLEFT", parent, "TOPLEFT", 4, -4 - (index - 1) * (DEATH_ROW_HEIGHT + 2))
        row.text:Hide()
        row.name = widgets.CreateText(row, "GameFontNormal", "TOPLEFT", row, "TOPLEFT", 12, -7, 240)
        row.age = widgets.CreateText(row, "GameFontHighlightSmall", "TOPRIGHT", row, "TOPRIGHT", -10, -8, 70)
        row.age:SetJustifyH("RIGHT")
        row.zone = widgets.CreateText(row, "GameFontHighlightSmall", "TOPLEFT", row, "TOPLEFT", 12, -24, 308)
        row.blow = widgets.CreateText(row, "GameFontDisableSmall", "BOTTOMLEFT", row, "BOTTOMLEFT", 12, 7, 225)
        row.suspects = widgets.CreateText(row, "GameFontDisableSmall", "BOTTOMRIGHT", row, "BOTTOMRIGHT", -10, 7, 80)
        row.suspects:SetJustifyH("RIGHT")
        local line = row:CreateTexture(nil, "BORDER")
        line:SetHeight(1)
        line:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 8, -1)
        line:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -8, -1)
        line:SetColorTexture(0.62, 0.45, 0.18, 0.35)
        return row
    end

    local function BuildDeathList()
        local inset = Shared.CreatePanel(widgets, panel, 0, -64, 340, 398)
        deathRows = {}
        for i = 1, DEATHS_PER_PAGE do deathRows[i] = CreateDeathRow(inset, i) end
        -- The page follows the selected death, so turning it selects the newest death of that page.
        deathPager = widgets.CreatePager(inset, 190, function(page)
            SelectDeath(shownDeaths[(page - 1) * DEATHS_PER_PAGE + 1])
        end)
        deathPager:SetPoint("BOTTOM", inset, "BOTTOM", 0, 6)
        inset:EnableMouseWheel(true)
        inset:SetScript("OnMouseWheel", function(_, delta) deathPager.Turn(delta > 0 and -1 or 1) end)
        local elapsed = 0
        inset:SetScript("OnUpdate", function(_, delta)
            elapsed = elapsed + delta
            if elapsed >= AGE_SECONDS then
                elapsed = 0
                RefreshAges()
            end
        end)
    end

    function tab.Build(parent)
        panel = widgets.CreateTabPanel(parent)
        Shared.CreateHeading(widgets, panel, 0, 0, 340, "YOUR DEATHS")
        characterField = widgets.CreateDropdown(panel, {
            width = 340, caption = "Character:",
            options = function()
                local options = { { value = "ALL", label = "All characters" } }
                for _, character in ipairs(servers.Characters()) do
                    options[#options + 1] = { value = character.fullName, label = servers.CharacterLabel(character.fullName) }
                end
                return options
            end,
            current = function() return view.deathCharacter end,
            onSelect = SelectCharacter,
        })
        characterField:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -32)
        BuildDeathList()

        BuildOverview()
        suspectsView, logView = CreateFrame("Frame", nil, panel), CreateFrame("Frame", nil, panel)
        suspectsView:SetAllPoints()
        logView:SetAllPoints()
        Shared.CreateHeading(widgets, suspectsView, 352, -152, 476, "SUSPECTS")
        candidateList = Shared.CreateList(widgets, suspectsView, "DeathCandidateScroll", 352, -184, 476, 130, 38, function(row)
            view.candidateIndex = row.index
            tab.Refresh()
        end)
        BuildDamageLog()
        BuildDetails()
        return panel
    end

    local function CollectDeaths() -- newest first
        local items, deaths = {}, journal.Deaths()
        for i = #deaths, 1, -1 do
            local death = deaths[i]
            if type(death) == "table"
                and (view.deathCharacter == "ALL" or (death.characterFullName or "") == view.deathCharacter) then
                items[#items + 1] = death
            end
        end
        return items
    end

    -- Keeps the current selection if it is still listed, otherwise selects the newest death. Returns it and its
    -- place in the list.
    local function ResolveSelectedDeath(deaths)
        local selected = 1
        for index, death in ipairs(deaths) do
            if view.deathId and death.id == view.deathId then selected = index break end
        end
        view.deathId = deaths[selected] and deaths[selected].id or nil
        return deaths[selected], selected
    end

    local function KillingBlow(death)
        for _, event in ipairs(type(death.recapEvents) == "table" and death.recapEvents or {}) do
            if type(event) == "table" and event.killingBlow == true and event.sourceName then
                return event
            end
        end
    end

    local function ShowDeaths(position)
        local page = math.ceil(position / DEATHS_PER_PAGE)
        for i, row in ipairs(deathRows) do
            local death = shownDeaths[(page - 1) * DEATHS_PER_PAGE + i]
            row.item = death
            row:SetShown(death ~= nil)
            if death then
                row:SetSelected(death == selectedDeath)
                row.name:SetText(string.format("%s  |cff9c907a%s|r", servers.CharacterLabel(death.characterFullName),
                    death.server or servers.ActiveKey()))
                row.zone:SetText("|cffd8ccb0" .. Theme.ZoneName(death.zone) .. "|r")
                local blow = KillingBlow(death)
                row.blow:SetText(blow and "Killing blow: " .. tostring(blow.sourceName) or "Killing blow not recorded")
                row.suspects:SetText(ns.Util.CountOf(#(death.players or {}), "suspect"))
            end
        end
        RefreshAges()
        deathPager:SetShown(#shownDeaths > 0)
        deathPager.Set(page, math.max(1, math.ceil(#shownDeaths / DEATHS_PER_PAGE)))
    end

    local function DescribeSources(candidate)
        if type(candidate.sources) == "table" and #candidate.sources > 0 then
            local labels, seen = {}, {}
            for _, source in ipairs(candidate.sources) do
                local label = Theme.Source(source)
                if not seen[label] then
                    seen[label] = true
                    labels[#labels + 1] = label
                end
            end
            return table.concat(labels, ", ")
        end
        return Theme.Source(candidate.source or "Recap")
    end

    -- Killer first, then by damage dealt, then the most recently seen.
    local function CollectCandidates(death, summary)
        local items = {}
        for _, candidate in ipairs(death and death.players or {}) do
            local stats = candidate.recapConfirmed and summary.players[identity.Canonical(
                identity.DisplayKey(candidate), candidate.name, candidate.realm)] or nil
            items[#items + 1] = {
                candidate = candidate, stats = stats, position = #items,
                role = stats and stats.killingBlow and ROLES.KILLER
                    or candidate.recapConfirmed and ROLES.DAMAGE or ROLES.NEARBY,
            }
        end
        table.sort(items, function(a, b)
            if a.role ~= b.role then return a.role.order < b.role.order end
            local damageA, damageB = a.stats and a.stats.damage or 0, b.stats and b.stats.damage or 0
            if damageA ~= damageB then return damageA > damageB end
            local seenA, seenB = a.candidate.lastSeen or 0, b.candidate.lastSeen or 0
            if seenA ~= seenB then return seenA > seenB end
            return a.position < b.position
        end)
        return items
    end

    local function DescribeDamage(stats, total)
        if stats.damage <= 0 then
            return ns.Util.CountOf(stats.hits, "hit")
        end
        return string.format("%s damage (%d%%)", Theme.Number(stats.damage), ns.Util.Round(stats.damage / total * 100))
    end

    local function DescribeSeen(candidate, death)
        local lastSeen, diedAt = tonumber(candidate.lastSeen), tonumber(death.timestamp)
        if not lastSeen or not diedAt then
            return "seen recently"
        end
        local seconds = math.max(0, ns.Util.Round(diedAt - lastSeen))
        return seconds < 60 and string.format("seen %ds before", seconds)
            or string.format("seen %dm before", math.floor(seconds / 60))
    end

    local function DescribeProfile(candidate)
        return string.format("Level %s %s%s|r%s", tostring(candidate.level or "?"), Theme.ClassColor(candidate.class),
            Theme.ClassName(candidate.class) or "(class unknown)", candidate.guild and ("  |cff40e659<" .. candidate.guild .. ">|r") or "")
    end

    local function DescribeBlow(event)
        return string.format("%s%s%s", event.spellName or "Attack",
            tonumber(event.amount) and (", " .. Theme.Number(event.amount)) or "",
            tonumber(event.overkill) and (", " .. Theme.Number(event.overkill) .. " overkill") or "")
    end

    local function DescribeRole(item, death, summary)
        local stats, blow = item.stats, summary.killingBlow
        if item.role == ROLES.KILLER then
            return "Landed the killing blow (" .. DescribeBlow(stats.killingBlow) .. ")"
        end
        local text = "Not in the death recap, " .. DescribeSeen(item.candidate, death)
        if item.role == ROLES.DAMAGE then
            text = stats and stats.lastHit and string.format("Last hit %.1fs before you died", stats.lastHit)
                or "Hit you just before you died"
        end
        return text .. (blow and ("  |  Killing blow: " .. tostring(blow.sourceName)) or "")
    end

    local function Names(list)
        local parts = {}
        for i = 1, math.min(#list, MAX_LISTED) do
            parts[i] = list[i].name .. (list[i].damage > 0 and (" " .. Theme.Number(list[i].damage)) or "")
        end
        return table.concat(parts, ", ") .. (#list > MAX_LISTED and string.format(" (+%d more)", #list - MAX_LISTED) or "")
    end

    local function ShowOverview(death, summary)
        local attackers = #summary.others
        for _ in pairs(summary.players) do attackers = attackers + 1 end
        overview.zone:SetText(death and Theme.ZoneName(death.zone) or "No deaths yet")
        overview.time:SetText(death and Theme.Clock(death.timestamp) or "")
        local blow = death and KillingBlow(death)
        overview.blow:SetText(not death and "You haven't died yet. Keep it up."
            or blow and string.format("Killing blow: |cffff5544%s|r (%s)", tostring(blow.sourceName), DescribeBlow(blow))
            or "Killing blow not recorded")
        overview.damage:SetText(death and string.format("%s damage from %s  |  Layer ID: %s", Theme.Number(summary.total),
            ns.Util.CountOf(attackers, "attacker"), tostring(death.layerId or "unknown")) or "")
        overview.others:SetText(#summary.others > 0 and ("Also damaged by: " .. Names(summary.others)) or "")

        overview.log:SetEnabled(death ~= nil)
        overview.log:SetText(view.damageLog and "Show Suspects" or "Damage Log")
        overview.log.hint = view.damageLog and "Back to the suspects of this death." or "Every hit that led to this death, the last one first."
        local attackersLeft = NewAttackers(death)
        overview.grudgeAll:SetEnabled(#attackersLeft > 0)
        overview.grudgeAll.hint = #attackersLeft > 0
            and "Puts " .. ns.Util.CountOf(#attackersLeft, "player") .. " who damaged you on your Grudge List."
            or "Every player who damaged you here is already on your Grudge List, or nobody was identified."
        local hasRecap = death ~= nil and recap.Find(death)
        overview.blizzard:SetEnabled(hasRecap)
        overview.blizzard.hint = hasRecap and "Opens the game's own recap of this death."
            or "The game no longer has a recap of this death. It only keeps the recent ones. The Damage Log always works."
    end

    local function ShowDamageLog(death)
        local events = death and type(death.recapEvents) == "table" and death.recapEvents or {}
        logView.empty:SetShown(#events == 0)
        logList.Set(events, function(row, event)
            if not row.amount then DecorateHit(row) end
            local isBlow = event.killingBlow == true
            row:SetSelected(isBlow)
            row.when:SetText(isBlow and "|cffff5544Death|r" or event.secondsBefore and string.format("-%.1fs", event.secondsBefore) or "")
            row.text:SetText(string.format("%s  |cffc4b28e%s|r", tostring(event.sourceName), event.spellName or "Attack"))
            row.amount:SetText(tonumber(event.amount) and "|cffff6655" .. Theme.Number(event.amount) .. "|r"
                .. (tonumber(event.overkill) and " |cff9c907a(" .. Theme.Number(event.overkill) .. " over)|r" or "") or "?")
        end)
    end

    local function DescribeFaction(candidate)
        if not candidate.faction then
            return ""
        end
        return "  |  " .. candidate.faction
            .. (units.Allegiance(candidate.faction) == "own" and " |cffff8844(your faction)|r" or "")
    end

    local function ShowDetails(item, death, summary, counts)
        -- Nothing to add when the suspect is on the Grudge List already.
        addButton:SetShown(item ~= nil and not grudges.Find(identity.DisplayKey(item.candidate), item.candidate.name, item.candidate.realm))
        if not item then
            for _, line in pairs(detail) do line:SetText("") end
            detail.title:SetText(death and "No suspects" or "Nobody selected")
            detail.role:SetText(death and "No known player was around when you died." or "")
            return
        end
        local candidate, stats = item.candidate, item.stats
        detail.title:SetText(queries.Line(identity.DisplayKey(candidate), counts))
        detail.role:SetText(item.role.color .. item.role.label .. "|r  " .. DescribeRole(item, death, summary))
        detail.profile:SetText(DescribeProfile(candidate) .. DescribeFaction(candidate))
        detail.damage:SetText(stats and string.format("Hit you with: %s  |  %s%s", Names(stats.spells), DescribeDamage(stats, summary.total),
            stats.damage > 0 and " in " .. ns.Util.CountOf(stats.hits, "hit") or "") or "No damage from them in the death recap")
        local sawOtherLayer = death.layerId and candidate.layerId and candidate.layerId ~= death.layerId
        detail.origin:SetText("Evidence: " .. DescribeSources(candidate)
            .. (sawOtherLayer and "  |  Last seen on layer " .. candidate.layerId or ""))
    end

    function tab.Refresh()
        local deaths, counts = CollectDeaths(), players.DeathCounts()
        local characterLabel = view.deathCharacter == "ALL" and "all characters" or servers.CharacterLabel(view.deathCharacter)
        characterField.SetLabel(view.deathCharacter == "ALL" and "All characters" or servers.CharacterLabel(view.deathCharacter))

        local position
        selectedDeath, position = ResolveSelectedDeath(deaths)
        shownDeaths = deaths
        ShowDeaths(position)

        local summary = ns.RecapSummary.Build(selectedDeath or {}, identity)
        local candidates = CollectCandidates(selectedDeath, summary)
        if not candidates[view.candidateIndex or 0] then
            view.candidateIndex = candidates[1] and 1 or nil
        end
        local selected = candidates[view.candidateIndex or 0]
        selectedCandidate = selected and selected.candidate
        candidateList.Set(candidates, function(row, item, index)
            if not row.badge then DecorateRow(row) end
            local candidate, role = item.candidate, item.role
            local key = identity.DisplayKey(candidate)
            local tier = queries.Title(key, counts)
            row.index = index
            row:SetSelected(index == view.candidateIndex)
            row.tint:SetColorTexture(role.rgb[1], role.rgb[2], role.rgb[3], role.tint)
            row.stripe:SetColorTexture(role.rgb[1], role.rgb[2], role.rgb[3], 0.95)
            row.text:SetText(string.format("%s%s %s[%s]|r", identity.Display(key, candidate.name, candidate.realm),
                grudges.Find(key, candidate.name, candidate.realm) and " |cffff6655[GRUDGE]|r" or "", tier.color, tier.label))
            row.info:SetText(DescribeProfile(candidate))
            row.badge:SetText(role.color .. role.label .. "|r")
            row.effect:SetText(item.stats and DescribeDamage(item.stats, summary.total)
                or DescribeSeen(candidate, selectedDeath))
        end)
        ShowDetails(selected, selectedDeath, summary, counts)
        ShowOverview(selectedDeath, summary)
        suspectsView:SetShown(not view.damageLog)
        logView:SetShown(view.damageLog)
        if view.damageLog then ShowDamageLog(selectedDeath) end

        panel.statusText:SetText(string.format(
            "Ruleset: %s  |  Deaths: %d (%s)  |  Suspects in this death: %d",
            servers.ActiveKey(), #deaths, characterLabel, #candidates))
    end

    return tab
end
