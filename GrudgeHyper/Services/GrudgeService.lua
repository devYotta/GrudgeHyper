-- GrudgeHyper Services/GrudgeService.lua
-- The Grudge List. Entries are only ever added, edited or removed by an explicit user action.
local _, ns = ...

--- deps: database, players, servers, identity, units, environment, encounters, settings, safeApi, clock, bus, log
function ns.CreateGrudgeService(deps)
    local database, players, servers, identity = deps.database, deps.players, deps.servers, deps.identity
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

    --- info: { displayKey|key, name, realm, class, level, zone }. Adds, or updates an existing entry.
    function grudges.Add(info, note)
        if not database.IsOpen() or type(info) ~= "table" then
            return false
        end
        local fullKey, name, realm = identity.Split(identity.DisplayKey(info), info.name, info.realm)
        local canonical = string.lower(fullKey)
        if not identity.IsUsable(canonical) then
            return false
        end
        local now = clock.Now()
        local entry, previousKey = players.FindGrudge(canonical, name, realm)
        entry = entry or { addedAt = now, notes = {} }
        entry.key, entry.displayKey, entry.name = canonical, fullKey, name
        entry.realm = realm
        local class, level, zone = api.ToString(info.class), api.ToNumber(info.level), api.ToString(info.zone)
        entry.class = (class and class ~= "Unknown") and class or entry.class or "Unknown"
        entry.level = (level and level > 0) and level or entry.level
        entry.zone = (zone and zone ~= "") and zone or entry.zone
        entry.updatedAt = now
        local text = identity.Trim(note)
        if text ~= "" then
            AppendNote(entry, text, zone, now)
        end
        entry.note = entry.note or ""
        players.SaveGrudge(canonical, entry, previousKey)

        bus.Publish(ns.Events.GRUDGE_CHANGED, "added", canonical)
        log.Print(string.format("Added %s to Grudge List (%s)", identity.Display(fullKey, name, realm), servers.ActiveKey())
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
        log.Printf("Removed %s from Grudge List (%s).",
            identity.Display(identity.DisplayKey(entry), entry.name, entry.realm), servers.ActiveKey())
    end

    --- /grudge "message" on the current target.
    function grudges.AddTarget(message)
        if not units.Exists("target") then
            log.Print("No target selected. Target a player first and run /grudge \"message\".")
            return
        end
        if not units.IsPlayer("target") then
            log.Print("Target is not a player.")
            return
        end
        local key, name, realm = units.PlayerKey("target")
        if not key then
            log.Print("Target player identity is currently restricted or unreadable.")
            return
        end
        local class, level = units.Metadata("target")
        local text = identity.Trim(message)
        grudges.Add({
            displayKey = key, name = name, realm = realm, class = class, level = level, zone = environment.Zone(),
        }, text:match('^"(.-)"$') or text)
        -- Marking a player is a deliberate interaction: they are a death candidate from now on.
        encounters.Track("target", "Manual Target")
    end

    return grudges
end
