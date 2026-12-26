-- GrudgeHyper Services/NearbyService.lua
-- Enemy players the game shows a nameplate for: who of them matters to the user, and the alert when one appears.
-- Nothing here is sent. Other services may listen to ENEMY_SEEN.
local _, ns = ...

local ALERT_SECONDS = 300  -- between two alerts about the same enemy
local REDRAW_SECONDS = 0.5 -- records often change several times at once

--- deps: enemyMarks, units, environment, settings, sounds, database, clock, bus, log
function ns.CreateNearbyService(deps)
    local units, settings, clock, bus, log = deps.units, deps.settings, deps.clock, deps.bus, deps.log
    local plates = {}       -- nameplate unit -> { isEnemy, isUnread, found }
    local known = {}        -- player key -> result of enemyMarks.Of, or false
    local lastAlertAt = {}  -- canonical name -> time
    local isRedrawPlanned = false
    local nearby = {}

    -- Many plates come and go in a large fight, so each player is only looked up once until the records change.
    local function Lookup(unit)
        local key = units.PlayerKey(unit)
        if not key or key == UNKNOWNOBJECT then return nil, true end
        if known[key] == nil then known[key] = deps.enemyMarks.Of(unit) or false end
        return known[key] or nil, false
    end

    local function Read(unit)
        local plate = { isEnemy = units.IsOpposingPlayer(unit) }
        if plate.isEnemy then plate.found, plate.isUnread = Lookup(unit) end
        plates[unit] = plate
        return plate
    end

    local function IsAlarming(found)
        return found.grudge ~= nil or found.hunted ~= nil or found.pactTarget ~= nil or found.mark.id == "NEMESIS"
    end

    local function Alert(unit, found)
        if not found then return end
        local now, name = clock.Now(), log.Name(found.name)
        local reason = not IsAlarming(found) and "only marked, " .. found.mark.id or settings.Get("nearbyAlert") ~= true and "the alert is off"
            or units.IsDead(unit) and "the enemy is dead" or units.IsSelfDead() and "the user is dead"
            or now - (lastAlertAt[found.canonical] or -ALERT_SECONDS) < ALERT_SECONDS and "alerted a short time ago"
        if reason then return log.Detail("nearby: no alert for %s, %s", name, reason) end
        lastAlertAt[found.canonical] = now
        local class, level = units.Metadata(unit)
        log.Trace("nearby: alert for %s (%s)", name, found.mark.id)
        if settings.Get("nearbySound") == true then deps.sounds.Alert("nearby") end
        bus.Publish(ns.Events.ENEMY_NEARBY, {
            name = units.FullName(unit) or found.name, canonical = found.canonical, mark = found.mark, class = class, level = level,
        })
    end

    local function Look(unit)
        if not deps.database.IsOpen() or deps.environment.IsPaused() then return end
        local plate = Read(unit)
        bus.Publish(ns.Events.ENEMY_PLATES_CHANGED, unit)
        if plate.isUnread then log.Detail("nearby: an enemy's name is not readable yet") end
        if not plate.isEnemy or plate.isUnread then return end
        Alert(unit, plate.found)
        bus.Publish(ns.Events.ENEMY_SEEN, unit)
    end

    --- The game shows a nameplate.
    function nearby.OnPlate(unit)
        if type(unit) == "string" then Look(unit) end
    end

    --- The game hides a nameplate.
    function nearby.OffPlate(unit)
        if type(unit) ~= "string" or not plates[unit] then return end
        plates[unit] = nil
        bus.Publish(ns.Events.ENEMY_PLATES_CHANGED, unit)
    end

    --- What the enemy of a nameplate is, from TargetMarks.Describe, or nil.
    function nearby.Mark(unit)
        local found = plates[unit] and plates[unit].found
        return found and found.mark or nil
    end

    --- Every nameplate unit on screen, also those of friends and creatures.
    function nearby.Units()
        local list = {}
        for unit in pairs(plates) do list[#list + 1] = unit end
        table.sort(list)
        return list
    end

    --- Every few seconds: enemies who are still there, and names the game had not loaded yet.
    function nearby.Tick()
        if deps.environment.IsPaused() then return end
        for _, unit in ipairs(nearby.Units()) do
            local plate = plates[unit]
            if plate and plate.isUnread then
                Look(unit)
            elseif plate and plate.isEnemy then
                bus.Publish(ns.Events.ENEMY_SEEN, unit)
            end
        end
    end

    -- An enemy who only matters since this moment is in view already, so there is no alert.
    local function Redraw()
        isRedrawPlanned = false
        for _, unit in ipairs(nearby.Units()) do
            if plates[unit].isEnemy then
                local hadMark = plates[unit].found ~= nil
                local found = Read(unit).found
                if found and not hadMark then lastAlertAt[found.canonical] = clock.Now() end
            end
        end
        bus.Publish(ns.Events.ENEMY_PLATES_CHANGED)
    end

    local E = ns.Events
    bus.SubscribeMany({
        E.GRUDGE_CHANGED, E.VENGEANCE_CHANGED, E.RULESET_CHANGED, E.DATA_RESET, E.GUILD_DATA_CHANGED, E.HUNT_STATUS_CHANGED,
        E.PACT_CHANGED,
    }, function()
        known = {}
        if isRedrawPlanned then return end
        isRedrawPlanned = clock.After(REDRAW_SECONDS, Redraw) ~= nil
    end)
    bus.Subscribe(E.LOGGING_STATE_CHANGED, function(reason)
        if not reason then return end
        plates = {}
        bus.Publish(E.ENEMY_PLATES_CHANGED)
    end)

    return nearby
end
