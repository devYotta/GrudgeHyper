-- GrudgeHyper UI/Toast.lua
-- Pop-ups for rank-ups, achievements, challenges and new debts, one after the other. They never take mouse clicks.
local _, ns = ...

local L = ns.L
local Icons = ns.Icons
local SHOW_SECONDS, MAX_POPUPS = 4.5, 10
local DEFAULT_RGB = { 0.94, 0.76, 0.29 }
local KINDS = { -- icon of each kind; a rank has its own emblem
    achievement = Icons.MEDAL.unlocked, challenge = Icons.CHALLENGE.done, debt = Icons.CARDS.debts, pact = Icons.BLOODBOUND_PAGES.pact,
}

--- deps: notices, settings, clock, bus, log
function ns.CreateToast(deps)
    local settings, bus = deps.settings, deps.bus
    local toast, count = {}, 0

    local notice = deps.notices.Create({
        group = "popup", label = L("Achievement"), frameName = "Toast", sound = "triumph", soundSetting = "popupSound", isCalm = true, isPassive = true,
        Sample = function()
            return { rgb = DEFAULT_RGB, icon = KINDS.achievement, title = L("Achievement Unlocked"), line = L("Pop-ups look like this.") }
        end,
    })

    local function Add(title, text, rgb, kind, rankId)
        if not deps.clock.HasTimers() or notice.Count() >= MAX_POPUPS then return end
        count = count + 1
        notice.Show({
            id = count, key = count, title = tostring(title), line = tostring(text), rgb = rgb or DEFAULT_RGB, seconds = SHOW_SECONDS,
            icon = kind == "rank" and Icons.Rank(rankId) or KINDS[kind] or ns.Assets.ADDON_ICON,
            isSilent = kind == nil or kind == "debt", -- a new debt comes with a death, which has its own sound
        })
    end

    --- kind: a key of KINDS, or "rank" with the rank's ID. Without a kind it is silent and shows the addon's icon.
    function toast.Show(title, ...)
        if settings.Get("vhNotifications") then Add(title, ...) else deps.log.Trace("pop-up not shown, they are off: %s", deps.log.Text(title)) end
    end

    bus.Subscribe(ns.Events.TOAST, toast.Show)
    return toast
end
