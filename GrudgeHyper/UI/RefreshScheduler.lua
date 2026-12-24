-- GrudgeHyper UI/RefreshScheduler.lua
-- Turns internal events into at most one redraw of the visible tab every 0.25 seconds. Hidden tabs are
-- never redrawn: switching to a tab always refreshes it.
local _, ns = ...

local INTERVAL_SECONDS = 0.25

--- deps: bus, window, view
function ns.CreateRefreshScheduler(deps)
    local bus, window, view = deps.bus, deps.window, deps.view
    local dirty, elapsed = {}, 0
    local scheduler = {}

    -- The frame is hidden (and its OnUpdate idle) unless something is waiting to be drawn.
    local frame = CreateFrame("Frame")
    frame:Hide()
    frame:SetScript("OnUpdate", function(self, delta)
        elapsed = elapsed + delta
        if elapsed < INTERVAL_SECONDS then
            return
        end
        elapsed = 0
        self:Hide()
        local pending = dirty
        dirty = {}
        if window.IsShown() then
            window.RefreshTitle()
            if pending.all or pending[view.tab] then
                window.RefreshTab()
            end
        end
    end)

    --- tabId, or "all"
    function scheduler.MarkDirty(tabId)
        dirty[tabId] = true
        frame:Show()
    end

    local E = ns.Events
    local DIRTY_TABS = {
        [E.KILL_RECORDED] = "all", [E.DEATH_RECORDED] = "all", [E.DEATH_IDENTIFIED] = "all", [E.GRUDGE_CHANGED] = "all",
        [E.RULESET_CHANGED] = "all", [E.DATA_RESET] = "all", [E.LOGS_CLEARED] = "all", [E.WORLD_ENTERED] = "all",
        [E.ENCOUNTERS_CHANGED] = "history", [E.KILL_DETAILED] = "history",
        [E.LOGGING_STATE_CHANGED] = "history", [E.VENGEANCE_CHANGED] = "vengeance",
        [E.GUILD_DATA_CHANGED] = "guild", [E.HUNT_STATUS_CHANGED] = "guild",
        [E.ASSIST_CHANGED] = "guild", [E.GUILDS_MET_CHANGED] = "guild",
        [E.GUILD_STANDINGS_CHANGED] = "guild", [E.KINDRED_CHANGED] = "bloodbound",
        [E.PACT_CHANGED] = "bloodbound", [E.PACT_RALLY_CHANGED] = "bloodbound",
    }
    for event, tabId in pairs(DIRTY_TABS) do
        bus.Subscribe(event, function() scheduler.MarkDirty(tabId) end)
    end
    -- The buttons below a dossier depend on the guild's Hunt and on the pact.
    for _, event in ipairs({ E.GUILD_DATA_CHANGED, E.PACT_CHANGED }) do
        bus.Subscribe(event, function()
            scheduler.MarkDirty("grudge")
            scheduler.MarkDirty("vengeance")
        end)
    end
    bus.Subscribe(E.SETTING_CHANGED, function(key)
        if key == "vhShowChallenges" then scheduler.MarkDirty("vengeance") end
        if key == "shareGuild" then scheduler.MarkDirty("guild") end
        if key == "shareKindred" then scheduler.MarkDirty("bloodbound") end
    end)

    return scheduler
end
