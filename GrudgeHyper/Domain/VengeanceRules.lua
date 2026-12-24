-- GrudgeHyper Domain/VengeanceRules.lua
-- Every tunable number and definition of the Vengeance Hall, plus the pure scoring functions that use
-- them. Vengeance Points (VP) are a local, cosmetic addon score. No events, frames or saved data here.
local _, ns = ...

local L = ns.L
local Rules = {}
ns.VengeanceRules = Rules

-- ----------------------------------------------------------------------------
-- Scoring (Vengeance Points are a LOCAL, non-tradable addon score only)
-- ----------------------------------------------------------------------------
Rules.SCORING = {
    KILL = 10,                      -- confirmed honorable kill
    REVENGE_KILL = 30,              -- replaces KILL (not additive) when a Blood Debt is settled
    FIRST_VICTORY_BONUS = 5,        -- once per canonical rival, ever
    DEATH_PENALTY = 5,              -- recap-attributed death
    SETTLE_BONUS = 10,              -- per settled Blood Debt
    MAX_SETTLE_BONUS_DEBTS = 5,     -- at most this many debts pay the bonus per kill

    -- Anti-farming: kills of the SAME rival inside the window pay 100% / 50% / 25% / 0%
    FARM_WINDOW_SECONDS = 3600,
    FARM_MULTIPLIERS = { 1.0, 0.5, 0.25, 0 },

    -- Kills without revenge: this many a day pay in full. Later ones pay less, without the first victory bonus.
    FULL_KILLS_PER_DAY = 15,
    TIRED_MULTIPLIER = 0.5,

    -- Blood Debt bounty value (UI / revenge basis only, never paid out by itself)
    DEBT_VALUE_PER_DEATH = 10,
    DEBT_VALUE_CAP = 50,

    -- Death penalty caps (keeps the system from punishing casual players)
    PENALTY_RIVAL_WINDOW_SECONDS = 86400,
    PENALTY_RIVAL_CAP = 15,         -- max VP lost to one rival per rolling 24h
    PENALTY_DAILY_CAP = 30,         -- max VP lost per local calendar day
}

Rules.LIMITS = {
    LEDGER = 600,
    DEBTS = 300,
    RIVALS = 400,
    KEYS = 600,
    KILL_TIMES = 8,
    DAYS_SEEN = 40,
    CHALLENGE_RIVALS = 100,
    CHALLENGE_LOG = 60,
}

Rules.NEMESIS = {
    SCORE = { DEATH = 10, REVENGE = 5, ACTIVE_DEBT = 5 },
    BLOOD_RIVAL_INTERACTIONS = 3,   -- confirmed kills + deaths
    ARCH_DEATHS = 5,                -- confirmed deaths caused by the rival
    ETERNAL_INTERACTIONS = 15,      -- confirmed kills + deaths
}

Rules.MERCIFUL_COUNT = 3
Rules.GIANT_LEVEL_GAP = 5           -- levels above the user that make a revenge kill a giant's fall
Rules.COMEBACK_DEFICIT = 5          -- kills a rival must have been ahead before the score is evened

-- Every class an opposing player can have.
Rules.CLASSES = { "DRUID", "HUNTER", "MAGE", "PALADIN", "PRIEST", "ROGUE", "SHAMAN", "WARLOCK", "WARRIOR" }

-- ----------------------------------------------------------------------------
-- Ranks (derived from CURRENT VP; highest rank ever reached is stored separately)
-- ----------------------------------------------------------------------------
Rules.RANKS = {
    { id = "OUTCAST",       label = L("Unproven"),      min = 0,    color = "|cff9ca3af", rgb = { 0.61, 0.64, 0.69 }, seal = L("Ashen Mark") },
    { id = "BLOODIED",      label = L("Bloodied"),      min = 100,  color = "|cffe07a5f", rgb = { 0.88, 0.48, 0.37 }, seal = L("Crimson Mark") },
    { id = "AVENGER",       label = L("Avenger"),       min = 350,  color = "|cffd9534f", rgb = { 0.85, 0.33, 0.31 }, seal = L("Iron Sigil") },
    { id = "RAVAGER",       label = L("Ravager"),       min = 900,  color = "|cffcd7f32", rgb = { 0.80, 0.50, 0.20 }, seal = L("Bronze Sigil") },
    { id = "WARLORD",       label = L("Warlord"),       min = 2000, color = "|cffc0c7d1", rgb = { 0.75, 0.78, 0.82 }, seal = L("Silver Sigil") },
    { id = "EXECUTIONER",   label = L("Executioner"),   min = 4500, color = "|cfff0c24b", rgb = { 0.94, 0.76, 0.29 }, seal = L("Gilded Sigil") },
    { id = "LIVING_LEGEND", label = L("Living Legend"), min = 9000, color = "|cffffe08a", rgb = { 1.00, 0.88, 0.54 }, seal = L("Crowned Sigil") },
}

