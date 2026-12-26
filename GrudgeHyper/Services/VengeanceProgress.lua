-- GrudgeHyper Services/VengeanceProgress.lua
-- Achievements and daily / weekly challenges, evaluated only from events VengeanceService confirmed.
local _, ns = ...

local L = ns.L
local Rules = ns.VengeanceRules
local ITEMS_PER_PERIOD = 3
local ACHIEVEMENT_RGB, CHALLENGE_RGB = { 0.94, 0.76, 0.29 }, { 0.64, 0.89, 0.21 }

--- deps: vengeanceRepo, clock, bus
function ns.CreateVengeanceProgress(deps)
    local repo, clock, bus = deps.vengeanceRepo, deps.clock, deps.bus
    local progress = {}

    -- Achievements ------------------------------------------------------------------------------

    --- current (capped at the target), target
    function progress.Achievement(state, definition)
        local profile = state.profile
        local value = definition.metric == "bestStreak" and profile.bestRevengeStreak
            or profile.stats[definition.metric] or 0
        return math.min(definition.target, value), definition.target
    end

    --- Extra tooltip line for achievements whose progress is not obvious, or nil.
    function progress.AchievementHint(state, definition)
        local profile = state.profile
        if definition.metric == "revengeClasses" then
            local missing = {}
            for _, class in ipairs(Rules.CLASSES) do
                if not profile.revengeClasses[class] then
                    missing[#missing + 1] = ns.Theme.ClassName(class)
                end
            end
            return #missing > 0 and (L("Still missing: %s", table.concat(missing, ", "))) or nil
        elseif definition.metric == "maxGuildRevenge" then
            return profile.topRevengeGuild and (L("Best so far: <%s>", profile.topRevengeGuild)) or nil
        elseif definition.metric == "bestStreak" then
            return L("Dying to a rival who already owes you a Blood Debt breaks the streak.")
        end
        return nil
    end

    local function EvaluateAchievements(state)
        for _, definition in ipairs(Rules.ACHIEVEMENTS) do
            local record = state.achievements[definition.id]
            if not record then
                record = { unlocked = false, progress = 0 }
                state.achievements[definition.id] = record
            end
            local current, target = progress.Achievement(state, definition)
            record.progress = current
            if not record.unlocked and current >= target then
                record.unlocked = true
                record.unlockedAt = clock.Now()
                state.lastEpithet = definition.epithet
                repo.AddLedger(state, { type = "ACHIEVEMENT_UNLOCKED", ach = definition.id, name = definition.title })
                bus.Publish(ns.Events.TOAST, L("Achievement unlocked: %s", definition.title),
                    definition.desc, ACHIEVEMENT_RGB, "achievement")
            end
        end
    end

    -- Challenges ---------------------------------------------------------------------------------

    local definitionsById = {}
    for _, pool in ipairs({ Rules.DAILY_POOL, Rules.WEEKLY_POOL }) do
        for _, definition in ipairs(pool) do
            definitionsById[definition.id] = definition
        end
    end

    function progress.Definition(id)
        return definitionsById[id]
    end

    function progress.ChallengeValue(period, metric)
        local counters = period.counters
        if metric == "distinctRivals" then return counters.rivalCount or 0 end
        if metric == "days" then return counters.dayCount or 0 end
        return counters[metric] or 0
    end

    -- A deterministic rotation: the same date always offers the same objectives.
    local function NewPeriod(key, pool, number)
        local items = {}
        for i = 0, ITEMS_PER_PERIOD - 1 do
            items[#items + 1] = { id = pool[(number + i) % #pool + 1].id, done = false }
        end
        return {
            key = key, items = items,
            counters = {
                kills = 0, settled = 0, revengeKills = 0, vp = 0, knownKills = 0,
                rivals = {}, rivalCount = 0, days = {}, dayCount = 0,
            },
        }
    end

    local function IsCurrent(period, key)
        return type(period) == "table" and period.key == key and type(period.items) == "table"
            and type(period.counters) == "table" and type(period.counters.rivals) == "table"
            and type(period.counters.days) == "table"
    end

    --- Starts a new daily / weekly period when the local date moved on (weeks start on Monday).
    function progress.EnsurePeriods(state)
        local today = clock.Date("*t", clock.Now())
        local noon = clock.TimeOf({ year = today.year, month = today.month, day = today.day, hour = 12 })
        local weekStart = noon - ((today.wday + 5) % 7) * 86400
        local challenges = state.challenges
        local dayKey, weekKey = clock.DayKey(noon), clock.DayKey(weekStart)
        if not IsCurrent(challenges.daily, dayKey) then
            challenges.daily = NewPeriod(dayKey, Rules.DAILY_POOL, math.floor(noon / 86400))
        end
        if not IsCurrent(challenges.weekly, weekKey) then
            challenges.weekly = NewPeriod(weekKey, Rules.WEEKLY_POOL, math.floor(weekStart / (86400 * 7)))
        end
        return challenges
    end

    -- Rewards are modest and do not count toward the weekly "earn VP" objective.
    local function EvaluateChallenges(state, applyVP)
        for _, period in ipairs({ state.challenges.daily, state.challenges.weekly }) do
            for _, item in ipairs(period.items) do
                local definition = definitionsById[item.id]
                if definition and not item.done
                    and progress.ChallengeValue(period, definition.metric) >= definition.target then
                    item.done = true
                    item.doneAt = clock.Now()
                    applyVP(state, definition.reward)
                    ns.Util.PushCapped(state.challengeLog,
                        { id = definition.id, period = period.key, t = item.doneAt }, Rules.LIMITS.CHALLENGE_LOG)
                    bus.Publish(ns.Events.TOAST, L("Challenge Complete"),
                        string.format("%s (+%d VP)", definition.title, definition.reward), CHALLENGE_RGB, "challenge")
                end
            end
        end
    end

    local function CountDay(counters, day)
        if not counters.days[day] then
            counters.days[day] = true
            counters.dayCount = (counters.dayCount or 0) + 1
        end
    end

    -- Kills that pay 0 VP (farm cap) do not advance challenges.
    local function CountKill(counters, rival, kill)
        if kill.rewarded then
            counters.kills = counters.kills + 1
            if not counters.rivals[rival.key] and counters.rivalCount < Rules.LIMITS.CHALLENGE_RIVALS then
                counters.rivals[rival.key] = true
                counters.rivalCount = counters.rivalCount + 1
            end
            if kill.knownRival then counters.knownKills = counters.knownKills + 1 end
            if kill.settled > 0 then
                counters.revengeKills = counters.revengeKills + 1
                counters.settled = counters.settled + kill.settled
            end
        end
        counters.vp = counters.vp + math.max(0, kill.applied)
    end

    local function Advance(state, now, applyVP, count)
        local challenges = progress.EnsurePeriods(state)
        for _, period in ipairs({ challenges.daily, challenges.weekly }) do
            if count then count(period.counters) end
            CountDay(period.counters, clock.DayKey(now))
        end
        EvaluateChallenges(state, applyVP)
        EvaluateAchievements(state)
    end

    --- kill: { applied, settled, rewarded, knownRival, now }; applyVP(state, amount) grants rewards.
    function progress.AfterKill(state, rival, kill, applyVP)
        Advance(state, kill.now, applyVP, function(counters) CountKill(counters, rival, kill) end)
    end

    function progress.AfterDeath(state, now, applyVP)
        Advance(state, now, applyVP)
    end

    --- attackers: different players who damaged the user in a fight with a revenge kill.
    function progress.AfterRevengeFight(state, attackers)
        local stats = state.profile.stats
        stats.maxRevengeAttackers = math.max(stats.maxRevengeAttackers, attackers)
        EvaluateAchievements(state)
    end

    function progress.AfterPardon(state)
        EvaluateAchievements(state)
    end

    return progress
end
