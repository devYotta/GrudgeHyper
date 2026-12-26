-- GrudgeHyper App/GameEvents.lua
-- The boundary between WoW and the addon: the only place that listens to game events. Each event is
-- translated into one or two service calls; what happens next travels on the internal bus.
local _, ns = ...

local KINDRED_SECONDS = 10 -- how often the addon looks for players nearby
local NEARBY_SECONDS = 5   -- the same for enemies with a nameplate, and for the user's corpse

--- Plumbing: one frame, guarded registration, isolated handlers. deps: log
function ns.CreateGameEvents(deps)
    local log = deps.log
    local frame = CreateFrame("Frame")
    local handlers, received = {}, {}
    local gameEvents = {}

    frame:SetScript("OnEvent", function(_, event, ...)
        received[event] = (received[event] or 0) + 1
        local ok, err = ns.Try(handlers[event], ...)
        if not ok then
            log.ReportError("Event " .. event, err)
        end
    end)

    --- Events this client does not know are skipped. Returns whether the event is registered.
    function gameEvents.On(event, handler)
        local ok = pcall(frame.RegisterEvent, frame, event)
        if ok then
            handlers[event] = handler
        end
        return ok
    end

    --- registered, number received this session (for /ghyper debug)
    function gameEvents.Status(event)
        return handlers[event] ~= nil, received[event] or 0
    end

    return gameEvents
end

