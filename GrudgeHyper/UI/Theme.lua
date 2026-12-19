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

--- "2026-01-31 18:05:09"
function ns.Theme.Clock(timestamp)
    if type(timestamp) ~= "number" then
        return "Unknown time"
    end
    return date("%Y-%m-%d %H:%M:%S", timestamp)
end

--- "01-31 18:05", for narrow rows
function ns.Theme.ClockShort(timestamp)
    if type(timestamp) ~= "number" then
        return "unknown"
    end
    return date("%m-%d %H:%M", timestamp)
end

function ns.Theme.StatusTag(status)
    if not status or status == "" then
        return ""
    end
    return " " .. (ns.Theme.STATUS_COLORS[status] or "") .. "[" .. status .. "]|r"
end
