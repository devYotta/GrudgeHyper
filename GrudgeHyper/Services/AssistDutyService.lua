-- GrudgeHyper Services/AssistDutyService.lua
-- Remembers the calls for help the user was told about. Missing 5 within 24 hours without helping once costs guild
-- points. The user's own addon reports it, because only it knows which calls the user saw.
local _, ns = ...

local AssistCall, GuildBoard = ns.AssistCall, ns.GuildBoard
local LIMIT, WINDOW_SECONDS = GuildBoard.MISSED_CALLS, GuildBoard.MISSED_SECONDS

--- deps: assist, guildSync, guildRepo, calendar, bus, log
function ns.CreateAssistDutyService(deps)
    local assist, sync, repo, calendar = deps.assist, deps.guildSync, deps.guildRepo, deps.calendar
    local bus, log = deps.bus, deps.log
    local isSending, wasWarned = false, false
    local duty = {}

    -- told: call ID -> { at, isAnswered, isOver }
    local function Told()
        local store = not repo.IsDemo() and sync.IsSharing() and repo.Store()
        return store and store.told or nil
    end

    bus.Subscribe(ns.Events.ASSIST_CHANGED, function(call, isNew)
        local told = call and Told()
        if not told or assist.Role(call) == "own" then return end
        if isNew then told[call.id] = { at = call.at } end
        local entry = told[call.id]
        if not entry then return end
        if assist.Role(call) == "helping" then entry.isAnswered = true end
        if call.result == "canceled" and not entry.isAnswered then
            told[call.id] = nil -- the caller took it back, so nobody missed it
        elseif call.result then
            entry.isOver = true
        end
    end)

    --- Calls of the last 24 hours that ended without the user's help. 0 when they helped once.
    function duty.Missed()
        local told, now, count, hasHelped = Told(), calendar.Now(), 0, false
        for id, entry in pairs(told or {}) do
            if now - entry.at > WINDOW_SECONDS then
                told[id] = nil
            elseif entry.isAnswered then
                hasHelped = true
            elseif entry.isOver or now - entry.at >= AssistCall.CALL_SECONDS then
                count = count + 1
            end
        end
        return hasHelped and 0 or count
    end

    --- Every minute. A penalty that fewer than 3 members can store is tried again.
    function duty.Tick()
        local count = duty.Missed()
        if count < LIMIT - 1 then wasWarned = false end
        if count == LIMIT - 1 and not wasWarned then
            wasWarned = true
            log.Printf("You missed %d calls for help in the last 24 hours. One more costs you %d guild points, unless you help somebody.", count,
                GuildBoard.POINTS.MISSED)
        elseif count >= LIMIT and not isSending then
            isSending = sync.Send("PENALTY", { math.min(count, 999) }, function() isSending = false end) == true
        end
    end

    bus.Subscribe(ns.Events.GUILD_EVENT_STORED, function(event, isOwn)
        if event.kind ~= "PENALTY" or not isOwn then return end
        local told = Told()
        for id, entry in pairs(told or {}) do
            if entry.at <= event.time then told[id] = nil end -- the next penalty needs 5 new ones
        end
        log.Printf("You lost %d guild points: you missed %d calls for help within 24 hours and didn't help once.", GuildBoard.POINTS.MISSED, event.missed)
    end)

    return duty
end
