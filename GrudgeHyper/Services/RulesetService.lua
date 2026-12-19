-- GrudgeHyper Services/RulesetService.lua
-- Which ruleset is active, and the character roster filed under it.
local _, ns = ...

local Normalize = ns.Rulesets.Normalize

--- deps: database, servers, units, identity, safeApi, clock, bus, log
function ns.CreateRulesetService(deps)
    local database, servers, units, identity = deps.database, deps.servers, deps.units, deps.identity
    local api, clock, bus, log = deps.safeApi, deps.clock, deps.bus, deps.log
    local rulesets = {}

    --- Saved choice first, then the client's own hints, then PVP.
    function rulesets.Detect()
        local db = database.Root()
        local saved = db and Normalize(db.lastServer)
        if saved then
            return saved
        end
        for _, cvar in ipairs({ "realmType", "serverType", "gameMode", "worldServerType", "ruleset" }) do
            local ok, value = api.Call(GetCVar, cvar)
            local found = ok and Normalize(api.ToString(value))
            if found then
                return found
            end
        end
        local ok, realm = api.Call(GetRealmName)
        return ok and Normalize(api.ToString(realm)) or ns.Rulesets.DEFAULT
    end

    local function Activate(key)
        database.Root().lastServer = servers.SetActiveKey(key)
    end

    --- Called once the database is open, and again after it was replaced.
    function rulesets.Initialize()
        Activate(rulesets.Detect())
        ns.Schema.Migrate(database.Root(), servers.Active(), identity, servers.OwnCharacterName())
        servers.Active() -- counts migrated logs into the tallies
        servers.RepairDeaths()
    end

    function rulesets.RegisterCharacter()
        if not database.IsOpen() then
            return
        end
        local class, level, faction = units.Metadata("player")
        servers.UpdateCharacter(servers.OwnCharacterName(), {
            fullName = servers.OwnCharacterName(), name = units.OwnName(), server = servers.ActiveKey(),
            class = class, level = level, faction = faction, lastPlayed = clock.Now(),
        })
    end

    --- manual = true remembers the choice as a user override.
    function rulesets.Select(ruleset, manual)
        local db = database.Root()
        if not db then
            return
        end
        Activate(ruleset)
        db.manualServerOverride = manual and true or false
        rulesets.RegisterCharacter()
        bus.Publish(ns.Events.RULESET_CHANGED, servers.ActiveKey())
        if manual then
            log.Print("Active server ruleset set to " .. servers.ActiveKey() .. ".")
        end
    end

    --- Forgets the saved choice and asks the client again.
    function rulesets.Redetect()
        local db = database.Root()
        if not db then
            return
        end
        db.lastServer = nil
        rulesets.Select(rulesets.Detect(), false)
        log.Print("Re-detected server ruleset: " .. servers.ActiveKey() .. ".")
    end

    function rulesets.IsManual()
        local db = database.Root()
        return db ~= nil and db.manualServerOverride == true
    end

    return rulesets
end
