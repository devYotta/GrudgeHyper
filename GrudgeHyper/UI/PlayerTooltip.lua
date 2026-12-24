-- GrudgeHyper UI/PlayerTooltip.lua
-- Two lines in the game's player tooltip: rank and Vengeance Points of players who have the addon.
local _, ns = ...

local L = ns.L

--- deps: safeApi, units, profiles, bus
function ns.CreatePlayerTooltip(deps)
    local api, units, profiles = deps.safeApi, deps.units, deps.profiles

    local function AddLines(tooltip, profile)
        local rank = ns.VengeanceRules.RankFor(profile.points)
        tooltip:AddLine("|cffe8c574" .. ns.DISPLAY_NAME .. ":|r " .. rank.color .. rank.label .. "|r", 1, 1, 1)
        tooltip:AddLine(L("%s Vengeance Points", ns.Theme.Number(profile.points)), 0.88, 0.84, 0.76)
    end

    local function OnUnitTooltip(tooltip)
        if tooltip ~= GameTooltip or not units.Exists("mouseover") then
            return
        end
        local profile = profiles.For("mouseover")
        if profile then AddLines(tooltip, profile) end
    end

    local kind = type(Enum) == "table" and type(Enum.TooltipDataType) == "table" and Enum.TooltipDataType.Unit or nil
    if kind ~= nil and api.Has(TooltipDataProcessor, "AddTooltipPostCall") then
        api.Call(TooltipDataProcessor.AddTooltipPostCall, kind, OnUnitTooltip)
    end

    -- The first answer arrives while the tooltip is already open. Later ones are shown the next time it opens.
    deps.bus.Subscribe(ns.Events.PROFILE_RECEIVED, function(entry, isNew)
        if isNew and kind ~= nil and GameTooltip and GameTooltip:IsShown() and profiles.For("mouseover") == entry then
            AddLines(GameTooltip, entry)
            GameTooltip:Show() -- fits the tooltip to its new height
        end
    end)

    return {}
end
