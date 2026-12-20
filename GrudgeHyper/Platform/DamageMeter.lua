-- GrudgeHyper Platform/DamageMeter.lua
-- Read-only gateway to Blizzard's C_DamageMeter session list. Never resets Blizzard's meter.
local _, ns = ...

--- deps: safeApi, identity, units
function ns.CreateDamageMeter(deps)
    local api, identity, units = deps.safeApi, deps.identity, deps.units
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

    --- ID of the newest session, or nil.
    function meter.LatestSessionId()
        local raw = RawSessions()
        return raw[#raw] and SessionId(raw[#raw]) or nil
    end

    -- Players have a class; NPCs have none. Pets are not counted as a second attacker.
    local function IsPlayerSource(details)
        local class = api.ToString(details.unitClassFilename)
        return class ~= nil and class ~= ""
            and not (api.IsReadable(details.isMob) and details.isMob == true)
            and not (api.IsReadable(details.isPet) and details.isPet == true)
    end

    --- Names and classes (name -> class file) of the players who damaged `ownGuid` in a session, or nil while the
    --- data is unavailable or secret.
    function meter.PlayerAttackers(sessionId, ownGuid)
        local kind = type(Enum) == "table" and type(Enum.DamageMeterType) == "table" and Enum.DamageMeterType.DamageTaken
        if not kind or not ownGuid or not api.Has(C_DamageMeter, "GetCombatSessionSourceFromID") then
            return nil
        end
        local ok, source = api.Call(C_DamageMeter.GetCombatSessionSourceFromID, sessionId, kind, ownGuid)
        if not ok or not api.IsReadable(source) or type(source) ~= "table"
            or not api.IsReadable(source.combatSpells) or type(source.combatSpells) ~= "table" then
            return nil
        end
        local names, classes = {}, {}
        local ownName = identity.Canonical((units.PlayerKey("player")))
        for _, spell in ipairs(source.combatSpells) do
            if not api.IsReadable(spell) or type(spell) ~= "table" then
                return nil
            end
            local details = spell.combatSpellDetails
            if api.IsSecret(details) then
                return nil
            end
            if type(details) == "table" then
                if api.IsSecret(details.unitName) or api.IsSecret(details.unitClassFilename) then
                    return nil
                end
                local name = identity.Clean(details.unitName)
                if name ~= "" and not classes[name] and IsPlayerSource(details) and identity.Canonical(name) ~= ownName then
                    classes[name] = api.ToString(details.unitClassFilename)
                    names[#names + 1] = name
                end
            end
        end
        return names, classes
    end

    function meter.Sessions()
        local sessions = {}
        for _, info in ipairs(RawSessions()) do
            local id = SessionId(info)
            local name = identity.Clean(info.name)
            sessions[#sessions + 1] = {
                sessionId = id,
                name = name ~= "" and name or ("Fight #" .. tostring(id or "?")),
                duration = api.ToNumber(api.FirstReadable(info.durationSeconds, info.duration)),
                sourceCount = SourceCount(id),
            }
        end
        return sessions
    end

    return meter
end
