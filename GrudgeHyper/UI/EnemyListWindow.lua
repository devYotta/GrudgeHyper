-- GrudgeHyper UI/EnemyListWindow.lua
-- Small window with up to three enemies, and its two uses: the nearby alert and the corpse warning. They are never open
-- at the same time.
local _, ns = ...

local Icons, AssistText = ns.Icons, ns.AssistText
local WIDTH, HEADER, ROW, MAX_ROWS = 310, 36, 42, 3
local NEARBY_SECONDS = 12

-- name: of the frame. onClose(): the user closed it. Show(title, rows) with rows { icon, text, detail }.
local function CreateListWindow(widgets, name, border, onClose)
    local frame, title, rows
    local window = {}

    local function Build()
        frame = CreateFrame("Frame", ns.FRAME_PREFIX .. name, UIParent, "BackdropTemplate")
        frame:SetPoint("TOP", UIParent, "TOP", 360, -140) -- beside the rally window
        frame:SetFrameStrata("HIGH")
        frame:SetClampedToScreen(true)
        widgets.ApplyBackdrop(frame, { edge = 14, inset = 4, bg = { 0.09, 0.065, 0.045, 0.96 }, border = border })
        widgets.MakeDraggable(frame)
        title = widgets.CreateText(frame, "GameFontNormal", "TOPLEFT", frame, "TOPLEFT", 14, -13, WIDTH - 50)
        local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, -2)
        close:SetScript("OnClick", onClose)
        rows = {}
        for i = 1, MAX_ROWS do
            local row, y = {}, -HEADER - (i - 1) * ROW
            row.icon = frame:CreateTexture(nil, "ARTWORK")
            row.icon:SetSize(32, 32)
            row.icon:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, y)
            row.text = widgets.CreateText(frame, "GameFontHighlight", "TOPLEFT", frame, "TOPLEFT", 54, y - 1, WIDTH - 68)
            row.detail = widgets.CreateText(frame, "GameFontHighlightSmall", "TOPLEFT", frame, "TOPLEFT", 54, y - 18, WIDTH - 68)
            rows[i] = row
        end
    end

    function window.Show(heading, list)
        if not frame then Build() end
        title:SetText(heading)
        local count = math.min(#list, MAX_ROWS)
        frame:SetSize(WIDTH, HEADER + count * ROW + 6)
        for i, row in ipairs(rows) do
            local item = i <= count and list[i] or nil
            row.icon:SetShown(item ~= nil)
            if item then Icons.Apply(row.icon, item.icon) end
            row.text:SetText(item and item.text or "")
            row.detail:SetText(item and item.detail or "")
        end
        frame:Show()
    end

    function window.Hide() if frame then frame:Hide() end end

    return window
end

--- deps: widgets, settings, clock, bus
function ns.CreateNearbyWindow(deps)
    local clock, bus = deps.clock, deps.bus
    local enemies, token = {}, 0
    local nearbyWindow, window = {}, nil

    local function Hide()
        enemies, token = {}, token + 1
        window.Hide()
    end
    window = CreateListWindow(deps.widgets, "NearbyFrame", { 0.86, 0.26, 0.18, 0.95 }, Hide)

    --- enemy: { name, canonical, mark, class, level }
    function nearbyWindow.Show(enemy)
        for i = #enemies, 1, -1 do
            if enemies[i].canonical == enemy.canonical then table.remove(enemies, i) end
        end
        table.insert(enemies, 1, enemy)
        enemies[MAX_ROWS + 1] = nil
        local rows = {}
        for i, item in ipairs(enemies) do
            local r, g, b = unpack(item.mark.rgb)
            rows[i] = {
                icon = Icons.TargetEmblem(item.mark.id),
                text = AssistText.Enemy({ name = item.name, class = item.class or "UNKNOWN", level = item.level or 0 }, 0),
                detail = string.format("|cff%02x%02x%02x%s|r  %s", r * 255, g * 255, b * 255, item.mark.heading, item.mark.line),
            }
        end
        window.Show(#rows == 1 and "|cffff7a66Enemy Nearby|r" or "|cffff7a66Enemies Nearby|r", rows)
        token = token + 1
        local own = token
        clock.After(NEARBY_SECONDS, function() if token == own then Hide() end end)
    end

    --- Three examples.
    function nearbyWindow.RunDemo()
        local kinds = {}
        for _, kind in ipairs(ns.TargetMarks.KINDS) do kinds[kind.id] = ns.TargetMarks.Describe(kind.sample) end
        nearbyWindow.Show({ name = "Uzgar Splitskull", canonical = "demo3", mark = kinds.GRUDGE, class = "SHAMAN", level = 57 })
        nearbyWindow.Show({ name = "Skarn Bloodeye", canonical = "demo2", mark = kinds.GUILD, class = "HUNTER", level = 60 })
        nearbyWindow.Show({ name = "Vexa Gravewhisper", canonical = "demo1", mark = kinds.NEMESIS, class = "WARLOCK", level = 60 })
    end

    local E = ns.Events
    bus.Subscribe(E.ENEMY_NEARBY, nearbyWindow.Show)
    bus.SubscribeMany({ E.DATA_RESET, E.RULESET_CHANGED }, Hide)
    bus.Subscribe(E.CORPSE_CHANGED, function() if #deps.corpse.Sightings() > 0 then Hide() end end, 10)
    bus.Subscribe(E.SETTING_CHANGED, function(setting) if setting == "nearbyAlert" then Hide() end end)

    return nearbyWindow
end

--- deps: widgets, corpse, bus
function ns.CreateCorpseWindow(deps)
    local corpse = deps.corpse
    local window = CreateListWindow(deps.widgets, "CorpseFrame", { 0.45, 0.70, 0.86, 0.95 }, corpse.Dismiss)
    local corpseWindow = {}

    function corpseWindow.Refresh()
        local rows = {}
        for i, sighting in ipairs(corpse.Sightings()) do
            local seconds = math.max(5, math.floor(sighting.age / 5) * 5)
            rows[i] = {
                icon = ns.Assets.MAP_PIN_DEATH, text = "|cffffc864" .. sighting.name .. "|r",
                detail = string.format("Seen %d seconds ago by %s", seconds, sighting.by or "you"),
            }
        end
        if #rows == 0 then return window.Hide() end
        window.Show("|cff9cd4ffEnemies Near Your Corpse|r", rows)
    end

    deps.bus.Subscribe(ns.Events.CORPSE_CHANGED, corpseWindow.Refresh)
    return corpseWindow
end
