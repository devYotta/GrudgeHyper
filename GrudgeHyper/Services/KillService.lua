-- GrudgeHyper Services/KillService.lua
-- Turns Blizzard's kill signals into one stored kill. Four signals may describe the same kill:
--   PARTY_KILL (GUIDs, primary) | honor-gain chat line | "You have slain X!" | PLAYER_PVP_KILLS_CHANGED
-- Every path ends in kills.Record, the only place that deduplicates and writes.
local _, ns = ...

--- deps: database, journal, servers, players, identity, units, environment, encounters, rulesets, safeApi, clock, bus, log
function ns.CreateKillService(deps)
    local database, journal, servers, players = deps.database, deps.journal, deps.servers, deps.players
    local identity, units, environment = deps.identity, deps.units, deps.environment
    local encounters, rulesets = deps.encounters, deps.rulesets
    local api, clock, bus, log = deps.safeApi, deps.clock, deps.bus, deps.log
    local kills = {}

    -- Candidate history expires; the Grudge List does not. Either one makes a name a known player.
    local function FindKnown(key, name, realm)
        return players.FindEncounter(key, name, realm) or players.FindGrudge(key, name, realm)
    end

    -- Levels the victim was above the user: negative when lower, nil when unknown.
    local function LevelGap(known)
        if known and known.isSkull then
            return ns.KillRules.SKULL_LEVEL_GAP
        end
        local level, own = known and tonumber(known.level), units.OwnLevel()
        return level and own and level - own or nil
    end

    -- The guild may have loaded after the player was first seen, so the target is asked again.
    local function GuildOf(known, victimGuid)
        return victimGuid and units.GUID("target") == victimGuid and units.Guild("target") or known and known.guild or nil
    end

    --- Records one verified PvP kill. Returns the new record, or nil when paused, unusable or duplicate.
    function kills.Record(rawVictim, source, victimGuid)
        if not database.IsOpen() then
            return nil
        end
        local pauseReason = environment.PauseReason()
        if pauseReason then
            log.Trace("kill ignored: logging paused (%s)", log.Text(pauseReason))
            return nil
        end
        local key, name, realm = identity.Split(rawVictim)
        local canonical = string.lower(key)
        if canonical == "" then
            return nil
        end
        local now = clock.Now()
        local known = FindKnown(key, name, realm)
        log.Trace("kill via %s: victim=%s, matched known player=%s, player ID=%s", source, log.Name(key),
            known and log.Name(known.displayKey or known.key) or "no", victimGuid and "yes" or "no")

        local duplicate = ns.KillRules.FindDuplicate(journal.Kills(), canonical, victimGuid, now, identity)
        if duplicate then
            duplicate.victimGuid = duplicate.victimGuid or victimGuid
            log.Trace("kill ignored: duplicate of the kill of %s %d seconds ago", log.Name(duplicate.victim), now - (duplicate.timestamp or now))
            bus.Publish(ns.Events.KILL_DUPLICATE, duplicate, source)
            return nil
        end

        if known then
            -- Reuse the stored identity, so a realm-less chat name lands on the right player.
            key = known.displayKey or known.key or key
            name, realm = known.name or name, known.realm or realm
        end
        local victim = identity.Display(key, name, realm)
        rulesets.RegisterCharacter()
        local character = servers.OwnCharacterName()
        servers.CountLifetime("kills", character)
        players.CountTally("kills", victim, name, realm, now)
        log.Trace("kill recorded: stored as %s | on Grudge List=%s | kills of this player now=%s", log.Name(victim),
            players.FindGrudge(victim, name, realm) and "yes" or "no", players.Tally(victim).kills)

        local context = environment.Context()
        local record = {
            timestamp = now, victim = victim, victimGuid = victimGuid, isPlayer = true,
            class = known and known.class or "Unknown", level = known and known.level or "?",
            levelGap = LevelGap(known), guild = GuildOf(known, victimGuid),
            zone = environment.Zone(), characterFullName = character, source = source,
            pvpZone = context.pvpZone, warMode = context.warMode,
        }
        journal.AddKill(record)
        bus.Publish(ns.Events.KILL_RECORDED, record, source)
        return record
    end

    --- PARTY_KILL(attackerGUID, targetGUID). Only the local player's own killing blows on players count;
    --- pets, party members and assists are deliberately not attributed.
    function kills.OnPartyKill(rawAttacker, rawVictim)
        local pauseReason = environment.PauseReason()
        if pauseReason then
            log.Trace("PARTY_KILL ignored: logging paused (%s)", log.Text(pauseReason))
            return
        end
        local attacker, victim = units.ReadableGUID(rawAttacker), units.ReadableGUID(rawVictim)
        if not attacker or not victim then
            log.Trace("PARTY_KILL received but its GUIDs are restricted or empty; relying on the chat signals")
            return
        end
        if units.GUID("player") ~= attacker then
            log.Trace("PARTY_KILL attacker is not you (party member, pet or unknown): not counted")
            return
        end
        if not victim:find("^Player%-") then
            log.Trace("PARTY_KILL victim is not a player GUID: ignored")
            return
        end

        -- The victim is whoever the GUID says, never simply "the current target".
        local targetIsVictim = units.GUID("target") == victim
        local key = (targetIsVictim and units.PlayerKey("target") or nil)
            or encounters.KeyForGUID(victim) or units.PlayerKeyFromGUID(victim)
        if not key then
            log.Trace("PARTY_KILL victim identity unavailable; nothing guessed")
            return
        end
        -- A GUID proves "player", not "hostile": check the unit when we have it, otherwise require a
        -- player that is already tracked. Anyone else is left to the honor / slain message.
        if targetIsVictim then
            if not encounters.IsTrackable("target") then
                log.Trace("PARTY_KILL victim %s is not hostile: not counted", log.Name(key))
                return
            end
        elseif not FindKnown(identity.Split(key)) then
            log.Trace("PARTY_KILL victim %s is not tracked and hostility cannot be verified: waiting for honor/slain message", log.Name(key))
            return
        end
        kills.Record(key, "Party Kill", victim)
    end

    -- For signals that do not name the victim: the current target, but only if it is verifiably dead.
    -- (A living target is never the player who was just killed.)
    local function RecordDeadTarget(signal)
        if not encounters.IsTrackable("target") then
            log.Detail("%s: the current target is no enemy player either", signal)
            return
        end
        if not units.IsDead("target") then
            log.Trace("%s: current target is not dead, so it is not the victim", signal)
            return
        end
        local key = units.PlayerKey("target")
        if key then
            kills.Record(key, "PvP Kill", units.GUID("target"))
        end
    end

    -- Every word that is not in the game's own text could be a name.
    local function HideWords(message, template)
        return (message:gsub("[^%s%p%d]+", function(word) return not (template or ""):find(word, 1, true) and "?" or nil end))
    end

    --- CHAT_MSG_COMBAT_HONOR_GAIN
    function kills.OnHonorMessage(rawMessage)
        local message = api.ToString(rawMessage)
        local victim = identity.Clean(ns.KillRules.HonorVictim(message, api.ToString(COMBATLOG_HONORGAIN)))
        if victim == "" then
            log.Trace("honor message without a victim: %s | the game's own text: %s", message and HideWords(message, api.ToString(COMBATLOG_HONORGAIN)) or "unreadable",
                COMBATLOG_HONORGAIN)
        else
            log.Trace("honor message: victim=%s", log.Name(victim))
        end
        if victim ~= "" then
            kills.Record(victim, "Honor Kill")
        else
            RecordDeadTarget("honor message without a victim")
        end
    end

    --- PLAYER_PVP_KILLS_CHANGED: a counter changed, no victim is named.
    function kills.OnKillCounterChanged()
        RecordDeadTarget("PLAYER_PVP_KILLS_CHANGED")
    end

    --- CHAT_MSG_COMBAT_HOSTILE_DEATH: "You have slain X!". X may be an NPC, so X must be a known player
    --- or the player currently targeted.
    function kills.OnSlainMessage(rawMessage)
        local victim = identity.Clean(ns.KillRules.SlainVictim(api.ToString(rawMessage), api.ToString(SELFKILLOTHER)))
        if victim == "" or environment.IsPaused() then
            return
        end
        local tracked = FindKnown(identity.Split(victim)) ~= nil
        if not tracked and units.IsPlayer("target") then
            local key, name, realm = units.PlayerKey("target")
            tracked = key ~= nil and identity.LooselySame(identity.Canonical(victim), identity.Canonical(key, name, realm))
        end
        if tracked then
            kills.Record(victim, "Killing Blow")
        else
            log.Detail("slain message: not a known player, could be a creature")
        end
    end

    return kills
end
