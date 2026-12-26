-- GrudgeHyper Data/ServerRepository.lua
-- Per-ruleset records and the active-ruleset pointer.
local _, ns = ...

--- deps: database, identity, units (own character name, for records that predate characterFullName)
function ns.CreateServerRepository(deps)
    local database, identity, units = deps.database, deps.identity, deps.units
    local activeKey = ns.Rulesets.DEFAULT
    local checked = setmetatable({}, { __mode = "k" }) -- records that were checked since they were loaded
    local servers = {}

    --- "First Surname-RULESET": characters are filed per ruleset, not per realm.
    function servers.OwnCharacterName()
        return units.OwnFullName() .. "-" .. activeKey
    end

    --- The name of a character as shown to the user, without the ruleset.
    function servers.CharacterLabel(fullName)
        return (tostring(fullName or "?"):gsub("%-[^%-]*$", ""))
    end

    local function CharacterStat(server, character)
        local stat = server.stats.byCharacter[character]
        if type(stat) ~= "table" then
            stat = { kills = 0, deaths = 0 }
            server.stats.byCharacter[character] = stat
        end
        return stat
    end

    -- field: "kills" | "deaths"
    local function CountLifetime(server, field, character)
        local total = field == "kills" and "totalKills" or "totalDeaths"
        server.stats[total] = (tonumber(server.stats[total]) or 0) + 1
        local stat = CharacterStat(server, character)
        stat[field] = (tonumber(stat[field]) or 0) + 1
        return server.stats[total]
    end

    local function BackfillTally(server, field, stampField, rawKey, name, realm, timestamp, seen)
        local fullKey, short, parsedRealm = identity.Split(rawKey, name, realm)
        local canonical = string.lower(fullKey)
        if not identity.IsUsable(canonical) or (seen and seen[canonical]) then
            return
        end
        if seen then seen[canonical] = true end
        local tally = server.playerTallies[canonical]
            or { key = fullKey, name = short, realm = parsedRealm, kills = 0, deaths = 0 }
        tally[field] = (tonumber(tally[field]) or 0) + 1
        if (tonumber(timestamp) or 0) > (tonumber(tally[stampField]) or 0) then
            tally[stampField] = timestamp
        end
        server.playerTallies[canonical] = tally
    end

    -- Rebuilds lifetime counters and tallies from stored logs (once, after a schema 1 migration).
    local function Backfill(server)
        server.talliesBackfilled = true
        for _, kill in ipairs(server.kills) do
            if type(kill) == "table" and kill.victim and kill.victim ~= "" and kill.isPlayer ~= false then
                CountLifetime(server, "kills", kill.characterFullName or servers.OwnCharacterName())
                BackfillTally(server, "kills", "lastKillAt", kill.victim, nil, nil, kill.timestamp)
            end
        end
        for _, death in ipairs(server.deaths) do
            -- Every stored death counts; only explicitly recap-confirmed attackers get a tally.
            if type(death) == "table" then
                CountLifetime(server, "deaths", death.characterFullName or servers.OwnCharacterName())
                local seen = {}
                for _, player in ipairs(type(death.players) == "table" and death.players or {}) do
                    if type(player) == "table" and player.recapConfirmed ~= false then
                        BackfillTally(server, "deaths", "lastDeathAt",
                            player.key or identity.Display(nil, player.name, player.realm),
                            player.name, player.realm, death.timestamp, seen)
                    end
                end
            end
        end
    end

    -- Confirms and counts killers that the stored recap names but that were saved as "possible".
    -- Safe to repeat: confirmed players are skipped.
    local function ConfirmRecapKillers(server)
        for _, death in ipairs(server.deaths) do
            local named = {}
            for _, event in ipairs(type(death) == "table" and type(death.recapEvents) == "table" and death.recapEvents or {}) do
                if type(event) == "table" then named[identity.Canonical(event.sourceName)] = true end
            end
            for _, player in ipairs(type(death) == "table" and type(death.players) == "table" and death.players or {}) do
                if type(player) == "table" and player.recapConfirmed == false
                    and named[identity.Canonical(player.displayKey or player.key, player.name, player.realm)] then
                    player.recapConfirmed = true
                    player.sources = type(player.sources) == "table" and player.sources or {}
                    table.insert(player.sources, 1, "Death Recap")
                    player.source = table.concat(player.sources, ", ")
                    BackfillTally(server, "deaths", "lastDeathAt", player.displayKey or player.key,
                        player.name, player.realm, death.timestamp)
                end
            end
        end
    end

    --- Repairs stored deaths of every ruleset. Called once each time the database is opened.
    function servers.RepairDeaths()
        local db, keys = database.Root(), {}
        for key in pairs(db.servers) do keys[#keys + 1] = key end
        for _, key in ipairs(keys) do
            if ns.Rulesets.Normalize(key) == key then ConfirmRecapKillers(servers.Get(key)) end
        end
    end

    --- Record of a ruleset (created / repaired on demand), or nil while the database is closed.
    function servers.Get(key)
        local db = database.Root()
        if not db then
            return nil
        end
        -- Asked for with every lookup, so a record is only checked and repaired the first time.
        local server = type(db.servers) == "table" and db.servers[key]
        if server and checked[server] and server.talliesBackfilled then
            return server
        end
        server = ns.Schema.EnsureServer(db, ns.Rulesets.Normalize(key) or ns.Rulesets.DEFAULT)
        checked[server] = true
        if not server.talliesBackfilled then
            Backfill(server)
        end
        return server
    end

    function servers.Active()
        return servers.Get(activeKey)
    end

    function servers.ActiveKey()
        return activeKey
    end

    function servers.SetActiveKey(key)
        activeKey = ns.Rulesets.Normalize(key) or ns.Rulesets.DEFAULT
        return activeKey
    end

    --- { totalKills, totalDeaths, byCharacter } of the active ruleset.
    function servers.Stats()
        local server = servers.Active()
        return server and server.stats or { totalKills = 0, totalDeaths = 0, byCharacter = {} }
    end

    --- field: "kills" | "deaths". Returns the new lifetime total.
    function servers.CountLifetime(field, character)
        return CountLifetime(servers.Active(), field, character)
    end

    --- Characters of the active ruleset, most recently played first.
    function servers.Characters()
        local server, list = servers.Active(), {}
        for fullName, info in pairs(server and server.characters or {}) do
            if type(info) == "table" then
                list[#list + 1] = {
                    fullName = info.fullName or fullName,
                    name = info.name or fullName,
                    server = info.server or server.server,
                    class = info.class or "Unknown",
                    level = info.level or "?",
                    faction = info.faction or "",
                    lastPlayed = tonumber(info.lastPlayed) or 0,
                }
            end
        end
        table.sort(list, function(a, b) return a.lastPlayed > b.lastPlayed end)
        return list
    end

    local function RenameCharacter(value, old, new)
        for key, item in pairs(value) do
            if type(item) == "table" then
                RenameCharacter(item, old, new)
            elseif item == old and (key == "characterFullName" or key == "char") then
                value[key] = new
            end
        end
    end

    local function HasRecord(server, character)
        local stat = server.stats.byCharacter[character]
        return type(stat) == "table" and (tonumber(stat.kills) or 0) + (tonumber(stat.deaths) or 0) > 0
    end

    -- Whether a character with this first name and class is also filed under another ruleset.
    local function PlaysElsewhere(first, class)
        for key, server in pairs(database.Root().servers) do
            if key ~= activeKey and type(server) == "table" then
                for fullName, info in pairs(type(server.characters) == "table" and server.characters or {}) do
                    if type(info) == "table" and info.class == class and fullName:match("^[^ %-]+") == first then
                        return true
                    end
                end
            end
        end
        return false
    end

    local function MoveCharacter(server, old, new)
        server.characters[new] = server.characters[new] or server.characters[old]
        server.characters[new].fullName, server.characters[new].name = new, servers.CharacterLabel(new)
        server.characters[old] = nil
        local stat = server.stats.byCharacter[old]
        if type(stat) == "table" then
            local total = CharacterStat(server, new)
            total.kills = (tonumber(total.kills) or 0) + (tonumber(stat.kills) or 0)
            total.deaths = (tonumber(total.deaths) or 0) + (tonumber(stat.deaths) or 0)
            server.stats.byCharacter[old] = nil
        end
        RenameCharacter(server, old, new)
    end

    --- Moves what was filed under the first name alone to the full name of the logged-in character. Another
    --- character can have the same first name, so its class and level have to fit. On the active ruleset it is also
    --- enough that the other character plays elsewhere; on other rulesets only entries without kills or deaths move.
    function servers.AdoptFirstNameRecords(class, level)
        local first, fullName = units.OwnName(), units.OwnFullName()
        if first == fullName then
            return
        end
        for _, key in ipairs(ns.Rulesets.ALL) do
            local server = database.Root().servers[key] and servers.Get(key)
            local old = first .. "-" .. key
            local record = server and server.characters[old]
            if type(record) == "table" then
                local fits = record.class == class and (tonumber(record.level) or 0) <= (tonumber(level) or 0)
                if key == activeKey then
                    fits = fits or (record.class ~= class and PlaysElsewhere(first, record.class))
                else
                    fits = fits and not HasRecord(server, old)
                end
                if fits then MoveCharacter(server, old, fullName .. "-" .. key) end
            end
        end
    end

    function servers.UpdateCharacter(fullName, fields)
        local characters = servers.Active().characters
        local record = type(characters[fullName]) == "table" and characters[fullName] or {}
        for key, value in pairs(fields) do
            record[key] = value
        end
        record.class = record.class or "Unknown"
        characters[fullName] = record
    end

    --- Deep copy of one sub-table ("grudgeList", "vengeance") for every ruleset that has it.
    function servers.Snapshot(field)
        local snapshot, db = {}, database.Root()
        for key, server in pairs(db and db.servers or {}) do
            local ruleset = type(key) == "string" and ns.Rulesets.Normalize(key) or nil
            if ruleset and type(server) == "table" and type(server[field]) == "table" then
                snapshot[ruleset] = ns.Util.DeepCopy(server[field])
            end
        end
        return snapshot
    end

    function servers.Restore(field, snapshot)
        for key, value in pairs(snapshot or {}) do
            local server = servers.Get(key)
            if server and type(value) == "table" then
                server[field] = value
            end
        end
    end

    return servers
end
