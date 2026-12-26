-- GrudgeHyper Domain/Identity.lua
-- Canonical player identity. A player is stored under the lower-case key "name-realm", or "name" when
-- the realm is unknown. On WoW Forever the "realm" part is the character's surname: UnitName returns it
-- separately, while the death recap and chat lines write "First Surname". Split accepts both forms. Chat
-- lines and recaps often omit the realm that targeting records, so lookups may also match "same name,
-- one side has no realm" - but only when that match is unique.
local _, ns = ...

local MAX_CLEANED = 3000

-- The name without "-realm" at its end, or nil when it does not end like that.
local function WithoutRealm(name, realm)
    local length = #name - #realm - 1
    return length > 0 and name:sub(length + 1) == "-" .. realm and name:sub(1, length) or nil
end

--- deps.toString(value): returns a plain string, or nil for nil / secret / non-text values.
function ns.CreateIdentity(deps)
    local toString = deps.toString
    local cleaned, cleanedCount = {}, 0 -- text -> cleaned text, because the same names are asked for again and again
    local identity = {}

    function identity.Trim(text)
        local s = toString(text)
        return s and s:match("^%s*(.-)%s*$") or ""
    end

    --- Control characters removed, whitespace collapsed. "" for anything unusable.
    function identity.Clean(raw)
        local s = toString(raw)
        if not s then
            return ""
        end
        local known = cleaned[s]
        if known then
            return known
        end
        if cleanedCount >= MAX_CLEANED then
            cleaned, cleanedCount = {}, 0
        end
        known = (s:gsub("[%c]", ""):gsub("%s+", " ")):match("^%s*(.-)%s*$") or ""
        cleaned[s], cleanedCount = known, cleanedCount + 1
        return known
    end

    --- fullKey, shortName, realm ("" when unknown). Explicit name/realm win over parsing rawKey.
    function identity.Split(rawKey, rawName, rawRealm)
        local key = identity.Clean(rawKey)
        local name = identity.Clean(rawName)
        local realm = identity.Clean(rawRealm)
        if name == "" then
            name = key
        end
        if realm ~= "" and name ~= "" then
            local short = WithoutRealm(name, realm) or name
            return short .. "-" .. realm, short, realm
        end
        local parsedName, parsedRealm = key:match("^([^%-]+)%-(.+)$")
        if not parsedName then
            parsedName, parsedRealm = key:match("^(%S+) (.+)$") -- "First Surname"
        end
        if parsedName then
            parsedName, parsedRealm = identity.Clean(parsedName), identity.Clean(parsedRealm)
            if parsedName ~= "" and parsedRealm ~= "" then
                return parsedName .. "-" .. parsedRealm, parsedName, parsedRealm
            end
        end
        return key, key, realm
    end

    --- Lower-case storage key, "" when there is no usable name.
    function identity.Canonical(rawKey, name, realm)
        return string.lower((identity.Split(rawKey, name, realm)))
    end

    function identity.EntryCanonical(storageKey, entry)
        return identity.Canonical(entry.key or storageKey, entry.name, entry.realm)
    end

    --- "" and "unknown" never identify a real player.
    function identity.IsUsable(canonical)
        return canonical ~= nil and canonical ~= "" and canonical ~= "unknown"
    end

    --- name, realm ("" when unknown) of a canonical key.
    function identity.SplitCanonical(canonical)
        local name, realm = tostring(canonical or ""):match("^([^%-]+)%-(.+)$")
        if name then
            return name, realm
        end
        return tostring(canonical or ""), ""
    end

    --- Equal, or same name with the realm missing on at least one side.
    function identity.LooselySame(a, b)
        if not a or not b or a == "" or b == "" then
            return false
        end
        if a == b then
            return true
        end
        local nameA, realmA = identity.SplitCanonical(a)
        local nameB, realmB = identity.SplitCanonical(b)
        return nameA == nameB and (realmA == "" or realmB == "")
    end

    --- The single lookup used for grudges, tallies and encounters. Returns entry, storageKey or nil.
    --- Order: exact key, then canonical scan, then a UNIQUE loose match. hasCompetitor(canonical)
    --- vetoes the loose step when the name is known on another realm. keys: the storage keys worth looking at, for a
    --- long list (NameIndex); without it every entry is read.
    function identity.FindEntry(map, canonical, hasCompetitor, keys)
        if type(map) ~= "table" or canonical == "" then
            return nil, nil
        end
        if type(map[canonical]) == "table" then
            return map[canonical], canonical
        end
        local found, foundKey, matches = nil, nil, 0
        for position, value in pairs(keys or map) do
            local key = keys and value or position
            local entry = map[key]
            if type(entry) == "table" then
                local other = identity.EntryCanonical(key, entry)
                if other == canonical then
                    return entry, key
                elseif identity.LooselySame(canonical, other) then
                    found, foundKey, matches = entry, key, matches + 1
                end
            end
        end
        if matches == 1 and not (hasCompetitor and hasCompetitor(canonical)) then
            return found, foundKey
        end
        return nil, nil
    end

    --- Display name; never repeats a realm that the name already carries.
    function identity.Display(key, rawName, rawRealm)
        local name = identity.Clean(rawName)
        local realm = identity.Clean(rawRealm)
        if name ~= "" then
            if realm == "" or name == "-" .. realm or WithoutRealm(name, realm) then
                return name
            end
            return name .. "-" .. realm
        end
        local cleanKey = identity.Clean(key)
        return cleanKey ~= "" and cleanKey or "Unknown"
    end

    --- "First Surname", the form guild messages use.
    function identity.Spaced(key, rawName, rawRealm)
        local _, name, surname = identity.Split(key, rawName, rawRealm)
        return surname ~= "" and name .. " " .. surname or name
    end

    --- Best display key of any stored or candidate record.
    function identity.DisplayKey(record)
        return record.displayKey or record.key or identity.Display(nil, record.name, record.realm)
    end

    return identity
end
