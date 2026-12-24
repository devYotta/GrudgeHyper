-- GrudgeHyper UI/Theme.lua
-- Shared colors, textures, layout metrics and date formats.
local _, ns = ...

local L = ns.L

ns.Theme = {
    -- Every tab area is 836 x 488. Content uses a 828-wide grid and ends at y = 462 so the status line
    -- stays clear. A section header sits alone on its row; toolbars go on the row below it.
    LAYOUT = { width = 828, leftWidth = 340, rightWidth = 476, rightX = 352, gutter = 12 },
    -- Keys are the statuses as they are saved.
    STATUS_COLORS = {
        WANTED = "|cffff6655", NEMESIS = "|cfff0c24b", AVENGED = "|cffa3e635", PARDONED = "|cff9ca3af",
    },
}

--- Color code of a class token such as "MAGE"; the default text color for unknown classes.
function ns.Theme.ClassColor(class)
    local color = type(RAID_CLASS_COLORS) == "table" and RAID_CLASS_COLORS[class or ""]
    return color and color.colorStr and ("|c" .. color.colorStr) or "|cffe6d7b0"
end

--- 12345 -> "12,345"
function ns.Theme.Number(value)
    local text, count = tostring(ns.Util.Round(value)), 1
    while count > 0 do
        text, count = text:gsub("^(%-?%d+)(%d%d%d)", "%1" .. L.THOUSANDS .. "%2")
    end
    return text
end

--- "2026-01-31 18:05"
function ns.Theme.Clock(timestamp)
    if type(timestamp) ~= "number" then
        return L("unknown time")
    end
    return date("%Y-%m-%d %H:%M", timestamp)
end

--- "01-31 18:05", for narrow rows
function ns.Theme.ClockShort(timestamp)
    if type(timestamp) ~= "number" then
        return L("unknown")
    end
    return date("%m-%d %H:%M", timestamp)
end

local AGES = { { 31536000, L("%dy") }, { 2592000, L("%dmo") }, { 86400, L("%dd") }, { 3600, L("%dh") }, { 60, L("%dm") }, { 1, L("%ds") } }

--- "12s", "15m", "6h", "1d", "2mo", "1y"
function ns.Theme.Age(seconds)
    seconds = math.max(0, math.floor(seconds))
    for i, age in ipairs(AGES) do
        if seconds >= age[1] or i == #AGES then return L.Format(age[2], math.floor(seconds / age[1])) end
    end
end

--- "12s ago", "1d ago"
function ns.Theme.Ago(seconds)
    return L("%s ago", ns.Theme.Age(seconds))
end

local CLASSES = {
    DRUID = L("Druid"), HUNTER = L("Hunter"), MAGE = L("Mage"), PALADIN = L("Paladin"), PRIEST = L("Priest"), ROGUE = L("Rogue"),
    SHAMAN = L("Shaman"), WARLOCK = L("Warlock"), WARRIOR = L("Warrior"),
}

--- "ROGUE" -> "Rogue", as the game writes it when both have the same language.
function ns.Theme.ClassName(class)
    if type(class) ~= "string" or class == "" or class == "Unknown" then
        return nil
    end
    local localized = ns.language == ns.gameLanguage and type(LOCALIZED_CLASS_NAMES_MALE) == "table" and LOCALIZED_CLASS_NAMES_MALE[class]
    return localized or CLASSES[class] or class:sub(1, 1) .. class:sub(2):lower()
end

--- "Level 60 Rogue", leaving out what is not known.
function ns.Theme.LevelAndClass(level, class)
    return L("Level %s %s", tostring(level or "?"), ns.Theme.ClassName(class) or L("(class unknown)"))
end

local MONTHS = { L("January"), L("February"), L("March"), L("April"), L("May"), L("June"), L("July"), L("August"), L("September"),
    L("October"), L("November"), L("December") }

--- "2026-12" -> "December 2026"
function ns.Theme.MonthName(month)
    local year, number = month:match("^(%d+)%-(%d+)$")
    return L("%1$s %2$s", MONTHS[tonumber(number)], year)
end

ns.Theme.Ordinal = L.Ordinal

--- position: optional, of a player whose game may have another language. Then the map gives the name in the user's.
function ns.Theme.ZoneName(zone, position)
    if position and type(C_Map) == "table" and type(C_Map.GetMapInfo) == "function" then
        local ok, map = pcall(C_Map.GetMapInfo, position.mapId)
        if ok and type(map) == "table" and type(map.name) == "string" and map.name ~= "" then return map.name end
    end
    return type(zone) == "string" and zone ~= "" and zone ~= "Unknown zone" and zone or L("unknown zone")
end

--- "2K / 1D"
function ns.Theme.Tally(kills, deaths) return L("%dK / %dD", kills, deaths) end

--- "1 kill, 2 deaths", kills in green and deaths in red.
function ns.Theme.ColoredRecord(kills, deaths)
    return "|cffa3e635" .. ns.Util.CountOf(kills, "kill") .. "|r, |cffff6655" .. ns.Util.CountOf(deaths, "death") .. "|r"
end

-- Stored source names and how they read on screen.
local SOURCES = {
    ["Manual Target"] = L("targeted"), ["Manual Interaction"] = L("targeted"), ["Manual"] = L("targeted"),
    ["Mouseover"] = L("moused over"), ["Nameplate"] = L("nameplate"), ["Recap"] = L("death recap"),
}

--- "Manual Target (Possible)" -> "targeted", "Death Recap (Ambush, Grudge List)" -> "death recap (Ambush)"
function ns.Theme.Source(source)
    local text = tostring(source or "Manual"):gsub(" %(Possible%)$", ""):gsub(", Grudge List%)$", ")")
    return SOURCES[text] or (text:gsub("^Death Recap", L("death recap")))
end

local STATUS_NAMES = { WANTED = L("WANTED"), NEMESIS = L("NEMESIS"), AVENGED = L("AVENGED"), PARDONED = L("PARDONED") }

--- "WANTED" in the user's language, "none" without a status.
function ns.Theme.Status(status)
    return STATUS_NAMES[status] or L("none")
end

function ns.Theme.StatusTag(status)
    if not status or status == "" then
        return ""
    end
    return " " .. (ns.Theme.STATUS_COLORS[status] or "") .. "[" .. ns.Theme.Status(status) .. "]|r"
end
