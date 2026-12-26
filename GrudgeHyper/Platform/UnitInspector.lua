-- GrudgeHyper Platform/UnitInspector.lua
-- Read-only, secret-safe questions about a unit token. Returns plain Lua values or nil.
local _, ns = ...

-- Second result of UnitRace and GetPlayerInfoByGUID. The Skyborne are missing: they belong to both factions.
local RACE_FACTION = {
    Human = "Alliance", Dwarf = "Alliance", NightElf = "Alliance", Gnome = "Alliance",
    Orc = "Horde", Scourge = "Horde", Tauren = "Horde", Troll = "Horde",
}
local OPPOSITE = { Alliance = "Horde", Horde = "Alliance" }

--- deps: safeApi, identity
function ns.CreateUnitInspector(deps)
    local api, identity = deps.safeApi, deps.identity
    local playerFaction
    local ownName, ownSurname -- the last ones the game let the addon read
    local units = {}

    function units.CanInspectIdentity(unit)
        if api.Has(C_Secrets, "ShouldUnitIdentityBeSecret") then
            local ok, isSecret = api.Call(C_Secrets.ShouldUnitIdentityBeSecret, unit)
            -- The answer itself may be secret, so it is checked before being tested for truth.
            if ok and api.IsReadable(isSecret) and isSecret then
                return false
            end
        end
        return true
    end

    --- fullKey ("Name-Realm" or "Name"), name, realm - or nil when the identity is not readable.
    function units.PlayerKey(unit)
        if not units.CanInspectIdentity(unit) then
            return nil
        end
        local ok, rawName, rawRealm = api.Call(UnitName, unit)
        if not ok then
            return nil
        end
        local name = identity.Clean(rawName)
        if name == "" then
            return nil
        end
        local realm = identity.Clean(rawRealm)
        if realm ~= "" then
            return name .. "-" .. realm, name, realm
        end
        return name, name, nil
    end

    function units.Exists(unit)
        local ok, exists = api.Call(UnitExists, unit)
        return (ok and api.IsReadable(exists) and exists) and true or false
    end

    function units.IsPlayer(unit)
        if not units.Exists(unit) then
            return false
        end
        local ok, isPlayer = api.Call(UnitIsPlayer, unit)
        return ok and api.IsReadable(isPlayer) and isPlayer == true
    end

    function units.IsDead(unit)
        local ok, dead = api.Call(UnitIsDead, unit)
        return ok and api.IsReadable(dead) and dead == true
    end

    --- The value itself if it is a readable, non-empty GUID string, else nil.
    function units.ReadableGUID(value)
        if not api.IsReadable(value) or type(value) ~= "string" or value == "" then
            return nil
        end
        return value
    end

    function units.GUID(unit)
        local ok, guid = api.Call(UnitGUID, unit)
        if not ok then
            return nil
        end
        return units.ReadableGUID(guid)
    end

    --- Name lookup for a player GUID reported by the client itself.
    function units.PlayerKeyFromGUID(guid)
        local ok, _, _, _, _, _, rawName, rawRealm = api.Call(GetPlayerInfoByGUID, guid)
        local name = ok and api.ToString(rawName) or nil
        if not name or name == "" then
            return nil
        end
        local realm = api.ToString(rawRealm)
        if realm and realm ~= "" then
            return name .. "-" .. realm
        end
        return name
    end

    --- True for the GUID of a player character (not an NPC, pet or totem).
    function units.IsPlayerGUID(value)
        local guid = units.ReadableGUID(value)
        return guid ~= nil and guid:find("^Player%-") ~= nil
    end

    -- For a race of both factions: the faction of a player the game shows right now, or of a group member.
    local function FactionInView(guid, fullName)
        local ok, rawUnit = api.Call(UnitTokenFromGUID, guid)
        local unit = ok and api.ToString(rawUnit) or nil
        local okFaction, faction = api.Call(unit and UnitFactionGroup, unit)
        faction = okFaction and api.ToString(faction) or nil
        if faction then return faction end
        return fullName ~= "" and units.IsGroupedWith(fullName) and (playerFaction or units.RefreshPlayerFaction()) or nil
    end

    --- classFile, faction of a player GUID; nil for what the client does not know.
    function units.MetadataFromGUID(guid)
        local ok, _, rawClass, _, rawRace, _, rawName, rawSurname = api.Call(GetPlayerInfoByGUID, guid)
        if not ok then
            return nil, nil
        end
        local class = api.ToString(rawClass)
        return class ~= "" and class or nil,
            RACE_FACTION[api.ToString(rawRace) or ""] or FactionInView(guid, identity.Spaced(nil, rawName, rawSurname))
    end

    function units.RefreshPlayerFaction()
        local ok, faction = api.Call(UnitFactionGroup, "player")
        playerFaction = ok and api.ToString(faction) or playerFaction
        return playerFaction
    end

    function units.PlayerFaction()
        return playerFaction
    end

    --- "own" | "opposing", or nil when either side is unknown or neutral.
    function units.Allegiance(faction)
        local own = playerFaction or units.RefreshPlayerFaction()
        if not own or not faction then
            return nil
        end
        if faction == own then
            return "own"
        end
        return OPPOSITE[own] == faction and "opposing" or nil
    end

    --- "First Surname" of any readable player, the form the game uses for whispers.
    function units.FullName(unit)
        local key, name, surname = units.PlayerKey(unit)
        return key and (surname and name .. " " .. surname or name) or nil
    end

    function units.IsSelf(unit)
        return api.QueryBool(UnitIsUnit, "player", unit) == true or units.FullName(unit) == units.OwnFullName()
    end

    --- False for a group member who is too far away to be drawn.
    function units.IsNearby(unit) return api.QueryBool(UnitIsVisible, unit) ~= false end

    function units.IsOwnFaction(unit)
        local ok, faction = api.Call(UnitFactionGroup, unit)
        return units.Allegiance(ok and api.ToString(faction) or nil) == "own"
    end

    --- nil when the game does not say.
    function units.IsSelfDead() return api.QueryBool(UnitIsDeadOrGhost, "player") end
    function units.IsSelfGhost() return api.QueryBool(UnitIsGhost, "player") == true end

    function units.InCombat()
        return api.QueryBool(UnitAffectingCombat, "player") == true
    end

    --- Whether a group member is in the same copy of the world; nil when the game does not say.
    function units.IsInSameWorld(unit)
        local ok, reason = api.Call(UnitPhaseReason, unit)
        if not ok or api.IsSecret(reason) then
            return nil
        end
        return not api.IsReadable(reason)
    end

    -- The party or raid unit of a player ("First Surname"), or nil.
    local function GroupUnit(fullName)
        for _, group in ipairs({ { "party", 4 }, { "raid", 40 } }) do
            for i = 1, group[2] do
                local unit = group[1] .. i
                if units.Exists(unit) and units.FullName(unit) == fullName then return unit end
            end
        end
        return nil
    end

    --- Units of other players of the user's faction that the game shows right now: target, mouseover, group members
    --- and nameplates.
    function units.VisibleFriends()
        local list = {}
        local function Add(unit)
            if units.Exists(unit) and units.IsPlayer(unit) and units.IsOwnFaction(unit) and not units.IsSelf(unit) then list[#list + 1] = unit end
        end
        Add("target")
        Add("mouseover")
        for _, kind in ipairs({ { "party", 4 }, { "raid", 40 }, { "nameplate", 40 } }) do
            for i = 1, kind[2] do Add(kind[1] .. i) end
        end
        return list
    end

    --- Whether the friends list shows this player as online, or nil when they are not on it.
    function units.IsFriendOnline(name)
        if not api.Has(C_FriendList, "GetFriendInfo") then return nil end
        local ok, info = api.Call(C_FriendList.GetFriendInfo, name)
        if not ok or not api.IsReadable(info) or type(info) ~= "table" or not api.IsReadable(info.connected) then return nil end
        return info.connected == true
    end

    --- Names of the group members who are close enough to be drawn.
    function units.NearbyGroup()
        local list, seen = {}, {}
        for _, group in ipairs({ { "party", 4 }, { "raid", 40 } }) do
            for i = 1, group[2] do
                local unit = group[1] .. i
                local name = units.Exists(unit) and units.IsPlayer(unit) and not units.IsSelf(unit) and units.IsNearby(unit) and units.FullName(unit)
                if name and not seen[name] then list[#list + 1], seen[name] = name, true end
            end
        end
        return list
    end

    function units.IsGroupedWith(fullName)
        return GroupUnit(fullName) ~= nil
    end

    --- Like IsInSameWorld, for a group member by name.
    function units.IsMemberInSameWorld(fullName)
        local unit = GroupUnit(fullName)
        if not unit then return nil end
        return units.IsInSameWorld(unit)
    end

    local function IsHostileBy(query, unit)
        local ok, hostile = api.Call(query, "player", unit)
        return ok and api.IsReadable(hostile) and hostile == true
    end

    function units.IsOpposingPlayer(unit)
        if not units.IsPlayer(unit) then
            return false
        end
        -- Two units may only be compared when the client permits it (secret-value rules).
        local canCompare = not api.Has(C_Secrets, "CanCompareUnitTokens")
            or api.QueryBool(C_Secrets.CanCompareUnitTokens, "player", unit) ~= false
        if canCompare and (IsHostileBy(UnitIsEnemy, unit) or IsHostileBy(UnitCanAttack, unit)) then
            return true
        end
        local own = playerFaction or units.RefreshPlayerFaction()
        local ok, rawFaction = api.Call(UnitFactionGroup, unit)
        local faction = ok and api.ToString(rawFaction) or nil
        return faction ~= nil and own ~= nil and faction ~= own
    end

    --- classFile, level, faction, isSkull (each may be nil). isSkull: the level is hidden because the unit is
    --- at least 10 levels higher.
    function units.Metadata(unit)
        if not units.CanInspectIdentity(unit) then
            return nil, nil, nil, nil
        end
        local okClass, _, rawClass = api.Call(UnitClass, unit)
        local okLevel, rawLevel = api.Call(UnitLevel, unit)
        local okFaction, rawFaction = api.Call(UnitFactionGroup, unit)
        local level = okLevel and api.ToNumber(rawLevel) or nil
        local isSkull = level and level < 0 or nil
        if level and level <= 0 then
            level = nil
        end
        return okClass and api.ToString(rawClass) or nil, level, okFaction and api.ToString(rawFaction) or nil, isSkull
    end

    function units.OwnLevel()
        local ok, level = api.Call(UnitLevel, "player")
        return ok and api.ToNumber(level) or nil
    end

    --- Guild name, or nil when the player has none or the client has not loaded it yet.
    function units.Guild(unit)
        if not units.CanInspectIdentity(unit) then
            return nil
        end
        local ok, rawGuild = api.Call(GetGuildInfo, unit)
        local guild = ok and identity.Clean(rawGuild) or ""
        return guild ~= "" and guild or nil
    end

    --- The logged-in character's first name and surname ("" when it has none). The game can hide them for a while, so the
    --- last readable ones are remembered.
    function units.OwnName()
        local ok, rawName, rawSurname = api.Call(UnitNameUnmodified or UnitName, "player")
        local name = ok and identity.Clean(rawName) or ""
        if name ~= "" and not api.IsSecret(rawSurname) then
            ownName, ownSurname = name, identity.Clean(rawSurname)
        end
        return ownName or "Player", ownSurname or ""
    end

    --- False while the game has not let the addon read the name of the logged-in character.
    function units.KnowsOwnName()
        units.OwnName()
        return ownName ~= nil
    end

    --- "First Surname", or only the first name when there is no surname.
    function units.OwnFullName()
        local name, surname = units.OwnName()
        return surname ~= "" and name .. " " .. surname or name
    end

    return units
end
