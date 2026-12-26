-- GrudgeHyper Data/Schema.lua
-- Shape of the saved data: creation, repair and migrations. Works on plain tables it is given and
-- never touches _G. The layout is identical to CamelGrudge 1.8.0 (schema 2), so importing is a copy.
local _, ns = ...

local Schema = { VERSION = 2 }
ns.Schema = Schema

local function EnsureTable(owner, key)
    if type(owner[key]) ~= "table" then
        owner[key] = {}
    end
    return owner[key]
end

-- Once: data saved before the addon had its own sounds moves from the old sound defaults to the new ones.
-- A preset picked by the user is kept.
local function AdoptOwnSounds(db, config)
    if db.ownSounds then
        return
    end
    db.ownSounds = true
    if config.soundPreset == "horn_queue" then config.soundPreset = nil end
    if config.killBannerSound == false then config.killBannerSound = nil end
end

-- Earlier versions spoke a word instead of the kill theme. Who had turned it off hears no theme either.
local function AdoptKillTheme(config)
    if config.killBannerVoice == false and config.killBannerTheme == nil then config.killBannerTheme = false end
    config.killBannerVoice = nil
end

-- Earlier versions shared from the start and said so in the chat. Those users keep their settings and are not asked again.
local function AdoptSharing(config)
    if config.sharingAsked == nil and (config.profileNoticeShown or config.kindredNoticeShown) then config.sharingAsked = true end
    config.profileNoticeShown, config.kindredNoticeShown = nil, nil
end

--- Fills in anything missing or malformed at the root. Idempotent.
function Schema.EnsureRoot(db)
    EnsureTable(db, "manualHistory")
    EnsureTable(db, "servers")
    local config = EnsureTable(db, "config")
    AdoptOwnSounds(db, config)
    AdoptSharing(config)
    AdoptKillTheme(config)
    for key, default in pairs(ns.DEFAULTS) do
        if config[key] == nil then
            config[key] = default
        end
    end
    if db.manualServerOverride == nil then db.manualServerOverride = false end
    db.sessionSeq = tonumber(db.sessionSeq) or 0
    if type(db.minimapAngle) ~= "number" then db.minimapAngle = ns.DEFAULTS.minimapAngle end
    if type(db.uiAlpha) ~= "number" then db.uiAlpha = ns.DEFAULTS.defaultUiAlpha end
    return db
end

function Schema.NewRoot()
    return Schema.EnsureRoot({ schema = Schema.VERSION })
end

--- Creates or repairs the record of one ruleset. Idempotent and cheap (runs on every access).
function Schema.EnsureServer(db, key)
    local servers = EnsureTable(db, "servers")
    if type(servers[key]) ~= "table" then
        servers[key] = { talliesBackfilled = true }
    end
    local server = servers[key]
    server.server = key
    EnsureTable(server, "characters")
    EnsureTable(server, "grudgeList")
    EnsureTable(server, "deaths")
    EnsureTable(server, "kills")
    EnsureTable(server, "combatSessions")
    EnsureTable(server, "playerTallies")
    local stats = EnsureTable(server, "stats")
    EnsureTable(stats, "byCharacter")
    stats.totalKills = tonumber(stats.totalKills) or 0
    stats.totalDeaths = tonumber(stats.totalDeaths) or 0
    return server
end

--- Schema 1 (single global lists) -> 2 (per ruleset). `server` is the active ruleset's record.
--- Moved deaths are counted into the tallies afterwards through `talliesBackfilled = false`.
function Schema.Migrate(db, server, identity, characterName)
    if (tonumber(db.schema) or 1) >= 2 then
        return false
    end
    for key, entry in pairs(type(db.grudgeList) == "table" and db.grudgeList or {}) do
        if type(entry) == "table" then
            local canonical = identity.EntryCanonical(key, entry)
            if canonical ~= "" and server.grudgeList[canonical] == nil then
                entry.displayKey = entry.displayKey or identity.Display(key, entry.name, entry.realm)
                entry.key = canonical
                server.grudgeList[canonical] = entry
            end
        end
    end
    if type(db.deaths) == "table" then
        for index, death in ipairs(db.deaths) do
            if type(death) == "table" and type(death.players) == "table" and #death.players > 0 then
                death.id = death.id or ("legacy_death_" .. tostring(tonumber(death.timestamp) or 0) .. "_" .. index)
                death.characterFullName = death.characterFullName or characterName
                death.server = death.server or server.server
                server.deaths[#server.deaths + 1] = death
            end
        end
        server.talliesBackfilled = false
    end
    db.grudgeList, db.deaths, db.encounters, db.players = nil, nil, nil, nil
    db.schema = 2
    return true
end
