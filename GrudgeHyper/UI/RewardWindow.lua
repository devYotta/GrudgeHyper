-- GrudgeHyper UI/RewardWindow.lua
-- Tells a winner about their reward and asks whether they were paid. It comes back every 3 days until they were.
local _, ns = ...

local L = ns.L
local Theme, Icons = ns.Theme, ns.Icons
local GOLD = { 0.96, 0.72, 0.26 }
local LOGIN_DELAY = 10

--- deps: notices, rewards, clock, bus
function ns.CreateRewardWindow(deps)
    local rewards, clock, bus = deps.rewards, deps.clock, deps.bus
    local window, notice = {}, nil

    local function Content(question)
        local month = Theme.MonthName(question.month)
        local function Choose(isPaid)
            return function()
                notice.Hide()
                if isPaid == nil then rewards.Postpone(question) else rewards.Answer(question, isPaid) end
            end
        end
        return {
            key = question.month .. question.place, rgb = GOLD, icon = Icons.GUILD_PAGES.rewards,
            title = L("Guild Reward: %dg", question.gold),
            line = L("You finished %s in %s", Theme.Ordinal(question.place), month), detail = L("Have you been paid?"),
            tip = { L("Guild Reward"), L("You finished %s in %s and won %dg.", Theme.Ordinal(question.place), month, question.gold),
                L("Your guild master pays this reward.") },
            actions = {
                { label = L("Yes, I Was Paid"), icon = Icons.ACTIONS.accept, isWanted = true, run = Choose(true) },
                { label = L("Not Yet"), icon = Icons.ACTIONS.decline, isWanted = true, tip = L("Your guild master is told, and you are asked again in 3 days."), run = Choose(false) },
            },
            closeLabel = L("Ask Me Later"), onClose = Choose(nil),
        }
    end

    notice = deps.notices.Create({
        group = "action", label = L("Guild Reward"), frameName = "RewardFrame", sound = "reward", soundSetting = "popupSound", isCalm = true,
        Sample = function() return Content({ month = "2026-01", place = 1, gold = 60 }) end,
    })

    function window.Refresh()
        local question = rewards.QuestionDue()
        if question then notice.Show(Content(question)) else notice.Hide() end
    end

    bus.Subscribe(ns.Events.GUILD_DATA_CHANGED, window.Refresh)
    bus.Subscribe(ns.Events.WORLD_ENTERED, function() clock.After(LOGIN_DELAY, window.Refresh) end)
    bus.Subscribe(ns.Events.SETTING_CHANGED, function(setting)
        if setting == "shareGuild" then window.Refresh() end
    end)

    return window
end
