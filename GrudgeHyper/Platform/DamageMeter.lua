-- GrudgeHyper Platform/DamageMeter.lua
-- Read-only gateway to Blizzard's C_DamageMeter session list. Never resets Blizzard's meter.
local _, ns = ...

--- deps: safeApi, identity
function ns.CreateDamageMeter(deps)
    local api, identity = deps.safeApi, deps.identity
    local meter = {}

    function meter.IsAvailable()
        return api.Has(C_DamageMeter, "GetAvailableCombatSessions")
    end

    -- Readable session tables only.
    local function RawSessions()
        local sessions = {}
        if meter.IsAvailable() then
            local ok, available = api.Call(C_DamageMeter.GetAvailableCombatSessions)
            if ok and api.IsReadable(available) and type(available) == "table" then
                for _, info in ipairs(available) do
                    if api.IsReadable(info) and type(info) == "table" then
                        sessions[#sessions + 1] = info
                    end
                end
            end
        end
        return sessions
    end

    local function SessionId(info)
        local raw = api.FirstReadable(info.sessionID, info.id)
        return api.ToNumber(raw) or api.ToString(raw)
    end

    local function SourceCount(id)
        if id == nil then
            return 0
        end
        local ok, detail = api.Call(C_DamageMeter.GetCombatSessionFromID, id)
        if ok and api.IsReadable(detail) and type(detail) == "table"
            and api.IsReadable(detail.combatSources) and type(detail.combatSources) == "table" then
            return #detail.combatSources
        end
        return 0
    end

    --- IDs only (used when the user clears the addon's list).
    function meter.SessionIds()
        local ids = {}
        for _, info in ipairs(RawSessions()) do
            ids[#ids + 1] = SessionId(info)
        end
        return ids
    end

    function meter.Sessions()
        local sessions = {}
        for _, info in ipairs(RawSessions()) do
            local id = SessionId(info)
            local name = identity.Clean(info.name)
            sessions[#sessions + 1] = {
                sessionId = id,
                name = name ~= "" and name or ("Combat Session #" .. tostring(id or "?")),
                duration = api.ToNumber(api.FirstReadable(info.durationSeconds, info.duration)),
                sourceCount = SourceCount(id),
            }
        end
        return sessions
    end

    return meter
end
