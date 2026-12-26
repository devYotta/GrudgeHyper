-- GrudgeHyper Services/RulesetService.lua
-- Which ruleset is active, and the character roster filed under it.
local _, ns = ...

local L = ns.L
local Normalize = ns.Rulesets.Normalize

--- deps: database, servers, units, identity, safeApi, clock, bus, log
function ns.CreateRulesetService(deps)
    local database, servers, units, identity = deps.database, deps.servers, deps.units, deps.identity
    local api, clock, bus, log = deps.safeApi, deps.clock, deps.bus, deps.log
    local rulesets = {}

    local hasLoggedIn = false -- the client's rules may not be loaded before that

    local function IsRuleActive(name)
        local rule = type(Enum) == "table" and type(Enum.GameRule) == "table" and Enum.GameRule[name]
        if not rule or not api.Has(C_GameRules, "IsGameRuleActive") then
            return nil
        end
        return api.QueryBool(C_GameRules.IsGameRuleActive, rule)
    end

    -- The ruleset according to the client's game rules, or nil when it cannot be told. PVE is the absence of
    -- every other rule, so it is only certain after login.
    local function FromGameRules()
        local pvp, rp = IsRuleActive("PvPRuleset"), IsRuleActive("RPRuleset")
        if IsRuleActive("HardcoreRuleset") then
            return "HARDCORE"
        end
        if pvp == nil or rp == nil then
            return nil
        end
        if pvp then
            return rp and "RPPVP" or "PVP"
        end
        return rp and "RP" or (hasLoggedIn and "PVE") or nil
    end

    -- Older hints, for clients without these game rules.
    local function FromRealm()
        for _, cvar in ipairs({ "realmType", "serverType", "gameMode", "worldServerType", "ruleset" }) do
            local ok, value = api.Call(GetCVar, cvar)
            local found = ok and Normalize(api.ToString(value))
            if found then
                return found
            end
        end
        local ok, realm = api.Call(GetRealmName)
        return ok and Normalize(api.ToString(realm)) or nil
    end

    --- The user's choice as long as they are on the kind of server it was made on, then the client's game rules,
    --- then the last known ruleset, then older hints.
    function rulesets.Detect()
        local db = database.Root()
        local saved, detected = db and Normalize(db.lastServer), FromGameRules()
        if detected and not (saved and db.manualServerOverride and db.manualServerDetected == detected) then
            if db then db.manualServerOverride = false end -- the choice was for another kind of server
            return detected
        end
        return saved or FromRealm() or ns.Rulesets.DEFAULT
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
        if not database.IsOpen() or not units.KnowsOwnName() then
            return
        end
        local class, level, faction = units.Metadata("player")
        servers.AdoptFirstNameRecords(class, level)
        servers.UpdateCharacter(servers.OwnCharacterName(), {
            fullName = servers.OwnCharacterName(), name = units.OwnFullName(), server = servers.ActiveKey(),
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
        db.manualServerDetected = manual and FromGameRules() or nil
        rulesets.RegisterCharacter()
        bus.Publish(ns.Events.RULESET_CHANGED, servers.ActiveKey())
        if manual then
            log.Print(L("Ruleset set to %s.", servers.ActiveKey()))
        end
    end

    --- Called at login, when the client can tell its rules.
    function rulesets.OnLogin()
        hasLoggedIn = true
        local detected = rulesets.Detect()
        if detected ~= servers.ActiveKey() then
            rulesets.Select(detected, false)
        else
            rulesets.RegisterCharacter()
        end
    end

    --- What the client's game rules say, for diagnostics.
    function rulesets.Describe()
        return string.format("PvP=%s RP=%s Hardcore=%s", tostring(IsRuleActive("PvPRuleset")),
            tostring(IsRuleActive("RPRuleset")), tostring(IsRuleActive("HardcoreRuleset")))
    end

    --- Forgets the saved choice and asks the client again.
    function rulesets.Redetect()
        local db = database.Root()
        if not db then
            return
        end
        db.lastServer, db.manualServerOverride = nil, false
        rulesets.Select(rulesets.Detect(), false)
        log.Print(L("Detected ruleset: %s.", servers.ActiveKey()))
    end

    function rulesets.IsManual()
        local db = database.Root()
        return db ~= nil and db.manualServerOverride == true
    end

    return rulesets
end
