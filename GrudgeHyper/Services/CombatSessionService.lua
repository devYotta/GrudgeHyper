-- GrudgeHyper Services/CombatSessionService.lua
-- The addon's own combat summaries, merged for display with Blizzard's read-only damage meter list.
local _, ns = ...

--- deps: database, journal, meter, environment, settings, clock, bus
function ns.CreateCombatSessionService(deps)
    local database, journal, meter = deps.database, deps.journal, deps.meter
    local environment, settings, clock, bus = deps.environment, deps.settings, deps.clock, deps.bus
    local startedAt, startZone
    -- After "clear", Blizzard's existing sessions stay hidden and nothing new shows until the next fight.
    local suppressed, hiddenIds = false, {}
    local sessions = {}

    function sessions.OnCombatStart()
        suppressed = false
        startedAt = clock.Now()
        startZone = environment.Zone()
    end

    function sessions.OnCombatEnd()
        local began, zone = startedAt, startZone
        startedAt, startZone = nil, nil
        if not began or suppressed or not database.IsOpen() then
            return
        end
        local duration = math.max(1, clock.Now() - began)
        if duration < settings.Number("minCombatDurationSeconds") then
            return
        end
        journal.AddSession({
            sessionId = journal.NextSessionId(), name = "Combat (" .. tostring(zone) .. ")",
            duration = duration, sourceCount = 0, timestamp = clock.Now(),
        })
        bus.Publish(ns.Events.SESSIONS_CHANGED)
    end

    --- sessions, supported (false when there is neither a meter nor stored data)
    function sessions.List()
        local list, seen = {}, {}
        local function Add(session)
            local id = session.sessionId
            if id ~= nil then
                if hiddenIds[id] or seen[id] then return end
                seen[id] = true
            end
            list[#list + 1] = session
        end
        local stored = journal.Sessions()
        for _, session in ipairs(stored) do
            if type(session) == "table" then
                Add({
                    sessionId = session.sessionId,
                    name = session.name or ("Combat Session (" .. tostring(session.sessionId or "?") .. ")"),
                    duration = session.duration, sourceCount = session.sourceCount or 0,
                })
            end
        end
        if not suppressed then
            for _, session in ipairs(meter.Sessions()) do
                Add(session)
            end
        end
        return list, meter.IsAvailable() or #stored > 0
    end

    --- Clears the addon's list only; Blizzard's damage meter is left untouched.
    function sessions.Clear()
        journal.ClearSessions()
        suppressed, hiddenIds = true, {}
        for _, id in ipairs(meter.SessionIds()) do
            hiddenIds[id] = true
        end
        bus.Publish(ns.Events.SESSIONS_CHANGED)
    end

    bus.Subscribe(ns.Events.DATA_RESET, function()
        suppressed, hiddenIds = false, {}
    end)

    return sessions
end
