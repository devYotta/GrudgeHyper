-- GrudgeHyper Domain/NameMask.lua
-- Hides who is meant in a log that the user may share: "Vexa Gravewhisper" becomes "Enemy 1" in every line. A list at
-- the end tells what matters about each name for finding a problem, but not the name.
local _, ns = ...

local NameMask = {}
ns.NameMask = NameMask

local OPEN, CLOSE = "\1", "\2" -- around a name in a stored line
local WORD = "[%a\128-\255][%w\128-\255']*"

function NameMask.Mark(name) return OPEN .. name:gsub("[%c]", "") .. CLOSE end
function NameMask.Unmark(text) return (text:gsub("[\1\2]", "")) end

--- deps: identity, ownName, known (list of canonical names to look for in unmarked text), isEnemy(canonical),
---       relations(canonical) -> list of texts
function ns.CreateNameMask(deps)
    local identity = deps.identity
    local ownKey = identity.Canonical(deps.ownName)
    local aliases = { [ownKey] = "You" }
    local order, counts, known = {}, {}, { [ownKey] = true }
    for _, key in ipairs(deps.known) do
        if #key >= 3 then known[key] = true end
    end
    local ownFirst = identity.SplitCanonical(ownKey)
    local mask = {}

    local function AliasOf(name)
        local key = identity.Canonical(name)
        if aliases[key] then return aliases[key] end
        -- The same player written in another way, which can be the problem itself.
        for other, alias in pairs(aliases) do
            if identity.LooselySame(key, other) and not alias:find("(", 1, true) then
                aliases[key] = alias .. (key:find("-", 1, true) and " (with surname)" or " (first name only)")
                return aliases[key]
            end
        end
        local kind = deps.isEnemy(key) and "Enemy" or "Player"
        counts[kind] = (counts[kind] or 0) + 1
        aliases[key] = kind .. " " .. counts[kind]
        order[#order + 1] = { key = key, name = name, alias = aliases[key] }
        known[key] = true
        return aliases[key]
    end

    -- Names in text that comes from the game, like an error message: "First Surname", "First-Surname", or a single
    -- name with its capital letter.
    local function HideUnmarked(text)
        local result, position = {}, 1
        while true do
            local from, to = text:find(WORD, position)
            if not from then break end
            local word, _, last = text:sub(from, to), text:find("^[ %-]" .. WORD, to + 1)
            local both = last and text:sub(from, last)
            local isBoth = both and known[identity.Canonical(both)]
            local isOne = not isBoth and word ~= word:lower() and (known[word:lower()] or word:lower() == ownFirst)
            result[#result + 1] = text:sub(position, from - 1)
            result[#result + 1] = isBoth and AliasOf(both) or isOne and AliasOf(word) or word
            position = (isBoth and last or to) + 1
        end
        return table.concat(result) .. text:sub(position)
    end

    --- One line without names and player IDs, and without the game's codes for colors and links.
    function mask.Apply(line)
        line = line:gsub("Player%-[%w%-]+", "<player ID>"):gsub("|", "/")
        local result, position = {}, 1
        for from, name, after in line:gmatch("()\1([^\1\2]*)\2()") do
            result[#result + 1] = HideUnmarked(line:sub(position, from - 1))
            result[#result + 1] = AliasOf(name)
            position = after
        end
        return table.concat(result) .. HideUnmarked(line:sub(position))
    end

    --- What is known about each hidden name.
    function mask.Legend()
        local list = {}
        for i, entry in ipairs(order) do
            local facts = deps.relations(entry.key)
            table.insert(facts, 1, entry.key:find("-", 1, true) and "first name and surname" or "one name only")
            if entry.name:find("[\128-\255]") then table.insert(facts, 2, "with letters outside of English") end
            if entry.name:find("'", 1, true) then table.insert(facts, 2, "with an apostrophe") end
            list[i] = entry.alias .. ": " .. table.concat(facts, ", ")
        end
        return list
    end

    return mask
end
