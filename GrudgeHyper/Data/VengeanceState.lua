-- GrudgeHyper Data/VengeanceState.lua
-- Creation and repair of one ruleset's Vengeance state. Malformed saved data is dropped or clamped,
-- never allowed to break the addon.
local _, ns = ...

local Rules, Num = ns.VengeanceRules, ns.Util.Number
local VengeanceState = { SCHEMA = 1 }
ns.VengeanceState = VengeanceState

local STAT_KEYS = {
    "kills", "deaths", "revengeKills", "settledDebts", "pardonedDebts",
    "unresolvedDeaths", "maxRivalKills", "maxRivalDays",
    "giantRevenges", "maxGuildRevenge", "maxRevengeAttackers", "revengeClasses", "comebacks",
}
local RIVAL_COUNTERS = { "kills", "deaths", "revengeKills", "settled", "pardoned", "streak", "bestStreak", "worstDeficit" }
local VALID_DEBT_STATUS = { WANTED = true, AVENGED = true, PARDONED = true, ARCHIVED = true }

local function NewProfile()
    local profile = {
        points = 0, earned = 0, lost = 0, highestRank = 1,
        revengeStreak = 0, bestRevengeStreak = 0,
        stats = {}, revengeClasses = {}, penaltyDay = { day = "", amount = 0 }, killDay = { day = "", count = 0 },
    }
    for _, key in ipairs(STAT_KEYS) do
        profile.stats[key] = 0
    end
    return profile
end

function VengeanceState.New()
    return {
        schema = VengeanceState.SCHEMA, seq = 0, profile = NewProfile(),
        rivals = {}, debts = {}, ledger = {}, keys = {},
        achievements = {}, challenges = {}, challengeLog = {},
    }
end

function VengeanceState.NewRival(canonical, displayKey, name, realm, now)
    return {
        key = canonical, displayKey = displayKey, name = name, realm = realm or "",
        class = "Unknown", firstAt = now, lastAt = now,
        kills = 0, deaths = 0, revengeKills = 0, settled = 0, pardoned = 0,
        firstVictoryAwarded = false, streak = 0, bestStreak = 0, worstDeficit = 0,
        killTimes = {}, daysSeen = {}, penaltyLog = {}, debtIds = {},
    }
end

local function IsNumber(v) return type(v) == "number" and v == v end
local function IsString(v) return type(v) == "string" end
local function IsTable(v) return type(v) == "table" end
local function Counter(v, minimum, maximum) return math.floor(Num(v, minimum or 0, minimum or 0, maximum)) end

local function Filter(list, keep)
    local out = {}
    for _, value in ipairs(IsTable(list) and list or {}) do
        if keep(value) then out[#out + 1] = value end
    end
    return out
end

local function RepairProfile(p)
    p.points, p.earned, p.lost = Counter(p.points), Counter(p.earned), Counter(p.lost)
    p.highestRank = Counter(p.highestRank, 1, #Rules.RANKS)
    p.revengeStreak, p.bestRevengeStreak = Counter(p.revengeStreak), Counter(p.bestRevengeStreak)
    if not IsTable(p.stats) then p.stats = {} end
    for _, key in ipairs(STAT_KEYS) do
        p.stats[key] = Counter(p.stats[key])
    end
    if not IsTable(p.penaltyDay) then p.penaltyDay = {} end
    if not IsString(p.penaltyDay.day) then p.penaltyDay.day = "" end
    p.penaltyDay.amount = Num(p.penaltyDay.amount, 0, 0)
    if not IsTable(p.killDay) then p.killDay = {} end
    if not IsString(p.killDay.day) then p.killDay.day = "" end
    p.killDay.count = Counter(p.killDay.count)
end

local function RepairRival(key, r)
    r.key = key
    r.name = IsString(r.name) and r.name or key
    r.displayKey = IsString(r.displayKey) and r.displayKey or r.name
    r.realm = IsString(r.realm) and r.realm or ""
    r.class = IsString(r.class) and r.class or "Unknown"
    r.level = IsNumber(r.level) and r.level or nil
    r.revengeGuild = IsString(r.revengeGuild) and r.revengeGuild or nil
    r.zone = IsString(r.zone) and r.zone or nil
    r.firstZone = IsString(r.firstZone) and r.firstZone or nil
    r.firstAt, r.lastAt = Num(r.firstAt, 0, 0), Num(r.lastAt, 0, 0)
    for _, field in ipairs(RIVAL_COUNTERS) do
        r[field] = Counter(r[field])
    end
    r.firstVictoryAwarded = (r.firstVictoryAwarded == true)
    r.killTimes = Filter(r.killTimes, IsNumber)
    r.daysSeen = Filter(r.daysSeen, IsString)
    r.penaltyLog = Filter(r.penaltyLog, function(e) return IsTable(e) and IsNumber(e.t) and IsNumber(e.a) end)
    r.debtIds = Filter(r.debtIds, IsString)
end

-- Data from before classes were collected is filled in from the rivals who were already paid back.
local function RepairRevengeClasses(state)
    local profile, saved = state.profile, state.profile.revengeClasses
    local classes, count = {}, 0
    local function Has(class)
        if IsTable(saved) then return saved[class] == true end
        for _, rival in pairs(state.rivals) do
            if rival.class == class and rival.revengeKills > 0 then return true end
        end
        return false
    end
    for _, class in ipairs(Rules.CLASSES) do
        if Has(class) then classes[class], count = true, count + 1 end
    end
    profile.revengeClasses, profile.stats.revengeClasses = classes, count
end

function VengeanceState.Repair(state)
    state.schema = Num(state.schema, VengeanceState.SCHEMA, 1)
    state.seq = Counter(state.seq)
    if not IsTable(state.profile) then state.profile = NewProfile() end
    RepairProfile(state.profile)
    for _, key in ipairs({ "rivals", "debts", "achievements", "challenges" }) do
        if not IsTable(state[key]) then state[key] = {} end
    end

    for key, rival in pairs(state.rivals) do
        if IsTable(rival) and IsString(key) and key ~= "" then
            RepairRival(key, rival)
        else
            state.rivals[key] = nil
        end
    end
    RepairRevengeClasses(state)
    for id, debt in pairs(state.debts) do
        if IsTable(debt) and IsString(id) and IsString(debt.rivalKey) and state.rivals[debt.rivalKey] then
            debt.id = id
            debt.status = VALID_DEBT_STATUS[debt.status] and debt.status or "WANTED"
            debt.value = Num(debt.value, Rules.SCORING.DEBT_VALUE_PER_DEATH, 0)
            debt.createdAt = Num(debt.createdAt, 0, 0)
        else
            state.debts[id] = nil
        end
    end
    for _, rival in pairs(state.rivals) do
        rival.debtIds = Filter(rival.debtIds, function(id) return state.debts[id] ~= nil end)
    end

    state.ledger = Filter(state.ledger, function(e) return IsTable(e) and IsString(e.type) end)
    state.keys = Filter(state.keys, IsString)
    for id, record in pairs(state.achievements) do
        if not IsTable(record) then state.achievements[id] = nil end
    end
    state.challengeLog = Filter(state.challengeLog, IsTable)
end
