-- GrudgeHyper Data/EncounteredGuilds.lua
-- Guilds of players the user met, saved per ruleset with the date. Only what a member told the user directly.
local _, ns = ...

local GuildSummary = ns.GuildSummary
local DAY = 86400
local KEEP_SECONDS, OLD_SECONDS, BACKED_SECONDS = 90 * DAY, 30 * DAY, 7 * DAY
local MAX_GUILDS, MAX_MEMBERS = 200, 20

--- deps: servers, calendar
function ns.CreateEncounteredGuilds(deps)
    local servers, calendar = deps.servers, deps.calendar
    local checked = setmetatable({}, { __mode = "k" }) -- tables read this session
    local guilds = {}

    -- Removes entries of a table until `max` are left, the ones with the oldest `at` first.
    local function Shrink(entries, max)
        while ns.Util.Count(entries) > max do
            local oldest
            for key, entry in pairs(entries) do
                if not oldest or entry.at < entries[oldest].at then oldest = key end
            end
            entries[oldest] = nil
        end
    end

    local function ReadGuild(saved)
        local guild = { at = 0, members = {} }
        for key, member in pairs(type(saved) == "table" and type(saved.members) == "table" and saved.members or {}) do
            local summary = type(member) == "table" and GuildSummary.Copy(member.summary)
            if summary and type(member.name) == "string" and type(member.at) == "number" then
                guild.members[key] = { name = member.name, at = member.at, summary = summary }
                guild.at = math.max(guild.at, member.at)
            end
        end
        return next(guild.members) and guild or nil
    end

    -- Guild name -> { at, members = { [key] = { name, at, summary } } }, or nil without open saved data.
    local function Store()
        local server = servers.Active()
        if not server then return nil end
        local saved = server.encounteredGuilds
        if type(saved) ~= "table" or not checked[saved] then
            local clean = {}
            for name, guild in pairs(type(saved) == "table" and saved or {}) do
                clean[name] = type(name) == "string" and ReadGuild(guild) or nil
            end
            checked[clean], server.encounteredGuilds = true, clean
        end
        local store, now = server.encounteredGuilds, calendar.Now()
        for name, guild in pairs(store) do
            if now - guild.at > KEEP_SECONDS then store[name] = nil end
        end
        return store
    end

    --- key, name: the member who told the user about their guild.
    function guilds.Add(guildName, key, name, summary)
        local store, now = Store(), calendar.Now()
        if not store then return end
        local guild = store[guildName] or { members = {} }
        guild.at, guild.members[key] = now, { name = name, at = now, summary = summary }
        store[guildName] = guild
        Shrink(guild.members, MAX_MEMBERS)
        Shrink(store, MAX_GUILDS)
    end

    --- One guild as the list shows it. The newest report counts; backedBy is how many members said about the same
    --- during the last 7 days, the newest one included.
    function guilds.Describe(guildName, guild)
        local now, newest, backedBy = calendar.Now(), nil, 0
        for _, member in pairs(guild.members) do
            if not newest or member.at > newest.at or (member.at == newest.at and member.name < newest.name) then newest = member end
        end
        for _, member in pairs(guild.members) do
            if now - member.at <= BACKED_SECONDS and GuildSummary.IsSimilar(member.summary, newest.summary) then backedBy = backedBy + 1 end
        end
        return {
            name = guildName, summary = newest.summary, at = newest.at, contact = newest.name, met = ns.Util.Count(guild.members),
            backedBy = backedBy, isOld = now - newest.at > OLD_SECONDS,
        }
    end

    function guilds.List()
        local list = {}
        for name, guild in pairs(Store() or {}) do list[#list + 1] = guilds.Describe(name, guild) end
        return list
    end

    return guilds
end
