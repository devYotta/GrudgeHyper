-- GrudgeHyper Services/RivalQueries.lua
-- Read model for the Vengeance Hall UI: rival rows, target status and Chronicle sentences.
local _, ns = ...

local Rules = ns.VengeanceRules

--- deps: vengeanceRepo, players, identity
function ns.CreateRivalQueries(deps)
    local repo, players, identity = deps.vengeanceRepo, deps.players, deps.identity
    local rivals = {}

    local function Describe(item)
        item.titleId, item.titleLabel = Rules.NemesisTitle(item.kills, item.deaths, item.activeCount)
        item.status = Rules.RivalStatus(item.titleId, item.activeCount, item.settled, item.pardoned)
        item.score = Rules.NemesisScore(item.deaths, item.revengeKills, item.activeCount)
        return item
    end

    local function FromRival(state, rival)
        local active, value = repo.ActiveDebts(state, rival), 0
        for _, debt in ipairs(active) do
            value = value + (debt.value or 0)
        end
        return Describe({
            key = rival.key, displayKey = rival.displayKey, name = rival.name, realm = rival.realm,
            class = rival.class, level = rival.level, zone = rival.zone, firstZone = rival.firstZone,
            firstAt = rival.firstAt, lastAt = rival.lastAt or 0,
            kills = rival.kills, deaths = rival.deaths, revengeKills = rival.revengeKills,
            settled = rival.settled, pardoned = rival.pardoned,
            streak = rival.streak, bestStreak = rival.bestStreak, debtRecords = #rival.debtIds,
            activeCount = #active, activeValue = math.min(value, Rules.SCORING.DEBT_VALUE_CAP), legacy = false,
        })
    end

    -- Grudge-listed players whose tallies predate the Vengeance Hall (read-only rows).
    local function LegacyItems(state)
        local items = {}
        for key, tally in pairs(players.AllTallies()) do
            if type(tally) == "table" then
                local canonical = identity.Canonical(key, tally.name, tally.realm)
                local kills, deaths = tonumber(tally.kills) or 0, tonumber(tally.deaths) or 0
                local grudge = canonical ~= "" and not state.rivals[canonical] and kills + deaths > 0
                    and players.FindGrudge(canonical, tally.name, tally.realm)
                if grudge then
                    items[#items + 1] = Describe({
                        key = canonical, displayKey = tally.key or canonical, name = tally.name or canonical,
                        realm = tally.realm or "", class = grudge.class or "Unknown", level = grudge.level, zone = grudge.zone,
                        lastAt = math.max(tonumber(tally.lastKillAt) or 0, tonumber(tally.lastDeathAt) or 0),
                        kills = kills, deaths = deaths, revengeKills = 0, settled = 0, pardoned = 0,
                        streak = 0, bestStreak = 0, debtRecords = 0, activeCount = 0, activeValue = 0, legacy = true,
                    })
                end
            end
        end
        return items
    end

    local function MatchesSearch(item, query)
        local needle = string.lower(identity.Trim(query))
        if needle == "" then
            return true
        end
        local haystack = table.concat({
            tostring(item.displayKey or ""), tostring(item.name or ""), tostring(item.class or ""),
            tostring(item.zone or ""), item.titleLabel, item.status,
        }, " ")
        return string.find(string.lower(haystack), needle, 1, true) ~= nil
    end

    local DEBT_FILTERS = {
        ALL = function() return true end,
        ACTIVE = function(item) return item.activeCount > 0 end,
        AVENGED = function(item) return item.settled > 0 end,
        PARDONED = function(item) return item.pardoned > 0 end,
    }
    local NEMESIS_SORT_FIELD = { DEATHS = "deaths", REVENGE = "revengeKills", RECENT = "lastAt" }

    local function SortBy(items, field, activeFirst)
        table.sort(items, function(a, b)
            if activeFirst and (a.activeCount > 0) ~= (b.activeCount > 0) then return a.activeCount > 0 end
            if a[field] ~= b[field] then return a[field] > b[field] end
            if a.lastAt ~= b.lastAt then return a.lastAt > b.lastAt end
            return tostring(a.displayKey) < tostring(b.displayKey)
        end)
        return items
    end

    --- filter: ACTIVE | ALL | AVENGED | PARDONED
    function rivals.Debts(filter, search)
        local state, items = repo.State(), {}
        for _, rival in pairs(state and state.rivals or {}) do
            local item = FromRival(state, rival)
            if item.debtRecords > 0 and (DEBT_FILTERS[filter] or DEBT_FILTERS.ACTIVE)(item) and MatchesSearch(item, search) then
                items[#items + 1] = item
            end
        end
        return SortBy(items, "lastAt", true)
    end

    --- order: SCORE | ACTIVE (active debts only) | DEATHS | REVENGE | RECENT
    function rivals.Nemeses(order, search)
        local state, items = repo.State(), {}
        if not state then
            return items
        end
        local function Consider(item)
            if item.kills + item.deaths > 0 and (order ~= "ACTIVE" or item.activeCount > 0) and MatchesSearch(item, search) then
                items[#items + 1] = item
            end
        end
        for _, rival in pairs(state.rivals) do Consider(FromRival(state, rival)) end
        for _, item in ipairs(LegacyItems(state)) do Consider(item) end
        return SortBy(items, NEMESIS_SORT_FIELD[order] or "score", false)
    end

    --- Row for one exact player, or nil when there is no local record.
    function rivals.Find(rawKey, name, realm)
        local state = repo.State()
        local rival = state and state.rivals[identity.Canonical(rawKey, name, realm)]
        return rival and FromRival(state, rival) or nil
    end

    --- Current Vengeance Points, or nil while the database is closed.
    function rivals.Points()
        local state = repo.State()
        return state and state.profile.points or nil
    end

    function rivals.CountActiveDebts()
        local state = repo.State()
        return state and repo.CountActiveDebts(state) or 0
    end

    --- Newest-first { t, text, type, rival }; optionally limited and filtered to one rival.
    function rivals.Chronicle(limit, rivalKey)
        local state, entries = repo.State(), {}
        local ledger = state and state.ledger or {}
        for i = #ledger, 1, -1 do
            local event = ledger[i]
            if not rivalKey or event.rival == rivalKey then
                local ok, text = pcall(ns.ChronicleText.Format, event)
                if ok and text then
                    entries[#entries + 1] = { t = event.t, text = text, type = event.type, rival = event.rival }
                    if limit and #entries >= limit then break end
                end
            end
        end
        return entries
    end

    --- The ledger event a stored kill produced (revenge flag, VP), if it is still recent.
    function rivals.KillEvent(kill)
        local state = kill.vhEventId and repo.State()
        local ledger = state and state.ledger or {}
        for i = #ledger, math.max(1, #ledger - 20), -1 do
            if ledger[i].id == kill.vhEventId then
                return ledger[i]
            end
        end
        return nil
    end

    --- The ledger events of all kills, by the ID that a stored kill carries.
    function rivals.KillEvents()
        local state, events = repo.State(), {}
        for _, event in ipairs(state and state.ledger or {}) do
            if event.id then events[event.id] = event end
        end
        return events
    end

    return rivals
end
