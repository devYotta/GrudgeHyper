-- GrudgeHyper Domain/NameIndex.lua
-- Finds the entries of a list that share a first name, without reading the whole list. The index of a list is built
-- when it is first needed. Whoever adds, renames or removes an entry afterwards has to tell it.
local _, ns = ...

local EMPTY = {}

--- deps.identity
function ns.CreateNameIndex(deps)
    local identity = deps.identity
    local indexes = setmetatable({}, { __mode = "k" }) -- list -> { keys = first name -> storage keys, names = storage key -> first name }
    local nameIndex = {}

    local function Drop(index, key)
        local name = index.names[key]
        local keys = name and index.keys[name]
        if not keys then return end
        index.names[key] = nil
        for i = #keys, 1, -1 do
            if keys[i] == key then table.remove(keys, i) end
        end
        if #keys == 0 then index.keys[name] = nil end
    end

    local function Put(index, key, entry)
        local name = identity.SplitCanonical(identity.EntryCanonical(key, entry))
        if index.names[key] == name then return end
        Drop(index, key)
        index.names[key] = name
        index.keys[name] = index.keys[name] or {}
        table.insert(index.keys[name], key)
    end

    --- The storage keys of all entries with this first name. The result must not be changed.
    function nameIndex.Keys(list, name)
        local index = indexes[list]
        if not index then
            index = { keys = {}, names = {} }
            for key, entry in pairs(list) do
                if type(entry) == "table" then Put(index, key, entry) end
            end
            indexes[list] = index
        end
        return index.keys[name] or EMPTY
    end

    --- After an entry was added or changed.
    function nameIndex.Update(list, key, entry)
        if indexes[list] then Put(indexes[list], key, entry) end
    end

    --- After an entry was removed.
    function nameIndex.Remove(list, key)
        if indexes[list] then Drop(indexes[list], key) end
    end

    return nameIndex
end
