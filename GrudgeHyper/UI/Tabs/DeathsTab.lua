-- GrudgeHyper UI/Tabs/DeathsTab.lua
-- "Death Recaps": recorded deaths, the player candidates of the selected death, and their details.
local _, ns = ...

local Theme = ns.Theme

--- deps: widgets, dialogs, view, players, queries, grudges, journal, servers, identity, log
function ns.CreateDeathsTab(deps)
    local widgets, dialogs, view = deps.widgets, deps.dialogs, deps.view
    local players, queries, grudges, identity = deps.players, deps.queries, deps.grudges, deps.identity
    local journal, servers, log = deps.journal, deps.servers, deps.log
    local tab = { id = "deaths" }
    local panel, characterButton, deathList, candidateList, detail, addButton
    local selectedCandidate

    local function SelectCharacter(fullName)
        view.deathCharacter = fullName
        view.deathId, view.candidateIndex = nil, nil
        tab.Refresh()
    end

    local function OpenBlizzardRecap()
        if type(OpenDeathRecapUI) ~= "function" then
            log.Print("Death Recap UI is not available in this client build.")
        elseif not pcall(OpenDeathRecapUI) then
            log.Print("Death Recap UI could not be opened for this death.")
        end
    end

    -- One fact per row, each inside the pane's width.
    local function BuildDetails()
        widgets.CreateSectionHeader(panel, 352, -264, 476, "Selected Candidate & Recap Details")
        local inset = widgets.CreateInset(panel, 352, -292, 476, 170)
        local function Line(template, y)
            return widgets.CreateText(inset, template, "TOPLEFT", inset, "TOPLEFT", 14, y, 448)
        end
        detail = {
            title = Line("GameFontNormal", -12),
            sub = Line("GameFontHighlightSmall", -34),
            source = widgets.CreateWrappedText(inset, "GameFontDisableSmall", 14, -52, 448, 26),
            meta = Line("GameFontHighlightSmall", -82),
            character = Line("GameFontDisableSmall", -102),
        }
        addButton = widgets.CreateButton(inset, 160, "Add Selected to Grudge", function()
            if selectedCandidate then dialogs.GrudgeNote(selectedCandidate) end
        end)
        addButton:SetPoint("BOTTOMLEFT", inset, "BOTTOMLEFT", 14, 14)
        widgets.CreateButton(inset, 148, "Open Death Recap", OpenBlizzardRecap)
            :SetPoint("LEFT", addButton, "RIGHT", 12, 0)
    end

    function tab.Build(parent)
        panel = widgets.CreateTabPanel(parent)
        widgets.CreateSectionHeader(panel, 0, 0, 340, "Death Chronicles")
        characterButton = widgets.CreateButton(panel, 340, "Char: All")
        characterButton:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -28)
        local menu = widgets.CreateDropdown(characterButton)
        characterButton:SetScript("OnClick", function()
            local options = { { value = "ALL", label = "All Characters" } }
            for _, character in ipairs(servers.Characters()) do
                options[#options + 1] = { value = character.fullName, label = character.fullName }
            end
            menu.Open(options, view.deathCharacter, SelectCharacter)
        end)
        deathList = widgets.CreateList(panel, "DeathListScroll", 0, -60, 340, 402, 24, function(row)
            view.deathId, view.candidateIndex = row.item.id, nil
            tab.Refresh()
        end)

        widgets.CreateSectionHeader(panel, 352, 0, 476, "Candidate Players in Selected Death")
        candidateList = widgets.CreateList(panel, "DeathCandidateScroll", 352, -28, 476, 224, 24, function(row)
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
            return table.concat(candidate.sources, ", ")
        end
        return tostring(candidate.source or "Recap")
    end

    local function ShowDetails(candidate, death, counts)
        addButton:SetEnabled(candidate ~= nil)
        if not candidate then
            detail.title:SetText("No candidate selected")
            detail.sub:SetText("Select a death event on the left and a player candidate above.")
            detail.source:SetText("")
            detail.meta:SetText("Recap-confirmed killers increment tallies; manual-only entries are marked Possible.")
            detail.character:SetText("")
            return
        end
        local key = identity.DisplayKey(candidate)
        local tier, count = queries.Title(key, counts)
        local tally = players.Tally(key)
        detail.title:SetText(queries.Line(key, counts))
        detail.sub:SetText(string.format("Level %s %s  |  Zone: %s", tostring(candidate.level or "?"),
            candidate.class or "Unknown", candidate.zone or death.zone or "Unknown zone"))
        detail.source:SetText("Source: " .. DescribeSources(candidate))
        detail.meta:SetText(string.format("Title Tier: %s%s|r (%d recap death(s))  |  Record: %d Kill(s) / %d Death(s)",
            tier.color, tier.label, count, tally.kills, tally.deaths))
        detail.character:SetText("Character: " .. tostring(death.characterFullName or "Unknown"))
    end

    function tab.Refresh()
        local deaths, counts = CollectDeaths(), players.DeathCounts()
        local characterLabel = view.deathCharacter == "ALL" and "All" or view.deathCharacter
        characterButton:SetText("Char: " .. characterLabel .. "  v")

        local selectedDeath = ResolveSelectedDeath(deaths)
        deathList.Set(deaths, function(row, death)
            local candidates = death.players or {}
            row:SetSelected(death == selectedDeath)
            row.text:SetText(string.format("[%s] %s  |cffc4b28e(%d cand, %d recap)|r",
                death.characterFullName and death.characterFullName:match("^[^%-]+") or "?",
                Theme.ClockShort(death.timestamp), #candidates, CountConfirmed(candidates)))
        end)

        local candidates = selectedDeath and selectedDeath.players or {}
        if not candidates[view.candidateIndex or 0] then
            view.candidateIndex = candidates[1] and 1 or nil
        end
        selectedCandidate = candidates[view.candidateIndex or 0]
        candidateList.Set(candidates, function(row, candidate, index)
            local key = identity.DisplayKey(candidate)
            local tier = queries.Title(key, counts)
            row.index = index
            row:SetSelected(index == view.candidateIndex)
            row.text:SetText(string.format("%s%s%s %s[%s]|r  |cffc4b28eLv %s %s|r",
                identity.Display(key, candidate.name, candidate.realm),
                grudges.Find(key, candidate.name, candidate.realm) and " |cffff6655[GRUDGE]|r" or "",
                candidate.recapConfirmed and " |cffa3e635[Recap]|r" or " |cffc4b28e[Possible]|r",
                tier.color, tier.label, tostring(candidate.level or "?"), candidate.class or "Unknown"))
        end)
        ShowDetails(selectedCandidate, selectedDeath, counts)

        panel.statusText:SetText(string.format(
            "Server: %s | Deaths Shown: %d (Char: %s) | Candidates in Selected Death: %d",
            servers.ActiveKey(), #deaths, characterLabel, #candidates))
    end

    return tab
end
