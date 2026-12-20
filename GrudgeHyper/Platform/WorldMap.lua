-- GrudgeHyper Platform/WorldMap.lua
-- The user's own position, and the map marker the user can place with a click. The game tells addons nothing about
-- where enemies are. Positions are { mapId, x, y } with x and y from 0 to 1000.
local _, ns = ...

--- deps: safeApi
function ns.CreateWorldMap(deps)
    local api = deps.safeApi
    local worldMap = {}

    --- Map the user is on, or nil.
    function worldMap.CurrentId()
        if not api.Has(C_Map, "GetBestMapForUnit") then return nil end
        local ok, mapId = api.Call(C_Map.GetBestMapForUnit, "player")
        return ok and api.ToNumber(mapId) or nil
    end

    --- Position of the user, or nil where the game gives none, such as inside buildings.
    function worldMap.OwnPosition()
        local mapId = worldMap.CurrentId()
        if not mapId or not api.Has(C_Map, "GetPlayerMapPosition") then return nil end
        local ok, vector = api.Call(C_Map.GetPlayerMapPosition, mapId, "player")
        if not ok or not api.IsReadable(vector) or type(vector) ~= "table" then return nil end
        local okXY, rawX, rawY = api.Call(vector.GetXY, vector)
        local x, y = okXY and api.ToNumber(rawX), okXY and api.ToNumber(rawY)
        if not x or not y or x < 0 or x > 1 or y < 0 or y > 1 or x + y == 0 then return nil end
        return { mapId = mapId, x = ns.Util.Round(x * 1000), y = ns.Util.Round(y * 1000) }
    end

    --- Places the game's own map marker. Only after a click. Returns whether it worked.
    function worldMap.SetMarker(position)
        if not api.Has(C_Map, "SetUserWaypoint") or not api.Has(C_Map, "CanSetUserWaypointOnMap")
            or not api.Has(UiMapPoint, "CreateFromCoordinates")
            or api.QueryBool(C_Map.CanSetUserWaypointOnMap, position.mapId) ~= true then
            return false
        end
        local ok, point = api.Call(UiMapPoint.CreateFromCoordinates, position.mapId, position.x / 1000, position.y / 1000)
        if not ok or not (api.Call(C_Map.SetUserWaypoint, point)) then return false end
        if api.Has(C_SuperTrack, "SetSuperTrackedUserWaypoint") then
            api.Call(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
        end
        return true
    end

    return worldMap
end