--- deps: gameEvents, maintenance, rulesets, encounters, kills, deaths, fights, players, servers, units,
---       layers, environment, sounds, minimap, messages, profiles, guildSync, guildHistory, moderation, rewards, kindred,
---       pactSync, pactTargets, suggestions, nearby, corpse, profilePanel, networkTest, recorder, safeApi, database, clock, bus, log
function ns.CreateEventRouter(deps)
    local on = deps.gameEvents.On
    local maintenance, rulesets, encounters = deps.maintenance, deps.rulesets, deps.encounters
    local kills, deaths, players = deps.kills, deps.deaths, deps.players
    local servers, units, layers, environment = deps.servers, deps.units, deps.layers, deps.environment
    local fights = deps.fights
    local sounds, minimap, database = deps.sounds, deps.minimap, deps.database
    local messages, profiles, profilePanel = deps.messages, deps.profiles, deps.profilePanel
    local clock, bus, log = deps.clock, deps.bus, deps.log
    local E = ns.Events

    -- Lifecycle ------------------------------------------------------------------------------------

    local function Initialize()
        if database.IsOpen() then
            return
        end
        maintenance.Open()
        minimap.Create()
        clock.Every(60, players.PruneEncounters)
    end

    on("ADDON_LOADED", function(loadedName)
        if loadedName == ns.addonName then
            Initialize()
        elseif loadedName == "Blizzard_InspectUI" then
            profilePanel.AttachToInspect()
        end
    end)

    on("PLAYER_LOGIN", function()
        units.RefreshPlayerFaction()
        Initialize() -- only if ADDON_LOADED was missed
        environment.RefreshZone()
        rulesets.OnLogin()
        bus.Publish(E.TARGET_STALE)
        log.Print(ns.L("Version %s loaded for %s (%s). Type /ghyper to open it, or %s \"note\" to mark your target.",
            ns.VERSION, servers.OwnCharacterName(), servers.ActiveKey(), ns.ADD_COMMAND))
        deps.recorder.Resume()
        messages.Start()
        deps.networkTest.ShowNotice()
        profiles.ShowNotice()
        deps.kindred.ShowNotice()
        clock.Every(KINDRED_SECONDS, deps.kindred.Tick)
        clock.Every(NEARBY_SECONDS, deps.nearby.Tick)
        clock.Every(NEARBY_SECONDS, deps.corpse.Tick)
        -- A random moment, so a guild that logs in together does not send everything at once.
        local function TickGuild()
            deps.guildSync.Tick()
            deps.guildHistory.Tick()
            deps.moderation.Tick()
            deps.rewards.Tick()
        end
        clock.After(5 + math.random() * 15, TickGuild)
        clock.Every(60, TickGuild)
        local function TickPact()
            deps.pactSync.Tick()
            deps.pactTargets.Tick()
        end
        clock.After(8 + math.random() * 10, TickPact)
        clock.Every(60, TickPact)
        profilePanel.AttachToInspect() -- only if the inspect window was loaded before this addon
    end)

    local function LogPlace(why)
        local zone = environment.Zone()
        log.Allow(zone)
        log.Allow(zone:match("^[^/]+") or zone)
        log.Trace("place (%s): %s", why, zone)
    end
    for _, ruleset in ipairs(ns.Rulesets.ALL) do log.Allow(ruleset) end

    on("PLAYER_ENTERING_WORLD", function()
        units.RefreshPlayerFaction()
        environment.RefreshZone()
        rulesets.RegisterCharacter()
        LogPlace("loading screen")
        bus.Publish(E.WORLD_ENTERED)
    end)

    on("PLAYER_LOGOUT", function()
        players.PruneEncounters()
        sounds.Stop()
    end)

    -- Player and world state -----------------------------------------------------------------------

    for _, event in ipairs({ "ZONE_CHANGED", "ZONE_CHANGED_INDOORS" }) do
        on(event, environment.RefreshZone)
    end
    on("ZONE_CHANGED_NEW_AREA", function()
        layers.Forget()
        environment.RefreshZone()
        LogPlace("new zone")
    end)
    on("PLAYER_LEVEL_UP", rulesets.RegisterCharacter)
    on("PLAYER_REGEN_DISABLED", function()
        log.Detail("combat starts, layer=%s", layers.Current())
        fights.OnCombatStart()
    end)
    on("PLAYER_REGEN_ENABLED", function()
        log.Detail("combat ends")
        fights.OnCombatEnd()
    end)
    -- The chat only says that an addon was blocked. The log tells which function.
    for _, event in ipairs({ "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN" }) do
        on(event, function(name, action)
            if deps.safeApi.ToString(name) == ns.addonName then log.Trace("ERROR %s: the game refused %s", event, action) end
        end)
    end
    on("UI_SCALE_CHANGED", minimap.UpdatePosition)

    local pauseReason
    for _, event in ipairs({
        "ADDON_RESTRICTION_STATE_CHANGED", "PVP_MATCH_ACTIVE", "PVP_MATCH_INACTIVE", "PLAYER_JOINED_PVP_MATCH",
    }) do
        on(event, function()
            local reason = environment.PauseReason()
            if reason ~= pauseReason then
                pauseReason = reason
                log.Trace("logging state changed (%s): %s", event, reason and ("PAUSED - " .. log.Text(reason)) or "active")
                bus.Publish(E.LOGGING_STATE_CHANGED, reason)
            end
        end)
    end

    -- Encounters, kills and deaths -----------------------------------------------------------------

    on("PLAYER_TARGET_CHANGED", function()
        layers.Observe("target")
        if database.IsOpen() then
            encounters.Track("target", "Manual Target")
            bus.Publish(E.TARGET_CHANGED)
        end
    end)
    on("UPDATE_MOUSEOVER_UNIT", function()
        layers.Observe("mouseover")
        encounters.OnMouseover()
    end)
    on("PARTY_KILL", kills.OnPartyKill)
    on("CHAT_MSG_COMBAT_HOSTILE_DEATH", kills.OnSlainMessage)
    on("CHAT_MSG_COMBAT_HONOR_GAIN", kills.OnHonorMessage)
    on("PLAYER_PVP_KILLS_CHANGED", kills.OnKillCounterChanged)
    on("PLAYER_DEAD", function()
        deps.corpse.OnPlayerDead() -- first: it needs the place of death
        deaths.OnPlayerDead()
    end)
    on("NAME_PLATE_UNIT_ADDED", deps.nearby.OnPlate)
    on("NAME_PLATE_UNIT_REMOVED", deps.nearby.OffPlate)

    -- Other players with the addon --------------------------------------------------------------------

    on("CHAT_MSG_ADDON", messages.OnMessage)
    -- Only the name is used, to suggest it when inviting to a pact.
    for _, event in ipairs({ "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM" }) do
        on(event, function(_, name) deps.suggestions.OnWhisper(name) end)
    end

    return { Initialize = Initialize }
end
