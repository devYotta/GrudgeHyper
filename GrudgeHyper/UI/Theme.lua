-- GrudgeHyper UI/Theme.lua
-- Shared colors, textures, layout metrics and date formats.
local _, ns = ...

ns.Theme = {
    -- Every tab area is 836 x 488. Content uses a 828-wide grid and ends at y = 462 so the status line
    -- stays clear. A section header sits alone on its row; toolbars go on the row below it.
    LAYOUT = { width = 828, leftWidth = 340, rightWidth = 476, rightX = 352, gutter = 12 },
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
        text, count = text:gsub("^(%-?%d+)(%d%d%d)", "%1,%2")
    end
    return text
end

--- "2026-01-31 18:05"
function ns.Theme.Clock(timestamp)
    if type(timestamp) ~= "number" then
        return "unknown time"
    end
    return date("%Y-%m-%d %H:%M", timestamp)
end

--- "01-31 18:05", for narrow rows
function ns.Theme.ClockShort(timestamp)
    if type(timestamp) ~= "number" then
        return "unknown"
    end
    return date("%m-%d %H:%M", timestamp)
end

local AGES = { { 31536000, "y" }, { 2592000, "mo" }, { 86400, "d" }, { 3600, "h" }, { 60, "m" } }

--- "12s ago", "15m ago", "6h ago", "1d ago", "2mo ago", "1y ago"
function ns.Theme.Ago(seconds)
    seconds = math.max(0, math.floor(seconds))
    for _, age in ipairs(AGES) do
        if seconds >= age[1] then
            return math.floor(seconds / age[1]) .. age[2] .. " ago"
        end
    end
    return seconds .. "s ago"
end

--- "ROGUE" -> "Rogue", in the client's language when it offers the name.
function ns.Theme.ClassName(class)
    if type(class) ~= "string" or class == "" or class == "Unknown" then
        return nil
    end
    local localized = type(LOCALIZED_CLASS_NAMES_MALE) == "table" and LOCALIZED_CLASS_NAMES_MALE[class]
    return localized or class:sub(1, 1) .. class:sub(2):lower()
end

--- "Level 60 Rogue", leaving out what is not known.
function ns.Theme.LevelAndClass(level, class)
    return "Level " .. tostring(level or "?") .. " " .. (ns.Theme.ClassName(class) or "(class unknown)")
end

local MONTHS = { "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" }

--- "2026-12" -> "December 2026"
function ns.Theme.MonthName(month)
    local year, number = month:match("^(%d+)%-(%d+)$")
    return MONTHS[tonumber(number)] .. " " .. year
end

--- 1 -> "1st", 12 -> "12th"
function ns.Theme.Ordinal(number)
    local suffix = math.floor(number / 10) % 10 ~= 1 and ({ "st", "nd", "rd" })[number % 10] or "th"
    return number .. suffix
end

function ns.Theme.ZoneName(zone)
    return type(zone) == "string" and zone ~= "" and zone ~= "Unknown zone" and zone or "unknown zone"
end

--- "1 kill, 2 deaths", kills in green and deaths in red.
function ns.Theme.ColoredRecord(kills, deaths)
    return "|cffa3e635" .. ns.Util.CountOf(kills, "kill") .. "|r, |cffff6655" .. ns.Util.CountOf(deaths, "death") .. "|r"
end

-- Stored source names and how they read on screen.
local SOURCES = {
    ["Manual Target"] = "targeted", ["Manual Interaction"] = "targeted", ["Manual"] = "targeted",
    ["Mouseover"] = "moused over", ["Nameplate"] = "nameplate", ["Recap"] = "death recap",
}

--- "Manual Target (Possible)" -> "targeted", "Death Recap (Ambush, Grudge List)" -> "death recap (Ambush)"
function ns.Theme.Source(source)
    local text = tostring(source or "Manual"):gsub(" %(Possible%)$", ""):gsub(", Grudge List%)$", ")")
    return SOURCES[text] or (text:gsub("^Death Recap", "death recap"))
end

function ns.Theme.StatusTag(status)
    if not status or status == "" then
        return ""
    end
    return " " .. (ns.Theme.STATUS_COLORS[status] or "") .. "[" .. status .. "]|r"
end
