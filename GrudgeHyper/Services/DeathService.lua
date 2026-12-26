-- GrudgeHyper Services/DeathService.lua
-- Records each death together with the players who may have caused it. The recap gives names, but not always
-- whether a name is a player. A player counts as "confirmed" when the recap names them AND something shows that
-- the name is an opposing player: a recent encounter, the Grudge List, the recap event itself, or - after the
-- death was stored - the damage meter or a later encounter. Everyone else seen recently is merely possible.
local _, ns = ...

local L = ns.L
local RECAP_ATTEMPTS = 3          -- first try plus two one-second waits
local RECAP_RETRY_SECONDS = 1.0
local METER_CHECK_SECONDS, MAX_METER_CHECKS, MAX_METER_READS = 2, 15, 3 -- the meter becomes readable after combat
local PLATE_SECONDS, MAX_PLATES = 180, 10 -- enemies of whom only the nameplate was seen
local STUCK_WAIT_SECONDS = 10     -- a wait older than this is abandoned so later deaths still record

--- deps: database, journal, servers, players, identity, environment, layers, deathRecap, rulesets, units, meter,
--- settings, clock, bus, log
function ns.CreateDeathService(deps)
    local database, journal, servers, players = deps.database, deps.journal, deps.servers, deps.players
    local identity, environment, recap = deps.identity, deps.environment, deps.deathRecap
    local layers, rulesets, settings, clock = deps.layers, deps.rulesets, deps.settings, deps.clock
    local units, meter, bus, log = deps.units, deps.meter, deps.bus, deps.log
    local waitingSince, lastRecordedAt = nil, 0
    local lastRecap
    local openSources = setmetatable({}, { __mode = "k" }) -- death -> its unidentified sources
    local deaths = {}

    --- Summary of the last recap read, for /ghyper debug.
    function deaths.LastRecap()
        return lastRecap
    end

    local function IsOwnName(canonical)
        return canonical == identity.Canonical(units.OwnFullName())
    end

    -- Returns the known player behind a recap source and where they are known from.
    local function MatchSource(event, sources)
        local entry = players.FindEncounter(event.sourceName)
        if entry then
            return entry.isPlayer ~= false and entry or nil, "candidate history"
        end
        local grudge = players.FindGrudge(event.sourceName)
        local info = sources[event.sourceName]
        if grudge or not info or units.Allegiance(info.faction) == "own" or IsOwnName(identity.Canonical(event.sourceName)) then
            return grudge, "Grudge List"
        end
        return { class = info.class, faction = info.faction }, "recap event"
    end

    local function NewCandidateList(now)
        local byCanonical, ordered = {}, {}
        local list = {}

        -- Finds or creates the candidate for a known player and copies over what is known.
        function list.Add(known, fallbackKey)
            local fullKey, name, realm = identity.Split(known.displayKey or known.key or fallbackKey, known.name, known.realm)
            local canonical = string.lower(fullKey)
            if not identity.IsUsable(canonical) then
                return nil
            end
            local candidate = byCanonical[canonical]
            if not candidate then
                candidate = {
                    key = canonical, displayKey = fullKey, name = name, realm = realm,
                    class = "Unknown", level = "?", zone = environment.Zone(), lastSeen = now,
                    recapConfirmed = false, sources = {}, source = "",
                }
                byCanonical[canonical] = candidate
                ordered[#ordered + 1] = candidate
            end
            if known.class and known.class ~= "Unknown" then candidate.class = known.class end
            if known.zone and known.zone ~= "" then candidate.zone = known.zone end
            candidate.guild = known.guild or candidate.guild
            candidate.faction = known.faction or candidate.faction
            candidate.layerId = known.layerId or candidate.layerId
            candidate.level = known.level or candidate.level
            candidate.lastSeen = known.lastSeen or candidate.lastSeen
            return candidate
        end

        function list.AddSource(candidate, text)
            for _, existing in ipairs(candidate.sources) do
                if existing == text then return end
            end
            candidate.sources[#candidate.sources + 1] = text
        end

        function list.Finish()
            for _, candidate in ipairs(ordered) do
                candidate.source = table.concat(candidate.sources, ", ")
            end
            table.sort(ordered, function(a, b)
                if a.recapConfirmed ~= b.recapConfirmed then return a.recapConfirmed end
                return (a.lastSeen or 0) > (b.lastSeen or 0)
            end)
            return ordered
        end
        return list
    end

    -- For the log: an unknown name can be a player, so only its form is written down.
    local function Shape(name)
        local _, words = tostring(name):gsub("%S+", "")
        return string.format("of %d %s", words, words == 1 and "word" or "words")
    end

    local function CollectCandidates(events, sources, now)
        local list, traced = NewCandidateList(now), {}
        for _, event in ipairs(events) do
            local known, matchedBy = MatchSource(event, sources)
            if not traced[event.sourceName] then
                traced[event.sourceName] = true
                log.Trace("recap source %s: %s", known and log.Name(event.sourceName) or Shape(event.sourceName),
                    known and ("confirmed via " .. matchedBy) or "could be a creature, asked again later")
            end
            local candidate = known and list.Add(known, event.sourceName)
            if candidate then
                candidate.recapConfirmed = true
                list.AddSource(candidate, "Death Recap (" .. event.spellName
                    .. (matchedBy == "Grudge List" and ", Grudge List" or "") .. ")")
            end
        end
        local retention = settings.Number("historyRetentionSeconds")
        for _, item in ipairs(players.RecentEncounters(now, retention, PLATE_SECONDS, MAX_PLATES)) do
            local candidate = list.Add(item.entry, item.key)
            if candidate then
                list.AddSource(candidate, (item.entry.lastSource or "Manual Interaction") .. " (Possible)")
            end
        end
        return list.Finish()
    end

    -- Returns how many distinct players the recap confirmed.
    local function CountConfirmed(candidates, now)
        local count = 0
        for _, candidate in ipairs(candidates) do -- candidates are already unique per canonical key
            if candidate.recapConfirmed then
                count = count + 1
                players.CountTally("deaths", candidate.displayKey, candidate.name, candidate.realm, now)
            end
        end
        return count
    end

    -- Attackers that become known after the death was stored -------------------------------------------

    -- canonical name -> the recap event, for each source that is not a confirmed player of the death.
    local function UnidentifiedSources(death)
        local open = {}
        for _, event in ipairs(type(death.recapEvents) == "table" and death.recapEvents or {}) do
            open[identity.Canonical(event.sourceName)] = event
        end
        for _, player in ipairs(type(death.players) == "table" and death.players or {}) do
            if player.recapConfirmed then
                open[identity.Canonical(player.displayKey or player.key, player.name, player.realm)] = nil
            end
        end
        return open
    end

    -- The same for a stored death, remembered until one of its attackers is identified. false when every source is known.
    local function OpenSources(death)
        local open = openSources[death]
        if open == nil then
            open = UnidentifiedSources(death)
            open = next(open) and open or false
            openSources[death] = open
        end
        return open
    end

    -- Confirms the player behind an unidentified source. info: { class, level, guild, faction, layerId }.
    local function Identify(death, event, info)
        local fullKey, name, realm = identity.Split(event.sourceName)
        local canonical = string.lower(fullKey)
        if not identity.IsUsable(canonical) or IsOwnName(canonical) then
            return
        end
        local known
        for index, player in ipairs(death.players) do
            if identity.Canonical(player.displayKey or player.key, player.name, player.realm) == canonical then
                known = table.remove(death.players, index)
                break
            end
        end
        known = known or {
            key = canonical, displayKey = fullKey, name = name, realm = realm, zone = death.zone,
            lastSeen = death.timestamp, class = info.class or "Unknown", level = info.level or "?",
            guild = info.guild, faction = info.faction, sources = {},
        }
        log.Trace("attacker of an earlier death is known now: %s", log.Name(known.displayKey))
        known.recapConfirmed = true
        openSources[death] = nil
        known.sources = type(known.sources) == "table" and known.sources or {}
        table.insert(known.sources, 1, "Death Recap (" .. tostring(event.spellName or "Attack") .. ")")
        known.source = table.concat(known.sources, ", ")
        table.insert(death.players, 1, known)
        players.CountTally("deaths", known.displayKey, known.name, known.realm, death.timestamp)
        log.Print(L("Death Recaps updated: %s is one of the players who attacked you.",
            identity.Display(known.displayKey, known.name, known.realm)))
        bus.Publish(ns.Events.DEATH_IDENTIFIED, death)
    end

    -- Asks the damage meter which of the remaining sources are players.
    local function WatchMeter(death)
        local reads = 0
        local function Check(attempt)
            local open = UnidentifiedSources(death)
            local sessionId = next(open) and meter.LatestSessionId()
            local names, classes = nil, nil
            if sessionId then names, classes = meter.PlayerAttackers(sessionId, units.GUID("player")) end
            for _, name in ipairs(names or {}) do
                for canonical, event in pairs(open) do
                    if identity.LooselySame(canonical, identity.Canonical(name)) then
                        Identify(death, event, { class = classes[name] })
                        open[canonical] = nil
                        break
                    end
                end
            end
            if names then reads = reads + 1 end
            log.State("death meter", "damage meter after a death: session=%s, player attackers=%s, still unknown=%d",
                sessionId and "yes" or "no", names and #names or "not readable", ns.Util.Count(open))
            if next(open) and reads < MAX_METER_READS and attempt < MAX_METER_CHECKS then
                clock.After(METER_CHECK_SECONDS, function() Check(attempt + 1) end)
            end
        end
        if clock.HasTimers() and meter.IsAvailable() and next(UnidentifiedSources(death)) then
            clock.After(METER_CHECK_SECONDS, function() Check(1) end)
        end
    end

    -- An NPC or pet can share a single name with a player, so only a name with a surname is proof.
    local function IdentifyFromEncounter(entry)
        if type(entry) ~= "table" or entry.isPlayer == false or (entry.realm or "") == ""
            or units.Allegiance(entry.faction) == "own" then
            return
        end
        local canonical = identity.Canonical(entry.displayKey or entry.key, entry.name, entry.realm)
        for _, death in ipairs(journal.Deaths()) do
            local open = type(death) == "table" and type(death.players) == "table" and OpenSources(death)
            local event = open and open[canonical]
            if event then Identify(death, event, entry) end
        end
    end

    --- Stores the death that just happened, with or without an identified attacker.
    function deaths.Record()
        if not database.IsOpen() then
            return nil
        end
        local pauseReason = environment.PauseReason()
        if pauseReason then
            log.Trace("death not recorded: logging paused (%s)", log.Text(pauseReason))
            return nil
        end
        local now = clock.Now()
        local debounce = settings.Number("deathDebounceSeconds")
        if now - lastRecordedAt < debounce then
            log.Trace("death ignored: another death was recorded within %ss", debounce)
            return nil
        end

        local events, summary, sources = recap.Read()
        lastRecap = summary
        log.Trace("death recap read: id=%s table=%s rawEvents=%s namedSources=%s identified=%s",
            summary.recapId or "default", summary.tableReturned, summary.rawEvents, summary.namedEvents, summary.identified)
        local candidates = CollectCandidates(events, sources, now)

        lastRecordedAt = now
        rulesets.RegisterCharacter()
        local character = servers.OwnCharacterName()
        local lifetime = servers.CountLifetime("deaths", character)
        local confirmed = CountConfirmed(candidates, now)
        local context = environment.Context()
        local record = {
            id = "death_" .. now .. "_" .. (#journal.Deaths() + 1),
            timestamp = now, zone = environment.Zone(), server = servers.ActiveKey(),
            characterFullName = character, players = candidates, recapEvents = events,
            layerId = layers.Current(), pvpZone = context.pvpZone, warMode = context.warMode,
        }
        record.recapId = select(2, recap.Find(record))
        journal.AddDeath(record)
        log.Trace("death recorded: candidates=%d recapConfirmed=%d", #candidates, confirmed)
        bus.Publish(ns.Events.DEATH_RECORDED, record)
        WatchMeter(record)

        if #candidates == 0 then
            log.Print(L("Death logged. No known player to blame. Lifetime deaths: %d.", lifetime))
        else
            log.Print(L("Death logged. %s, %d named by the death recap. Lifetime deaths: %d.",
                ns.Util.CountOf(#candidates, "suspect"), confirmed, lifetime))
        end
        return record
    end

    local function RecordReported()
        local ok, err = pcall(deaths.Record)
        if not ok then
            log.ReportError("Death recording", err)
            log.Print(L("|cffff6655Couldn't log that death:|r %s", tostring(err)))
        end
    end

    --- PLAYER_DEAD. The recap may fill in a moment later, so wait up to ~2 seconds for it.
    function deaths.OnPlayerDead()
        if not database.IsOpen() then
            return
        end
        log.Trace("PLAYER_DEAD received | logging=%s", environment.PauseReason() and log.Text(environment.PauseReason()) or "active")
        if waitingSince and clock.Now() - waitingSince < STUCK_WAIT_SECONDS then
            return
        end
        if not clock.HasTimers() then
            RecordReported()
            return
        end
        waitingSince = clock.Now()
        local function Try(attempt)
            local ok, ready = pcall(recap.IsReady)
            if not ok or ready or attempt >= RECAP_ATTEMPTS then
                waitingSince = nil
                RecordReported()
            else
                log.Trace("death recap not ready yet (attempt %s), waiting 1s", attempt)
                clock.After(RECAP_RETRY_SECONDS, function() Try(attempt + 1) end)
            end
        end
        Try(1)
    end

    bus.Subscribe(ns.Events.ENCOUNTERS_CHANGED, IdentifyFromEncounter)
    bus.Subscribe(ns.Events.WORLD_ENTERED, function()
        if database.IsOpen() and not environment.IsPaused() then
            for _, entry in pairs(players.Encounters()) do IdentifyFromEncounter(entry) end
        end
    end)

    return deaths
end
