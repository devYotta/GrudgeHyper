-- GrudgeHyper Services/GrudgeService.lua
-- The Grudge List. Entries are only ever added, edited or removed by an explicit user action, and only
-- players of the opposing faction can be added.
local _, ns = ...

local L = ns.L

--- deps: database, players, identity, units, environment, encounters, settings, safeApi, clock, bus, log
function ns.CreateGrudgeService(deps)
    local database, players, identity = deps.database, deps.players, deps.identity
    local units, environment, encounters = deps.units, deps.environment, deps.encounters
    local settings, api, clock, bus, log = deps.settings, deps.safeApi, deps.clock, deps.bus, deps.log
    local grudges = {}

    grudges.Find = players.FindGrudge
    grudges.All = players.Grudges

    local function AppendNote(entry, text, zone, now)
        entry.note = text
        entry.notes = type(entry.notes) == "table" and entry.notes or {}
        ns.Util.PushCapped(entry.notes, { text = text, timestamp = now, zone = zone or environment.Zone() },
            settings.Number("maxGrudgeNotes"))
    end

    --- true, or false and the reason. Existing entries can always be edited. A record without a faction
    --- is accepted: only opposing players are recorded in the first place.
    function grudges.CanAdd(info)
        local key = identity.DisplayKey(info)
        if players.FindGrudge(key, info.name, info.realm) then
            return true
        end
        local encounter = not info.faction and players.FindEncounter(key, info.name, info.realm) or nil
        local faction = api.ToString(info.faction) or (encounter and encounter.faction)
        if units.Allegiance(faction) == "own" then
            return false, L("%s is on your side (%s). Only enemy players can go on the Grudge List.",
                identity.Display(key, info.name, info.realm), faction)
        end
        return true
    end

    --- info: { displayKey|key, name, realm, class, level, zone, guild, faction }. Adds, or updates an entry.
    function grudges.Add(info, note)
        if not database.IsOpen() or type(info) ~= "table" then
            return false
        end
        local fullKey, name, realm = identity.Split(identity.DisplayKey(info), info.name, info.realm)
        local canonical = string.lower(fullKey)
        if not identity.IsUsable(canonical) then
            return false
        end
        local allowed, reason = grudges.CanAdd(info)
        if not allowed then
            log.Print(reason)
            return false
        end
        local now = clock.Now()
        local entry, previousKey = players.FindGrudge(canonical, name, realm)
        local isNew = entry == nil
        entry = entry or { addedAt = now, notes = {} }
        entry.key, entry.displayKey, entry.name = canonical, fullKey, name
        entry.realm = realm
        local class, level, zone = api.ToString(info.class), api.ToNumber(info.level), api.ToString(info.zone)
        entry.class = (class and class ~= "Unknown") and class or entry.class or "Unknown"
        entry.level = (level and level > 0) and level or entry.level
        entry.zone = (zone and zone ~= "") and zone or entry.zone
        entry.guild = api.ToString(info.guild) or entry.guild
        entry.faction = api.ToString(info.faction) or entry.faction
        entry.updatedAt = now
        local text = identity.Trim(note)
        if text ~= "" then
            AppendNote(entry, text, zone, now)
        end
        entry.note = entry.note or ""
        players.SaveGrudge(canonical, entry, previousKey)

        bus.Publish(ns.Events.GRUDGE_CHANGED, "added", canonical)
        log.Print(L.Format(isNew and L("%s is now on your Grudge List") or L("Updated your grudge against %s"),
            identity.Display(fullKey, name, realm))
            .. (text ~= "" and (": \"" .. text .. "\"") or "."))
        return true
    end

    function grudges.Remove(key)
        local entry, storageKey = players.FindGrudge(key)
        if not entry then
            return
        end
        players.DeleteGrudge(storageKey)
        bus.Publish(ns.Events.GRUDGE_CHANGED, "removed", storageKey)
        log.Print(L("%s is off your Grudge List.", identity.Display(identity.DisplayKey(entry), entry.name, entry.realm)))
    end

    --- /grudge "message" or /ghyper add "message" on the current target.
    function grudges.AddTarget(message)
        if not units.Exists("target") then
            log.Print(L("You have no target. Target an enemy player, then type %s \"note\".", ns.ADD_COMMAND))
            return
        end
        if not units.IsPlayer("target") then
            log.Print(L("Your target isn't a player."))
            return
        end
        local key, name, realm = units.PlayerKey("target")
        if not key then
            log.Print(L("The game won't let addons read this player right now. Try again later."))
            return
        end
        local class, level, faction = units.Metadata("target")
        if not units.Allegiance(faction) and not players.FindGrudge(key, name, realm) then
            log.Print(L("Couldn't tell which faction your target is on. Only enemy players can go on the Grudge List."))
            return
        end
        local text = identity.Trim(message)
        local added = grudges.Add({
            displayKey = key, name = name, realm = realm, class = class, level = level, zone = environment.Zone(),
            guild = units.Guild("target"), faction = faction,
        }, text:match('^"(.-)"$') or text)
        if not added then
            return
        end
        -- Marking a player is a deliberate interaction: they are a death candidate from now on.
        encounters.Track("target", "Manual Target")
    end

    -- Sightings ------------------------------------------------------------------------------------

    local function Saw(key, name, realm, zone)
        local entry = database.IsOpen() and players.FindGrudge(key, name, realm)
        if entry then entry.seenAt, entry.seenZone = clock.Now(), zone or environment.Zone() end
    end

    -- Entries of earlier versions only tell when the user last fought them, or listed them.
    local function LastSeen(entry)
        local seenAt = tonumber(entry.seenAt) or 0
        local tally = players.Tally(identity.DisplayKey(entry))
        local otherwise = math.max(tonumber(tally.lastKillAt) or 0, tonumber(tally.lastDeathAt) or 0, tonumber(entry.addedAt) or 0)
        if seenAt >= otherwise then return seenAt, entry.seenZone or entry.zone end
        return otherwise, entry.zone
    end

    --- The players on the list the user saw last: { key, entry, at, zone }, the latest first. There is no age limit.
    function grudges.LastSeen(count)
        local list = {}
        for key, entry in pairs(players.Grudges()) do
            if type(entry) == "table" then
                local at, zone = LastSeen(entry)
                if at > 0 then list[#list + 1] = { key = key, entry = entry, at = at, zone = zone } end
            end
        end
        table.sort(list, function(a, b)
            if a.at ~= b.at then return a.at > b.at end
            return a.key < b.key
        end)
        for i = #list, count + 1, -1 do list[i] = nil end
        return list
    end

    local E = ns.Events
    bus.Subscribe(E.ENCOUNTERS_CHANGED, function(entry) Saw(entry.displayKey, entry.name, entry.realm, entry.zone) end)
    bus.Subscribe(E.ENEMY_SEEN, function(unit)
        local key, name, realm = units.PlayerKey(unit)
        if key then Saw(key, name, realm) end
    end)
    bus.Subscribe(E.KILL_RECORDED, function(kill) Saw(kill.victim, nil, nil, kill.zone) end)
    bus.Subscribe(E.DEATH_RECORDED, function(death)
        for _, player in ipairs(death.players) do
            if player.recapConfirmed then Saw(player.displayKey, player.name, player.realm, death.zone) end
        end
    end)

    return grudges
end
