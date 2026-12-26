-- GrudgeHyper Services/PlayerQueries.lua
-- Read-only questions the UI and alerts ask about a player: title, record line, search and filters.
-- `counts` is the optional result of players.DeathCounts(), shared across one refresh.
local _, ns = ...

local L = ns.L

--- deps: players, identity
function ns.CreatePlayerQueries(deps)
    local players, identity = deps.players, deps.identity
    local queries = {}

    --- title tier, number of confirmed death recaps
    function queries.Title(playerKey, counts)
        local canonical = identity.Canonical(playerKey)
        local count = counts and (counts[canonical] or 0) or players.DeathCount(canonical)
        return ns.Titles.ForCount(count), count
    end

    function queries.Line(playerKey, counts)
        local tier = queries.Title(playerKey, counts)
        local tally = players.Tally(playerKey)
        local grudge = players.FindGrudge(playerKey)
        return string.format("%s %s[%s]|r  |cffe8b85a%s|r",
            grudge and identity.Display(grudge.key, grudge.name, grudge.realm) or identity.Display(playerKey, playerKey),
            tier.color, tier.label, L("%dK / %dD", tally.kills, tally.deaths))
    end

    local function MatchesSearch(item, query, counts)
        local needle = string.lower(identity.Trim(query))
        if needle == "" then
            return true
        end
        local key = identity.DisplayKey(item)
        local note = item.note or ""
        if note == "" then
            local grudge = players.FindGrudge(key, item.name, item.realm)
            note = grudge and grudge.note or ""
        end
        local haystack = table.concat({
            key, item.name or "", item.class or "", item.zone or "", note, queries.Title(key, counts).label,
        }, " ")
        return string.find(string.lower(haystack), needle, 1, true) ~= nil
    end

    --- filters: { class, zone, titleId, search }; "ALL" or nil disables a filter.
    function queries.Matches(item, filters, counts)
        local function Active(value) return value ~= nil and value ~= "ALL" end
        if Active(filters.class) and string.upper(item.class or "UNKNOWN") ~= string.upper(filters.class) then
            return false
        end
        if Active(filters.zone) and (item.zone or "Unknown zone") ~= filters.zone then
            return false
        end
        if Active(filters.titleId) and queries.Title(identity.DisplayKey(item), counts).id ~= filters.titleId then
            return false
        end
        return MatchesSearch(item, filters.search, counts)
    end

    --- Sorted distinct classes and zones of a map or list of player records.
    function queries.FilterOptions(records)
        local classes, zones, seen = {}, {}, { class = {}, zone = {} }
        local function Add(kind, list, value)
            if value and value ~= "" and not seen[kind][value] then
                seen[kind][value] = true
                list[#list + 1] = value
            end
        end
        for _, record in pairs(records) do -- pairs: the grudge list is keyed by player, not by index
            if type(record) == "table" then
                if record.class ~= "Unknown" then
                    Add("class", classes, string.upper(record.class or ""))
                end
                Add("zone", zones, record.zone)
            end
        end
        table.sort(classes)
        table.sort(zones)
        return classes, zones
    end

    return queries
end
