-- GrudgeHyper Domain/AssistCall.lua
-- A call for assistance: what it contains, how it is sent, and its time limits. No WoW API here.
local _, ns = ...

local WireFormat, GuildBoard = ns.WireFormat, ns.GuildBoard

local AssistCall = {
    OFFER_SECONDS = 300,    -- after a death, the player can call this long
    CALL_SECONDS = 1200,    -- a call ends by itself
    JOIN_SECONDS = 300,     -- a helper has this long to join the caller's group
    PAUSE_SECONDS = 7200,   -- between two calls of one player, whether somebody helped or not
    KEEP_SECONDS = 120,     -- an ended call is remembered, so the kill that ended it can still be stored
}
ns.AssistCall = AssistCall

--- Position from three text fields, or nil. Map 0 means that the sender's position is not known.
function AssistCall.ReadPosition(mapId, x, y)
    mapId, x, y = WireFormat.ReadNumber(mapId, 999999), WireFormat.ReadNumber(x, 1000), WireFormat.ReadNumber(y, 1000)
    return mapId and mapId > 0 and x and y and { mapId = mapId, x = x, y = y } or nil
end

--- mapId, x, y for sending.
function AssistCall.PositionFields(position)
    if not position then return 0, 0, 0 end
    return position.mapId, position.x, position.y
end

--- The fields of a call in sending order. call: { at, enemy, class, level, others, zone, position }
function AssistCall.Fields(call)
    return call.at, call.enemy, call.class or "", call.level, call.others, call.zone, AssistCall.PositionFields(call.position)
end

--- A checked call from plain fields, or nil.
function AssistCall.Read(caller, callerKey, ...)
    local fields = {}
    for i = 1, select("#", ...) do fields[i] = tostring((select(i, ...))) end
    local at = tonumber(fields[1] and fields[1]:match("^%d%d%d%d%d%d%d%d%d%d$"))
    local enemy, level, others = GuildBoard.ReadName(fields[2]), WireFormat.ReadNumber(fields[4], 99), WireFormat.ReadNumber(fields[5], 99)
    if not at or not enemy or not level or not others or not GuildBoard.ReadName(caller) then return nil end
    return {
        id = string.format("%s:%d", callerKey, at), caller = caller, callerKey = callerKey, at = at,
        endsAt = at + AssistCall.CALL_SECONDS, enemy = enemy, class = GuildBoard.ReadClass(fields[3]), level = level,
        others = others, zone = ns.Util.Truncate(fields[6] or "", 40),
        position = AssistCall.ReadPosition(fields[7], fields[8], fields[9]), helpers = {},
    }
end

--- The player who killed the user, from a stored death: the killing blow if its source is a known player,
--- otherwise the first player named by the recap. Returns player, number of other players named.
function AssistCall.KillerOf(death, canonical)
    local blow, killer, first, count = nil, nil, nil, 0
    for _, event in ipairs(type(death.recapEvents) == "table" and death.recapEvents or {}) do
        if event.killingBlow == true then blow = canonical(event.sourceName) end
    end
    for _, player in ipairs(type(death.players) == "table" and death.players or {}) do
        if player.recapConfirmed then
            count, first = count + 1, first or player
            if blow and canonical(player.displayKey or player.key, player.name, player.realm) == blow then killer = player end
        end
    end
    return killer or first, math.max(0, count - 1)
end

--- "45.2, 61.0"
function AssistCall.Coordinates(position)
    return string.format("%.1f, %.1f", position.x / 10, position.y / 10)
end
