-- GrudgeHyper Core/EventBus.lua
-- Minimal publish/subscribe used for INTERNAL state changes. WoW game events never travel on it
-- directly: App/GameEvents.lua translates them into service calls, and services publish the result.
local _, ns = ...

-- Closed list of internal events. Using a name that is not listed is an error, so typos fail loudly.
ns.Events = {
    KILL_RECORDED = "KILL_RECORDED",                 -- killRecord, sourceTag
    KILL_DETAILED = "KILL_DETAILED",                 -- killRecord: the details of its fight are known now
    KILL_DUPLICATE = "KILL_DUPLICATE",               -- existingKillRecord, sourceTag
    DEATH_RECORDED = "DEATH_RECORDED",               -- deathRecord
    DEATH_IDENTIFIED = "DEATH_IDENTIFIED",           -- deathRecord: one more of its attackers is known now
    GRUDGE_CHANGED = "GRUDGE_CHANGED",               -- "added" | "removed", canonicalKey
    ENCOUNTERS_CHANGED = "ENCOUNTERS_CHANGED",       -- encounter entry
    MOUSEOVER_SETTLED = "MOUSEOVER_SETTLED",         -- debounced player mouseover
    TARGET_CHANGED = "TARGET_CHANGED",               -- the user selected another target
    TARGET_STALE = "TARGET_STALE",                   -- same target, displayed status may be outdated
    VENGEANCE_CHANGED = "VENGEANCE_CHANGED",
    REVENGE_TAKEN = "REVENGE_TAKEN",                 -- rivalKey: a kill settled Blood Debts
    RANK_REACHED = "RANK_REACHED",                   -- rank definition
    TOAST = "TOAST",                                 -- title, text, rgb, kind (UI/Toast.lua), rank ID
    RULESET_CHANGED = "RULESET_CHANGED",             -- rulesetKey
    SETTING_CHANGED = "SETTING_CHANGED",             -- key, value
    LOGGING_STATE_CHANGED = "LOGGING_STATE_CHANGED", -- pauseReason or nil
    LOGS_CLEARED = "LOGS_CLEARED",
    DATA_RESET = "DATA_RESET",
    WORLD_ENTERED = "WORLD_ENTERED",
    PROFILE_RECEIVED = "PROFILE_RECEIVED",           -- profile, isNew: first answer of this player
    VERSION_HEARD = "VERSION_HEARD",                 -- playerName, version: another player's addon told its version
    GUILD_DATA_CHANGED = "GUILD_DATA_CHANGED",       -- guild events were added
    GUILD_EVENT_STORED = "GUILD_EVENT_STORED",       -- event, isOwn: 3 other members stored it just now
    HUNT_STATUS_CHANGED = "HUNT_STATUS_CHANGED",     -- isOpen: can guild events be stored right now?
    GUILD_STANDINGS_CHANGED = "GUILD_STANDINGS_CHANGED", -- Vengeance Points or achievements of a guildmate changed
    GUILDS_MET_CHANGED = "GUILDS_MET_CHANGED",       -- a player told about their guild, or a search began or ended
    ASSIST_CHANGED = "ASSIST_CHANGED",               -- call or nil, isNew: a new call, or the user may call now
    PACT_CHANGED = "PACT_CHANGED",                   -- what: "members", "targets", "invitations", "online" or "ended"
    PACT_ASKED = "PACT_ASKED",                       -- { kind, id, from }: a member says that the user belongs to a pact, or that it is over
    PACT_RALLY_CHANGED = "PACT_RALLY_CHANGED",       -- like ASSIST_CHANGED, for the pact
    KINDRED_CHANGED = "KINDRED_CHANGED",             -- the players nearby, or their warnings
    KINDRED_WARNING = "KINDRED_WARNING",             -- warning: a player nearby was killed just now
    KINDRED_SAW = "KINDRED_SAW",                     -- { enemy, position, by }: a warned player saw the user's killer
    ENEMY_PLATES_CHANGED = "ENEMY_PLATES_CHANGED",   -- nameplate unit, or nil for all of them
    ENEMY_NEARBY = "ENEMY_NEARBY",                   -- { name, canonical, mark, class, level }: time for an alert
    ENEMY_SEEN = "ENEMY_SEEN",                       -- nameplate unit of any enemy player, again every few seconds
    RECORDING_CHANGED = "RECORDING_CHANGED",         -- the Log Recorder started, stopped or deleted a recording
    CORPSE_CHANGED = "CORPSE_CHANGED",               -- what is known about the user's corpse, or the time of it
}

--- deps.onError(event, err): receives every subscriber error.
function ns.CreateEventBus(deps)
    local onError = deps.onError
    local subscribers = {}
    local sequence = 0
    local bus = {}

    local function CheckEvent(event)
        if type(event) ~= "string" or ns.Events[event] == nil then
            error("unknown internal event: " .. tostring(event), 3)
        end
    end

    --- Higher priority runs first; equal priorities run in subscription order.
    --- Returns a function that removes the subscription.
    function bus.Subscribe(event, handler, priority)
        CheckEvent(event)
        if type(handler) ~= "function" then
            error("bus handler must be a function", 2)
        end
        sequence = sequence + 1
        local entry = { handler = handler, priority = priority or 0, order = sequence }
        -- Copy-on-write: a Publish that is already iterating keeps its own stable list.
        local list = { entry }
        for _, existing in ipairs(subscribers[event] or {}) do
            list[#list + 1] = existing
        end
        table.sort(list, function(a, b)
            if a.priority ~= b.priority then return a.priority > b.priority end
            return a.order < b.order
        end)
        subscribers[event] = list
        return function()
            local kept = {}
            for _, existing in ipairs(subscribers[event] or {}) do
                if existing ~= entry then kept[#kept + 1] = existing end
            end
            subscribers[event] = kept
        end
    end

    function bus.SubscribeMany(events, handler, priority)
        for _, event in ipairs(events) do
            bus.Subscribe(event, handler, priority)
        end
    end

    --- Synchronous. One failing subscriber never prevents the others, or the publisher, from finishing.
    function bus.Publish(event, ...)
        CheckEvent(event)
        for _, entry in ipairs(subscribers[event] or {}) do
            local ok, err = ns.Try(entry.handler, ...)
            if not ok and onError then
                onError(event, err)
            end
        end
    end

    return bus
end
