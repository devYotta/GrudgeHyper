-- GrudgeHyper Services/NameSuggestions.lua
-- Completes a player's name while the user types it, like the game's mailbox does: Kindred nearby, players of recent
-- whispers, and the names the game itself suggests. Whispers are never read, only who they were with, for this session.
local _, ns = ...

local L = ns.L
local MAX_RECENT, MAX_FROM_GAME = 20, 10

--- deps: kindred, pact, identity, units, safeApi
function ns.CreateNameSuggestions(deps)
    local identity, api = deps.identity, deps.safeApi
    local recent = {} -- names, the last one first
    local suggestions = {}

    --- "First Surname" from any way the game writes a name, or nil.
    function suggestions.Read(raw)
        local name = identity.Spaced(raw)
        return ns.GuildBoard.ReadName(name) and name or nil
    end

    --- A whisper was sent or received.
    function suggestions.OnWhisper(rawName)
        local name = suggestions.Read(api.ToString(rawName))
        if not name then return end
        for i = #recent, 1, -1 do if recent[i]:lower() == name:lower() then table.remove(recent, i) end end
        table.insert(recent, 1, name)
        recent[MAX_RECENT + 1] = nil
    end

    local function FromGame(text)
        local find = api.Has(C_AutoComplete, "GetAutoCompleteResults") and C_AutoComplete.GetAutoCompleteResults or GetAutoCompleteResults
        if type(find) ~= "function" then return {} end
        local flags = type(Enum) == "table" and Enum.AutoCompleteEntryFlag
        local ok, results = api.Call(find, text, MAX_FROM_GAME, #text, true, AUTOCOMPLETE_FLAG_ALL or 0xFFFFFFFF,
            type(flags) == "table" and flags.Bnet or AUTOCOMPLETE_FLAG_BNET or 8) -- everybody except Battle.net names
        local names = {}
        for _, entry in ipairs(ok and api.IsReadable(results) and type(results) == "table" and results or {}) do
            names[#names + 1] = suggestions.Read(api.ToString(type(entry) == "table" and entry.name or entry))
        end
        return names
    end

    local function Matches(name, text)
        name = name:lower()
        return name:sub(1, #text) == text or name:find(" " .. text, 1, true) ~= nil
    end

    --- Up to max players whose name begins with the text: { name, class, source }. Without text, Kindred and recent whispers.
    function suggestions.For(text, max)
        text = identity.Clean(text):gsub("%-", " "):lower()
        local list, known = {}, { [identity.Canonical(deps.units.OwnFullName())] = true }
        local function Add(name, source, class)
            local key = identity.Canonical(name)
            if #list >= max or known[key] or not Matches(name, text) or deps.pact.IsTaken(key) then return end
            known[key] = true
            list[#list + 1] = { name = name, class = class, source = source }
        end
        if deps.kindred.Status() ~= "demo" or deps.pact.IsDemo() then
            for _, entry in ipairs(deps.kindred.List()) do Add(entry.name, L("Kindred"), entry.class) end
        end
        for _, name in ipairs(recent) do Add(name, L("Whisper")) end
        if text ~= "" then
            for _, name in ipairs(FromGame(text)) do Add(name, "") end
        end
        return list
    end

    return suggestions
end
