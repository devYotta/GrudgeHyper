-- GrudgeHyper UI/AssistMapPins.lua
-- Shows on the world map where a caller died and where their enemy was last seen. The pins lie on a frame of their
-- own above the map. Nothing of the game's map is changed or hooked.
local _, ns = ...

local Icons, AssistText = ns.Icons, ns.AssistText
local REDRAW_SECONDS, PIN_SIZE = 0.3, 24

--- deps: widgets, assist, safeApi, calendar, bus, log
function ns.CreateAssistMapPins(deps)
    local widgets, assist, api, calendar = deps.widgets, deps.assist, deps.safeApi, deps.calendar
    local overlay, canvas
    local pins = {}
    local mapPins = {}

    local function CreatePin(index)
        local pin = CreateFrame("Frame", nil, overlay)
        pin:SetSize(PIN_SIZE, PIN_SIZE)
        pin:EnableMouse(true)
        pin.icon = pin:CreateTexture(nil, "ARTWORK")
        pin.icon:SetAllPoints()
        widgets.AddTooltip(pin, "ANCHOR_RIGHT", function(self, tooltip)
            local call, now = self.call, calendar.Now()
            tooltip:SetText(self.kind == "death" and call.caller .. " died here" or call.enemy, 1.00, 0.78, 0.39)
            tooltip:AddLine(self.kind == "death" and AssistText.Death(call, now) or AssistText.Sighting(call, now), 0.9, 0.9, 0.9, true)
        end)
        pins[index] = pin
        return pin
    end

    -- Every place to show on a map: the user's own call and the one they are helping with.
    local function Places(mapId)
        local places = {}
        for _, call in ipairs(assist.Calls()) do
            if assist.Role(call) ~= "open" then
                if call.position and call.position.mapId == mapId then
                    places[#places + 1] = { kind = "death", call = call, position = call.position }
                end
                if call.sighting and call.sighting.position.mapId == mapId then
                    places[#places + 1] = { kind = "enemy", call = call, position = call.sighting.position }
                end
            end
        end
        return places
    end

    -- The map is zoomed by scaling its canvas, so the pins are scaled back to keep their size.
    local function Draw()
        local okMap, rawMapId = api.Call(WorldMapFrame.GetMapID, WorldMapFrame)
        local mapId = okMap and api.ToNumber(rawMapId)
        local places = mapId and Places(mapId) or {}
        local width, height = canvas:GetWidth(), canvas:GetHeight()
        local scale = UIParent:GetEffectiveScale() / canvas:GetEffectiveScale()
        for i = 1, math.max(#pins, #places) do
            local pin, place = pins[i] or CreatePin(i), places[i]
            if place then
                pin.kind, pin.call = place.kind, place.call
                Icons.Apply(pin.icon, Icons.MAP_PINS[place.kind])
                pin:SetScale(scale)
                pin:ClearAllPoints()
                pin:SetPoint("CENTER", overlay, "TOPLEFT", place.position.x / 1000 * width / scale, -place.position.y / 1000 * height / scale)
            end
            pin:SetShown(place ~= nil)
        end
    end

    local function Attach()
        if overlay or type(WorldMapFrame) ~= "table" or type(WorldMapFrame.GetCanvas) ~= "function" then return end
        local ok, found = api.Call(WorldMapFrame.GetCanvas, WorldMapFrame)
        if not ok or type(found) ~= "table" then return end
        canvas = found
        overlay = CreateFrame("Frame", nil, canvas)
        overlay:SetAllPoints()
        overlay:SetFrameStrata("HIGH")
        local elapsed = REDRAW_SECONDS
        overlay:SetScript("OnUpdate", function(self, delta) -- runs only while the map is open
            elapsed = elapsed + delta
            if elapsed < REDRAW_SECONDS then return end
            elapsed = 0
            local drawn, err = pcall(Draw)
            if not drawn then
                self:Hide()
                deps.log.ReportError("Map pins", err)
            end
        end)
    end

    deps.bus.Subscribe(ns.Events.ASSIST_CHANGED, function()
        if #assist.Calls() > 0 then Attach() end
    end)

    return mapPins
end
