-- GrudgeHyper Domain/Util.lua
-- Small pure helpers shared by every layer.
local _, ns = ...

local Util = {}
ns.Util = Util

function Util.Clamp(value, minValue, maxValue)
    if value < minValue then return minValue end
    if value > maxValue then return maxValue end
    return value
end

function Util.Round(value)
    return math.floor(value + 0.5)
end

--- Number in [minValue, maxValue]; malformed or NaN input becomes `default` (0).
function Util.Number(value, default, minValue, maxValue)
    local n = tonumber(value)
    if not n or n ~= n then n = default or 0 end
    if minValue and n < minValue then n = minValue end
    if maxValue and n > maxValue then n = maxValue end
    return n
end

function Util.DeepCopy(original)
    if type(original) ~= "table" then
        return original
    end
    local copy = {}
    for k, v in pairs(original) do
        copy[Util.DeepCopy(k)] = Util.DeepCopy(v)
    end
    return copy
end

--- Appends and drops the oldest entries beyond `cap`.
function Util.PushCapped(list, value, cap)
    list[#list + 1] = value
    while #list > cap do
        table.remove(list, 1)
    end
    return value
end

function Util.Count(map)
    local n = 0
    for _ in pairs(map or {}) do n = n + 1 end
    return n
end

function Util.Plural(n, one, many)
    return n == 1 and one or many
end

--- "1 kill", "3 kills". many: optional irregular plural.
function Util.CountOf(n, one, many)
    return string.format("%d %s", n, Util.Plural(n, one, many or one .. "s"))
end

--- "1 kill, 2 deaths"
function Util.Record(kills, deaths)
    return Util.CountOf(kills, "kill") .. ", " .. Util.CountOf(deaths, "death")
end

--- Shortens without splitting a UTF-8 character.
function Util.Truncate(text, maxLength)
    text = tostring(text or "")
    if #text <= maxLength then
        return text
    end
    return (text:sub(1, maxLength - 3):gsub("[\192-\255][\128-\191]*$", "")) .. "..."
end
