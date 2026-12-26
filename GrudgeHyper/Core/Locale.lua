-- GrudgeHyper Core/Locale.lua
-- Translations. The English text in the code is also the key: ns.L("%s killed %s", a, b) looks up the text for the user's
-- language, fills in the values, and falls back to English when there is no translation. The texts are in Locales/.
-- The saved data is loaded before the code (see the TOC file), so the user's choice already counts here.
local _, ns = ...

ns.LANGUAGES = {
    { id = "enUS", label = "English" },
    { id = "deDE", label = "Deutsch" },
    { id = "frFR", label = "Français" },
    { id = "esES", label = "Español" },
    { id = "ptBR", label = "Português" },
    { id = "ruRU", label = "Русский" },
    { id = "koKR", label = "한국어" },
}

-- Versions of the game that share a translation.
local SHARED = { enGB = "enUS", esMX = "esES", ptPT = "ptBR" }

-- Which form a number needs: 1 is the first text given to L.Count, 2 the second, and so on.
local function OneOrMany(n) return n == 1 and 1 or 2 end
local function UpToOneOrMany(n) return n < 2 and 1 or 2 end
local PLURALS = {
    enUS = OneOrMany, deDE = OneOrMany, esES = OneOrMany, frFR = UpToOneOrMany, ptBR = UpToOneOrMany,
    koKR = function() return 1 end,
    ruRU = function(n)
        local last, lastTwo = n % 10, n % 100
        if last == 1 and lastTwo ~= 11 then return 1 end
        return last >= 2 and last <= 4 and (lastTwo < 12 or lastTwo > 14) and 2 or 3
    end,
}

local function Find(id)
    id = SHARED[id] or id
    for _, language in ipairs(ns.LANGUAGES) do
        if language.id == id then return id end
    end
end

local function Chosen()
    local saved = rawget(_G, ns.DB_NAME)
    local config = type(saved) == "table" and saved.config
    return type(config) == "table" and Find(config.language) or nil
end

-- nil when there is no translation for the language of the game.
ns.gameLanguage = Find(type(GetLocale) == "function" and GetLocale() or "enUS")
ns.language = Chosen() or ns.gameLanguage or "enUS"

local L, texts = {}, {}
local pluralOf = PLURALS[ns.language]

-- Where shown texts come from, so the log can tell in English what the user saw.
local RECENT = 300
local englishOf = {}                         -- text in the user's language -> English text
local recent, sources, position = {}, {}, 0  -- the last filled in texts, and the texts they were made from

local function Remember(result, text)
    position = position % RECENT + 1
    recent[position], sources[position] = result, text
    return result
end

--- Between groups of three digits.
L.THOUSANDS = ({ deDE = ".", frFR = " ", esES = ".", ptBR = ".", ruRU = " " })[ns.language] or ","

--- Like string.format, and also understands "%2$s" for the second value, because other languages need another order.
function L.Format(text, ...)
    if not text:find("%%%d%$") then return Remember(string.format(text, ...), text) end
    local values, ordered, count = { ... }, {}, 0
    local plain = text:gsub("%%(%d)%$", function(position)
        count = count + 1
        ordered[count] = values[tonumber(position)]
        return "%"
    end)
    return Remember(string.format(plain, unpack(ordered, 1, count)), text)
end

-- The places of a text where values go: calls fn(from, to, number of the value).
local function EachValue(text, fn)
    local at, count = 1, 0
    while true do
        local from, to, code = text:find("%%([%d%$%.%-]*[%a%%])", at)
        if not from then return end
        if code ~= "%" then
            count = count + 1
            fn(from, to, tonumber(code:match("^(%d)%$")) or count)
        end
        at = to + 1
    end
end

local function Escape(text) return (text:gsub("%%%%", "%%"):gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")) end

-- result was made from text: the English text with the same values.
local function Refill(result, text, translate)
    local pattern, order, at = "^", {}, 1
    EachValue(text, function(from, to, number)
        pattern = pattern .. Escape(text:sub(at, from - 1)) .. "(.-)"
        order[#order + 1], at = number, to + 1
    end)
    local values, found = {}, { result:match(pattern .. Escape(text:sub(at)) .. "$") }
    for i, number in ipairs(order) do values[number] = found[i] end
    local english, filled = englishOf[text] or text, ""
    at = 1
    EachValue(english, function(from, to, number)
        filled, at = filled .. english:sub(at, from - 1) .. translate(values[number] or "?"), to + 1
    end)
    return (filled .. english:sub(at)):gsub("%%%%", "%%")
end

--- A text on the screen in English. describe(part) is asked for each part that is not one of the addon's own texts, like
--- a name or a note, and returns what to write instead.
function L.InEnglish(shown, describe)
    local function Clean(text) return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|[rn]", " "):gsub("|T.-|t", ""):gsub("%s+", " ")) end
    local function Translate(text, depth)
        if englishOf[text] then return Clean(englishOf[text]) end
        for i = 0, depth < 8 and RECENT - 1 or -1, 1 do
            local slot = (position - i - 1) % RECENT + 1
            local result = recent[slot]
            local from, to = nil, nil
            if result and result:find("%S") then from, to = text:find(result, 1, true) end
            if from and (from == 1 or not text:sub(from - 1, from):find("^%w%w")) and not text:sub(to, to + 1):find("^%w%w") then
                local before, after = text:sub(1, from - 1), text:sub(to + 1)
                return (before ~= "" and Translate(before, depth + 1) or "")
                    .. Clean((Refill(result, sources[slot], function(value) return Translate(value, depth + 1) end)))
                    .. (after ~= "" and Translate(after, depth + 1) or "")
            end
        end
        local lead, core, trail = Clean(text):match("^([%s%p]*)(.-)([%s%p]*)$")
        if not core:find("[%a\128-\255]") then return lead .. core .. trail end
        return lead .. (englishOf[core] and Clean(englishOf[core]) or englishOf[core .. trail:match("^%S*")] and Clean((englishOf[core .. trail:match("^%S*")]:gsub("%p+$", "")))
            or describe(core)) .. trail
    end
    return (Translate(shown, 0):match("^%s*(.-)%s*$"))
end

--- L.Count(3, "%d kill", "%d kills"). The number is the first value of the text, more can follow.
function L.Count(n, one, many, ...)
    local forms = texts[one]
    local text = type(forms) == "table" and forms[pluralOf(n)] or n == 1 and one or many
    englishOf[text] = n == 1 and one or many
    return L.Format(text, n, ...)
end

--- Marks a text that is saved or sent in English and translated only where it is shown.
function L.Mark(text)
    englishOf[text] = text
    return text
end

--- 1 -> "1st"
function L.Ordinal(n)
    if ns.language == "enUS" then
        return n .. (math.floor(n / 10) % 10 ~= 1 and ({ "st", "nd", "rd" })[n % 10] or "th")
    end
    return string.format(n == 1 and texts["1st"] or texts["2nd"] or "%d.", n)
end

--- Adds the texts of the user's language. A text for L.Count is a list with all forms.
function ns.AddTexts(translations)
    for english, text in pairs(translations) do texts[english] = text end
end

ns.L = setmetatable(L, {
    __call = function(_, english, ...)
        local text = texts[english]
        if type(text) ~= "string" then text = english end
        englishOf[text] = english
        if select("#", ...) == 0 then return Remember(text, text) end
        return L.Format(text, ...)
    end,
})
