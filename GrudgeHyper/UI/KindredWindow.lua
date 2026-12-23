-- GrudgeHyper UI/KindredWindow.lua
-- The card for a death warning of a nearby player. It closes by itself, and a newer warning takes its place.
local _, ns = ...

local AssistText, Icons = ns.AssistText, ns.Icons
local SHOW_SECONDS = 20
local RED = { 0.94, 0.34, 0.24 }

--- deps: notices, calendar, settings, bus
function ns.CreateKindredWindow(deps)
    local settings = deps.settings
    local current, count = nil, 0 -- the shown warning, and how many there were
    local window, notice = {}, nil

    local function Hide()
        current = nil
        notice.Hide()
    end

    local function Draw()
        if not current then return end
        local now, warning = deps.calendar.Now(), current
        local title = warning.caller .. " Was Killed"
        local remark = warning.isGrudge and "This enemy is on your Grudge List." or warning.isUnsure and "This might be on another layer." or nil
        notice.Show({
            key = count, rgb = RED, icon = Icons.EVENTS.death, title = title, line = AssistText.EnemyOf(warning),
            detail = AssistText.Spot(warning, now) .. (warning.isGrudge and "  |cffffc864Grudge|r" or ""),
            seconds = SHOW_SECONDS, isUrgent = true, closeLabel = "Dismiss", onClose = Hide, onExpire = Hide,
            tip = { title, "By " .. AssistText.EnemyOf(warning), AssistText.Death(warning, now), remark },
        })
    end

    notice = deps.notices.Create({
        id = "kindred", label = "Kindred Warning", frameName = "KindredFrame", sound = "kindred", onTick = Draw,
        Sample = function()
            return { rgb = RED, icon = Icons.EVENTS.death, title = "Selene Ashwood Was Killed", detail = "Duskwood (42.5, 61.0), 5s ago",
                line = AssistText.Enemy({ name = "Vexa Gravewhisper", class = "WARLOCK", level = 60 }, 0) }
        end,
    })

    --- Opens the card for a warning.
    function window.Show(warning)
        if settings.Get("kindredWindow") ~= true then return end
        current, count = warning, count + 1
        Draw()
    end

    local E = ns.Events
    deps.bus.Subscribe(E.KINDRED_WARNING, window.Show)
    deps.bus.Subscribe(E.DATA_RESET, Hide)
    deps.bus.Subscribe(E.SETTING_CHANGED, function(setting)
        if setting == "kindredWindow" or setting == "shareKindred" then Hide() end
    end)

    return window
end
