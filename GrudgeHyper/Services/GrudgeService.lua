-- GrudgeHyper Services/GrudgeService.lua
-- The Grudge List. Entries are only ever added, edited or removed by an explicit user action, and only
-- players of the opposing faction can be added.
local _, ns = ...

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
            return false, string.format("%s is on your side (%s). Only enemy players can go on the Grudge List.",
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
        log.Print(string.format(isNew and "%s is now on your Grudge List" or "Updated your grudge against %s",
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
        log.Printf("%s is off your Grudge List.", identity.Display(identity.DisplayKey(entry), entry.name, entry.realm))
    end

    --- /grudge "message" or /ghyper add "message" on the current target.
    function grudges.AddTarget(message)
        if not units.Exists("target") then
            log.Printf("You have no target. Target an enemy player, then type %s \"note\".", ns.ADD_COMMAND)
            return
        end
        if not units.IsPlayer("target") then
            log.Print("Your target isn't a player.")
            return
        end
        local key, name, realm = units.PlayerKey("target")
        if not key then
            log.Print("The game won't let addons read this player right now. Try again later.")
            return
        end
        local class, level, faction = units.Metadata("target")
        if not units.Allegiance(faction) and not players.FindGrudge(key, name, realm) then
            log.Print("Couldn't tell which faction your target is on. Only enemy players can go on the Grudge List.")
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

    return grudges
end
