-- GrudgeHyper Domain/Profile.lua
-- What one player shows another: Vengeance Points and achievements. The rank follows from the points. Grudges,
-- notes, deaths and places are never part of it.
local _, ns = ...

local Rules, WireFormat = ns.VengeanceRules, ns.WireFormat
local MAX_POINTS = 9999999

local Profile = {}
ns.Profile = Profile

--- From saved data. progressOf(state, definition) returns the current value of an achievement.
function Profile.FromState(state, progressOf)
    local profile = {
        points = math.min(MAX_POINTS, math.floor(ns.Util.Number(state.profile.points, 0, 0))), unlocked = 0, achievements = {},
    }
    for i, definition in ipairs(Rules.ACHIEVEMENTS) do
        local record = state.achievements[definition.id]
        local unlocked = record ~= nil and record.unlocked == true
        if unlocked then profile.unlocked = profile.unlocked + 1 end
        profile.achievements[i] = { current = math.floor((progressOf(state, definition))), unlocked = unlocked }
    end
    return profile
end

--- "points, unlocked achievements, addon version"
function Profile.SummaryFields(profile)
    return profile.points, profile.unlocked, ns.VERSION
end

--- Summary from three received fields, or nil when they make no sense.
function Profile.ReadSummary(points, unlocked, version)
    points, unlocked = WireFormat.ReadNumber(points, MAX_POINTS), WireFormat.ReadNumber(unlocked, 999)
    if not points or not unlocked then
        return nil
    end
    return { points = points, unlocked = math.min(unlocked, #Rules.ACHIEVEMENTS), version = ns.Util.Truncate(version or "", 20) }
end

--- "1*,3,0": progress in the order of VengeanceRules.ACHIEVEMENTS, * for unlocked. New achievements must be added
--- at the end of that list, otherwise two addon versions would mix them up.
function Profile.WriteAchievements(profile)
    local parts = {}
    for i, achievement in ipairs(profile.achievements) do
        parts[i] = achievement.current .. (achievement.unlocked and "*" or "")
    end
    return table.concat(parts, ",")
end

--- Always one entry per known achievement; missing or malformed ones count as not started.
function Profile.ReadAchievements(text)
    local values, list = {}, {}
    for value in tostring(text or ""):gmatch("[^,]+") do
        values[#values + 1] = value
    end
    for i, definition in ipairs(Rules.ACHIEVEMENTS) do
        local digits, star = (values[i] or ""):match("^(%d+)(%*?)$")
        local current = WireFormat.ReadNumber(digits, 999999) or 0
        list[i] = { current = math.min(current, definition.target), unlocked = star == "*" }
    end
    return list
end
