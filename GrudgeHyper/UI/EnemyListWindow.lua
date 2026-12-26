-- GrudgeHyper UI/EnemyListWindow.lua
-- The two cards with a list of enemies: the nearby alert and the corpse warning. They are never open at the same time.
local _, ns = ...

local L = ns.L
local Icons, AssistText = ns.Icons, ns.AssistText
local MAX_ROWS, NEARBY_SECONDS = 3, 12
local RED, BLUE = { 0.94, 0.34, 0.24 }, { 0.42, 0.74, 0.96 }

--- deps: notices, corpse, settings, bus
function ns.CreateNearbyWindow(deps)
    local bus = deps.bus
    local enemies, count = {}, 0
    local nearbyWindow, notice = {}, nil

    local function Rows(list)
        local rows = {}
        for i, item in ipairs(list) do
            local r, g, b = unpack(item.mark.rgb)
            rows[i] = {
                icon = Icons.TargetEmblem(item.mark.id),
                text = AssistText.Enemy({ name = item.name, class = item.class or "UNKNOWN", level = item.level or 0 }, 0),
                detail = string.format("|cff%02x%02x%02x%s|r  %s", r * 255, g * 255, b * 255, item.mark.heading, item.mark.line),
            }
        end
        return rows
    end

    local function Examples()
        local kinds = {}
        for _, kind in ipairs(ns.TargetMarks.KINDS) do kinds[kind.id] = ns.TargetMarks.Describe(kind.sample) end
        return {
            { name = "Vexa Gravewhisper", canonical = "example1", mark = kinds.NEMESIS, class = "WARLOCK", level = 60 },
            { name = "Skarn Bloodeye", canonical = "example2", mark = kinds.GUILD, class = "HUNTER", level = 60 },
            { name = "Uzgar Splitskull", canonical = "example3", mark = kinds.GRUDGE, class = "SHAMAN", level = 57 },
        }
    end

    local function Hide()
        enemies = {}
        notice.Hide()
    end

    notice = deps.notices.Create({
        group = "warning", label = L("Enemy Nearby"), frameName = "NearbyFrame", sound = "nearby",
        Sample = function() return { rgb = RED, title = L("Enemy Nearby"), rows = Rows({ Examples()[1] }) } end,
    })

    --- enemy: { name, canonical, mark, class, level }
    function nearbyWindow.Show(enemy)
        for i = #enemies, 1, -1 do
            if enemies[i].canonical == enemy.canonical then table.remove(enemies, i) end
        end
        table.insert(enemies, 1, enemy)
        enemies[MAX_ROWS + 1] = nil
        count = count + 1
        notice.Show({ key = count, rgb = RED, title = #enemies == 1 and L("Enemy Nearby") or L("Enemies Nearby"), rows = Rows(enemies),
            seconds = NEARBY_SECONDS, onClose = Hide, onExpire = Hide })
    end

    --- Three examples, for the settings and /ghyper nearby.
    function nearbyWindow.Preview()
        local list = Examples()
        for i = #list, 1, -1 do nearbyWindow.Show(list[i]) end
    end

    local E = ns.Events
    bus.Subscribe(E.ENEMY_NEARBY, nearbyWindow.Show)
    bus.SubscribeMany({ E.DATA_RESET, E.RULESET_CHANGED }, Hide)
    bus.Subscribe(E.CORPSE_CHANGED, function() if #deps.corpse.Sightings() > 0 then Hide() end end, 10)
    bus.Subscribe(E.SETTING_CHANGED, function(setting) if setting == "nearbyAlert" then Hide() end end)

    return nearbyWindow
end

--- deps: notices, corpse, bus
function ns.CreateCorpseWindow(deps)
    local corpse = deps.corpse
    local corpseWindow = {}

    local function Content(sightings)
        local rows = {}
        for i, sighting in ipairs(sightings) do
            local seconds = math.max(5, math.floor(sighting.age / 5) * 5)
            rows[i] = {
                icon = Icons.MAP_PINS.death, text = "|cffffc864" .. sighting.name .. "|r",
                detail = L("Seen %d seconds ago by %s", seconds, sighting.by or L("you")),
            }
        end
        return { key = "corpse", rgb = BLUE, title = L("Enemies Near Your Corpse"), rows = rows, onClose = corpse.Dismiss }
    end

    local notice = deps.notices.Create({
        group = "warning", label = L("Corpse Warning"), frameName = "CorpseFrame", sound = "corpse",
        Sample = function() return Content({ { name = "Skarn Bloodeye", by = "Mira Dawnfield", age = 20 } }) end,
    })

    function corpseWindow.Refresh()
        local sightings = corpse.Sightings()
        if #sightings == 0 then notice.Hide() else notice.Show(Content(sightings)) end
    end

    deps.bus.Subscribe(ns.Events.CORPSE_CHANGED, corpseWindow.Refresh)
    return corpseWindow
end
