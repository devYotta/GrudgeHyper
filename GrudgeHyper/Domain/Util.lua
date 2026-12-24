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

--- "1 kill", "3 kills" in the user's language. many: optional irregular plural.
function Util.CountOf(n, one, many)
    return ns.L.Count(n, "%d " .. one, "%d " .. (many or one .. "s"))
end

--- "1 kill, 2 deaths"
function Util.Record(kills, deaths)
    return Util.CountOf(kills, "kill") .. ", " .. Util.CountOf(deaths, "death")
end

-- Lower-case letters outside of ASCII, for the translations.
local UPPER = { ["\195"] = { 160, 190, "\195", -32 }, ["\208"] = { 176, 191, "\208", -32 }, ["\209"] = { 128, 143, "\208", 32 } }

--- Like string.upper, also for letters with accents and Cyrillic ones.
function Util.Upper(text)
    return (text:upper():gsub("([\195\208\209])([\128-\191])", function(lead, letter)
        local rule, byte = UPPER[lead], letter:byte()
        if lead == "\209" and byte == 145 then return "\208\129" end
        if byte >= rule[1] and byte <= rule[2] and not (lead == "\195" and byte == 183) then return rule[3] .. string.char(byte + rule[4]) end
    end))
end

--- Number of letters, not bytes.
function Util.Letters(text)
    return select(2, text:gsub("[^\128-\191]", ""))
end

--- Shortens a text on the screen to a number of letters.
function Util.Shorten(text, maxLetters)
    text = tostring(text or "")
    if Util.Letters(text) <= maxLetters then return text end
    local count = 0
    for at in text:gmatch("()[^\128-\191]") do
        count = count + 1
        if count > maxLetters - 3 then return text:sub(1, at - 1) .. "..." end
    end
end

--- Shortens to a number of bytes, for messages, without splitting a UTF-8 character.
function Util.Truncate(text, maxLength)
    text = tostring(text or "")
    if #text <= maxLength then
        return text
    end
    return (text:sub(1, maxLength - 3):gsub("[\192-\255][\128-\191]*$", "")) .. "..."
end
