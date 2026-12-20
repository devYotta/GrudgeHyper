-- GrudgeHyper Domain/GuildSummary.lua
-- What players of other guilds see about a guild: a few numbers, never names, targets, calls or places.
-- The numbers come from one member's addon, so they are for display only.
local _, ns = ...

local WireFormat = ns.WireFormat
local MAX_NAME, MAX_NUMBER = 40, 9999

local GuildSummary = {}
ns.GuildSummary = GuildSummary

-- Numbers in sending order. finished: calls for help that ended in the last 30 days, avenged: those that ended with
-- the enemy killed. rewards: approved in the last 12 months, paid and unanswered: what their winners said.
local NUMBERS = { "active", "avenged", "finished", "paid", "unanswered", "rewards" }

--- Guild name, the numbers, 1 when the guild is recruiting.
function GuildSummary.Fields(guild, summary)
    local fields = { guild }
    for _, name in ipairs(NUMBERS) do fields[#fields + 1] = math.min(MAX_NUMBER, summary[name]) end
    fields[#fields + 1] = summary.isRecruiting and 1 or 0
    return unpack(fields)
end

--- guild, summary from received fields, or nil when they make no sense.
function GuildSummary.Read(fields)
    local guild, summary = fields[1], {}
    if not guild or guild == "" or #guild > MAX_NAME then return nil end
    for i, name in ipairs(NUMBERS) do
        summary[name] = WireFormat.ReadNumber(fields[i + 1], MAX_NUMBER)
        if not summary[name] then return nil end
    end
    local recruiting = WireFormat.ReadNumber(fields[#NUMBERS + 2], 1)
    if not recruiting or summary.active < 1 or summary.avenged > summary.finished
        or summary.paid + summary.unanswered > summary.rewards then
        return nil
    end
    summary.isRecruiting = recruiting == 1
    return guild, summary
end

--- Checked copy of a saved summary, or nil.
function GuildSummary.Copy(saved)
    if type(saved) ~= "table" then return nil end
    local fields = { "x" }
    for _, name in ipairs(NUMBERS) do fields[#fields + 1] = tostring(saved[name]) end
    fields[#fields + 1] = saved.isRecruiting == true and "1" or "0"
    return (select(2, GuildSummary.Read(fields)))
end

--- Whether two members reported about the same. Every member has seen slightly different things.
function GuildSummary.IsSimilar(a, b)
    for _, name in ipairs(NUMBERS) do
        if math.abs(a[name] - b[name]) > math.max(2, 0.2 * math.max(a[name], b[name])) then return false end
    end
    return true
end
