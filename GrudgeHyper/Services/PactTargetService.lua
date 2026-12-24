-- GrudgeHyper Services/PactTargetService.lua
-- The enemies a pact hunts: the user's five slots, who received them, kills with their cooldown, and sightings.
local _, ns = ...

local L = ns.L
local PactBoard, GuildBoard, WireFormat, AssistCall = ns.PactBoard, ns.GuildBoard, ns.WireFormat, ns.AssistCall
local SIGHTING_SECONDS = 180
local PIN_SECONDS = 300
local DROPPED_SECONDS = 60 -- the news that a slot is empty can arrive before the kill that emptied it
local NEEDED_AT_ONCE = 3 -- members whose slots are asked for with one answer

--- deps: pactRepo, pactSync, pact, units, identity, worldMap, environment, messages, settings, sounds, calendar, clock, bus, log
function ns.CreatePactTargetService(deps)
    local repo, sync, units = deps.pactRepo, deps.pactSync, deps.units
    local worldMap, environment, messages = deps.worldMap, deps.environment, deps.messages
    local settings, sounds, calendar = deps.settings, deps.sounds, deps.calendar
    local identity, clock, bus = deps.identity, deps.clock, deps.bus
    local alertedAt = {} -- enemy key -> time of the last alert or own report
    local targets = {}
    local Say = sync.Say
    local droppedAt = {} -- enemy key -> when a member took them off the list
    local cache          -- result of PactBoard.Targets until something changes

    local function Changed()
        cache = nil
        bus.Publish(ns.Events.PACT_CHANGED, "targets")
    end

    -- Questions ------------------------------------------------------------------------------------

    local function Compute()
        local pact = repo.Pact()
        if not pact then return {}, {}, {} end
        if not cache or cache.pact ~= pact then
            cache = { pact = pact }
            cache.list, cache.dropped, cache.byKey = PactBoard.Targets(sync.Members(), pact.targets, pact.kills, repo.Canonical)
        end
        return cache.list, cache.dropped, cache.byKey
    end

    --- Every target, the newest first: { key, enemy, class, level, reason, by, byKey, slot, since, seen }.
    function targets.List()
        local pact, list = repo.Pact(), (Compute())
        for _, target in ipairs(list) do target.seen = pact.seen[target.key] end
        return list
    end

    --- The target for a player, or nil.
    function targets.Find(key, name, realm)
        if not key or not repo.Pact() then return nil end
        local _, _, byKey = Compute()
        return byKey[identity.Canonical(key, name, realm)]
    end

    --- Like Find, but only while kills count.
    function targets.FindOpen(key, name, realm)
        return (repo.IsDemo() or not messages.BlockReason()) and targets.Find(key, name, realm) or nil
    end

    function targets.IsOwn(target) return target.byKey == repo.OwnKey() end

    --- Enemies who were killed lately: { enemy, class, by, left, kill }, the shortest wait first.
    function targets.Cooldowns()
        local pact, now, list = repo.Pact(), calendar.Now(), {}
        for _, kill in pairs(pact and pact.kills or {}) do
            local left = PactBoard.CooldownLeft(kill, now)
            if left then list[#list + 1] = { enemy = kill.enemy, class = kill.class, by = kill.by, left = left, kill = kill } end
        end
        table.sort(list, function(a, b)
            if a.left ~= b.left then return a.left < b.left end
            return a.enemy < b.enemy
        end)
        return list
    end

    --- Kills of the last 30 days, the newest first: { enemy, class, by, at }. An enemy counts once, with the last kill.
    function targets.Kills()
        local pact, list = repo.Pact(), {}
        for _, kill in pairs(pact and pact.kills or {}) do
            if calendar.Now() - kill.at < PactBoard.KEEP_SECONDS and not PactBoard.IsTakenBack(kill) then list[#list + 1] = kill end
        end
        table.sort(list, function(a, b)
            if a.at ~= b.at then return a.at > b.at end
            return a.enemy < b.enemy
        end)
        return list
    end

    --- Recent sightings with a position, for the map.
    function targets.Pins()
        local pact, now, list = repo.Pact(), calendar.Now(), {}
        for _, target in ipairs(pact and targets.List() or {}) do
            if target.seen and target.seen.position and now - target.seen.at < PIN_SECONDS then list[#list + 1] = target end
        end
        return list
    end

    local function OwnSlots(isWriting)
        local pact, key = repo.Pact(), repo.OwnKey()
        if isWriting then pact.targets[key] = pact.targets[key] or {} end
        return pact.targets[key] or {}
    end

    --- The user's slots 1 to 5: { index, target, received, others, has, misses }, target nil while it is empty.
    function targets.Slots()
        local list, pact, own = {}, repo.Pact(), repo.OwnKey()
        if not pact then return list end
        local _, dropped = Compute()
        local slots = OwnSlots()
        for index = 1, PactBoard.SLOTS do
            local entry, slot = { index = index }, slots[index]
            if slot and slot.enemy ~= "" and not (dropped[own] and dropped[own][index]) then
                entry.target, entry.has, entry.misses = slot, {}, {}
                for _, member in ipairs(sync.Members()) do
                    if member.key ~= own then
                        local version = pact.got[index] and pact.got[index][member.key] or 0
                        table.insert(version >= slot.since and entry.has or entry.misses, member)
                    end
                end
                entry.received, entry.others = #entry.has, #entry.has + #entry.misses
            end
            list[index] = entry
        end
        return list
    end

    -- Slots ----------------------------------------------------------------------------------------

    local function SendSlot(index, slot, name)
        if name then return sync.Send(name, "TGT", PactBoard.SlotFields(units.OwnFullName(), index, slot)) end
        return sync.Broadcast("TGT", PactBoard.SlotFields(units.OwnFullName(), index, slot))
    end

    -- Writes one of the user's slots and tells the pact. enemy "" empties it.
    local function Write(index, enemy, reason)
        local pact, slots = repo.Pact(), OwnSlots(true)
        local known = slots[index]
        local version = math.max(calendar.Now(), known and known.version + 1 or 0)
        local isSame = known and known.enemy ~= "" and enemy.name ~= "" and repo.Canonical(known.enemy) == repo.Canonical(enemy.name)
        slots[index] = {
            version = version, since = isSame and known.since or version, enemy = enemy.name, class = enemy.class or "UNKNOWN",
            level = tonumber(enemy.level) or 0, reason = PactBoard.ReadReason(reason),
        }
        if not isSame then pact.got[index] = {} end
        SendSlot(index, slots[index])
        Changed()
        if repo.IsDemo() and enemy.name ~= "" and not isSame then targets.DemoReceive(index) end
    end

    function targets.FreeSlot()
        for _, slot in ipairs(targets.Slots()) do
            if not slot.target then return slot.index end
        end
        return nil
    end

    --- Whether the user may name this enemy, or why not. index: the slot they would replace, if any.
    function targets.CanName(enemy, index)
        if not repo.Pact() then return false, L("You need a pact for this. Found one in the Bloodbound tab.") end
        if not index and not targets.FreeSlot() then
            return false, L("Your %d slots are full. Change or remove one of your targets first.", PactBoard.SLOTS)
        end
        if not enemy then return true end
        local listed = targets.Find(enemy.name)
        if listed and not (index and targets.IsOwn(listed) and listed.slot == index) then
            return false, L("%s is already a pact target, named by %s.", enemy.name, targets.IsOwn(listed) and L("you") or listed.by)
        end
        local left = PactBoard.CooldownLeft(repo.Pact().kills[repo.Canonical(enemy.name)], calendar.Now())
        if left then
            return false, L("Your pact killed %s. You can name them again in %s, or as soon as they kill one of you.", enemy.name,
                ns.AssistText.Duration(left))
        end
        return true
    end

    --- Puts an enemy { name, class, level } into a slot, or the first free one.
    function targets.Name(enemy, reason, index)
        local isAllowed, why = targets.CanName(enemy, index)
        if not isAllowed then
            Say(why)
            return false
        end
        Write(index or targets.FreeSlot(), enemy, reason)
        Say(L("%s is now a target of your pact.", enemy.name))
        return true
    end

    --- Changes only the reason.
    function targets.SetReason(index, reason)
        local slot = OwnSlots()[index]
        if slot and slot.enemy ~= "" then Write(index, { name = slot.enemy, class = slot.class, level = slot.level }, reason) end
    end

    function targets.Remove(index)
        local slot = OwnSlots()[index]
        if not slot or slot.enemy == "" then return end
        Write(index, { name = "" })
        Say(L("%s is no longer a target of your pact.", slot.enemy))
    end

    -- Empties own slots that no longer count.
    local function Sweep()
        if not repo.Pact() then return end
        local _, dropped = Compute()
        for index, why in pairs(dropped[repo.OwnKey()] or {}) do
            local enemy = OwnSlots()[index].enemy
            if why == "taken" then
                Say(L("%s was named by another member first, so your slot is free again.", enemy))
            elseif why == "cooldown" then
                Say(L("Your pact killed %s less than a day ago, so your slot is free again.", enemy))
            end
            Write(index, { name = "" })
        end
    end

    -- Copies of others -------------------------------------------------------------------------------

    local function Versions(slots)
        local list = {}
        for i = 1, PactBoard.SLOTS do list[i] = slots and slots[i] and slots[i].version or 0 end
        return unpack(list)
    end

    -- isGreeting: the member wants what they miss. After a single slot more may still be on the way.
    local function OnVersions(member, versions, isGreeting)
        local pact, slots = repo.Pact(), OwnSlots()
        for index = 1, PactBoard.SLOTS do
            local version = PactBoard.ReadTime(versions[index]) or 0
            local slot = slots[index]
            pact.got[index] = pact.got[index] or {}
            pact.got[index][member.key] = version
            if isGreeting and slot and version < slot.version then
                SendSlot(index, slot, member.name)
            elseif isGreeting and version > (slot and slot.version or 0) and version <= calendar.Now() + PactBoard.CLOCK_TOLERANCE then
                -- The user's saved data is older than what the pact holds: what the user sees counts.
                OwnSlots(true)[index] = {
                    version = version + 1, since = slot and slot.since or version + 1, enemy = slot and slot.enemy or "",
                    class = slot and slot.class or "UNKNOWN", level = slot and slot.level or 0, reason = slot and slot.reason or "",
                }
                SendSlot(index, OwnSlots()[index])
            end
        end
        Changed()
    end

    sync.Attach({
        digest = function()
            local pact = repo.Pact()
            return pact and PactBoard.TargetDigest(sync.Members(), pact.targets, pact.kills, calendar.Now()) or 0
        end,
        versions = function(key) return Versions(repo.Pact().targets[key]) end,
        onVersions = function(member, versions) OnVersions(member, versions, true) end,
        -- Tells which slots and kills the user knows. The other member asks for what they miss.
        onAsked = function(member)
            local pact, now = repo.Pact(), calendar.Now()
            for _, other in ipairs(sync.Members()) do
                if other.key ~= member.key then sync.Send(member.name, "VER", other.name, PactBoard.SlotDigest(pact.targets[other.key])) end
            end
            for _, kill in pairs(pact.kills) do
                if now - kill.at < PactBoard.COOLDOWN_SECONDS then
                    sync.Send(member.name, "KILL", kill.enemy, kill.class or "", kill.level or 0, kill.at, kill.by, kill.endedAt or 0)
                end
            end
        end,
    })

    sync.Handle("ACK", function(fields, member) OnVersions(member, fields) end)

    local needed = {} -- member key -> { at, count }
    sync.Handle("VER", function(fields, member)
        local owner = fields[1] and sync.Member(repo.Canonical(fields[1]))
        -- Members who are online send their own slots.
        if not owner or owner.key == repo.OwnKey() or owner.key == member.key or sync.IsOnline(owner.key) then return end
        if WireFormat.ReadNumber(fields[2], 999999999) == PactBoard.SlotDigest(repo.Pact().targets[owner.key]) then return end
        local now, entry = clock.Now(), needed[member.key]
        if not entry or now - entry.at >= 60 then
            entry = { at = now, count = 0 }
            needed[member.key] = entry
        end
        if entry.count < NEEDED_AT_ONCE then
            entry.count = entry.count + 1
            sync.Send(member.name, "NEED", owner.name)
        end
    end)

    sync.Handle("NEED", function(fields, member)
        local owner = fields[1] and sync.Member(repo.Canonical(fields[1]))
        for index, slot in pairs(owner and repo.Pact().targets[owner.key] or {}) do
            sync.Send(member.name, "TGT", PactBoard.SlotFields(owner.name, index, slot))
        end
    end)

    sync.Handle("TGT", function(fields, member)
        local name, index, slot = PactBoard.ReadSlot(fields, calendar.Now())
        local owner = name and sync.Member(repo.Canonical(name))
        if not owner or owner.key == repo.OwnKey() then return end
        if owner.key ~= member.key and not sync.IsConfirmed(table.concat(fields, ";"), member) then return end
        local slots = repo.Pact().targets[owner.key] or {}
        repo.Pact().targets[owner.key] = slots
        local known = slots[index]
        if not known or slot.version > known.version then
            if known and known.enemy ~= "" then droppedAt[repo.Canonical(known.enemy)] = clock.Now() end
            slots[index] = slot
            Changed()
            local isNew = slot.enemy ~= "" and (not known or known.since ~= slot.since)
            local target = isNew and targets.Find(slot.enemy)
            if target and target.byKey == owner.key and owner.key == member.key and calendar.Now() - slot.since < PIN_SECONDS then
                Say(L("%s named %s a target of your pact.", owner.name, slot.enemy)
                    .. (slot.reason ~= "" and " " .. L("Reason: %s", L(slot.reason)) or ""))
            end
        end
        if owner.key == member.key then sync.Send(owner.name, "ACK", Versions(slots)) end
    end)

    -- Kills ----------------------------------------------------------------------------------------

    -- isLive: it happened just now.
    local function AddKill(kill, isLive)
        local pact, key = repo.Pact(), repo.Canonical(kill.enemy)
        local known, target = pact.kills[key], targets.Find(kill.enemy)
        if known and (known.at > kill.at or known.at == kill.at and (known.endedAt or not kill.endedAt)) then return end
        local isSame = known and known.at == kill.at
        kill.ownerKey = target and target.byKey or isSame and known.ownerKey or nil
        kill.reason = target and target.reason or isSame and known.reason or ""
        pact.kills[key] = kill
        cache = nil
        if isLive then
            local isOwn = kill.by == units.OwnFullName()
            if isOwn then table.insert(pact.ownKills, kill.at) end
            local text = isOwn and L("You killed %s, a target of your pact.", kill.enemy) or L("%s killed %s, a target of your pact.", kill.by, kill.enemy)
            if target then text = text .. " " .. (targets.IsOwn(target) and L("You named them.") or L("%s named them.", target.by)) end
            text = text .. " " .. L("They can be named again in 24 hours.")
            if targets.MayTakeBack(kill) then text = text .. " " .. L("If that didn't happen, take the kill back on the Targets page.") end
            Say(text)
        end
        Sweep()
        Changed()
    end

    --- Whether the user named the killed enemy and may say that the kill never happened.
    function targets.MayTakeBack(kill)
        return kill.ownerKey == repo.OwnKey() and repo.Canonical(kill.by) ~= repo.OwnKey() and PactBoard.CooldownLeft(kill, calendar.Now()) ~= nil
    end

    -- name: who took it back
    local function EndFalseKill(kill, name)
        local pact = repo.Pact()
        kill.endedAt = kill.at
        if repo.Canonical(kill.by) == repo.OwnKey() then
            for i = #pact.ownKills, 1, -1 do if pact.ownKills[i] == kill.at then table.remove(pact.ownKills, i) end end
        end
        Say(name and L("%s took back the kill of %s that %s reported. It doesn't count.", name, kill.enemy, kill.by)
            or L("You took back the kill of %s that %s reported. It doesn't count.", kill.enemy, kill.by))
        Changed()
    end

    --- The kill never happened. The enemy gets one of the user's free slots again.
    function targets.TakeBack(kill)
        if not targets.MayTakeBack(kill) then return end
        EndFalseKill(kill)
        sync.Broadcast("KILL", kill.enemy, kill.class or "", kill.level or 0, kill.at, kill.by, kill.endedAt)
        local index, enemy = targets.FreeSlot(), { name = kill.enemy, class = kill.class, level = kill.level }
        if index and targets.CanName(enemy, index) then Write(index, enemy, kill.reason) end
    end

    bus.Subscribe(ns.Events.KILL_RECORDED, function(record)
        local target = targets.Find(record.victim)
        if not target then return end
        local kill = { enemy = target.enemy, class = target.class, level = target.level, at = calendar.Now(), by = units.OwnFullName() }
        -- Sent first: AddKill may empty the slot, and a kill only counts for the others while the enemy is a target.
        sync.Broadcast("KILL", kill.enemy, kill.class, kill.level, kill.at, kill.by, 0)
        AddKill(kill, true)
    end)

    sync.Handle("KILL", function(fields, member)
        local now, enemy, at = calendar.Now(), GuildBoard.ReadName(fields[1]), PactBoard.ReadTime(fields[4])
        local by, endedAt = GuildBoard.ReadName(fields[5]), PactBoard.ReadTime(fields[6])
        if not enemy or not at or not by or at > now + PactBoard.CLOCK_TOLERANCE or now - at >= PactBoard.COOLDOWN_SECONDS then return end
        local isOwn, known = repo.Canonical(by) == member.key, repo.Pact().kills[repo.Canonical(enemy)]
        if known and known.at == at and endedAt == at and known.ownerKey == member.key then
            if not known.endedAt then EndFalseKill(known, member.name) end
            return
        end
        -- A member's word is enough for their own kill of a real target. Everything else needs a second member.
        local wasTarget = clock.Now() - (droppedAt[repo.Canonical(enemy)] or -DROPPED_SECONDS) < DROPPED_SECONDS
        if not (isOwn and (wasTarget or targets.Find(enemy))) and not sync.IsConfirmed(table.concat(fields, ";"), member) then return end
        AddKill({ enemy = enemy, class = GuildBoard.ReadClass(fields[2]), level = WireFormat.ReadNumber(fields[3], 99) or 0, at = at, by = by,
            endedAt = endedAt }, isOwn and now - at < PactBoard.CLOCK_TOLERANCE)
    end)

    -- The enemy killed a member after the pact killed them.
    local function EndCooldown(enemy, name)
        local kill, now = repo.Pact() and repo.Pact().kills[repo.Canonical(enemy)], calendar.Now()
        if not PactBoard.CooldownLeft(kill, now) or now <= kill.at then return false end
        kill.endedAt = now
        Say(name and L("%s killed %s. The pact can name them again now.", kill.enemy, name)
            or L("%s killed you. The pact can name them again now.", kill.enemy))
        Changed()
        return true
    end

    local function OnDeath(death)
        if clock.Now() - (death.timestamp or 0) >= PactBoard.CLOCK_TOLERANCE or not repo.Pact() then return end
        local killer = AssistCall.KillerOf(death, identity.Canonical)
        local name = killer and identity.Spaced(identity.DisplayKey(killer), killer.name, killer.realm)
        if name and EndCooldown(name) then sync.Broadcast("DIED", name) end
    end
    bus.Subscribe(ns.Events.DEATH_RECORDED, OnDeath)
    bus.Subscribe(ns.Events.DEATH_IDENTIFIED, OnDeath)
    sync.Handle("DIED", function(fields, member)
        local enemy = GuildBoard.ReadName(fields[1])
        if enemy then EndCooldown(enemy, member.name) end
    end)

    -- Sightings ------------------------------------------------------------------------------------

    local function IsDue(key)
        return clock.Now() - (alertedAt[key] or -SIGHTING_SECONDS) >= SIGHTING_SECONDS
    end

    local function Look(unit)
        if not repo.Pact() or not units.IsOpposingPlayer(unit) or units.IsDead(unit) then return end
        local name = units.FullName(unit)
        local target = name and targets.FindOpen(name)
        if not target or not IsDue(target.key) then return end
        local position, zone = worldMap.OwnPosition(), environment.Zone()
        if not sync.Broadcast("SAW", target.enemy, ns.Util.Truncate(zone or "", 40), AssistCall.PositionFields(position)) then return end
        alertedAt[target.key] = clock.Now()
        repo.Pact().seen[target.key] = { at = calendar.Now(), by = units.OwnFullName(), zone = zone, position = position }
        Say(L("You found %s. Your pact knows where.", target.enemy))
        Changed()
    end
    bus.Subscribe(ns.Events.ENEMY_SEEN, Look)
    bus.Subscribe(ns.Events.TARGET_CHANGED, function() Look("target") end)
    bus.Subscribe(ns.Events.MOUSEOVER_SETTLED, function() Look("mouseover") end)

    local function AddSighting(target, name, zone, position)
        repo.Pact().seen[target.key] = { at = calendar.Now(), by = name, zone = zone, position = position }
        if IsDue(target.key) then
            alertedAt[target.key] = clock.Now()
            Say(L("|cffb880ffPact sighting:|r %s saw |cffffc864%s|r in %s%s.", name, target.enemy, ns.Theme.ZoneName(zone, position),
                position and " (" .. AssistCall.Coordinates(position) .. ")" or ""))
            if settings.Get("pactSound") == true then sounds.Alert("sighting") end
        end
        Changed()
    end

    sync.Handle("SAW", function(fields, member)
        local target = fields[1] and targets.Find(fields[1])
        if target then
            AddSighting(target, member.name, ns.Util.Truncate(fields[2] or "", 40), AssistCall.ReadPosition(fields[3], fields[4], fields[5]))
        end
    end)

    -- State ----------------------------------------------------------------------------------------

    bus.Subscribe(ns.Events.PACT_CHANGED, function(what)
        if what == "targets" then return end
        cache = nil
        if what == "members" then Sweep() end
        if what == "ended" then alertedAt, needed, droppedAt = {}, {}, {} end
    end, 10)

    --- Every minute: another member may have named the same enemy meanwhile.
    function targets.Tick()
        cache = nil
        Sweep()
    end

    -- Example --------------------------------------------------------------------------------------

    -- The made-up members receive a new target one after the other.
    function targets.DemoReceive(index)
        for i, member in ipairs(sync.Members()) do
            deps.pact.Later(i, function()
                local pact, slot = repo.Pact(), repo.Pact() and OwnSlots()[index]
                if slot and member.key ~= repo.OwnKey() and sync.IsOnline(member.key) then
                    pact.got[index] = pact.got[index] or {}
                    pact.got[index][member.key] = slot.version
                    Changed()
                end
            end)
        end
    end

    --- A made-up member sees a target near the user. Starts the example if needed.
    function targets.RunDemoSighting()
        if not repo.IsDemo() or not repo.Pact() then
            if repo.IsDemo() then deps.pact.ToggleDemo() end
            deps.pact.ToggleDemo()
        end
        local target = targets.List()[1]
        if target then
            alertedAt[target.key] = nil
            AddSighting(target, ns.PactDemo.CO_FOUNDERS[1].name, environment.Zone(), worldMap.OwnPosition())
        end
    end

    return targets
end
