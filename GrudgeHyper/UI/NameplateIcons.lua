-- GrudgeHyper UI/NameplateIcons.lua
-- The emblem above the nameplate of an enemy who matters to the user. The nameplate itself is not changed.
local _, ns = ...

local Icons = ns.Icons
local SIZE, GAP = 30, 2
local DEMO_SECONDS = 10

--- deps: nearby, safeApi, settings, clock, bus
function ns.CreateNameplateIcons(deps)
    local nearby, api, settings = deps.nearby, deps.safeApi, deps.settings
    local byPlate, byUnit = {}, {} -- the game reuses its nameplate frames, so each keeps its icon
    local isDemo, demoToken = false, 0
    local nameplateIcons = {}

    local function IconFor(unit)
        if not api.Has(C_NamePlate, "GetNamePlateForUnit") then return nil end
        local ok, plate = api.Call(C_NamePlate.GetNamePlateForUnit, unit)
        if not ok or type(plate) ~= "table" then return nil end
        if not byPlate[plate] then
            local icon = CreateFrame("Frame", nil, plate)
            icon:SetPoint("BOTTOM", plate, "TOP", 0, GAP)
            icon.texture = icon:CreateTexture(nil, "OVERLAY")
            icon.texture:SetAllPoints()
            byPlate[plate] = icon
        end
        return byPlate[plate]
    end

    local function DemoMark(index)
        local kinds = ns.TargetMarks.KINDS
        return { id = kinds[(index - 1) % 6 + 1].id } -- those that get an icon
    end

    local function Draw(unit, index)
        if byUnit[unit] then byUnit[unit]:Hide() end
        byUnit[unit] = nil
        local mark = nearby.Mark(unit)
        if isDemo then
            mark = index and DemoMark(index) or mark
        elseif settings.Get("nameplateIcons") ~= true or mark and (mark.id == "AVENGED" or mark.id == "PARDONED") then
            return
        end
        local icon = mark and IconFor(unit)
        if not icon then return end
        local size = SIZE * ns.Util.Clamp(settings.Number("nameplateIconSize"), settings.Number("minNameplateIconSize"),
            settings.Number("maxNameplateIconSize")) / 100
        icon:SetSize(size, size)
        Icons.Apply(icon.texture, Icons.TargetEmblem(mark.id))
        icon:Show()
        byUnit[unit] = icon
    end

    function nameplateIcons.Refresh()
        for unit, icon in pairs(byUnit) do
            icon:Hide()
            byUnit[unit] = nil
        end
        for index, unit in ipairs(nearby.Units()) do Draw(unit, index) end
    end

    --- Puts an example above every nameplate on screen for a few seconds.
    function nameplateIcons.RunDemo()
        isDemo, demoToken = true, demoToken + 1
        local own = demoToken
        deps.clock.After(DEMO_SECONDS, function()
            if demoToken ~= own then return end
            isDemo = false
            nameplateIcons.Refresh()
        end)
        nameplateIcons.Refresh()
        return #nearby.Units()
    end

    deps.bus.Subscribe(ns.Events.ENEMY_PLATES_CHANGED, function(unit)
        if unit then Draw(unit) else nameplateIcons.Refresh() end
    end)
    deps.bus.Subscribe(ns.Events.SETTING_CHANGED, function(setting)
        if setting == "nameplateIcons" or setting == "nameplateIconSize" then nameplateIcons.Refresh() end
    end)

    return nameplateIcons
end
