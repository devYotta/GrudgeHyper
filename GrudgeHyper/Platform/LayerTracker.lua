-- GrudgeHyper Platform/LayerTracker.lua
-- Reads the layer (zone copy) the player is on. The client has no layer API; the ID is part of every NPC
-- GUID: Creature-0-server-map-LAYER-npc-spawn. Without a readable NPC nearby the layer stays unknown.
local _, ns = ...

local MAX_AGE_SECONDS = 120 -- how long the last seen ID stays valid while no NPC is in view
local NAMEPLATES = 40

--- deps: units, clock, bus
function ns.CreateLayerTracker(deps)
    local units, clock = deps.units, deps.clock
    local lastId, lastSeenAt
    local layers = {}

    local function LayerOf(unit)
        local guid = units.GUID(unit)
        if not guid then
            return nil
        end
        local kind, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-(%d+)%-%d+%-%x+$")
        id = (kind == "Creature" or kind == "Vehicle") and tonumber(id) or nil
        return id and id > 0 and id or nil
    end

    --- Remembers the layer when the unit is an NPC.
    function layers.Observe(unit)
        local id = LayerOf(unit)
        if id then
            lastId, lastSeenAt = id, clock.Now()
        end
        return id
    end

    --- Current layer ID, or nil when no NPC revealed it recently.
    function layers.Current()
        if layers.Observe("target") or layers.Observe("mouseover") then
            return lastId
        end
        for i = 1, NAMEPLATES do
            if layers.Observe("nameplate" .. i) then
                return lastId
            end
        end
        if lastId and clock.Now() - lastSeenAt <= MAX_AGE_SECONDS then
            return lastId
        end
        return nil
    end

    --- Layer IDs belong to one zone, so a zone change invalidates the remembered one.
    function layers.Forget()
        lastId, lastSeenAt = nil, nil
    end

    deps.bus.Subscribe(ns.Events.WORLD_ENTERED, layers.Forget)

    return layers
end
