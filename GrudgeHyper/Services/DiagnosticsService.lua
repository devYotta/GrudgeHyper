-- GrudgeHyper Services/DiagnosticsService.lua
-- Read-only reports for troubleshooting: /ghyper debug, probe, log and stats.
local _, ns = ...

--- deps: database, servers, players, units, layers, encounters, environment, deaths, fights, rivals, vengeanceRepo, gameEvents, safeApi, log
function ns.CreateDiagnosticsService(deps)
    local database, servers, players = deps.database, deps.servers, deps.players
    local units, encounters, environment = deps.units, deps.encounters, deps.environment
    local deaths, rivals, repo, gameEvents = deps.deaths, deps.rivals, deps.vengeanceRepo, deps.gameEvents
    local api, log = deps.safeApi, deps.log
    local Has, Describe = api.Has, api.Describe
    local diagnostics = {}

    local function Printf(fmt, ...) log.Show(string.format(fmt, ...)) end

    local function LoggingState()
        local reason = environment.PauseReason()
        return reason and ("PAUSED - " .. reason) or "ACTIVE"
    end

    -- First result of an API call as printable text.
    local function Ask(namespace, name, ...)
        local fn = namespace
        if name then
            fn = type(namespace) == "table" and namespace[name] or nil
        end
        if type(fn) ~= "function" then
            return "n/a"
        end
        local ok, value = pcall(fn, ...)
        if not ok then
            return "error"
        end
        return Describe(value)
    end

    function diagnostics.Stats()
        local stats = servers.Stats()
        Printf("Lifetime record (%s): %s.", servers.ActiveKey(), ns.Util.Record(stats.totalKills, stats.totalDeaths))
    end

    function diagnostics.Debug()
        Printf("Debug (%s v%s): DB open=%s | Server=%s | Char=%s | C_Secrets=%s | issecretvalue=%s | C_DeathRecap=%s | C_DamageMeter=%s | C_Timer=%s",
            ns.addonName, ns.VERSION, tostring(database.IsOpen()), servers.ActiveKey(), servers.OwnCharacterName(),
            tostring(type(C_Secrets) == "table"), tostring(type(issecretvalue) == "function"),
            tostring(type(C_DeathRecap) == "table"), tostring(type(C_DamageMeter) == "table"), tostring(type(C_Timer) == "table"))

        local parts = {}
        for _, event in ipairs({ "PARTY_KILL", "CHAT_MSG_COMBAT_HONOR_GAIN", "CHAT_MSG_COMBAT_HOSTILE_DEATH",
            "PLAYER_PVP_KILLS_CHANGED", "PLAYER_DEAD", "PLAYER_TARGET_CHANGED" }) do
            local registered, received = gameEvents.Status(event)
            parts[#parts + 1] = string.format("%s=%s/%d", event, registered and "on" or "unavailable", received)
        end
        log.Show("Debug (events: registered/received this session): " .. table.concat(parts, " | "))

        local last = deaths.LastRecap()
        Printf("Debug (recap API): GetRecapEvents=%s HasRecapEvents=%s GetRecapIDs(legacy)=%s | last read: %s",
            tostring(Has(C_DeathRecap, "GetRecapEvents")), tostring(Has(C_DeathRecap, "HasRecapEvents")),
            tostring(Has(C_DeathRecap, "GetRecapIDs")),
            last and string.format("table=%s raw=%d named=%d identified=%d", tostring(last.tableReturned), last.rawEvents,
                last.namedEvents, last.identified)
                or "no death read yet")
        Printf("Debug (ruleset): active=%s (%s) | game rules: %s", servers.ActiveKey(),
            deps.rulesets.IsManual() and "chosen" or "detected", deps.rulesets.Describe())
        log.Show("Debug (last revenge fight): " .. deps.fights.LastResult())
        Printf("Debug (restrictions): logging=%s | secretRestrictions=%s | C_RestrictedActions=%s | C_PvP=%s | canDisplayHonorableKills=%s",
            LoggingState(), Ask(C_Secrets, "HasSecretRestrictions"), tostring(type(C_RestrictedActions) == "table"),
            tostring(type(C_PvP) == "table"), Ask(C_PvP, "CanDisplayHonorableKills"))

        local state = repo.State()
        Printf("Debug (Vengeance): state=%s | VP=%s | activeDebts=%s | trace=%s | lastError=%s",
            tostring(state ~= nil), state and state.profile.points or "n/a", state and rivals.CountActiveDebts() or "n/a",
            tostring(log.IsLive()), log.LastError() or "none")
    end

    --- Every check that decides whether the CURRENT TARGET can be tracked.
    function diagnostics.Probe()
        Printf("probe 1/5 target: exists=%s isPlayer=%s", Ask(UnitExists, nil, "target"), Ask(UnitIsPlayer, nil, "target"))
        local key, name, realm = units.PlayerKey("target")
        Printf("probe 2/5 identity: identitySecret=%s key=%s",
            Ask(C_Secrets, "ShouldUnitIdentityBeSecret", "target"), tostring(key))
        Printf("probe 3/5 hostility: canCompare=%s UnitIsEnemy=%s UnitCanAttack=%s targetFaction=%s playerFaction=%s => opposing=%s, onGrudgeList=%s",
            Ask(C_Secrets, "CanCompareUnitTokens", "player", "target"), Ask(UnitIsEnemy, nil, "player", "target"),
            Ask(UnitCanAttack, nil, "player", "target"), Ask(UnitFactionGroup, nil, "target"), tostring(units.PlayerFaction()),
            tostring(units.IsOpposingPlayer("target")), tostring(encounters.IsGrudgedUnit("target")))
        local types = type(Enum) == "table" and type(Enum.AddOnRestrictionType) == "table" and Enum.AddOnRestrictionType or {}
        Printf("probe 4/5 logging: %s | IsInInstance=%s | IsBattleground=%s IsArena=%s IsMatchActive=%s | restriction PvPMatch=%s Map=%s",
            LoggingState(), Ask(IsInInstance), Ask(C_PvP, "IsBattleground"), Ask(C_PvP, "IsArena"), Ask(C_PvP, "IsMatchActive"),
            types.PvPMatch and Ask(C_RestrictedActions, "GetAddOnRestrictionState", types.PvPMatch) or "n/a",
            types.Map and Ask(C_RestrictedActions, "GetAddOnRestrictionState", types.Map) or "n/a")
        local tally = key and players.Tally(key) or { kills = 0, deaths = 0 }
        local stats = servers.Stats()
        Printf("probe 5/5 records: ruleset=%s | inCandidateHistory=%s | tally K=%d D=%d | lifetime K=%d D=%d",
            servers.ActiveKey(), tostring(key ~= nil and players.FindEncounter(key, name, realm) ~= nil),
            tally.kills, tally.deaths, stats.totalKills, stats.totalDeaths)
        Printf("probe extra: guild=%s | layerId=%s", tostring(units.Guild("target")), tostring(deps.layers.Current()))
    end

    function diagnostics.Log()
        local lines = log.Lines()
        if #lines == 0 then
            log.Show("Nothing logged yet this session: no kills, honor, targets or deaths.")
            return
        end
        local first = math.max(1, #lines - 24)
        Printf("Event log (last %d of %d):", #lines - first + 1, #lines)
        for i = first, #lines do
            log.Show("  " .. lines[i])
        end
    end

    function diagnostics.ToggleTrace()
        log.SetLive(not log.IsLive())
        log.Show("Live log " .. (log.IsLive()
            and "on. Kills, honor and death recaps are reported here as they come in. Type /ghyper trace again to stop." or "off."))
    end

    return diagnostics
end
