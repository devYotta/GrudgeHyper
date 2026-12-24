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

--- Between groups of three digits.
L.THOUSANDS = ({ deDE = ".", frFR = " ", esES = ".", ptBR = ".", ruRU = " " })[ns.language] or ","

--- Like string.format, and also understands "%2$s" for the second value, because other languages need another order.
function L.Format(text, ...)
    if not text:find("%%%d%$") then return string.format(text, ...) end
    local values, ordered, count = { ... }, {}, 0
    text = text:gsub("%%(%d)%$", function(position)
        count = count + 1
        ordered[count] = values[tonumber(position)]
        return "%"
    end)
    return string.format(text, unpack(ordered, 1, count))
end

--- L.Count(3, "%d kill", "%d kills"). The number is the first value of the text, more can follow.
function L.Count(n, one, many, ...)
    local forms = texts[one]
    local text = type(forms) == "table" and forms[pluralOf(n)] or n == 1 and one or many
    return L.Format(text, n, ...)
end

--- Marks a text that is saved or sent in English and translated only where it is shown.
function L.Mark(text) return text end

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
        if select("#", ...) == 0 then return text end
        return L.Format(text, ...)
    end,
})
