-- GrudgeHyper Domain/TargetMarks.lua
-- What a targeted enemy is to the user, and how the target badge words it. Pure rules: no frames, no saved data.
-- To add a kind: an entry here, and in UI/Assets.lua its emblem (TB_EMBLEM_ and the id).
local _, ns = ...

local L = ns.L
local TargetMarks = {}
ns.TargetMarks = TargetMarks

local Util = ns.Util

local function Score(f) return L("%dK / %dD against them", f.kills, f.deaths) end

local function Bounty(f) return L("Bounty: %d VP", f.bounty) end

-- The first kind that matches is used, so the most important comes first.
--   rgb: color of the heading, glow and lines    pulse: the glow breathes    sample: facts for the preview
TargetMarks.KINDS = {
    {
        id = "GUILD", rgb = { 0.36, 0.90, 0.52 }, pulse = true,
        matches = function(f) return f.guildBy ~= nil end,
        heading = function() return L("THE HUNT") end,
        line = function(f) return f.pactBy and L("Also a pact target") or L("Nominated by %s", f.guildBy) end,
        sample = { guildBy = L("a guildmate"), isGrudge = true },
    },
    {
        id = "PACT", rgb = { 0.72, 0.50, 1.00 }, pulse = true,
        matches = function(f) return f.pactBy ~= nil end,
        heading = function() return L("PACT TARGET") end,
        line = function(f) return f.pactReason ~= "" and "\"" .. Util.Shorten(f.pactReason, 40) .. "\"" or L("Nominated by %s", f.pactBy) end,
        sample = { pactBy = L("a pact member"), isGrudge = true },
    },
    {
        id = "NEMESIS", rgb = { 0.45, 0.78, 1.00 }, pulse = true,
        matches = function(f) return f.title == "ARCH" or f.title == "ETERNAL" end,
        heading = function(f) return f.title == "ETERNAL" and L("ETERNAL ENEMY") or L("ARCH-NEMESIS") end,
        line = function(f)
            return f.debts > 0 and Bounty(f) or f.deaths > f.kills and L("Killed you %d times", f.deaths) or Score(f)
        end,
        sample = { title = L("ARCH"), kills = 2, deaths = 7, isGrudge = true },
    },
    {
        id = "WANTED", rgb = { 1.00, 0.32, 0.26 }, pulse = true,
        matches = function(f) return f.debts > 0 end,
        heading = function() return L("WANTED") end,
        line = Bounty,
        sample = { title = L("WANTED"), kills = 0, deaths = 2, debts = 2, bounty = 20, isGrudge = true },
    },
    {
        id = "RIVAL", rgb = { 1.00, 0.58, 0.22 },
        matches = function(f) return f.title == "BLOOD" end,
        heading = function() return L("BLOOD RIVAL") end,
        line = Score,
        sample = { title = L("BLOOD"), kills = 2, deaths = 2 },
    },
    {
        id = "GRUDGE", rgb = { 0.97, 0.74, 0.30 },
        matches = function(f) return f.isGrudge end,
        heading = function() return L("GRUDGE") end,
        line = function(f)
            return f.note ~= "" and "\"" .. Util.Shorten(f.note, 40) .. "\"" or f.kills + f.deaths > 0 and Score(f) or L("On your Grudge List")
        end,
        sample = { kills = 0, deaths = 1, isGrudge = true, note = L("Camped me at the bridge") },
    },
    {
        id = "AVENGED", rgb = { 0.60, 0.86, 0.42 },
        matches = function(f) return f.settled > 0 end,
        heading = function() return L("AVENGED") end,
        line = function(f) return L("%s settled", Util.CountOf(f.settled, "Blood Debt")) end,
        sample = { kills = 1, deaths = 1, settled = 1 },
    },
    {
        id = "PARDONED", rgb = { 0.68, 0.72, 0.78 },
        matches = function(f) return f.pardoned > 0 end,
        heading = function() return L("PARDONED") end,
        line = function() return L("You let this one go") end,
        sample = { kills = 0, deaths = 1, pardoned = 1 },
    },
}

--- facts: { title, kills, deaths, debts, bounty, settled, pardoned, isGrudge, note, guildBy, pactBy, pactReason }. title is an ID from
--- VengeanceRules.NemesisTitle, guildBy the member who put them on the guild's Most Wanted list,
--- pactBy and pactReason who named them a target of the pact, and why. Anything unknown may be left out.
--- Returns { id, rgb, pulse, marked, heading, line }, or nil for a player who needs no badge. marked: the player is
--- on the Grudge List although the badge is about something else.
function TargetMarks.Describe(facts)
    local f = { title = facts.title or "", isGrudge = facts.isGrudge == true, note = facts.note or "", guildBy = facts.guildBy,
        pactBy = facts.pactBy, pactReason = facts.pactReason or "" }
    for _, field in ipairs({ "kills", "deaths", "debts", "bounty", "settled", "pardoned" }) do
        f[field] = Util.Number(facts[field], 0)
    end
    for _, kind in ipairs(TargetMarks.KINDS) do
        if kind.matches(f) then
            return {
                id = kind.id, rgb = kind.rgb, pulse = kind.pulse == true, marked = f.isGrudge and kind.id ~= "GRUDGE",
                heading = kind.heading(f), line = kind.line(f),
            }
        end
    end
    return nil
end
