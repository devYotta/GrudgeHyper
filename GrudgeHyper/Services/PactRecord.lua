-- GrudgeHyper Services/PactRecord.lua
-- What the members of a pact did in the last 30 days: for every member their Vengeance Points, slain targets and answered rallies. Everybody counts for themselves and tells it with each greeting.
local _, ns = ...

local PactBoard, Rules = ns.PactBoard, ns.VengeanceRules

--- deps: pactRepo, pactSync, pactRallies, profiles, settings, units, calendar, bus
function ns.CreatePactRecord(deps)
    local repo, sync, rallies, calendar = deps.pactRepo, deps.pactSync, deps.pactRallies, deps.calendar
    local record = {}

    local function IsRecent(at) return calendar.Now() - at < PactBoard.KEEP_SECONDS end

    -- A rally that its caller canceled before the user answered was not missed.
    local function OwnStats()
        local pact, stats = repo.Pact(), { kills = 0, told = 0, helped = 0 }
        local own = deps.settings.Get("shareProfile") == true and deps.profiles.Own()
        stats.points = own and own.points or nil
        for _, at in ipairs(pact and pact.ownKills or {}) do
            if IsRecent(at) then stats.kills = stats.kills + 1 end
        end
        for _, entry in ipairs(rallies.List()) do
            if entry.isAnswered then stats.helped = stats.helped + 1 end
            if not entry.isOwn and (entry.isAnswered or rallies.IsOver(entry) and entry.result ~= "canceled") then stats.told = stats.told + 1 end
        end
        return stats
    end
    sync.AttachStats(OwnStats)

    --- { points, rank, kills, told, helped, percent }, or nil before the member told. points and rank are nil when they
    --- don't show their profile, percent while they had no rally to answer.
    function record.Of(member)
        local pact = repo.Pact()
        local isOwn = member.key == repo.OwnKey()
        local stats = pact and (isOwn and OwnStats() or pact.stats[member.key])
        if not stats then return nil end
        if isOwn then
            local own = deps.profiles.Own()
            stats.points = own and own.points -- the user sees their own in any case
        end
        return {
            points = stats.points, rank = stats.points and (Rules.RankFor(stats.points)) or nil, kills = stats.kills,
            told = stats.told, helped = stats.helped, percent = stats.told > 0 and ns.Util.Round(stats.helped / stats.told * 100) or nil,
        }
    end

    return record
end
