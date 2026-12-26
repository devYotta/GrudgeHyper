-- GrudgeHyper Domain/DeathWarning.lua
-- What a killed player tells their Kindred, how it is sent, and when it matters to the receiver. No WoW API here.
local _, ns = ...

local WireFormat, GuildBoard, AssistCall = ns.WireFormat, ns.GuildBoard, ns.AssistCall

local DeathWarning = {
    PAUSE_SECONDS = 300,   -- between two warnings to the same player
    SHOWN_SECONDS = 300,   -- a warning stays on the map this long
    CLOCK_TOLERANCE = 120,
    SAW_SECONDS = 20,      -- between two reports that the killer was seen
    SAW_YARDS = 100,       -- how far from the corpse a sighting still matters
}
ns.DeathWarning = DeathWarning

--- The fields of a warning in sending order. warning: { at, enemy, class, level, others, zone, mapId, position,
--- zoneId }. 0 stands for an unknown map or position.
function DeathWarning.Fields(warning)
    local position = warning.position
    return warning.at, warning.enemy, warning.class or "", warning.level, warning.others, warning.zone, warning.mapId or 0,
        position and position.x or 0, position and position.y or 0, warning.zoneId or 0
end

--- A checked warning from text fields, or nil.
function DeathWarning.Read(sender, senderKey, fields)
    local at = tonumber(fields[1] and fields[1]:match("^%d%d%d%d%d%d%d%d%d%d$"))
    local enemy, level, others = GuildBoard.ReadName(fields[2]), WireFormat.ReadNumber(fields[4], 99), WireFormat.ReadNumber(fields[5], 99)
    local mapId = WireFormat.ReadNumber(fields[7], 999999)
    if not at or not enemy or not level or not others or not mapId then return nil end
    local position = AssistCall.ReadPosition(fields[7], fields[8], fields[9])
    if position and position.x + position.y == 0 then position = nil end
    return {
        id = string.format("%s:%d", senderKey, at), caller = sender, callerKey = senderKey, at = at, enemy = enemy,
        class = GuildBoard.ReadClass(fields[3]), level = level, others = others, zone = ns.Util.Truncate(fields[6] or "", 40),
        mapId = mapId > 0 and mapId or nil, position = position, zoneId = AssistCall.ReadZoneId(fields[10]),
    }
end

--- Whether a warning matters to a player on this map and in this zone. A player who was never seen by the caller only
--- gets the zone.
function DeathWarning.IsHere(warning, mapId, zone, zoneId)
    if warning.mapId then return warning.mapId == mapId end
    return AssistCall.IsSameZone(warning, zone, zoneId)
end
