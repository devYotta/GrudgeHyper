-- GrudgeHyper Data/PlayerRepository.lua
-- The three stores keyed by player identity - grudges, kill/death tallies and recent encounters -
-- behind one shared lookup rule (identity.FindEntry).
local _, ns = ...

--- deps: database, servers, identity, settings, clock
function ns.CreatePlayerRepository(deps)
    local database, servers, identity = deps.database, deps.servers, deps.identity
    local settings, clock = deps.settings, deps.clock
    local players = {}

    function players.Grudges()
        local server = servers.Active()
        return server and server.grudgeList or {}
    end

    --- Recently inspected players (death candidates), shared by all rulesets, pruned by age.
    function players.Encounters()
        local db = database.Root()
        return db and db.manualHistory or {}
    end

    local function Tallies()
        local server = servers.Active()
        return server and server.playerTallies or {}
    end

    -- True when the same name is already known on a DIFFERENT realm.
    local function HasCompetitor(canonical)
        local name, realm = identity.SplitCanonical(canonical)
        if realm == "" then
            return false
        end
        for _, source in ipairs({ players.Grudges(), Tallies(), players.Encounters() }) do
            for key, entry in pairs(source) do
                if type(entry) == "table" then
                    local other = identity.EntryCanonical(key, entry)
                    local otherName, otherRealm = identity.SplitCanonical(other)
                    if otherName == name and otherRealm ~= "" and other ~= canonical then
                        return true
                    end
                end
            end
        end
        return false
    end

    function players.FindGrudge(rawKey, name, realm)
        return identity.FindEntry(players.Grudges(), identity.Canonical(rawKey, name, realm), HasCompetitor)
    end

    function players.FindEncounter(rawKey, name, realm)
        return identity.FindEntry(players.Encounters(), identity.Canonical(rawKey, name, realm), HasCompetitor)
    end

    local function FindTally(rawKey)
        return identity.FindEntry(Tallies(), identity.Canonical(rawKey), HasCompetitor)
    end

    function players.SaveGrudge(canonical, entry, previousKey)
        local grudges = players.Grudges()
        if previousKey and previousKey ~= canonical then
            grudges[previousKey] = nil
        end
        grudges[canonical] = entry
    end

    function players.DeleteGrudge(storageKey)
        players.Grudges()[storageKey] = nil
    end

    --- Plain copy { kills, deaths, ... }; zeros when the player is unknown.
    function players.Tally(rawKey)
        local tally = FindTally(rawKey)
        if not tally then
            return { kills = 0, deaths = 0 }
        end
        return {
            key = tally.key or rawKey, name = tally.name or rawKey, realm = tally.realm or "",
            kills = tonumber(tally.kills) or 0, deaths = tonumber(tally.deaths) or 0,
            lastKillAt = tally.lastKillAt, lastDeathAt = tally.lastDeathAt,
        }
    end

    --- field: "kills" | "deaths"
    function players.CountTally(field, rawKey, rawName, rawRealm, timestamp)
        local fullKey, name, realm = identity.Split(rawKey, rawName, rawRealm)
        local canonical = string.lower(fullKey)
        if not identity.IsUsable(canonical) then
            return
        end
        local tally, storageKey = FindTally(fullKey)
        tally = tally or { key = fullKey, name = name, realm = realm, kills = 0, deaths = 0 }
        if not tally.key or tally.key == "" or realm ~= "" then
            tally.key = fullKey
        end
        if name ~= "" then tally.name = name end
        if realm ~= "" then tally.realm = realm end
        tally[field] = (tonumber(tally[field]) or 0) + 1
        tally[field == "kills" and "lastKillAt" or "lastDeathAt"] = timestamp
        Tallies()[storageKey or canonical] = tally
    end

    --- All tallies of the active ruleset, for read-only iteration.
    function players.AllTallies()
        return Tallies()
    end

    --- canonical -> confirmed deaths. Build once per refresh and pass around as a cache.
    function players.DeathCounts()
        local counts = {}
        for key, tally in pairs(Tallies()) do
            local deaths = type(tally) == "table" and tonumber(tally.deaths) or 0
            if deaths > 0 then
                local canonical = identity.Canonical(key, tally.name, tally.realm)
                if canonical ~= "" then
                    counts[canonical] = math.max(counts[canonical] or 0, deaths)
                end
            end
        end
        return counts
    end

    -- Keeps the most recently seen players when the list exceeds its cap.
    local function EnforceEncounterCap()
        local encounters, list = players.Encounters(), {}
        for key, entry in pairs(encounters) do
            if type(entry) == "table" then
                list[#list + 1] = { key = key, lastSeen = tonumber(entry.lastSeen) or 0 }
            else
                encounters[key] = nil
            end
        end
        local cap = settings.Number("maxManualHistory")
        if #list <= cap then
            return
        end
        table.sort(list, function(a, b) return a.lastSeen > b.lastSeen end)
        for i = cap + 1, #list do
            encounters[list[i].key] = nil
        end
    end

    function players.SaveEncounter(storageKey, entry)
        players.Encounters()[storageKey] = entry
        EnforceEncounterCap()
    end

    --- Enemies seen within `seconds` as { key, entry }: those the user targeted or hovered, the latest first, then at most
    --- `maxPlates` of whom only the nameplate was seen, within `plateSeconds`.
    function players.RecentEncounters(now, seconds, plateSeconds, maxPlates)
        local list, count = {}, 0
        for key, entry in pairs(players.Encounters()) do
            local isPlate = type(entry) == "table" and entry.lastSource == ns.NAMEPLATE_SOURCE
            if type(entry) == "table" and entry.isPlayer ~= false
                and now - (tonumber(entry.lastSeen) or 0) <= (isPlate and plateSeconds or seconds) then
                list[#list + 1] = { key = key, entry = entry, isPlate = isPlate }
            end
        end
        table.sort(list, function(a, b)
            if a.isPlate ~= b.isPlate then return b.isPlate end
            local seenA, seenB = tonumber(a.entry.lastSeen) or 0, tonumber(b.entry.lastSeen) or 0
            if seenA ~= seenB then return seenA > seenB end
            return tostring(a.key) < tostring(b.key)
        end)
        for i = 1, #list do
            if list[i].isPlate then
                count = count + 1
                if count > maxPlates then list[i] = nil end
            end
        end
        return list
    end

    function players.PruneEncounters()
        if not database.IsOpen() then
            return
        end
        local encounters, now = players.Encounters(), clock.Now()
        local retention = settings.Number("historyRetentionSeconds")
        for key, entry in pairs(encounters) do
            if type(entry) ~= "table" or now - (tonumber(entry.lastSeen) or 0) > retention then
                encounters[key] = nil
            end
        end
        EnforceEncounterCap()
    end

    function players.ClearEncounters()
        local db = database.Root()
        if db then db.manualHistory = {} end
    end

    return players
end
