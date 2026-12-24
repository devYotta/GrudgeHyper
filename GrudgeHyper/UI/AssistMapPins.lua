-- GrudgeHyper UI/AssistMapPins.lua
-- Marks on the world map by itself where a caller died, where their enemy was last seen, where Kindred were killed, and
-- where pact targets were seen. The tooltip tells how long a marker stays; a right click removes it. A new marker drops onto
-- the map with quick rings around its place, later a single calm ring repeats. The pins lie on a frame of their own above
-- the map. Nothing of the game's map is changed or hooked.
local _, ns = ...

local L = ns.L
local Icons, AssistText = ns.Icons, ns.AssistText
local REDRAW_SECONDS, PIN_SIZE = 0.3, 22
local SIGHTING_SECONDS = 300 -- the enemy has moved on after that
local FOCUS_SECONDS, FOCUS_SIZE = 60, 1.6 -- a place the user asked to see: at least this long, and this much larger
local DROP_SECONDS, DROP_HEIGHT = 0.5, 34
local ARRIVAL_SECONDS = 4                 -- quick rings after a marker appeared, then calm ones
local QUICK = { every = 0.9, lasts = 0.9, reach = 3.6, strength = 1 }
local CALM = { every = 3.2, lasts = 1.4, reach = 2.6, strength = 0.75 }

-- The tip of the death pin stands on the exact place. A seen enemy is somewhere around it, so those markers lie on it.
local LOOKS = {
    death = { icon = Icons.MAP_PINS.death, color = { 1.00, 0.16, 0.12 }, anchor = "BOTTOM", ringHeight = 0.5 },
    enemy = { icon = Icons.MAP_PINS.enemy, color = { 1.00, 0.40, 0.00 }, anchor = "CENTER", ringHeight = 1 },
    target = { icon = Icons.MAP_PINS.target, color = { 0.66, 0.30, 1.00 }, anchor = "CENTER", ringHeight = 1 },
}

