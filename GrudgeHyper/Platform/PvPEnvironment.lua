-- GrudgeHyper Platform/PvPEnvironment.lua
-- Where the player is and whether recording is allowed there. Open world only: battlegrounds, arenas,
-- active PvP matches and Blizzard's PvP-match / restricted-map add-on restrictions pause all logging.
-- Combat and encounter restrictions are deliberately NOT pauses: kills and deaths happen in combat and
-- every read is already guarded.
local _, ns = ...

local L = ns.L

--- deps: safeApi
function ns.CreatePvPEnvironment(deps)
    local api = deps.safeApi
    local cachedZone
    local env = {}

    -- nil when unknown. "Activating" counts as active. Never guesses a restriction type the client
    -- did not publish.
    local function RestrictionActive(name)
        local enum = type(Enum) == "table" and Enum.AddOnRestrictionType or nil
        local restriction = type(enum) == "table" and enum[name] or nil
        if type(restriction) ~= "number" or type(C_RestrictedActions) ~= "table" then
            return nil
        end
        local ok, state = api.Call(C_RestrictedActions.GetAddOnRestrictionState, restriction)
        if ok and api.IsReadable(state) and type(state) == "number" then
            return state ~= 0
        end
        return api.QueryBool(C_RestrictedActions.IsAddOnRestrictionActive, restriction)
    end

    --- Human-readable reason why nothing may be recorded right now, or nil when recording is allowed.
    function env.PauseReason()
        local ok, inside, instanceType = api.Call(IsInInstance)
        if ok and api.IsReadable(inside) and inside then
            local kind = api.ToString(instanceType)
            if kind == "pvp" or kind == "arena" then
                return L("battleground or arena")
            end
        end
        if type(C_PvP) == "table" then
            if api.QueryBool(C_PvP.IsBattleground) then return L("battleground or arena") end
            if api.QueryBool(C_PvP.IsArena) then return L("battleground or arena") end
            if api.QueryBool(C_PvP.IsMatchActive) then return L("PvP match in progress") end
        end
        if RestrictionActive("PvPMatch") then
            return L("the game limits addons in this match")
        end
        if RestrictionActive("Map") then
            return L("the game limits addons on this map")
        end
        return nil
    end

    function env.IsPaused()
        return env.PauseReason() ~= nil
    end

    --- Read-only context stored on kills and deaths: { pvpZone, warMode }, only facts that were readable.
    function env.Context()
        local context = {}
        if type(C_PvP) == "table" then
            local ok, rawType = api.Call(C_PvP.GetZonePVPInfo)
            local pvpType = ok and api.ToString(rawType) or nil
            if pvpType and pvpType ~= "" then
                context.pvpZone = pvpType
            end
            context.warMode = api.QueryBool(C_PvP.IsWarModeActive)
        end
        return context
    end

    --- In a city or an inn.
    function env.IsResting() return api.QueryBool(IsResting) == true end

    function env.RefreshZone()
        local okZone, rawZone = api.Call(GetRealZoneText)
        local zone = okZone and api.ToString(rawZone) or ""
        if zone == "" then zone = "Unknown zone" end
        local okSub, rawSub = api.Call(GetSubZoneText)
        local sub = okSub and api.ToString(rawSub) or ""
        cachedZone = (sub ~= "" and sub ~= zone) and (zone .. " / " .. sub) or zone
        return cachedZone
    end

    function env.Zone()
        return cachedZone or env.RefreshZone()
    end

    return env
end
