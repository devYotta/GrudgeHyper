-- GrudgeHyper Services/EncounterService.lua
-- Remembers opposing players the user targeted or hovered, or whose nameplate the game showed. They become death
-- candidates and let a later kill signal be tied to a real player.
local _, ns = ...

local MAX_CACHED_GUIDS = 300
local PLATE_SECONDS = 30 -- how often an enemy who stays in view is read again in full

ns.NAMEPLATE_SOURCE = "Nameplate"

--- deps: players, identity, units, layers, environment, settings, clock, bus, log
function ns.CreateEncounterService(deps)
    local players, identity, units = deps.players, deps.identity, deps.units
    local layers, environment, settings, clock = deps.layers, deps.environment, deps.settings, deps.clock
    local bus, log = deps.bus, deps.log
    local guidToKey, guidOrder = {}, {} -- session only, never saved
    local readAt = {} -- storage key -> when the enemy was last read in full
    local pendingToken, pendingTimer
    local encounters = {}

    local function CacheGUID(unit, fullKey)
        local guid = units.GUID(unit)
        if not guid then
            return
        end
        if not guidToKey[guid] then
            guidOrder[#guidOrder + 1] = guid
            if #guidOrder > MAX_CACHED_GUIDS then
                guidToKey[table.remove(guidOrder, 1)] = nil
            end
        end
        guidToKey[guid] = fullKey
    end

    --- Identity of a recently inspected player, even after the target changed.
    function encounters.KeyForGUID(guid)
        return guidToKey[guid]
    end

    --- A grudged player is tracked by definition, even when hostility checks are inconclusive.
    function encounters.IsGrudgedUnit(unit)
        if not units.IsPlayer(unit) then
            return false
        end
        local key, name, realm = units.PlayerKey(unit)
        return key ~= nil and players.FindGrudge(key, name, realm) ~= nil
    end

    function encounters.IsTrackable(unit)
        return units.IsOpposingPlayer(unit) or encounters.IsGrudgedUnit(unit)
    end

    --- Records the unit as a recent encounter. Returns the entry, or nil when it does not qualify.
    function encounters.Track(unit, source)
        local function Skip(...)
            if unit == "target" then log.Trace(...) end
            return nil
        end
        local pauseReason = environment.PauseReason()
        if pauseReason then
            return Skip("target not logged: logging paused (%s)", log.Text(pauseReason))
        end
        if not units.IsPlayer(unit) then
            return nil
        end
        local key, name, realm = units.PlayerKey(unit)
        if not key then
            return Skip("target not logged: player identity is restricted or unreadable")
        end
        local grudged = players.FindGrudge(key, name, realm) ~= nil
        if not grudged and not units.IsOpposingPlayer(unit) then
            return Skip("target not logged: a player, but not recognized as an enemy (faction=%s, war with them=%s)", units.IsOwnFaction(unit) and "own" or "other or unknown", units.IsOpposingPlayer(unit))
        end

        local now = clock.Now()
        local class, level, faction, isSkull = units.Metadata(unit)
        local entry, storageKey = players.FindEncounter(key, name, realm)
        storageKey = storageKey or identity.Canonical(key, name, realm)
        entry = entry or { firstSeen = now }
        entry.key = storageKey
        entry.displayKey = key
        entry.name = name
        entry.realm = realm or entry.realm or ""
        entry.isPlayer = true
        entry.class = class or entry.class or "Unknown"
        entry.level = level or entry.level
        entry.isSkull = isSkull or (not level and entry.isSkull) or nil
        entry.faction = faction or entry.faction
        entry.guild = units.Guild(unit) or entry.guild
        entry.layerId = layers.Current()
        entry.zone = environment.Zone()
        entry.lastSeen = now
        -- A nameplate tells less than what the user did, so it never replaces that.
        if source ~= ns.NAMEPLATE_SOURCE or not entry.lastSource then entry.lastSource = source or "Manual" end
        readAt[storageKey] = now
        players.SaveEncounter(storageKey, entry)
        CacheGUID(unit, key)

        if unit == "target" then
            log.Trace("target logged as death candidate: %s (on Grudge List=%s, source=%s)", log.Name(key), grudged, source)
        end
        if unit ~= "target" then log.Detail("enemy seen: %s (%s, on Grudge List=%s)", log.Name(key), source, grudged) end
        bus.Publish(ns.Events.ENCOUNTERS_CHANGED, entry)
        return entry
    end

    -- Every few seconds for each enemy in view, so most of the time only the moment is noted.
    local function OnPlate(unit)
        if environment.IsPaused() then return end
        local key, name, realm = units.PlayerKey(unit)
        if not key then return end
        local entry, storageKey = players.FindEncounter(key, name, realm)
        local now = clock.Now()
        if entry and now - (readAt[storageKey] or 0) < PLATE_SECONDS then
            entry.lastSeen = now
        else
            encounters.Track(unit, ns.NAMEPLATE_SOURCE)
        end
    end

    -- Something stable that tells two hovered players apart.
    local function MouseoverToken()
        if not units.IsPlayer("mouseover") then
            return nil
        end
        return units.GUID("mouseover") or units.PlayerKey("mouseover")
    end

    --- Debounced: only a player still under the cursor after the delay is recorded.
    function encounters.OnMouseover()
        local token = MouseoverToken()
        if pendingTimer then
            if token ~= nil and token == pendingToken then
                return -- already waiting for this player
            end
            pendingTimer.Cancel()
            pendingTimer = nil
        end
        pendingToken = token
        if not token then
            return
        end
        local function Settle()
            pendingTimer = nil
            if MouseoverToken() == token then
                encounters.Track("mouseover", "Mouseover")
                bus.Publish(ns.Events.MOUSEOVER_SETTLED)
            end
        end
        if clock.HasTimers() then
            pendingTimer = clock.After(settings.Number("mouseoverDebounceSeconds"), Settle)
        else
            Settle()
        end
    end

    bus.Subscribe(ns.Events.ENEMY_SEEN, OnPlate)
    bus.Subscribe(ns.Events.DATA_RESET, function()
        readAt = {}
        if pendingTimer then pendingTimer.Cancel() end
        pendingTimer, pendingToken = nil, nil
    end)

    return encounters
end
