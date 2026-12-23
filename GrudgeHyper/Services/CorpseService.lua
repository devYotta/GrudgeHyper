-- GrudgeHyper Services/CorpseService.lua
-- Which enemies were seen near the user's corpse: by the user until they release their spirit, then by Kindred who were
-- warned about the killer, and by players who answer the user's rally.
local _, ns = ...

local NEAR_YARDS = 100
local FRESH_SECONDS = 120  -- older sightings no longer say much
local SOUND_SECONDS = 60   -- an enemy who was reported within this time makes no sound again
local MAX_SECONDS = 1800   -- a corpse is watched this long at most
local MAX_SHOWN = 3

--- deps: units, identity, worldMap, environment, settings, sounds, clock, bus
function ns.CreateCorpseService(deps)
    local units, identity, worldMap = deps.units, deps.identity, deps.worldMap
    local settings, clock, bus = deps.settings, deps.clock, deps.bus
    local current -- { at, position, isGhost, isDismissed, seen = { canonical name -> { name, by, at } } }
    local demo
    local corpse = {}

    local function Changed() bus.Publish(ns.Events.CORPSE_CHANGED) end

    --- What the window shows, the newest first: { name, by, age }. by is nil for the user's own sightings.
    function corpse.Sightings()
        local state, list = demo or current, {}
        if not state or not demo and (not state.isGhost or state.isDismissed or settings.Get("corpseWarning") ~= true) then return list end
        for _, sighting in pairs(state.seen) do
            local age = clock.Now() - sighting.at
            if age < FRESH_SECONDS then list[#list + 1] = { name = sighting.name, by = sighting.by, age = age } end
        end
        table.sort(list, function(a, b)
            if a.age ~= b.age then return a.age < b.age end
            return a.name < b.name
        end)
        list[MAX_SHOWN + 1] = nil
        return list
    end

    -- by: another player, or nil when the user saw the enemy
    local function Add(name, position, by)
        if not current or not worldMap.IsNear(current.position, position, NEAR_YARDS) then return end
        local key, now = identity.Canonical(name), clock.Now()
        local old = current.seen[key]
        current.seen[key] = { name = name, by = by, at = now }
        if not current.isGhost or current.isDismissed or settings.Get("corpseWarning") ~= true then return end
        if by and settings.Get("nearbySound") == true and now - (old and old.at or -SOUND_SECONDS) >= SOUND_SECONDS then
            deps.sounds.Alert("corpse")
        end
        Changed()
    end

    --- Called at the moment of death, before the user can release their spirit.
    function corpse.OnPlayerDead()
        demo = nil
        local position = not deps.environment.IsPaused() and worldMap.OwnPosition() or nil
        current = position and { at = clock.Now(), position = position, seen = {} } or nil
        Changed()
    end

    --- Every few seconds: whether the user is a ghost, or alive again.
    function corpse.Tick()
        if demo then return Changed() end
        if not current then return end
        if units.IsSelfDead() == false or clock.Now() - current.at >= MAX_SECONDS then
            current = nil
        else
            current.isGhost = units.IsSelfGhost()
        end
        Changed()
    end

    --- Closes the window until the next death.
    function corpse.Dismiss()
        if current then current.isDismissed = true end
        demo = nil
        Changed()
    end

    --- Example for a few seconds.
    function corpse.RunDemo()
        local now = clock.Now()
        local example = { seen = {
            { name = "Skarn Bloodeye", by = "Mira Dawnfield", at = now - 20 }, { name = "Vexa Gravewhisper", at = now - 45 },
        } }
        demo = example
        clock.After(15, function()
            if demo ~= example then return end
            demo = nil
            Changed()
        end)
        Changed()
    end

    local E = ns.Events
    bus.Subscribe(E.ENEMY_SEEN, function(unit)
        if not current or units.IsDead(unit) then return end
        local name, position = units.FullName(unit), worldMap.OwnPosition()
        if name and position then Add(name, position) end
    end)
    bus.Subscribe(E.KINDRED_SAW, function(sighting) Add(sighting.enemy, sighting.position, sighting.by) end)
    bus.SubscribeMany({ E.ASSIST_CHANGED, E.PACT_RALLY_CHANGED }, function(call)
        if not current or not call or not call.sighting or call.callerKey ~= identity.Canonical(units.OwnFullName()) then return end
        if call.sighting == current.lastRally then return end
        current.lastRally = call.sighting
        Add(call.enemy, call.sighting.position, call.sighting.by)
    end)
    bus.Subscribe(E.DATA_RESET, function()
        current, demo = nil, nil
        Changed()
    end)
    bus.Subscribe(E.SETTING_CHANGED, function(setting) if setting == "corpseWarning" then Changed() end end)

    return corpse
end
