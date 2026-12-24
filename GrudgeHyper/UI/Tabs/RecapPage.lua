-- GrudgeHyper UI/Tabs/RecapPage.lua
-- The layout that Death Recaps and Kill Recaps share. Left: the recorded fights. Right: the selected one as a whole with its
-- actions, and below it either the people in it with the details of one of them, or its damage log.
local _, ns = ...

local Theme, Shared = ns.Theme, ns.VengeanceUI

local ROWS_PER_PAGE, ROW_HEIGHT = 5, 58 -- only these rows are ever filled in
local LEFT_WIDTH, RIGHT_X, RIGHT_WIDTH = 340, 352, 476
local ACTION_WIDTH, ACTION_SIZE = 456, { height = 38, icon = 22 }
local ADD_WIDTH, ADD_SIZE = 142, { height = 34, icon = 20 }
local TEXT_WIDTH, LINES_BESIDE_ADD = 448, 2 -- the first lines of the details make room for the button
local DETAIL_LINES = { "GameFontNormal", "GameFontHighlightSmall", "GameFontHighlightSmall", "GameFontHighlightSmall", "GameFontDisableSmall" }

--- deps: widgets, view, servers, clock
--- spec: { id (in view.recaps), scroll, listTitle, itemTitle, peopleTitle, logTitle, logEmpty, and the functions
---   Records() -> the records, newest first          IdOf(record) -> what tells it apart
---   RowTip(record) -> title of the row's tooltip     OnAdd(person)
---   FillRow(record) -> name, place, left, right
---   Describe(record or nil) -> {
---     overview = { title, facts (up to 3 lines) },
---     actions = { { text, icon, onClick, isEnabled, hint } }, 3 of them
---     people = { { role = { label, color, rgb, tint }, title, info, effect } },
---     Details(person or nil) -> up to 5 lines, whether the person can be added
---     log = { { when, text, amount, isMarked } } } }
function ns.CreateRecapPage(deps, spec)
    local widgets, servers, clock = deps.widgets, deps.servers, deps.clock
    local page = {}
    local frame, characterField, rows, pager, overview, peopleView, logView, peopleList, logList, details, addButton
    local shown, selectedPerson = {}, nil

    local function State() return deps.view.recaps[spec.id] end

    local function SelectRecord(record)
        local state = State()
        state.record, state.person = spec.IdOf(record), nil
        page.Refresh()
    end

    -- Left ---------------------------------------------------------------------------------------------

    -- Two lines on the left and the age and a number on the right.
    local function CreateRow(parent, index)
        local row = widgets.CreateSelectButton(parent, LEFT_WIDTH - 8, ROW_HEIGHT, function(self) SelectRecord(self.item) end,
            function(self, tooltip) tooltip:SetText(spec.RowTip(self.item)) end)
        row:SetPoint("TOPLEFT", parent, "TOPLEFT", 4, -4 - (index - 1) * (ROW_HEIGHT + 2))
        row.text:Hide()
        row.name = widgets.CreateText(row, "GameFontNormal", "TOPLEFT", row, "TOPLEFT", 12, -7, 240)
        row.age = widgets.CreateText(row, "GameFontHighlightSmall", "TOPRIGHT", row, "TOPRIGHT", -10, -8, 70)
        row.age:SetJustifyH("RIGHT")
        row.place = widgets.CreateText(row, "GameFontHighlightSmall", "TOPLEFT", row, "TOPLEFT", 12, -24, 308)
        row.left = widgets.CreateText(row, "GameFontDisableSmall", "BOTTOMLEFT", row, "BOTTOMLEFT", 12, 7, 205)
        row.right = widgets.CreateText(row, "GameFontDisableSmall", "BOTTOMRIGHT", row, "BOTTOMRIGHT", -10, 7, 100)
        row.right:SetJustifyH("RIGHT")
        Shared.AddRowLine(row)
        return row
    end

    local function BuildList()
        Shared.CreateHeading(widgets, frame, 0, 0, LEFT_WIDTH, spec.listTitle)
        characterField = widgets.CreateDropdown(frame, {
            width = LEFT_WIDTH, caption = "Character:",
            options = function()
                local options = { { value = "ALL", label = "All characters" } }
                for _, character in ipairs(servers.Characters()) do
                    options[#options + 1] = { value = character.fullName, label = servers.CharacterLabel(character.fullName) }
                end
                return options
            end,
            current = function() return State().character end,
            onSelect = function(fullName)
                local state = State()
                state.character, state.record, state.person = fullName, nil, nil
                page.Refresh()
            end,
        })
        characterField:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -32)
        local inset = Shared.CreatePanel(widgets, frame, 0, -64, LEFT_WIDTH, 346)
        rows = {}
        for i = 1, ROWS_PER_PAGE do rows[i] = CreateRow(inset, i) end
        -- The page follows the selected record, so turning it selects the newest one of that page.
        pager = widgets.CreatePager(inset, 190, function(number) SelectRecord(shown[(number - 1) * ROWS_PER_PAGE + 1]) end)
        pager:SetPoint("BOTTOM", inset, "BOTTOM", 0, 6)
        inset:EnableMouseWheel(true)
        inset:SetScript("OnMouseWheel", function(_, delta) pager.Turn(delta > 0 and -1 or 1) end)
    end

    -- Right --------------------------------------------------------------------------------------------

    local function BuildOverview()
        Shared.CreateHeading(widgets, frame, RIGHT_X, 0, RIGHT_WIDTH, spec.itemTitle)
        local inset = Shared.CreatePanel(widgets, frame, RIGHT_X, -32, RIGHT_WIDTH, 124)
        overview = {
            title = widgets.CreateText(inset, "GameFontNormal", "TOPLEFT", inset, "TOPLEFT", 14, -10, 290),
            time = widgets.CreateText(inset, "GameFontDisableSmall", "TOPRIGHT", inset, "TOPRIGHT", -14, -11, 150),
            facts = {}, current = {},
        }
        overview.time:SetJustifyH("RIGHT")
        for i, template in ipairs({ "GameFontHighlightSmall", "GameFontHighlightSmall", "GameFontDisableSmall" }) do
            overview.facts[i] = widgets.CreateText(inset, template, "TOPLEFT", inset, "TOPLEFT", 14, -13 - i * 16, 448)
        end
        local items = {}
        for i = 1, 3 do
            items[i] = {
                label = "", icon = ns.Icons.RECAPS.log, onClick = function() overview.current[i].onClick() end,
                tip = function() return overview.current[i].hint end,
            }
        end
        overview.actions = Shared.CreateButtonGroup(widgets, inset, ACTION_WIDTH, items, nil, ACTION_SIZE)
        overview.actions:SetPoint("BOTTOM", inset, "BOTTOM", 0, 8)
    end

    -- Adds the second line, the role badge and the role color to a pooled list row.
    local function DecoratePerson(row)
        row.tint = row:CreateTexture(nil, "BACKGROUND", nil, -1)
        row.tint:SetAllPoints()
        row.stripe = row:CreateTexture(nil, "ARTWORK")
        row.stripe:SetSize(4, 30)
        row.stripe:SetPoint("RIGHT", row, "RIGHT", -1, 0)
        row.text:ClearAllPoints()
        row.text:SetPoint("TOPLEFT", row, "TOPLEFT", 10, -4)
        row.text:SetWidth(310)
        row.info = widgets.CreateText(row, "GameFontDisableSmall", "BOTTOMLEFT", row, "BOTTOMLEFT", 10, 4, 270)
        row.badge = widgets.CreateText(row, "GameFontHighlightSmall", "TOPRIGHT", row, "TOPRIGHT", -10, -4, 110)
        row.badge:SetJustifyH("RIGHT")
        row.effect = widgets.CreateText(row, "GameFontHighlightSmall", "BOTTOMRIGHT", row, "BOTTOMRIGHT", -10, 4, 150)
        row.effect:SetJustifyH("RIGHT")
    end

    local function BuildPeople()
        peopleView = CreateFrame("Frame", nil, frame)
        peopleView:SetAllPoints()
        Shared.CreateHeading(widgets, peopleView, RIGHT_X, -162, RIGHT_WIDTH, spec.peopleTitle)
        peopleList = Shared.CreateList(widgets, peopleView, spec.scroll .. "PeopleScroll", RIGHT_X, -194, RIGHT_WIDTH, 114, 34, function(row)
            State().person = row.index
            page.Refresh()
        end)
        -- One fact per line, each inside the pane's width.
        local inset = Shared.CreatePanel(widgets, peopleView, RIGHT_X, -314, RIGHT_WIDTH, 96)
        details = {}
        for i, template in ipairs(DETAIL_LINES) do
            details[i] = widgets.CreateText(inset, template, "TOPLEFT", inset, "TOPLEFT", 14, 8 - i * 17, TEXT_WIDTH)
        end
        addButton = Shared.CreateButtonGroup(widgets, inset, ADD_WIDTH, { {
            label = "Add to Grudge", icon = ns.Icons.RECAPS.grudge,
            onClick = function() if selectedPerson then spec.OnAdd(selectedPerson) end end,
            tip = function() return "Puts this player on your Grudge List. You can write down the reason." end,
        } }, nil, ADD_SIZE)
        addButton:SetPoint("TOPRIGHT", inset, "TOPRIGHT", -8, -6)
    end

    -- One row per hit or ability: when or which way, who, with what, and how much.
    local function DecorateHit(row)
        row.when = widgets.CreateText(row, "GameFontDisableSmall", "LEFT", row, "LEFT", 10, 0, 52)
        row.text:ClearAllPoints()
        row.text:SetPoint("LEFT", row, "LEFT", 66, 0)
        row.text:SetWidth(250)
        row.amount = widgets.CreateText(row, "GameFontHighlightSmall", "RIGHT", row, "RIGHT", -10, 0, 120)
        row.amount:SetJustifyH("RIGHT")
    end

    local function BuildLog()
        logView = CreateFrame("Frame", nil, frame)
        logView:SetAllPoints()
        Shared.CreateHeading(widgets, logView, RIGHT_X, -162, RIGHT_WIDTH, spec.logTitle)
        logList = Shared.CreateList(widgets, logView, spec.scroll .. "DamageScroll", RIGHT_X, -194, RIGHT_WIDTH, 216, 22)
        logView.empty = widgets.CreateText(logView, "GameFontDisableSmall", "TOPLEFT", logView, "TOPLEFT", RIGHT_X + 14, -208, 440)
        logView.empty:SetText(spec.logEmpty)
    end

    function page.Build(parent)
        frame = CreateFrame("Frame", nil, parent)
        frame:SetAllPoints()
        BuildList()
        BuildOverview()
        BuildPeople()
        BuildLog()
    end

    function page.SetShown(isShown) frame:SetShown(isShown) end

    -- Drawing ------------------------------------------------------------------------------------------

    -- Keeps the current selection if it is still listed, otherwise selects the newest record.
    local function ResolveSelection()
        local state, selected = State(), 1
        for index, record in ipairs(shown) do
            if state.record and spec.IdOf(record) == state.record then selected = index break end
        end
        state.record = shown[selected] and spec.IdOf(shown[selected]) or nil
        return shown[selected], selected
    end

    local function ShowRecords(selectedRecord, position)
        local number, now = math.ceil(position / ROWS_PER_PAGE), clock.Now()
        for i, row in ipairs(rows) do
            local record = shown[(number - 1) * ROWS_PER_PAGE + i]
            row.item = record
            row:SetShown(record ~= nil)
            if record then
                local name, place, left, right = spec.FillRow(record)
                local at = tonumber(record.timestamp)
                row:SetSelected(record == selectedRecord)
                row.name:SetText(name)
                row.age:SetText(at and Theme.Ago(now - at) or "")
                row.place:SetText("|cffd8ccb0" .. place .. "|r")
                row.left:SetText(left)
                row.right:SetText(right)
            end
        end
        pager:SetShown(#shown > 0)
        pager.Set(number, math.max(1, math.ceil(#shown / ROWS_PER_PAGE)))
    end

    local function ShowOverview(record, model)
        overview.title:SetText(model.overview.title)
        overview.time:SetText(record and Theme.Clock(record.timestamp) or "")
        for i, text in ipairs(overview.facts) do text:SetText(model.overview.facts[i] or "") end
        overview.current = model.actions
        for i, button in ipairs(overview.actions.buttons) do
            button:SetAction(model.actions[i].text, model.actions[i].icon)
            button:SetUsable(model.actions[i].isEnabled)
        end
    end

    local function ShowPeople(model)
        local state = State()
        if not model.people[state.person or 0] then state.person = model.people[1] and 1 or nil end
        selectedPerson = model.people[state.person or 0]
        peopleList.Set(model.people, function(row, person, index)
            if not row.badge then DecoratePerson(row) end
            local role = person.role
            row.index = index
            row:SetSelected(index == state.person)
            row.tint:SetColorTexture(role.rgb[1], role.rgb[2], role.rgb[3], role.tint)
            row.stripe:SetColorTexture(role.rgb[1], role.rgb[2], role.rgb[3], 0.95)
            row.text:SetText(person.title)
            row.info:SetText(person.info)
            row.badge:SetText(role.color .. role.label .. "|r")
            row.effect:SetText(person.effect)
        end)
        local lines, canAdd = model.Details(selectedPerson)
        for i, text in ipairs(details) do
            text:SetWidth(canAdd == true and i <= LINES_BESIDE_ADD and TEXT_WIDTH - ADD_WIDTH or TEXT_WIDTH)
            text:SetText(lines[i] or "")
        end
        addButton:SetShown(canAdd == true)
    end

    local function ShowLog(model)
        logView.empty:SetShown(#model.log == 0)
        logList.Set(model.log, function(row, hit)
            if not row.amount then DecorateHit(row) end
            row:SetSelected(hit.isMarked == true)
            row.when:SetText(hit.when)
            row.text:SetText(hit.text)
            row.amount:SetText(hit.amount)
        end)
    end

    --- The action that switches between the people and the damage log. peopleLabel: the button while the log is open.
    function page.LogAction(record, peopleLabel, peopleHint, logHint)
        local isOpen = State().isLogOpen == true
        return {
            text = isOpen and peopleLabel or "Damage Log", icon = isOpen and ns.Icons.RECAPS.people or ns.Icons.RECAPS.log, hint = isOpen and peopleHint or logHint, isEnabled = record ~= nil,
            onClick = function()
                State().isLogOpen = not isOpen
                page.Refresh()
            end,
        }
    end

    --- Label of the character whose records are shown.
    function page.CharacterLabel()
        local character = State().character
        return character == "ALL" and "All characters" or servers.CharacterLabel(character)
    end

    --- Whether a record belongs to the character chosen above the list.
    function page.IsOfCharacter(record)
        local character = State().character
        return character == "ALL" or (record.characterFullName or "") == character
    end

    function page.Refresh()
        characterField.SetLabel(page.CharacterLabel())
        shown = spec.Records()
        local record, position = ResolveSelection()
        ShowRecords(record, position)
        local model, isLogOpen = spec.Describe(record), State().isLogOpen == true
        ShowOverview(record, model)
        ShowPeople(model)
        peopleView:SetShown(not isLogOpen)
        logView:SetShown(isLogOpen)
        if isLogOpen then ShowLog(model) end
        page.shown, page.model = shown, model
    end

    return page
end

-- Wording shared by both pages -------------------------------------------------------------------------

local RecapText = {}
ns.RecapText = RecapText

local MAX_LISTED = 4 -- abilities and other sources named in one line
local DAY = 86400

--- "Level 60 Rogue  <Guild>"
function RecapText.Profile(player)
    return string.format("Level %s %s%s|r%s", tostring(player.level or "?"), Theme.ClassColor(player.class),
        Theme.ClassName(player.class) or "(class unknown)", player.guild and ("  |cff40e659<" .. player.guild .. ">|r") or "")
end

--- "Fireball 1,200, Scorch 300 (+2 more)"
function RecapText.Names(list)
    local parts = {}
    for i = 1, math.min(#list, MAX_LISTED) do
        parts[i] = list[i].name .. (list[i].damage > 0 and (" " .. Theme.Number(list[i].damage)) or "")
    end
    return table.concat(parts, ", ") .. (#list > MAX_LISTED and string.format(" (+%d more)", #list - MAX_LISTED) or "")
end

--- How long before the end a player was seen.
function RecapText.Seen(player, record)
    local lastSeen, endedAt = tonumber(player.lastSeen), tonumber(record.timestamp)
    if not lastSeen or not endedAt then return "seen recently" end
    local seconds = math.max(0, ns.Util.Round(endedAt - lastSeen))
    return seconds < 60 and string.format("seen %ds before", seconds) or string.format("seen %dm before", math.floor(seconds / 60))
end

--- The faction, with a warning when it is the user's own.
function RecapText.Faction(units, faction)
    if not faction then return "" end
    return "  |  " .. faction .. (units.Allegiance(faction) == "own" and " |cffff8844(your faction)|r" or "")
end

--- The most frequent name of a list and how often it is in there; the first one when tied.
local function MostFrequent(names)
    local counts, best = {}, nil
    for _, name in ipairs(names) do counts[name] = (counts[name] or 0) + 1 end
    for _, name in ipairs(names) do
        if not best or counts[name] > counts[best] then best = name end
    end
    return best, best and counts[best] or 0
end
RecapText.MostFrequent = MostFrequent

--- "Today: 1  |  Last 7 days: 4  |  Best zone: Duskwood (3)"
function RecapText.Totals(records, clock, zoneLabel)
    local now, today, week, zones = clock.Now(), 0, 0, {}
    for _, record in ipairs(records) do
        local at = tonumber(record.timestamp) or 0
        if clock.DayKey(at) == clock.DayKey(now) then today = today + 1 end
        if now - at < 7 * DAY then week = week + 1 end
        if type(record.zone) == "string" and ns.ChronicleText.IsKnownZone(record.zone) then
            zones[#zones + 1] = (record.zone:gsub(" / .*$", "")) -- "Zone / Subzone"
        end
    end
    local zone, count = MostFrequent(zones)
    return string.format("Today: %d  |  Last 7 days: %d%s", today, week, zone and string.format("  |  %s: %s (%d)", zoneLabel, zone, count) or "")
end
