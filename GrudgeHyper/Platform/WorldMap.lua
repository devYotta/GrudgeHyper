-- GrudgeHyper Platform/WorldMap.lua
-- The user's own position, and where positions lie on a shown map. The game tells addons nothing about
-- where enemies are. Positions are { mapId, x, y } with x and y from 0 to 1000.
local _, ns = ...

--- deps: safeApi
function ns.CreateWorldMap(deps)
    local api = deps.safeApi
    local ZONE = 3 -- Enum.UIMapType.Zone
    local worldMap = {}

    --- Map the user is on, or nil.
    function worldMap.CurrentId()
        if not api.Has(C_Map, "GetBestMapForUnit") then return nil end
        local ok, mapId = api.Call(C_Map.GetBestMapForUnit, "player")
        return ok and api.ToNumber(mapId) or nil
    end

    local function Info(mapId)
        if not api.Has(C_Map, "GetMapInfo") then return nil end
        local ok, info = api.Call(C_Map.GetMapInfo, mapId)
        return ok and api.IsReadable(info) and type(info) == "table" and info or nil
    end

    --- Map of the whole zone the user is in, or nil. The map of a cave inside the zone leads to the zone. Tells no more than
    --- the zone's name, but is the same in every language.
    function worldMap.CurrentZoneId()
        local mapId = worldMap.CurrentId()
        for _ = 1, 5 do
            local info = mapId and Info(mapId)
            if not info then return nil end
            local kind = api.ToNumber(info.mapType)
            if kind == ZONE then return mapId end
            if not kind or kind < ZONE then return nil end
            mapId = api.ToNumber(info.parentMapID)
        end
        return nil
    end

    --- Name of a map in the user's language, or nil.
    function worldMap.Name(mapId)
        local info = mapId and Info(mapId)
        local name = info and api.ToString(info.name)
        return name ~= "" and name or nil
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

    --- Whether two positions on the same map are at most this far apart. Without the size of the map, a yard counts as
    --- a fiftieth of a percent of it, which suits an average zone.
    function worldMap.IsNear(a, b, yards)
        if not a or not b or a.mapId ~= b.mapId then return false end
        local width, height
        if api.Has(C_Map, "GetMapWorldSize") then
            local ok, rawWidth, rawHeight = api.Call(C_Map.GetMapWorldSize, a.mapId)
            width, height = ok and api.ToNumber(rawWidth), ok and api.ToNumber(rawHeight)
        end
        if not width or not height or width <= 0 or height <= 0 then width, height = 5000, 3333 end
        local x, y = (a.x - b.x) / 1000 * width, (a.y - b.y) / 1000 * height
        return x * x + y * y <= yards * yards
    end

    --- Opens the game's map at a zone. The game does not allow it in combat. Returns whether it worked.
    function worldMap.Open(mapId)
        if not api.Has(C_Map, "OpenWorldMap") or api.QueryBool(InCombatLockdown) then return false end
        return (api.Call(C_Map.OpenWorldMap, mapId)) == true
    end

    --- Where a position lies on a map that is shown, as x and y from 0 to 1, or nil. Works for the map itself and, where
    --- the game tells how maps lie on each other, for maps around it such as the continent.
    function worldMap.OnMap(position, mapId)
        if position.mapId == mapId then return position.x / 1000, position.y / 1000 end
        if not api.Has(C_Map, "GetMapRectOnMap") then return nil end
        local ok, rawLeft, rawRight, rawTop, rawBottom = api.Call(C_Map.GetMapRectOnMap, position.mapId, mapId)
        if not ok then return nil end
        local left, right, top, bottom = api.ToNumber(rawLeft), api.ToNumber(rawRight), api.ToNumber(rawTop), api.ToNumber(rawBottom)
        if not left or not right or not top or not bottom or right <= left or bottom <= top then return nil end
        local x, y = left + position.x / 1000 * (right - left), top + position.y / 1000 * (bottom - top)
        if x < 0 or x > 1 or y < 0 or y > 1 then return nil end
        return x, y
    end

    return worldMap
end
