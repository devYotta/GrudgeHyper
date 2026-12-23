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

local MAX_ID = 999999999

--- The fields of a warning in sending order. warning: { at, enemy, class, level, others, zone, mapId, position, layerId }.
--- 0 stands for an unknown map, position or layer.
function DeathWarning.Fields(warning)
    local position = warning.position
    return warning.at, warning.enemy, warning.class or "", warning.level, warning.others, warning.zone, warning.mapId or 0,
        position and position.x or 0, position and position.y or 0, warning.layerId or 0
end

--- A checked warning from text fields, or nil.
function DeathWarning.Read(sender, senderKey, fields)
    local at = tonumber(fields[1] and fields[1]:match("^%d%d%d%d%d%d%d%d%d%d$"))
    local enemy, level, others = GuildBoard.ReadName(fields[2]), WireFormat.ReadNumber(fields[4], 99), WireFormat.ReadNumber(fields[5], 99)
    local mapId, layerId = WireFormat.ReadNumber(fields[7], 999999), WireFormat.ReadNumber(fields[10], MAX_ID)
    if not at or not enemy or not level or not others or not mapId or not layerId then return nil end
    local position = AssistCall.ReadPosition(fields[7], fields[8], fields[9])
    if position and position.x + position.y == 0 then position = nil end
    return {
        id = string.format("%s:%d", senderKey, at), caller = sender, callerKey = senderKey, at = at, enemy = enemy,
        class = GuildBoard.ReadClass(fields[3]), level = level, others = others, zone = ns.Util.Truncate(fields[6] or "", 40),
        mapId = mapId > 0 and mapId or nil, position = position, layerId = layerId > 0 and layerId or nil,
    }
end

--- Whether a warning matters to a player on this map and layer: "here", "unsure" when a layer is unknown,
--- "elsewhere", or nil when a map is unknown. The game hides parts of the IDs that layers are read from, so different
--- layer IDs are no proof of different layers.
function DeathWarning.Relevance(warning, mapId, layerId)
    if not warning.mapId or not mapId then return nil end
    if warning.mapId ~= mapId then return "elsewhere" end
    return warning.layerId and warning.layerId == layerId and "here" or "unsure"
end
