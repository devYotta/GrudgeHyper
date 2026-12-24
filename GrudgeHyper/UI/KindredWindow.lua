-- GrudgeHyper UI/KindredWindow.lua
-- A card for every death warning of a nearby player. It closes by itself, and a newer warning of the same player takes
-- its place.
local _, ns = ...

local L = ns.L
local AssistText, Icons = ns.AssistText, ns.Icons
local SHOW_SECONDS = 20
local RED = { 0.94, 0.34, 0.24 }

--- deps: notices, calendar, settings, bus
function ns.CreateKindredWindow(deps)
    local settings = deps.settings
    local shown = {} -- caller -> warning
    local window, notice = {}, nil

    local function HideAll()
        shown = {}
        notice.Hide()
    end

    local function Draw(caller)
        local now, warning = deps.calendar.Now(), shown[caller]
        if not warning then return end
        local function Close()
            shown[caller] = nil
            notice.Hide(caller)
        end
        local title = L("%s Was Killed", warning.caller)
        local remark = warning.isGrudge and L("This enemy is on your Grudge List.") or nil
        notice.Show({
            id = caller, key = warning, rgb = RED, icon = Icons.EVENTS.death, title = title, line = AssistText.EnemyOf(warning),
            detail = AssistText.Spot(warning, now) .. (warning.isGrudge and L("  |cffffc864Grudge|r") or ""),
            seconds = SHOW_SECONDS, isUrgent = true, closeLabel = L("Dismiss"), onClose = Close, onExpire = Close,
            tip = { title, L("By %s", AssistText.EnemyOf(warning)), AssistText.Death(warning, now), remark },
        })
    end

    local function Refresh()
        for caller in pairs(shown) do Draw(caller) end
    end

    notice = deps.notices.Create({
        group = "warning", label = L("Kindred Warning"), frameName = "KindredFrame", sound = "kindred", onTick = Refresh,
        Sample = function()
            return { rgb = RED, icon = Icons.EVENTS.death, title = L("%s Was Killed", "Selene Ashwood"), detail = "Duskwood (42.5, 61.0), " .. ns.Theme.Ago(5),
                line = AssistText.Enemy({ name = "Vexa Gravewhisper", class = "WARLOCK", level = 60 }, 0) }
        end,
    })

    --- Opens a card for a warning.
    function window.Show(warning)
        if settings.Get("kindredWindow") ~= true then return end
        shown[warning.caller] = warning
        Draw(warning.caller)
    end

    local E = ns.Events
    deps.bus.Subscribe(E.KINDRED_WARNING, window.Show)
    deps.bus.Subscribe(E.DATA_RESET, HideAll)
    deps.bus.Subscribe(E.SETTING_CHANGED, function(setting)
        if setting == "kindredWindow" or setting == "shareKindred" then HideAll() end
    end)

    return window
end
