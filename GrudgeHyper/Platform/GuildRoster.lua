-- GrudgeHyper Platform/GuildRoster.lua
-- Who is in the user's guild, and their rank. Rank 0 is the guild master, rank 1 the rank directly below.
local _, ns = ...

local KEEP_SECONDS = 15

--- deps: safeApi, identity, units, clock
function ns.CreateGuildRoster(deps)
    local api, identity, units, clock = deps.safeApi, deps.identity, deps.units, deps.clock
    local ranks, readAt, readGuild
    local roster = {}

    local function Read()
        local found = {}
        local ok, count = api.Call(GetNumGuildMembers)
        for i = 1, ok and api.ToNumber(count) or 0 do
            local okInfo, rawName, _, rawRank = api.Call(GetGuildRosterInfo, i)
            local name, rank = okInfo and api.ToString(rawName), okInfo and api.ToNumber(rawRank)
            if name and rank then found[identity.Canonical(name)] = rank end
        end
        -- Without the user's own name the list is not loaded, or writes names in another form. Then it is no use.
        return found[identity.Canonical(units.OwnFullName())] and found or nil
    end

    local function Ranks()
        local now, guild = clock.Now(), units.Guild("player")
        if not ranks or readGuild ~= guild or now - readAt >= KEEP_SECONDS then
            ranks, readAt, readGuild = Read(), now, guild
        end
        return ranks
    end

    --- Asks the game for a fresh list. It arrives a moment later.
    function roster.Request()
        if api.Has(C_GuildInfo, "GuildRoster") then api.Call(C_GuildInfo.GuildRoster) end
    end

    --- Rank of a member by canonical name, or nil when it is not known.
    function roster.RankOf(key)
        local list = Ranks()
        return list and list[key] or nil
    end

    --- Nil when the list is not known.
    function roster.IsMember(key)
        local list = Ranks()
        if not list then return nil end
        return list[key] ~= nil
    end

    return roster
end
