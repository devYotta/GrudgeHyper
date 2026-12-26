-- GrudgeHyper UI/NameplateIcons.lua
-- The emblem above the nameplate of an enemy who matters to the user. The nameplate itself is not changed.
local _, ns = ...

local Icons = ns.Icons
local SIZE, GAP = 30, 2
local PREVIEW_SECONDS = 10

--- deps: nearby, safeApi, settings, clock, bus
function ns.CreateNameplateIcons(deps)
    local nearby, api, settings = deps.nearby, deps.safeApi, deps.settings
    local byPlate, byUnit = {}, {} -- the game reuses its nameplate frames, so each keeps its icon
    local isPreview, previewToken = false, 0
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

    local function PreviewMark(index)
        local kinds = ns.TargetMarks.KINDS
        return { id = kinds[(index - 1) % 6 + 1].id } -- those that get an icon
    end

    local function Draw(unit, index)
        if byUnit[unit] then byUnit[unit]:Hide() end
        byUnit[unit] = nil
        local mark = nearby.Mark(unit)
        if isPreview then
            mark = index and PreviewMark(index) or mark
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
    function nameplateIcons.Preview()
        isPreview, previewToken = true, previewToken + 1
        local own = previewToken
        deps.clock.After(PREVIEW_SECONDS, function()
            if previewToken ~= own then return end
            isPreview = false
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