--- deps: widgets, assist, pactRally, pactTargets, kindred, units, worldMap, safeApi, settings, calendar, bus, log
function ns.CreateAssistMapPins(deps)
    local widgets, assist, api, calendar = deps.widgets, deps.assist, deps.safeApi, deps.calendar
    local kindred, pactRally, pactTargets = deps.kindred, deps.pactRally, deps.pactTargets
    local overlay, canvas, Draw
    local pins = {}
    local removed = {} -- places the user removed: key -> true
    local appeared, time = {}, 0 -- when each place was first drawn since the map opened, in seconds the map was open
    local focus -- { key, item, endsAt }: the place the user asked to see
    local mapPins = {}

    local function FillTooltip(self, tooltip)
        local place, now = self.place, calendar.Now()
        local item = place.item
        if place.kind == "death" then
            tooltip:SetText(L("%s died here", item.caller), 1.00, 0.78, 0.39)
            tooltip:AddLine(L("Killed by %s", item.enemy), 0.9, 0.9, 0.9)
        else
            local seen = place.kind == "target" and item.seen or item.sighting
            tooltip:SetText(item.enemy, 1.00, 0.78, 0.39)
            local ago = ns.Theme.Ago(now - seen.at)
            tooltip:AddLine(place.kind == "target" and L("Pact target, seen %s", ago) or L("Seen %s", ago), 0.9, 0.9, 0.9)
        end
        local isEnding = place.left < 60
        tooltip:AddLine(L("%s left, right-click to remove", AssistText.Timer(place.left)), isEnding and 1 or 0.6, isEnding and 0.45 or 0.6, isEnding and 0.35 or 0.6)
    end

    local function CreatePin(index)
        local pin = CreateFrame("Frame", nil, overlay)
        pin:EnableMouse(true)
        pin.icon = pin:CreateTexture(nil, "ARTWORK")
        pin.glow = pin:CreateTexture(nil, "BACKGROUND", nil, 1)
        pin.glow:SetPoint("CENTER", pin, "CENTER", 0, 0)
        if pin.glow:SetTexture(ns.Assets.VH_RANK_GLOW) == false then pin.glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border") end
        pin.glow:SetBlendMode("ADD")
        pin.ring = pin:CreateTexture(nil, "BACKGROUND", nil, 2)
        Icons.Apply(pin.ring, Icons.MAP_PINS.ring)
        pin:SetScript("OnMouseUp", function(self, button)
            if button ~= "RightButton" or not self.place then return end
            removed[self.place.key] = true
            Draw()
        end)
        widgets.AddTooltip(pin, "ANCHOR_RIGHT", FillTooltip)
        pins[index] = pin
        return pin
    end

    -- Everything to show on a map: { kind, key, item, x, y, left }. A new sighting of a pact target is a new place; the
    -- enemy of a rally keeps one marker that moves.
    local function Places(mapId)
        local places, now = {}, calendar.Now()
        local function Add(kind, key, item, position, endsAt)
            local left = endsAt - now
            if not position or left <= 0 or removed[key] then return end
            local x, y = deps.worldMap.OnMap(position, mapId)
            if x then places[#places + 1] = { kind = kind, key = key, item = item, x = x, y = y, left = left } end
        end
        for _, rallies in ipairs({ assist, pactRally }) do
            for _, call in ipairs(rallies.Calls()) do
                Add("death", "death:" .. call.id, call, call.position, call.endsAt)
                if call.sighting then Add("enemy", "enemy:" .. call.id, call, call.sighting.position, call.sighting.at + SIGHTING_SECONDS) end
            end
        end
        for _, target in ipairs(pactTargets.Pins()) do
            Add("target", "target:" .. target.key .. target.seen.at, target, target.seen.position, target.seen.at + SIGHTING_SECONDS)
        end
        if focus and focus.endsAt <= now then focus = nil end
        for _, warning in ipairs(kindred.Active()) do
            local key = "death:" .. warning.id
            if not focus or focus.key ~= key then Add("death", key, warning, warning.position, warning.at + ns.DeathWarning.SHOWN_SECONDS) end
        end
        if focus then
            Add("death", focus.key, focus.item, focus.item.position, math.max(focus.endsAt, focus.item.at + ns.DeathWarning.SHOWN_SECONDS))
        end
        return places
    end

    -- 1 at the start, 0 on the ground, with one small bounce
    local function DropHeight(age)
        local t = age / DROP_SECONDS
        if t >= 1 then return 0 end
        if t < 0.6 then return 1 - (t / 0.6) ^ 2 end
        local bounce = (t - 0.8) / 0.2
        return 0.22 * (1 - bounce * bounce)
    end

    -- Every frame while the map is open.
    local function Animate(pin)
        local place = pin.place
        local look, size, age = LOOKS[place.kind], pin:GetWidth(), time - (appeared[place.appearKey] or time)
        pin.icon:SetPoint("CENTER", pin, "CENTER", 0, DropHeight(age) * DROP_HEIGHT)
        local rhythm = (pin.isFocus or age < ARRIVAL_SECONDS) and QUICK or CALM
        local progress = age >= DROP_SECONDS * 0.6 and (age - DROP_SECONDS * 0.6) % rhythm.every / rhythm.lasts or 1
        pin.ring:SetShown(progress < 1)
        if progress < 1 then
            local width = size * (0.7 + (rhythm.reach - 0.7) * (1 - (1 - progress) ^ 2)) -- fast first, then slower
            pin.ring:SetSize(width, width * look.ringHeight)
            pin.ring:SetAlpha(rhythm.strength * (1 - progress))
        end
        if pin.isFocus then pin.glow:SetAlpha(0.65 + 0.35 * math.sin(age * 4.5)) end
    end

    -- The map is zoomed by scaling its canvas, so the pins are scaled back to keep their size.
    function Draw()
        local okMap, rawMapId = api.Call(WorldMapFrame.GetMapID, WorldMapFrame)
        local mapId = okMap and api.ToNumber(rawMapId)
        local places = mapId and Places(mapId) or {}
        local width, height = canvas:GetWidth(), canvas:GetHeight()
        local scale = UIParent:GetEffectiveScale() / canvas:GetEffectiveScale()
        local size = PIN_SIZE * deps.settings.Number("mapPinSize") / 100
        local known = appeared
        appeared = {}
        for i = 1, math.max(#pins, #places) do
            local pin, place = pins[i] or CreatePin(i), places[i]
            pin.place = place
            if place then
                -- An enemy who is seen again appears again.
                local look, sighting = LOOKS[place.kind], place.kind == "enemy" and place.item.sighting
                place.appearKey = place.key .. (sighting and "@" .. sighting.at or "")
                appeared[place.appearKey] = known[place.appearKey] or time
                Icons.Apply(pin.icon, look.icon)
                pin.isFocus = focus ~= nil and focus.key == place.key
                local pinSize = pin.isFocus and size * FOCUS_SIZE or size
                pin.icon:SetSize(pinSize, pinSize)
                pin.ring:SetPoint("CENTER", pin, look.anchor, 0, 0)
                pin.ring:SetVertexColor(look.color[1], look.color[2], look.color[3])
                pin.glow:SetVertexColor(look.color[1], look.color[2], look.color[3])
                pin:SetSize(pinSize, pinSize)
                pin.glow:SetSize(pinSize * 3.2, pinSize * 3.2)
                pin.glow:SetShown(pin.isFocus)
                pin:SetScale(scale)
                pin:ClearAllPoints()
                pin:SetPoint(look.anchor, overlay, "TOPLEFT", place.x * width / scale, -place.y * height / scale)
                Animate(pin)
            end
            pin:SetShown(place ~= nil)
            if place and GameTooltip and GameTooltip:IsOwned(pin) then pin:GetScript("OnEnter")(pin) end -- the time counts down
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
        overlay:SetScript("OnShow", function() appeared, elapsed = {}, REDRAW_SECONDS end) -- all of them drop again
        overlay:SetScript("OnUpdate", function(self, delta) -- runs only while the map is open
            elapsed, time = elapsed + delta, time + delta
            local isDue = elapsed >= REDRAW_SECONDS
            if isDue then elapsed = 0 end
            local drawn, err = pcall(isDue and Draw or function()
                for _, pin in ipairs(pins) do if pin.place then Animate(pin) end end
            end)
            if not drawn then
                self:Hide()
                deps.log.ReportError("Map pins", err)
            end
        end)
    end

    --- Opens the map where a player was killed and highlights the place for a minute. item: { id, caller, at, mapId, position }
    function mapPins.ShowDeath(item)
        local mapId = item.position and item.position.mapId or item.mapId
        if deps.units.InCombat() then
            deps.log.Print(L("The game doesn't let addons open the map while you're in combat."))
        elseif not mapId then
            deps.log.Print(L("The place where %s died isn't known.", item.caller))
        else
            local key = "death:" .. item.id
            removed[key] = nil
            focus = item.position and { key = key, item = item, endsAt = calendar.Now() + FOCUS_SECONDS } or nil
            if not deps.worldMap.Open(mapId) then
                deps.log.Print(L("The map couldn't be opened. Open it yourself, the place is highlighted for a minute."))
            elseif not item.position then
                deps.log.Print(L("The exact place where %s died isn't known.", item.caller))
            end
            Attach()
        end
    end

    deps.bus.SubscribeMany({ ns.Events.ASSIST_CHANGED, ns.Events.PACT_RALLY_CHANGED }, function()
        if #assist.Calls() + #pactRally.Calls() > 0 then Attach() end
    end)
    deps.bus.Subscribe(ns.Events.PACT_CHANGED, function()
        if #pactTargets.Pins() > 0 then Attach() end
    end)
    deps.bus.Subscribe(ns.Events.KINDRED_CHANGED, function()
        if #kindred.Active() > 0 then Attach() end
    end)

    return mapPins
end
