-- GrudgeHyper Platform/DamageMeter.lua
-- Read-only gateway to Blizzard's C_DamageMeter: who damaged the user, and who damaged an enemy. The game adds the hits of
-- one ability together. Never resets Blizzard's meter.
local _, ns = ...

--- deps: safeApi, identity, units
function ns.CreateDamageMeter(deps)
    local api, identity, units = deps.safeApi, deps.identity, deps.units
    local meter = {}

    function meter.IsAvailable()
        return api.Has(C_DamageMeter, "GetAvailableCombatSessions")
    end

    -- Readable session tables only.
    local function RawSessions()
        local sessions = {}
        if meter.IsAvailable() then
            local ok, available = api.Call(C_DamageMeter.GetAvailableCombatSessions)
            if ok and api.IsReadable(available) and type(available) == "table" then
                for _, info in ipairs(available) do
                    if api.IsReadable(info) and type(info) == "table" then
                        sessions[#sessions + 1] = info
                    end
                end
            end
        end
        return sessions
    end

    local function SessionId(info)
        local raw = api.FirstReadable(info.sessionID, info.id)
        return api.ToNumber(raw) or api.ToString(raw)
    end

    --- ID of the newest session, or nil.
    function meter.LatestSessionId()
        local raw = RawSessions()
        return raw[#raw] and SessionId(raw[#raw]) or nil
    end

    --- IDs of the newest sessions, the newest first.
    function meter.RecentSessionIds(count)
        local raw, ids = RawSessions(), {}
        for i = #raw, math.max(1, #raw - count + 1), -1 do ids[#ids + 1] = SessionId(raw[i]) end
        return ids
    end

    local function Kind(name)
        return type(Enum) == "table" and type(Enum.DamageMeterType) == "table" and Enum.DamageMeterType[name] or nil
    end

    --- Whether this client can tell who damaged an enemy.
    function meter.KnowsEnemies()
        return meter.IsAvailable() and Kind("EnemyDamageTaken") ~= nil and api.Has(C_DamageMeter, "GetCombatSessionFromID")
            and api.Has(C_DamageMeter, "GetCombatSessionSourceFromID")
    end

    local function IsTrue(value) return api.IsReadable(value) and value == true end

    -- Players have a class; NPCs have none. Pets are not counted as a second attacker.
    local function IsPlayerSource(details)
        local class = api.ToString(details.unitClassFilename)
        return class ~= nil and class ~= "" and not IsTrue(details.isMob) and not IsTrue(details.isPet)
    end

    local function SpellName(spellId)
        local id = api.ToNumber(spellId)
        if not id or not api.Has(C_Spell, "GetSpellName") then return nil end
        local ok, raw = api.Call(C_Spell.GetSpellName, id)
        local name = ok and identity.Clean(raw) or ""
        return name ~= "" and name or nil
    end

    -- What hit one unit, one row per ability and attacker: { name, class, isPlayer, isPet, spell, creature, amount, overkill }.
    -- nil while the data is unavailable or secret. Second result: whether every amount could be read.
    local function HitsOn(sessionId, kind, guid, creatureId)
        if not api.Has(C_DamageMeter, "GetCombatSessionSourceFromID") then return nil end
        local ok, source = api.Call(C_DamageMeter.GetCombatSessionSourceFromID, sessionId, kind, guid, creatureId)
        if not ok or not api.IsReadable(source) or type(source) ~= "table"
            or not api.IsReadable(source.combatSpells) or type(source.combatSpells) ~= "table" then
            return nil
        end
        local rows, isComplete = {}, true
        for _, spell in ipairs(source.combatSpells) do
            if not api.IsReadable(spell) or type(spell) ~= "table" then return nil end
            local details = spell.combatSpellDetails
            if api.IsSecret(details) then return nil end
            if type(details) == "table" then
                if api.IsSecret(details.unitName) or api.IsSecret(details.unitClassFilename) then return nil end
                if api.IsSecret(details.amount) or api.IsSecret(spell.totalAmount) then isComplete = false end
                rows[#rows + 1] = {
                    name = identity.Clean(details.unitName), class = api.ToString(details.unitClassFilename),
                    isPlayer = IsPlayerSource(details), isPet = IsTrue(details.isPet),
                    spell = SpellName(spell.spellID), creature = identity.Clean(spell.creatureName),
                    amount = api.ToNumber(details.amount) or api.ToNumber(spell.totalAmount) or 0,
                    overkill = api.ToNumber(spell.overkillAmount) or 0,
                }
            end
        end
        return rows, isComplete
    end

    --- Names and classes (name -> class file) of the players who damaged `ownGuid` in a session, or nil while the
    --- data is unavailable or secret.
    function meter.PlayerAttackers(sessionId, ownGuid)
        local kind = Kind("DamageTaken")
        local rows = kind and ownGuid and HitsOn(sessionId, kind, ownGuid)
        if not rows then
            return nil
        end
        local names, classes = {}, {}
        local ownName = identity.Canonical((units.PlayerKey("player")))
        for _, row in ipairs(rows) do
            if row.name ~= "" and not classes[row.name] and row.isPlayer and identity.Canonical(row.name) ~= ownName then
                classes[row.name] = row.class
                names[#names + 1] = row.name
            end
        end
        return names, classes
    end

    --- The fight against one enemy: { seconds, dealt = hits on the enemy, taken = hits on the user }. False when the
    --- enemy was not in this session, nil while the data is unavailable or secret.
    function meter.Fight(sessionId, enemyGuid, enemyCanonical, ownGuid)
        local kind = Kind("EnemyDamageTaken")
        local ok, session = api.Call(C_DamageMeter.GetCombatSessionFromID, sessionId, kind)
        if not ok or not api.IsReadable(session) or type(session) ~= "table"
            or not api.IsReadable(session.combatSources) or type(session.combatSources) ~= "table" then
            return nil
        end
        for _, source in ipairs(session.combatSources) do
            if not api.IsReadable(source) or type(source) ~= "table" or api.IsSecret(source.name) or api.IsSecret(source.sourceGUID) then
                return nil
            end
            local guid, canonical = units.ReadableGUID(source.sourceGUID), identity.Canonical(identity.Clean(source.name))
            local isEnemy = enemyGuid and guid == enemyGuid
            if not isEnemy and not (enemyGuid and guid) and identity.IsUsable(canonical) then
                isEnemy = identity.LooselySame(canonical, enemyCanonical)
            end
            if isEnemy then
                local dealt, isComplete = HitsOn(sessionId, kind, guid, api.ToNumber(source.sourceCreatureID))
                if not dealt or not isComplete then return nil end
                local ownKind = Kind("DamageTaken")
                local taken = ownKind and ownGuid and HitsOn(sessionId, ownKind, ownGuid) or {}
                return { seconds = api.ToNumber(session.durationSeconds), dealt = dealt, taken = taken }
            end
        end
        return false
    end

    return meter
end