-- ----------------------------------------------------------------------------
-- Achievements (local and cosmetic - NOT Blizzard achievements)
-- metric names are resolved in Services/VengeanceProgress.lua
-- Add new ones at the end: profiles sent to other players rely on the order.
-- ----------------------------------------------------------------------------
Rules.ACHIEVEMENTS = {
    { id = "FIRST_BLOOD",         title = L("First Blood"),         desc = L("Get your first honorable kill."),                metric = "kills",         target = 1,   epithet = L("the Blooded") },
    { id = "PAYBACK",             title = L("Payback"),             desc = L("Settle your first Blood Debt."),                 metric = "settledDebts",  target = 1,   epithet = L("the Vengeful") },
    { id = "UNFINISHED_BUSINESS", title = L("Unfinished Business"), desc = L("Settle 5 Blood Debts."),                         metric = "settledDebts",  target = 5,   epithet = L("Debt Collector") },
    { id = "NEMESIS_HUNTER",      title = L("Nemesis Hunter"),      desc = L("Kill the same rival 5 times."),                  metric = "maxRivalKills", target = 5,   epithet = L("Nemesis Hunter") },
    { id = "PERSISTENT_GRUDGE",   title = L("Persistent Grudge"),   desc = L("Fight the same rival on 5 different days."),     metric = "maxRivalDays",  target = 5,   epithet = L("the Unforgiving") },
    { id = "NO_MERCY",            title = L("No Mercy"),            desc = L("Get 10 revenge kills."),                         metric = "revengeKills",  target = 10,  epithet = L("the Merciless") },
    { id = "THE_REAPER",          title = L("The Reaper"),          desc = L("Get 100 honorable kills."),                      metric = "kills",         target = 100, epithet = L("the Reaper") },
    { id = "DOUBLE_PAYBACK",      title = L("Double Payback"),      desc = L("Get 2 revenge kills in a row."),                 metric = "bestStreak",    target = 2,   epithet = "Twice-Avenged" },
    { id = "RELENTLESS",          title = L("Relentless"),          desc = L("Get 3 revenge kills in a row."),                 metric = "bestStreak",    target = 3,   epithet = L("the Relentless") },
    { id = "NEMESIS_BREAKER",     title = L("Nemesis Breaker"),     desc = L("Get 5 revenge kills in a row."),                 metric = "bestStreak",    target = 5,   epithet = L("Nemesis Breaker") },
    { id = "THE_MERCIFUL",        title = L("The Merciful"),        desc = L("Pardon %s Blood Debts.", Rules.MERCIFUL_COUNT), metric = "pardonedDebts", target = Rules.MERCIFUL_COUNT, epithet = L("the Merciful") },
    { id = "GIANT_SLAYER",        title = L("Giant Slayer"),        desc = L("Take revenge on a player %s or more levels above you.", Rules.GIANT_LEVEL_GAP), metric = "giantRevenges", target = 1, epithet = L("Giant Slayer") },
    { id = "GUILD_GRIEVANCE",     title = L("Guild Grievance"),     desc = L("Take revenge on 3 members of the same guild."),  metric = "maxGuildRevenge", target = 3,  epithet = L("Guild Hunter") },
    { id = "GUILD_WAR",           title = L("Guild War"),           desc = L("Take revenge on 5 members of the same guild."),  metric = "maxGuildRevenge", target = 5,  epithet = L("the Warbringer") },
    { id = "GUILD_BREAKER",       title = L("Guild Breaker"),       desc = L("Take revenge on 10 members of the same guild."), metric = "maxGuildRevenge", target = 10, epithet = L("Guild Breaker") },
    { id = "AGAINST_ALL_ODDS",    title = L("Against All Odds"),    desc = L("Take revenge while 3 or more players are attacking you."), metric = "maxRevengeAttackers", target = 3, epithet = L("the Unbowed") },
    { id = "CLASS_DISMISSED",     title = L("Class Dismissed"),     desc = L("Take revenge on every class."),                  metric = "revengeClasses",  target = #Rules.CLASSES, epithet = L("Bane of All") },
    { id = "EVEN_SCORE",          title = L("Even the Score"),      desc = L("Catch up with a rival who was %s or more kills ahead.", Rules.COMEBACK_DEFICIT), metric = "comebacks", target = 1, epithet = L("the Undaunted") },
    { id = "RED_HARVEST",         title = L("Red Harvest"),         desc = L("Get 500 honorable kills."),                      metric = "kills",         target = 500, epithet = L("the Dreaded") },
    { id = "DEATHS_EQUAL",        title = L("Death's Equal"),       desc = L("Get 1,000 honorable kills."),                    metric = "kills",         target = 1000, epithet = L("Death's Equal") },
    { id = "LONG_MEMORY",         title = L("Long Memory"),         desc = L("Get 50 revenge kills."),                         metric = "revengeKills",  target = 50,  epithet = L("the Unforgetting") },
    { id = "VENGEANCE_INCARNATE", title = L("Vengeance Incarnate"), desc = L("Get 100 revenge kills."),                        metric = "revengeKills",  target = 100, epithet = L("Vengeance Incarnate") },
}

-- ----------------------------------------------------------------------------
-- Daily / weekly challenges (optional, modest VP, evaluated from confirmed events)
-- A deterministic rotation picks 3 of each pool per period.
-- ----------------------------------------------------------------------------
Rules.DAILY_POOL = {
    { id = "D_KILLS3",    title = L("Get 3 honorable kills"),    metric = "kills",          target = 3, reward = 5 },
    { id = "D_SETTLE1",   title = L("Settle a Blood Debt"),      metric = "settled",        target = 1, reward = 5 },
    { id = "D_DISTINCT3", title = L("Kill 3 different players"), metric = "distinctRivals", target = 3, reward = 5 },
    { id = "D_KNOWN1",    title = L("Kill a known rival"),       metric = "knownKills",     target = 1, reward = 5 },
    { id = "D_KILLS5",    title = L("Get 5 honorable kills"),    metric = "kills",          target = 5, reward = 8 },
}

Rules.WEEKLY_POOL = {
    { id = "W_SETTLE3",   title = L("Settle 3 Blood Debts"),      metric = "settled",        target = 3,   reward = 30 },
    { id = "W_VP100",     title = L("Earn 100 Vengeance Points"), metric = "vp",             target = 100, reward = 30 },
    { id = "W_DISTINCT5", title = L("Kill 5 different players"), metric = "distinctRivals", target = 5,   reward = 30 },
    { id = "W_REVENGE3",  title = L("Get 3 revenge kills"),       metric = "revengeKills",   target = 3,   reward = 30 },
    { id = "W_DAYS3",     title = L("Fight on 3 different days"), metric = "days",           target = 3,   reward = 20 },
}

-- ----------------------------------------------------------------------------
-- Pure scoring functions
-- ----------------------------------------------------------------------------
local S, N, Util = Rules.SCORING, Rules.NEMESIS, ns.Util

--- rank, rankIndex, nextRank (nil at the highest rank).
function Rules.RankFor(points)
    local value = Util.Number(points, 0, 0)
    local index = 1
    for i, rank in ipairs(Rules.RANKS) do
        if value >= rank.min then index = i end
    end
    return Rules.RANKS[index], index, Rules.RANKS[index + 1]
end

--- Reward multiplier given how many kills of the same rival already happened inside the farm window.
function Rules.FarmMultiplier(priorKills)
    local multipliers = S.FARM_MULTIPLIERS
    return multipliers[priorKills + 1] or multipliers[#multipliers]
end

--- VP breakdown of one confirmed kill: killVP, firstVictoryVP, settleVP. killsToday: earlier kills without revenge that day.
function Rules.KillReward(priorKills, debtsSettled, isFirstVictory, killsToday)
    local multiplier = Rules.FarmMultiplier(priorKills)
    local isRevenge = debtsSettled > 0
    if not isRevenge and killsToday >= S.FULL_KILLS_PER_DAY then
        multiplier, isFirstVictory = multiplier * S.TIRED_MULTIPLIER, false
    end
    return Util.Round((isRevenge and S.REVENGE_KILL or S.KILL) * multiplier),
        isFirstVictory and S.FIRST_VICTORY_BONUS or 0,
        isRevenge and Util.Round(math.min(debtsSettled, S.MAX_SETTLE_BONUS_DEBTS) * S.SETTLE_BONUS * multiplier) or 0
end

--- VP lost to one death after the rolling per-rival cap and the daily cap.
function Rules.DeathPenalty(lostToRivalInWindow, lostToday)
    return math.min(S.DEATH_PENALTY,
        math.max(0, S.PENALTY_RIVAL_CAP - lostToRivalInWindow),
        math.max(0, S.PENALTY_DAILY_CAP - lostToday))
end

--- deaths x10 + revenge kills x5 + active debts x5 (the formula is shown in the UI).
function Rules.NemesisScore(deaths, revengeKills, activeDebts)
    return deaths * N.SCORE.DEATH + revengeKills * N.SCORE.REVENGE + activeDebts * N.SCORE.ACTIVE_DEBT
end

--- titleId, titleLabel
function Rules.NemesisTitle(kills, deaths, activeDebts)
    local interactions = kills + deaths
    if interactions >= N.ETERNAL_INTERACTIONS then
        return "ETERNAL", L("Eternal Enemy")
    elseif deaths >= N.ARCH_DEATHS then
        return "ARCH", L("Arch-Nemesis")
    elseif interactions >= N.BLOOD_RIVAL_INTERACTIONS then
        return "BLOOD", L("Blood Rival")
    elseif activeDebts > 0 then
        return "WANTED", L("New Rival")
    end
    return "", L("Unranked")
end

--- "WANTED" | "NEMESIS" | "AVENGED" | "PARDONED" | ""
function Rules.RivalStatus(titleId, activeDebts, settled, pardoned)
    if activeDebts > 0 then
        return "WANTED"
    elseif titleId == "ARCH" or titleId == "ETERNAL" then
        return "NEMESIS"
    elseif settled > 0 then
        return "AVENGED"
    elseif pardoned > 0 then
        return "PARDONED"
    end
    return ""
end
