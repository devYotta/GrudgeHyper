-- GrudgeHyper Domain/KillMoments.lua
-- What makes a kill special, and how the kill banner words it. Pure rules: no frames, no saved data.
-- To add a kind: an entry here, an emblem in UI/Icons.lua (KILL_EMBLEMS), and in UI/Assets.lua its image and
-- its spoken word (VOICE_ and the id).
local _, ns = ...

local KillMoments = { STREAK_MIN = 3 }
ns.KillMoments = KillMoments

local Util = ns.Util

-- The first kind that matches is used, so the rarest comes first.
--   rgb: color of the heading, light and bar    seconds: time on screen before it fades
--   grand: also shows the crest behind the emblem    sample: facts for the preview
KillMoments.KINDS = {
    {
        id = "COMEBACK", rgb = { 0.60, 0.86, 0.42 }, seconds = 3.2, grand = true,
        matches = function(f) return f.comeback end,
        heading = function() return "THE SCORE IS EVEN" end,
        line = function(f) return string.format("%s each. They used to be far ahead.", Util.CountOf(f.kills, "kill")) end,
        sample = { revenge = true, settled = 1, streak = 2, comeback = true, kills = 5, deaths = 5, vp = 30 },
    },
    {
        id = "NEMESIS", rgb = { 0.45, 0.78, 1.00 }, seconds = 3.6, grand = true,
        matches = function(f) return f.revenge and f.deaths >= ns.VengeanceRules.NEMESIS.ARCH_DEATHS end,
        heading = function() return "NEMESIS SLAIN" end,
        line = function(f) return string.format("They have killed you %d times. Not today.", f.deaths) end,
        sample = { revenge = true, settled = 1, streak = 1, kills = 3, deaths = 7, vp = 30 },
    },
    {
        id = "GIANT", rgb = { 1.00, 0.56, 0.20 }, seconds = 3.2, grand = true,
        matches = function(f) return f.levelGap >= ns.VengeanceRules.GIANT_LEVEL_GAP end,
        heading = function() return "GIANT SLAIN" end,
        line = function(f)
            return string.format(f.levelGap >= ns.KillRules.SKULL_LEVEL_GAP and "At least %d levels above you. Didn't help them."
                or "They were %d levels above you. Didn't help them.", f.levelGap)
        end,
        sample = { revenge = true, settled = 1, streak = 1, kills = 1, deaths = 1, levelGap = 8, vp = 45 },
    },
    {
        id = "HUNT", rgb = { 0.36, 0.90, 0.52 }, seconds = 3.2, grand = true,
        matches = function(f) return f.huntedBy ~= nil end,
        heading = function() return "HUNT TARGET SLAIN" end,
        line = function(f)
            return f.isOwnHunt and "You put them on The Hunt, and you ended it." or string.format("Nominated by %s. Your guild is avenged.", f.huntedBy)
        end,
        sample = { huntedBy = "a guildmate", kills = 1, deaths = 1, vp = 25 },
    },
    {
        id = "PACT", rgb = { 0.72, 0.50, 1.00 }, seconds = 3.2, grand = true,
        matches = function(f) return f.pactBy ~= nil end,
        heading = function() return "PACT TARGET SLAIN" end,
        line = function(f)
            return f.isOwnPact and "You named them, and you ended it." or string.format("Nominated by %s. The pact is avenged.", f.pactBy)
        end,
        sample = { pactBy = "a pact member", kills = 1, deaths = 1, vp = 25 },
    },
    {
        id = "STREAK", rgb = { 1.00, 0.38, 0.16 }, seconds = 2.9,
        matches = function(f) return f.revenge and f.streak >= KillMoments.STREAK_MIN end,
        heading = function(f) return "REVENGE STREAK x" .. f.streak end,
        line = function(f) return string.format("%d revenge kills in a row.", f.streak) end,
        sample = { revenge = true, settled = 1, streak = 4, kills = 2, deaths = 2, vp = 30 },
    },
    {
        id = "REVENGE", rgb = { 0.94, 0.24, 0.20 }, seconds = 2.7,
        matches = function(f) return f.revenge end,
        heading = function(f) return f.settled > 1 and "BLOOD DEBTS SETTLED" or "BLOOD DEBT SETTLED" end,
        line = function(f)
            return f.settled > 1 and string.format("%d debts paid at once. Revenge is yours.", f.settled) or "Revenge is yours."
        end,
        sample = { revenge = true, settled = 1, streak = 1, kills = 1, deaths = 1, vp = 45 },
    },
    {
        id = "GRUDGE", rgb = { 0.97, 0.74, 0.30 }, seconds = 2.4,
        matches = function() return true end,
        heading = function(f) return f.kills > 1 and "GRUDGE SETTLED AGAIN" or "GRUDGE SETTLED" end,
        line = function(f)
            return f.note ~= "" and "\"" .. Util.Truncate(f.note, 60) .. "\"" or "They had it coming."
        end,
        sample = { kills = 1, deaths = 0, note = "Camped me at the bridge", vp = 25 },
    },
}

--- facts: { revenge, settled, streak, comeback, kills, deaths, levelGap, note, huntedBy, isOwnHunt, pactBy, isOwnPact }; kills and
--- deaths are the score against this player, huntedBy the member who put them on The Hunt, isOwnHunt true when that
--- was the user, and pactBy and isOwnPact the same for a target of the pact. Anything unknown may be left out.
--- Returns { id, rgb, seconds, grand, heading, line }.
function KillMoments.Describe(facts)
    local f = {
        revenge = facts.revenge == true, comeback = facts.comeback == true, note = facts.note or "",
        settled = Util.Number(facts.settled, 0), streak = Util.Number(facts.streak, 0),
        kills = Util.Number(facts.kills, 0), deaths = Util.Number(facts.deaths, 0),
        levelGap = Util.Number(facts.levelGap, 0), huntedBy = facts.huntedBy, isOwnHunt = facts.isOwnHunt == true,
        pactBy = facts.pactBy, isOwnPact = facts.isOwnPact == true,
    }
    for _, kind in ipairs(KillMoments.KINDS) do
        if kind.matches(f) then
            return {
                id = kind.id, rgb = kind.rgb, seconds = kind.seconds, grand = kind.grand == true,
                heading = kind.heading(f), line = kind.line(f),
            }
        end
    end
end
