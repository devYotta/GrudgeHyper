-- GrudgeHyper UI/Tabs/DeathsTab.lua
-- "Death Recaps": recorded deaths, the suspects (player candidates) of the selected death, and their details.
local _, ns = ...

local Theme = ns.Theme

-- How a candidate relates to the death, strongest first.
local ROLES = {
    KILLER = { order = 1, label = "KILLER", color = "|cffff5544", rgb = { 1.00, 0.30, 0.24 }, tint = 0.20 },
    DAMAGE = { order = 2, label = "DAMAGED YOU", color = "|cffffa640", rgb = { 1.00, 0.62, 0.20 }, tint = 0.11 },
    NEARBY = { order = 3, label = "SEEN NEARBY", color = "|cff9c907a", rgb = { 0.55, 0.50, 0.42 }, tint = 0 },
}
local MAX_LISTED = 4 -- spells and other sources named in the details

--- deps: widgets, dialogs, view, players, queries, grudges, journal, servers, identity, units, log
function ns.CreateDeathsTab(deps)
    local widgets, dialogs, view = deps.widgets, deps.dialogs, deps.view
    local players, queries, grudges, identity = deps.players, deps.queries, deps.grudges, deps.identity
    local journal, servers, units, log = deps.journal, deps.servers, deps.units, deps.log
    local tab = { id = "deaths" }
    local panel, characterField, deathList, candidateList, detail, addButton
    local selectedCandidate

    local function SelectCharacter(fullName)
        view.deathCharacter = fullName
        view.deathId, view.candidateIndex = nil, nil
        tab.Refresh()
    end

    local function OpenBlizzardRecap()
        if type(OpenDeathRecapUI) ~= "function" then
            log.Print("This version of the game has no Death Recap window.")
        elseif not pcall(OpenDeathRecapUI) then
            log.Print("The game couldn't open its Death Recap window.")
        end
    end

    -- One fact per row, each inside the pane's width.
    local function BuildDetails()
        widgets.CreateSectionHeader(panel, 352, -248, 476, "Details")
        local inset = widgets.CreateInset(panel, 352, -276, 476, 186)
        local function Line(index, template)
            return widgets.CreateText(inset, template, "TOPLEFT", inset, "TOPLEFT", 14, 7 - index * 18, 448)
        end
        detail = {
            title = Line(1, "GameFontNormal"),
            role = Line(2, "GameFontHighlightSmall"),
            profile = Line(3, "GameFontHighlightSmall"),
            damage = Line(4, "GameFontHighlightSmall"),
            place = Line(5, "GameFontHighlightSmall"),
            others = Line(6, "GameFontDisableSmall"),
            origin = Line(7, "GameFontDisableSmall"),
        }
        addButton = widgets.CreateButton(inset, 160, "Add to Grudge List", function()
            if selectedCandidate then dialogs.GrudgeNote(selectedCandidate) end
        end)
        addButton:SetPoint("BOTTOMLEFT", inset, "BOTTOMLEFT", 14, 12)
        widgets.CreateButton(inset, 148, "Blizzard's Recap", OpenBlizzardRecap)
            :SetPoint("LEFT", addButton, "RIGHT", 12, 0)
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

    function tab.Build(parent)
        panel = widgets.CreateTabPanel(parent)
        widgets.CreateSectionHeader(panel, 0, 0, 340, "Your Deaths")
        characterField = widgets.CreateDropdown(panel, {
            width = 340, caption = "Character:",
            options = function()
                local options = { { value = "ALL", label = "All characters" } }
                for _, character in ipairs(servers.Characters()) do
                    options[#options + 1] = { value = character.fullName, label = character.fullName }
                end
                return options
            end,
            current = function() return view.deathCharacter end,
            onSelect = SelectCharacter,
        })
        characterField:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -28)
        deathList = widgets.CreateList(panel, "DeathListScroll", 0, -60, 340, 402, 24, function(row)
            view.deathId, view.candidateIndex = row.item.id, nil
            tab.Refresh()
        end)

        widgets.CreateSectionHeader(panel, 352, 0, 476, "Suspects")
        candidateList = widgets.CreateList(panel, "DeathCandidateScroll", 352, -28, 476, 208, 38, function(row)
            view.candidateIndex = row.index
            tab.Refresh()
        end)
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

    -- Keeps the current selection if it is still listed, otherwise selects the newest death.
    local function ResolveSelectedDeath(deaths)
        local selected = deaths[1]
        for _, death in ipairs(deaths) do
            if view.deathId and death.id == view.deathId then selected = death break end
        end
        view.deathId = selected and selected.id or nil
        return selected
    end

    local function CountConfirmed(candidates)
        local confirmed = 0
        for _, candidate in ipairs(candidates) do
            if candidate.recapConfirmed then confirmed = confirmed + 1 end
        end
        return confirmed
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

    local function DescribeLayer(candidate, death)
        if not death.layerId and not candidate.layerId then
            return "unknown"
        end
        if death.layerId and candidate.layerId and candidate.layerId ~= death.layerId then
            return string.format("%d (last seen on %d)", death.layerId, candidate.layerId)
        end
        return tostring(death.layerId or candidate.layerId)
    end

    local function DescribeFaction(candidate)
        if not candidate.faction then
            return ""
        end
        return "  |  " .. candidate.faction
            .. (units.Allegiance(candidate.faction) == "own" and " |cffff8844(your faction)|r" or "")
    end

    local function ShowDetails(item, death, summary, counts)
        addButton:SetEnabled(item ~= nil)
        if not item then
            for _, line in pairs(detail) do line:SetText("") end
            detail.title:SetText(death and "No suspects" or "Nobody selected")
            if death then
                detail.role:SetText("No known player was around when you died.")
                detail.others:SetText(#summary.others > 0 and ("Damage from: " .. Names(summary.others)) or "")
            else
                detail.role:SetText("You haven't died yet. Keep it up.")
            end
            return
        end
        local candidate, stats = item.candidate, item.stats
        detail.title:SetText(queries.Line(identity.DisplayKey(candidate), counts))
        detail.role:SetText(item.role.color .. item.role.label .. "|r  " .. DescribeRole(item, death, summary))
        detail.profile:SetText(DescribeProfile(candidate) .. DescribeFaction(candidate))
        detail.damage:SetText(stats and string.format("Hit you with: %s  |  %s%s", Names(stats.spells), DescribeDamage(stats, summary.total),
            stats.damage > 0 and " in " .. ns.Util.CountOf(stats.hits, "hit") or "") or "No damage from them in the death recap")
        detail.place:SetText(string.format("Zone: %s  |  Layer ID: %s",
            Theme.ZoneName(candidate.zone or death.zone), DescribeLayer(candidate, death)))
        detail.others:SetText(#summary.others > 0 and ("Also damaged by: " .. Names(summary.others)) or "")
        detail.origin:SetText(string.format("Your character: %s  |  Evidence: %s",
            tostring(death.characterFullName or "unknown"), DescribeSources(candidate)))
    end

    function tab.Refresh()
        local deaths, counts = CollectDeaths(), players.DeathCounts()
        local characterLabel = view.deathCharacter == "ALL" and "all characters" or view.deathCharacter
        characterField.SetLabel(view.deathCharacter == "ALL" and "All characters" or view.deathCharacter)

        local selectedDeath = ResolveSelectedDeath(deaths)
        deathList.Set(deaths, function(row, death)
            local candidates = death.players or {}
            row:SetSelected(death == selectedDeath)
            row.text:SetText(string.format("[%s] %s  |cffc4b28e(%s, %d named)|r",
                death.characterFullName and death.characterFullName:match("^[^%-]+") or "?",
                Theme.ClockShort(death.timestamp), ns.Util.CountOf(#candidates, "suspect"), CountConfirmed(candidates)))
        end)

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

        panel.statusText:SetText(string.format(
            "Ruleset: %s  |  Deaths: %d (%s)  |  Suspects in this death: %d",
            servers.ActiveKey(), #deaths, characterLabel, #candidates))
    end

    return tab
end
