-- GrudgeHyper Domain/WireFormat.lua
-- How a message between two copies of the addon is written: version, kind and fields, separated by tabs.
-- Decoding never trusts the text. It only ever produces plain strings without control or color codes.
local _, ns = ...

local WireFormat = { VERSION = "1", MAX_LENGTH = 255, MAX_FIELDS = 12 }
ns.WireFormat = WireFormat

-- Control characters would break the format, and "|" starts color codes, links and textures.
local function Clean(value)
    return (tostring(value):gsub("[%c|]", ""))
end

--- Text to send, or nil when it would be too long.
function WireFormat.Encode(kind, ...)
    local parts = { WireFormat.VERSION, kind }
    for i = 1, select("#", ...) do
        parts[#parts + 1] = Clean((select(i, ...)))
    end
    local text = table.concat(parts, "\t")
    return #text <= WireFormat.MAX_LENGTH and text or nil
end

--- kind, fields - or nil for anything that is not a message of this version.
function WireFormat.Decode(text)
    if type(text) ~= "string" or #text > WireFormat.MAX_LENGTH then
        return nil
    end
    local parts = {}
    for part in (text .. "\t"):gmatch("([^\t]*)\t") do
        parts[#parts + 1] = Clean(part)
    end
    local version, kind = table.remove(parts, 1), table.remove(parts, 1)
    if version ~= WireFormat.VERSION or not kind or not kind:find("^%u+$") or #parts > WireFormat.MAX_FIELDS then
        return nil
    end
    return kind, parts
end

--- A whole number from 0 to max written with digits only, or nil.
function WireFormat.ReadNumber(field, max)
    if type(field) ~= "string" or not field:find("^%d+$") or #field > 9 then
        return nil
    end
    local number = tonumber(field)
    return number <= max and number or nil
end
