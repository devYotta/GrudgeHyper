-- GrudgeHyper UI/Toast.lua
-- One pop-up at a time (rank-ups, achievements, challenges, new debts). It never takes mouse clicks.
local _, ns = ...

local Icons = ns.Icons
local SHOW_SECONDS, GAP_SECONDS, MAX_QUEUED = 4.5, 0.25, 5
local DEFAULT_RGB = { 0.94, 0.76, 0.29 }
local KINDS = { -- icon of each kind; a rank has its own emblem
    achievement = Icons.MEDAL.unlocked, challenge = Icons.CHALLENGE.done, debt = Icons.CARDS.debts, pact = Icons.BLOODBOUND_PAGES.pact,
}

--- deps: notices, settings, clock, bus
function ns.CreateToast(deps)
    local settings, clock, bus = deps.settings, deps.clock, deps.bus
    local queue, busy, count = {}, false, 0
    local toast = {}

    local notice = deps.notices.Create({
        id = "popup", label = "Pop-ups", frameName = "Toast", sound = "triumph", soundSetting = "popupSound", isCalm = true, isPassive = true,
        Sample = function()
            return { rgb = DEFAULT_RGB, icon = KINDS.achievement, title = "Achievement Unlocked", line = "Pop-ups look like this." }
        end,
    })

    local function ShowNext()
        local item = table.remove(queue, 1)
        busy = item ~= nil
        if not item then return end
        item.onExpire = function() clock.After(GAP_SECONDS, ShowNext) end
        notice.Show(item)
    end

    --- kind: a key of KINDS, or "rank" with the rank's ID. Without a kind it is silent and shows the addon's icon.
    function toast.Show(title, text, rgb, kind, rankId)
        if not settings.Get("vhNotifications") or not clock.HasTimers() or #queue >= MAX_QUEUED then
            return
        end
        count = count + 1
        queue[#queue + 1] = {
            key = count, title = tostring(title), line = tostring(text), rgb = rgb or DEFAULT_RGB, seconds = SHOW_SECONDS,
            icon = kind == "rank" and Icons.Rank(rankId) or KINDS[kind] or ns.Assets.ADDON_ICON,
            isSilent = kind == nil or kind == "debt", -- a new debt comes with a death, which has its own sound
        }
        if not busy then
            ShowNext()
        end
    end

    bus.Subscribe(ns.Events.TOAST, toast.Show)
    return toast
end
