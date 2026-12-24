-- GrudgeHyper Domain/Titles.lua
-- Grudge titles, derived only from how often a player appears in confirmed death recaps.
local _, ns = ...

local L = ns.L
local Titles = {}
ns.Titles = Titles

-- Ascending by minCount.
Titles.TIERS = {
    { id = "none",         label = L("Unmarked"),       minCount = 0,  color = "|cff8899aa" },
    { id = "one",          label = L("Skirmish Rat"),   minCount = 1,  color = "|cffe0e0e0" },
    { id = "two_five",     label = L("Rabid Dog"),      minCount = 2,  color = "|cff66ccff" },
    { id = "five_ten",     label = L("Mangy Jackal"),   minCount = 6,  color = "|cffa3e635" },
    { id = "ten_twenty",   label = L("Plague Vulture"), minCount = 11, color = "|cfffbbf24" },
    { id = "twenty_forty", label = L("Swamp Leech"),    minCount = 21, color = "|cfffb923c" },
    { id = "forty_plus",   label = L("Bog Cockroach"),  minCount = 40, color = "|cffff4444" },
}

function Titles.ForCount(count)
    local n = tonumber(count) or 0
    local result = Titles.TIERS[1]
    for _, tier in ipairs(Titles.TIERS) do
        if n >= tier.minCount then
            result = tier
        end
    end
    return result
end
