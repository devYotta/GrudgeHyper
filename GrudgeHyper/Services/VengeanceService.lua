-- GrudgeHyper Services/VengeanceService.lua
-- Vengeance Hall use cases: score a confirmed kill, record a Blood Debt for an attributed death,
-- pardon, reset. It reacts to KILL_RECORDED / DEATH_RECORDED and never listens to game events itself,
-- so a failure here cannot affect kill or death recording.
local _, ns = ...

local L = ns.L
local Rules = ns.VengeanceRules
local S, LIMITS = Rules.SCORING, Rules.LIMITS
local Util = ns.Util
local DEBT_RGB = { 0.85, 0.33, 0.31 }

--- deps: vengeanceRepo, progress, identity, environment, servers, safeApi, clock, bus, log
function ns.CreateVengeanceService(deps)
    local repo, progress, identity = deps.vengeanceRepo, deps.progress, deps.identity
    local environment, servers, api = deps.environment, deps.servers, deps.safeApi
    local clock, bus, log = deps.clock, deps.bus, deps.log
    local vengeance = { State = repo.State }

    -- Vengeance Points -----------------------------------------------------------------------------

    local pendingRanks = {}

    -- Applies a VP change (never below zero) and returns the change that actually happened.
    local function ApplyVP(state, delta)
        local profile = state.profile
        local points = math.max(0, profile.points + delta)
        local applied = points - profile.points
        profile.points = points
        if applied > 0 then
            profile.earned = profile.earned + applied
        else
            profile.lost = profile.lost - applied
        end
        local _, rankIndex = Rules.RankFor(points)
        if rankIndex > profile.highestRank then
            profile.highestRank = rankIndex
            pendingRanks[#pendingRanks + 1] = Rules.RANKS[rankIndex]
        end
        return applied
    end

    -- Ranks are announced after the event that earned them is fully written.
    local function Finish(state)
        local ranks = pendingRanks
        pendingRanks = {}
        for _, rank in ipairs(ranks) do
            repo.AddLedger(state, { type = "RANK_REACHED", rank = rank.id, name = rank.label })
            bus.Publish(ns.Events.TOAST, L("New rank: %s", rank.label), L("You earned the %s.", rank.seal), rank.rgb, "rank", rank.id)
            bus.Publish(ns.Events.RANK_REACHED, rank)
        end
        bus.Publish(ns.Events.VENGEANCE_CHANGED)
    end

    -- Rivals ---------------------------------------------------------------------------------------

    local function DisplayName(rival)
        return identity.Display(rival.displayKey, rival.name, rival.realm)
    end

    -- Exact canonical identity only: rivals are never merged across realms.
    local function GetOrCreateRival(state, rawKey, rawName, rawRealm, now)
        local fullKey, name, realm = identity.Split(rawKey, rawName, rawRealm)
        local canonical = string.lower(fullKey)
        if not identity.IsUsable(canonical) then
            return nil
        end
        return state.rivals[canonical]
            or repo.AddRival(state, ns.VengeanceState.NewRival(canonical, fullKey, name, realm, now))
    end

    local function Touch(state, rival, record, class, level, now)
        class, level = api.ToString(class), api.ToNumber(level)
        if class and class ~= "" and class ~= "Unknown" then rival.class = class end
        if level and level > 0 then rival.level = level end
        rival.lastAt = now
        if ns.ChronicleText.IsKnownZone(record.zone) then
            rival.zone = record.zone
            rival.firstZone = rival.firstZone or record.zone
        end
        local day = clock.DayKey(now)
        local seen = false
        for _, existing in ipairs(rival.daysSeen) do
            if existing == day then seen = true break end
        end
        if not seen then
            Util.PushCapped(rival.daysSeen, day, LIMITS.DAYS_SEEN)
        end
        local stats = state.profile.stats
        stats.maxRivalDays = math.max(stats.maxRivalDays, #rival.daysSeen)
    end

    -- Confirmed kill -------------------------------------------------------------------------------

    local function PriorKillsInWindow(rival, now)
        local recent = {}
        for _, killedAt in ipairs(rival.killTimes) do
            if now - killedAt <= S.FARM_WINDOW_SECONDS then recent[#recent + 1] = killedAt end
        end
        rival.killTimes = recent
        return #recent
    end

    -- Kills without revenge on the day of now: { day, count }
    local function KillDay(state, now)
        local killDay, day = state.profile.killDay, clock.DayKey(now)
        if killDay.day ~= day then
            killDay.day, killDay.count = day, 0
        end
        return killDay
    end

    local function SettleDebts(state, rival, debts, eventId, now)
        for _, debt in ipairs(debts) do
            debt.status, debt.settledAt, debt.settledBy = "AVENGED", now, eventId
        end
        rival.settled = rival.settled + #debts
        rival.revengeKills = rival.revengeKills + 1
        rival.streak = rival.streak + 1
        rival.bestStreak = math.max(rival.bestStreak, rival.streak)
        local profile = state.profile
        profile.stats.settledDebts = profile.stats.settledDebts + #debts
        profile.stats.revengeKills = profile.stats.revengeKills + 1
        profile.revengeStreak = profile.revengeStreak + 1
        profile.bestRevengeStreak = math.max(profile.bestRevengeStreak, profile.revengeStreak, rival.streak)
    end

    -- What makes this revenge special: the victim's level, guild and class.
    local function RecordRevenge(state, rival, kill)
        local profile, stats = state.profile, state.profile.stats
        if Util.Number(kill.levelGap, 0) >= Rules.GIANT_LEVEL_GAP then
            stats.giantRevenges = stats.giantRevenges + 1
        end
        if api.ToString(kill.guild) then
            rival.revengeGuild = kill.guild
            local members = 0
            for _, other in pairs(state.rivals) do
                if other.revengeGuild == kill.guild then members = members + 1 end
            end
            if members > stats.maxGuildRevenge then
                stats.maxGuildRevenge, profile.topRevengeGuild = members, kill.guild
            end
        end
        for _, class in ipairs(Rules.CLASSES) do
            if rival.class == class and not profile.revengeClasses[class] then
                profile.revengeClasses[class] = true
                stats.revengeClasses = stats.revengeClasses + 1
            end
        end
    end

    -- Evening the score counts once per comeback; the rival must get ahead again for the next one. Returns true
    -- when this kill did it, else nil.
    local function CheckComeback(state, rival)
        if rival.kills < rival.deaths then
            return nil
        end
        local isComeback = rival.worstDeficit >= Rules.COMEBACK_DEFICIT or nil
        if isComeback then
            state.profile.stats.comebacks = state.profile.stats.comebacks + 1
        end
        rival.worstDeficit = 0
        return isComeback
    end

    --- Scores one stored kill exactly once. `kill.vhEventId` links the record to its ledger event.
    function vengeance.OnKill(kill, source)
        local state = repo.State()
        if not state or kill.vhEventId or kill.isPlayer == false or environment.IsPaused() then
            return
        end
        local now = Util.Number(kill.timestamp, clock.Now())
        local rival = GetOrCreateRival(state, kill.victim, nil, nil, now)
        if not rival then
            return
        end
        source = tostring(source or kill.source or "Honor Kill")
        if not repo.ClaimKey(state, "K:" .. rival.key .. ":" .. now .. ":" .. source) then
            kill.vhEventId = "duplicate"
            log.Trace("Vengeance: kill not scored, it was already counted")
            return
        end

        -- Revenge: active debts against this exact rival that existed when the kill happened.
        local debts = {}
        for _, debt in ipairs(repo.ActiveDebts(state, rival)) do
            if (tonumber(debt.createdAt) or 0) <= now then debts[#debts + 1] = debt end
        end
        local killDay = KillDay(state, now)
        local killVP, firstVP, settleVP = Rules.KillReward(PriorKillsInWindow(rival, now), #debts, not rival.firstVictoryAwarded, killDay.count)
        if #debts == 0 and killVP > 0 then killDay.count = killDay.count + 1 end
        rival.firstVictoryAwarded = true

        local isFirstClash = rival.kills + rival.deaths == 0
        rival.worstDeficit = math.max(rival.worstDeficit, rival.deaths - rival.kills)
        rival.kills = rival.kills + 1
        local isComeback = CheckComeback(state, rival)
        Util.PushCapped(rival.killTimes, now, LIMITS.KILL_TIMES)
        Touch(state, rival, kill, kill.class, kill.level, now)
        local stats = state.profile.stats
        stats.kills = stats.kills + 1
        stats.maxRivalKills = math.max(stats.maxRivalKills, rival.kills)

        local eventId = repo.NextId(state, "ev")
        if #debts > 0 then
            SettleDebts(state, rival, debts, eventId, now)
            RecordRevenge(state, rival, kill)
        end
        local applied = ApplyVP(state, killVP + firstVP + settleVP)
        log.Trace("Vengeance: kill of %s scored %d VP (kill %d, first %d, Blood Debts %d for %d), kills without revenge today=%d", log.Name(DisplayName(rival)),
            applied, killVP, firstVP, settleVP, #debts, killDay.count)
        repo.AddLedger(state, {
            id = eventId, type = "HONORABLE_KILL", t = now, rival = rival.key, name = DisplayName(rival),
            zone = kill.zone, vp = applied, kills = rival.kills, deaths = rival.deaths,
            pvpZone = kill.pvpZone, warMode = kill.warMode,
            revenge = #debts > 0, settled = #debts, first = isFirstClash,
            streak = #debts > 0 and state.profile.revengeStreak or nil, comeback = isComeback,
            src = source, char = kill.characterFullName,
        })
        if #debts > 0 then
            repo.AddLedger(state, {
                type = "BLOOD_DEBT_SETTLED", t = now, rival = rival.key, name = DisplayName(rival),
                count = #debts, killEvent = eventId, zone = kill.zone, char = kill.characterFullName,
            })
        end
        kill.vhEventId = eventId
        progress.AfterKill(state, rival, {
            applied = applied, settled = #debts, rewarded = killVP > 0, knownRival = rival.deaths > 0, now = now,
        }, ApplyVP)
        Finish(state)
        if #debts > 0 then
            bus.Publish(ns.Events.REVENGE_TAKEN, rival.key)
        end
    end

    -- Confirmed death ------------------------------------------------------------------------------

    local function ComputePenalty(state, rival, now)
        local recent, lostToRival = {}, 0
        for _, entry in ipairs(rival.penaltyLog) do
            if now - entry.t <= S.PENALTY_RIVAL_WINDOW_SECONDS then
                recent[#recent + 1] = entry
                lostToRival = lostToRival + entry.a
            end
        end
        rival.penaltyLog = recent
        local today, day = state.profile.penaltyDay, clock.DayKey(now)
        if today.day ~= day then
            today.day, today.amount = day, 0
        end
        return Rules.DeathPenalty(lostToRival, today.amount)
    end

    -- One more death to this rival: a Blood Debt, and some lost points.
    local function ScoreDeath(state, death, killer, rival, now)
        -- Losing again while an earlier debt is still unanswered breaks the revenge streaks.
        if #repo.ActiveDebts(state, rival) > 0 then
            rival.streak, state.profile.revengeStreak = 0, 0
        end
        local isFirstClash = rival.kills + rival.deaths == 0
        rival.deaths = rival.deaths + 1
        rival.worstDeficit = math.max(rival.worstDeficit, rival.deaths - rival.kills)
        state.profile.stats.deaths = state.profile.stats.deaths + 1
        Touch(state, rival, death, killer.class, killer.level, now)

        local debt = repo.AddDebt(state, rival, {
            id = repo.NextId(state, "debt"), rivalKey = rival.key, deathId = death.id, createdAt = now,
            zone = death.zone, value = S.DEBT_VALUE_PER_DEATH, status = "WANTED",
            char = death.characterFullName, evidence = "RECAP",
        })
        -- A death from an earlier day, attributed late, costs no points.
        local isToday = clock.DayKey(now) == clock.DayKey(clock.Now())
        local applied = isToday and ApplyVP(state, -ComputePenalty(state, rival, now)) or 0
        if applied < 0 then
            rival.penaltyLog[#rival.penaltyLog + 1] = { t = now, a = -applied }
            state.profile.penaltyDay.amount = state.profile.penaltyDay.amount - applied
        end

        local event = repo.AddLedger(state, {
            type = "CONFIRMED_PVP_DEATH", t = now, rival = rival.key, name = DisplayName(rival),
            zone = death.zone, vp = applied, kills = rival.kills, deaths = rival.deaths,
            pvpZone = death.pvpZone, warMode = death.warMode, first = isFirstClash,
            debt = debt.id, deathId = death.id, evidence = "RECAP", char = death.characterFullName,
        })
        repo.AddLedger(state, {
            type = "BLOOD_DEBT_CREATED", t = now, rival = rival.key, name = DisplayName(rival),
            debt = debt.id, deathEvent = event.id, zone = death.zone, char = death.characterFullName,
        })
        progress.AfterDeath(state, now, ApplyVP)
        bus.Publish(ns.Events.TOAST, L("New Blood Debt"), L("%s is now Wanted.", DisplayName(rival)), DEBT_RGB, "debt")
        Finish(state)
    end

    --- Processes one stored death exactly once. Without a clear killer nobody is blamed or penalized.
    function vengeance.OnDeath(death)
        local state = repo.State()
        if not state or death.vhProcessed or environment.IsPaused() then
            return
        end
        death.vhProcessed = true
        if not repo.ClaimKey(state, "D:" .. tostring(death.id or death.timestamp)) then
            return
        end
        local now = Util.Number(death.timestamp, clock.Now())
        local stats = state.profile.stats
        local killer, reason = ns.DeathAttribution.Resolve(death, identity)
        local rival = killer and GetOrCreateRival(state, killer.displayKey or killer.key, killer.name, killer.realm, now)
        if not rival then
            stats.unresolvedDeaths = stats.unresolvedDeaths + 1
            repo.AddLedger(state, {
                type = "UNRESOLVED_DEATH", t = now, zone = death.zone, reason = reason, char = death.characterFullName,
            })
            Finish(state)
            return
        end

        ScoreDeath(state, death, killer, rival, now)
    end

    --- A stored death got another confirmed attacker. Scores it if it could not be attributed before, unless
    --- there was already another fight with that rival since.
    function vengeance.OnDeathIdentified(death)
        local state = repo.State()
        if not state or not death.vhProcessed or environment.IsPaused() then
            return
        end
        local now, index = Util.Number(death.timestamp, clock.Now()), nil
        for i, event in ipairs(state.ledger) do
            if event.type == "UNRESOLVED_DEATH" and event.t == now then index = i end
        end
        local killer = index and ns.DeathAttribution.Resolve(death, identity)
        local key = killer and identity.Canonical(killer.displayKey or killer.key, killer.name, killer.realm)
        if not killer or (state.rivals[key] and (state.rivals[key].lastAt or 0) > now) then
            return
        end
        local rival = GetOrCreateRival(state, killer.displayKey or killer.key, killer.name, killer.realm, now)
        if not rival then
            return
        end
        table.remove(state.ledger, index)
        state.profile.stats.unresolvedDeaths = math.max(0, state.profile.stats.unresolvedDeaths - 1)
        ScoreDeath(state, death, killer, rival, now)
        repo.SortLedger(state)
    end

    -- User actions ---------------------------------------------------------------------------------

    --- Forgives every active debt of one rival. Never awards VP; the debts stay in history.
    function vengeance.Pardon(rivalKey)
        local state = repo.State()
        local rival = state and state.rivals[identity.Canonical(rivalKey)]
        local debts = rival and repo.ActiveDebts(state, rival) or {}
        if #debts == 0 then
            return false
        end
        local now = clock.Now()
        for _, debt in ipairs(debts) do
            debt.status, debt.pardonedAt, debt.pardonReason = "PARDONED", now, "Manual pardon"
        end
        rival.pardoned = rival.pardoned + #debts
        state.profile.stats.pardonedDebts = state.profile.stats.pardonedDebts + #debts
        repo.AddLedger(state, {
            type = "BLOOD_DEBT_PARDONED", t = now, rival = rival.key, name = DisplayName(rival), count = #debts,
        })
        progress.AfterPardon(state)
        Finish(state)
        log.Print(L("You pardoned %s (%s). Mercy earns no Vengeance Points.", DisplayName(rival), Util.CountOf(#debts, "Blood Debt")))
        return true
    end

    --- Makes sure state and the current challenge period exist.
    function vengeance.Prepare()
        pendingRanks = {}
        local state = repo.State()
        if state then progress.EnsurePeriods(state) end
    end

    --- Wipes the progression of the active ruleset (the UI asks for confirmation first).
    function vengeance.Reset()
        repo.Reset()
        vengeance.Prepare()
        bus.Publish(ns.Events.VENGEANCE_CHANGED)
        log.Print(L("Your Vengeance Hall on %s starts over.", servers.ActiveKey()))
    end

    --- Empties the Chronicle only; counters, ranks and achievements are untouched.
    function vengeance.ClearChronicle()
        local state = repo.State()
        if state then
            state.ledger = {}
            bus.Publish(ns.Events.VENGEANCE_CHANGED)
            log.Print(L("Chronicle cleared. Your rank and progress are untouched."))
        end
    end

    function vengeance.PrintSummary()
        local state = repo.State()
        if not state then
            log.Print(L("The Vengeance Hall is still loading. Try again in a moment."))
            return
        end
        local profile, rank = state.profile, (Rules.RankFor(state.profile.points))
        log.Print(L("Vengeance Hall (%s): %s%s|r with %d VP. %s, %s, %s still open.",
            servers.ActiveKey(), rank.color, rank.label, profile.points,
            ns.Util.Record(profile.stats.kills, profile.stats.deaths),
            Util.CountOf(profile.stats.revengeKills, "revenge kill"), Util.CountOf(repo.CountActiveDebts(state), "Blood Debt")))
    end

    -- Highest priority: the kill banner and the UI read what is written here.
    bus.Subscribe(ns.Events.KILL_RECORDED, vengeance.OnKill, 100)
    bus.Subscribe(ns.Events.DEATH_RECORDED, vengeance.OnDeath, 100)
    bus.Subscribe(ns.Events.DEATH_IDENTIFIED, vengeance.OnDeathIdentified, 100)
    -- If scoring failed the first time, a later signal for the same stored kill gets another chance.
    bus.Subscribe(ns.Events.KILL_DUPLICATE, vengeance.OnKill, 100)

    return vengeance
end
