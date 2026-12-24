-- GrudgeHyper Domain/KillDemo.lua
-- Made-up kills for trying out the Kill Recaps alone. Never saved.
local _, ns = ...

ns.KillDemo = {}

local function Spells(...)
    local list = {}
    for _, spell in ipairs({ ... }) do list[#list + 1] = { name = spell[1], damage = spell[2], overkill = spell[3] } end
    return list
end

local function Person(name, class, spells)
    local person = { name = name, class = class, isPlayer = true, isYou = name == "You" or nil, damage = 0, spells = spells }
    for _, spell in ipairs(spells) do person.damage = person.damage + spell.damage end
    return person
end

--- The kills, oldest first.
function ns.KillDemo.Create(now, character)
    return {
        {
            timestamp = now - 90000, victim = "Uzgar-Splitskull", class = "SHAMAN", level = 57, guild = "Bonebreakers", isPlayer = true,
            zone = "Stranglethorn Vale", characterFullName = character, source = "Honor Kill", levelGap = -3, ownLevel = 60, players = {},
        },
        {
            timestamp = now - 4200, victim = "Vexa-Gravewhisper", class = "WARLOCK", level = 60, guild = "Night Watch", isPlayer = true,
            zone = "Duskwood", characterFullName = character, source = "Party Kill", levelGap = 0, ownLevel = 60, layerId = 77, players = {},
            fight = {
                seconds = 17,
                dealt = { Person("You", nil, Spells({ "Eviscerate", 1340, 212 }, { "Sinister Strike", 1120 }, { "Ambush", 905 })) },
                taken = { Person("Vexa Gravewhisper", "WARLOCK", Spells({ "Shadow Bolt", 1480 }, { "Corruption", 420 })) },
            },
        },
        {
            timestamp = now - 240, victim = "Skarn-Bloodeye", class = "HUNTER", level = 62, guild = "Night Watch", isPlayer = true,
            zone = "Duskwood / Raven Hill", characterFullName = character, source = "Party Kill", levelGap = 2, ownLevel = 60, layerId = 77,
            players = {
                { key = "korzul-mudfist", displayKey = "Korzul-Mudfist", name = "Korzul", realm = "Mudfist", class = "WARRIOR", level = 60, guild = "Night Watch", faction = nil, lastSeen = now - 246 },
                { key = "uzgar-splitskull", displayKey = "Uzgar-Splitskull", name = "Uzgar", realm = "Splitskull", class = "SHAMAN", level = 57, lastSeen = now - 300 },
            },
            fight = {
                seconds = 41,
                dealt = {
                    Person("You", nil, Spells({ "Eviscerate", 1610, 95 }, { "Sinister Strike", 1490 }, { "Backstab", 700 })),
                    Person("Mira Dawnfield", "PRIEST", Spells({ "Mind Blast", 820 }, { "Shadow Word: Pain", 510 })),
                    { name = "Wolf", isPlayer = false, damage = 160, spells = Spells({ "Bite", 160 }) },
                },
                taken = {
                    Person("Skarn Bloodeye", "HUNTER", Spells({ "Aimed Shot", 1250 }, { "Arcane Shot", 610 })),
                    Person("Korzul Mudfist", "WARRIOR", Spells({ "Mortal Strike", 740 })),
                },
            },
        },
    }
end
