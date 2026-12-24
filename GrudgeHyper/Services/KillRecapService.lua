-- GrudgeHyper Services/KillRecapService.lua
-- Adds the details of the fight to each recorded kill: where it happened, who was around, and who dealt which damage. The
-- damage comes from Blizzard's damage meter, which only becomes readable some seconds after combat.
local _, ns = ...

local CHECK_SECONDS, MAX_READS, MAX_WAIT_SECONDS = 2, 15, 900
local NEARBY_SECONDS, MAX_NEARBY = 180, 8 -- who counts as being around, and how many are kept
local MAX_PEOPLE, MAX_SPELLS = 12, 8

--- deps: meter, players, identity, units, layers, worldMap, journal, clock, bus, log
function ns.CreateKillRecapService(deps)
    local meter, players, identity, units = deps.meter, deps.players, deps.identity, deps.units
    local clock, bus, log = deps.clock, deps.bus, deps.log
    local waiting = {} -- { kill, canonical, sessions, reads, since }
    local isPlanned, demo = false, nil
    local recaps = {}

    -- Enemies seen shortly before the kill, those the user targeted or hovered first.
    local function Nearby(canonical, now)
        local list = {}
        for _, item in ipairs(players.RecentEncounters(now, NEARBY_SECONDS, NEARBY_SECONDS, MAX_NEARBY)) do
            local key, entry = item.key, item.entry
            if #list < MAX_NEARBY and not identity.LooselySame(identity.EntryCanonical(key, entry), canonical) then
                list[#list + 1] = {
                    key = key, displayKey = entry.displayKey, name = entry.name, realm = entry.realm, class = entry.class,
                    level = entry.level, guild = entry.guild, faction = entry.faction, lastSeen = entry.lastSeen,
                }
            end
        end
        return list
    end

    local function ByDamage(a, b)
        if a.damage ~= b.damage then return a.damage > b.damage end
        return a.name < b.name
    end

    -- Rows of the damage meter, added up for each attacker. What the user's pet did counts as the user's.
    local function AddUp(rows)
        local list, byName = {}, {}
        local own, pet = identity.Canonical(units.OwnFullName()), units.PlayerKey("pet")
        for _, row in ipairs(rows) do
            local isYou = identity.Canonical(row.name) == own or (row.isPet and pet ~= nil and row.name == pet)
            local name = isYou and "You" or row.name ~= "" and row.name or "Unknown"
            local person = byName[name]
            if not person then
                person = { name = name, class = row.class, isYou = isYou or nil, isPlayer = isYou or row.isPlayer or nil, damage = 0, spells = {} }
                byName[name] = person
                list[#list + 1] = person
            end
            local helper = row.creature ~= "" and row.creature or (isYou and row.isPet and row.name) or nil
            person.damage = person.damage + row.amount
            person.spells[#person.spells + 1] = {
                name = (row.spell or ns.L("Attack")) .. (helper and " (" .. helper .. ")" or ""), damage = row.amount,
                overkill = row.overkill > 0 and row.overkill or nil,
            }
        end
        table.sort(list, ByDamage)
        for i = #list, MAX_PEOPLE + 1, -1 do list[i] = nil end
        for _, person in ipairs(list) do
            table.sort(person.spells, ByDamage)
            for i = #person.spells, MAX_SPELLS + 1, -1 do person.spells[i] = nil end
        end
        return list
    end

    -- Returns whether this kill needs no further look.
    local function Read(item, now)
        if units.InCombat() then
            item.sessions = nil
            return now - item.since > MAX_WAIT_SECONDS
        end
        -- The newest sessions belong to this fight only until the next one starts.
        item.sessions = item.sessions or meter.RecentSessionIds(2)
        item.reads = item.reads + 1
        for _, sessionId in ipairs(item.sessions) do
            local fight = meter.Fight(sessionId, item.kill.victimGuid, item.canonical, units.GUID("player"))
            if fight then
                item.kill.fight = { seconds = fight.seconds, dealt = AddUp(fight.dealt), taken = AddUp(fight.taken) }
                log.Trace("kill recap: fight with '%s' read from session %s", item.kill.victim, sessionId)
                bus.Publish(ns.Events.KILL_DETAILED, item.kill)
                return true
            end
        end
        if #item.sessions == 0 then item.sessions = nil end
        return item.reads >= MAX_READS
    end

    local function Check()
        isPlanned = false
        local now, left = clock.Now(), {}
        for _, item in ipairs(waiting) do
            if not Read(item, now) then left[#left + 1] = item end
        end
        waiting = left
        if #waiting > 0 then isPlanned = clock.After(CHECK_SECONDS, Check) ~= nil end
    end

    local function OnKill(kill)
        local canonical, now = identity.Canonical(kill.victim), clock.Now()
        kill.layerId = deps.layers.Current()
        kill.place = deps.worldMap.OwnPosition()
        kill.ownLevel = units.OwnLevel()
        kill.players = Nearby(canonical, now)
        if not meter.KnowsEnemies() or not clock.HasTimers() then return end
        waiting[#waiting + 1] = { kill = kill, canonical = canonical, reads = 0, since = now }
        if not isPlanned then isPlanned = clock.After(CHECK_SECONDS, Check) ~= nil end
    end

    --- The recorded kills, oldest first, or the example.
    function recaps.List() return demo or deps.journal.Kills() end
    function recaps.IsDemo() return demo ~= nil end

    --- Shows or hides made-up kills. Nothing of them is saved.
    function recaps.ToggleDemo()
        demo = not demo and ns.KillDemo.Create(clock.Now(), units.OwnFullName()) or nil
        bus.Publish(ns.Events.KILL_DETAILED)
    end

    local E = ns.Events
    bus.Subscribe(E.KILL_RECORDED, OnKill)
    bus.SubscribeMany({ E.LOGS_CLEARED, E.DATA_RESET, E.RULESET_CHANGED }, function() waiting, demo = {}, nil end, 60)

    return recaps
end
