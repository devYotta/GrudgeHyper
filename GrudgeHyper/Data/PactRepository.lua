-- GrudgeHyper Data/PactRepository.lua
-- The user's pact, saved per ruleset and character, and which earlier pacts are over for them.
local _, ns = ...

local PactBoard, GuildBoard = ns.PactBoard, ns.GuildBoard
local MAX_PAST = 10

--- deps: servers, units, identity, calendar
function ns.CreatePactRepository(deps)
    local servers, units, identity, calendar = deps.servers, deps.units, deps.identity, deps.calendar
    local opened = setmetatable({}, { __mode = "k" }) -- pacts checked this session
    local demo
    local repo = {}

    function repo.OwnKey() return identity.Canonical(units.OwnFullName()) end
    function repo.Canonical(name) return identity.Canonical(name) end

    local function Table(value) return type(value) == "table" and value or {} end
    local function IsTime(value) return type(value) == "number" and value > 0 end

    --- An empty pact.
    function repo.New(id)
        return { id = id, records = {}, targets = {}, kills = {}, seen = {}, got = {}, lastSeen = {}, calledAt = {},
            stats = {}, rallies = {}, ownKills = {} }
    end

    -- What members told about themselves, and the history of rallies.
    local function CheckHistory(saved, pact, now)
        for key, stats in pairs(Table(saved.stats)) do
            if pact.records[key] and type(stats) == "table" then
                pact.stats[key] = PactBoard.ReadStats(tostring(stats.points or "-"), tostring(stats.kills), tostring(stats.told) .. ":" .. tostring(stats.helped))
            end
        end
        pact.rallies = ns.AssistCall.ReadHistory(saved.rallies, now)
        for _, at in ipairs(Table(saved.ownKills)) do
            if IsTime(at) and now - at < PactBoard.KEEP_SECONDS then table.insert(pact.ownKills, at) end
        end
    end

    -- Keeps only what is well-formed and still needed.
    local function Check(saved)
        local now, pact = calendar.Now(), repo.New(saved.id)
        pact.name = PactBoard.ReadPactName(saved.name)
        pact.namedAt = pact.name and IsTime(saved.namedAt) and saved.namedAt or nil
        for _, record in pairs(Table(saved.records)) do
            local read = type(record) == "table" and type(record.name) == "string" and type(record.role) == "string"
                and IsTime(record.joinedAt) and IsTime(record.at)
                and PactBoard.ReadRecord(PactBoard.WriteRecord(record), repo.Canonical, math.huge)
            if read then pact.records[read.key] = read end
        end
        local kept = {}
        for _, record in ipairs(PactBoard.Kept(pact.records, now)) do kept[record.key] = record end
        pact.records = kept
        for key, slots in pairs(Table(saved.targets)) do
            if kept[key] and PactBoard.IsActive(kept[key]) then
                pact.targets[key] = {}
                for index = 1, PactBoard.SLOTS do
                    local slot = type(slots) == "table" and slots[index]
                    if type(slot) == "table" and IsTime(slot.version) and IsTime(slot.since) and type(slot.enemy) == "string" then
                        pact.targets[key][index] = {
                            version = slot.version, since = slot.since, enemy = slot.enemy, class = GuildBoard.ReadClass(slot.class),
                            level = tonumber(slot.level) or 0, reason = PactBoard.ReadReason(slot.reason),
                        }
                    end
                end
            end
        end
        for key, kill in pairs(Table(saved.kills)) do
            if type(kill) == "table" and IsTime(kill.at) and type(kill.enemy) == "string" and type(kill.by) == "string"
                and now - kill.at < PactBoard.KEEP_SECONDS then
                pact.kills[key] = {
                    enemy = kill.enemy, by = kill.by, at = kill.at, class = GuildBoard.ReadClass(kill.class),
                    level = tonumber(kill.level) or 0, endedAt = IsTime(kill.endedAt) and kill.endedAt or nil,
                    ownerKey = kept[kill.ownerKey or 0] and kill.ownerKey or nil, reason = PactBoard.ReadReason(kill.reason),
                }
            end
        end
        for key, seen in pairs(Table(saved.seen)) do
            if type(seen) == "table" and IsTime(seen.at) and type(seen.by) == "string" and now - seen.at < PactBoard.KEEP_SECONDS then
                local place = Table(seen.position)
                local isPlace = type(place.mapId) == "number" and type(place.x) == "number" and type(place.y) == "number"
                pact.seen[key] = { at = seen.at, by = seen.by, zone = type(seen.zone) == "string" and seen.zone or "", position = isPlace and place or nil }
            end
        end
        CheckHistory(saved, pact, now)
        for index, got in pairs(Table(saved.got)) do pact.got[index] = Table(got) end
        for key, at in pairs(Table(saved.lastSeen)) do if kept[key] and IsTime(at) then pact.lastSeen[key] = at end end
        for key, at in pairs(Table(saved.calledAt)) do if IsTime(at) then pact.calledAt[key] = at end end
        return pact
    end

    --- The pact, the example while it is shown, or nil.
    function repo.Pact()
        if demo then return demo.pact end
        local server, key = servers.Active(), repo.OwnKey()
        local pact = server and type(server.pacts) == "table" and server.pacts[key]
        if type(pact) ~= "table" or type(pact.id) ~= "string" then return nil end
        if not opened[pact] then
            pact = Check(pact)
            opened[pact], server.pacts[key] = true, pact
        end
        return pact
    end

    function repo.Save(pact)
        if demo then
            demo.pact = pact
            return
        end
        local server = servers.Active()
        if not server then return end
        server.pacts = Table(server.pacts)
        server.pacts[repo.OwnKey()] = pact
        if pact then opened[pact] = true end
    end

    -- Earlier pacts --------------------------------------------------------------------------------------

    local function Past(isWriting)
        local server, key = servers.Active(), repo.OwnKey()
        if not server then return {} end
        if isWriting then
            server.pastPacts = Table(server.pastPacts)
            server.pastPacts[key] = Table(server.pastPacts[key])
        end
        return Table(Table(server.pastPacts)[key])
    end

    --- "left", "over" or nil
    function repo.HowItEnded(id)
        for _, past in ipairs(Past()) do
            if type(past) == "table" and past.id == id then return past.how end
        end
        return nil
    end

    function repo.Remember(id, how)
        if demo then return end
        local list = Past(true)
        for i = #list, 1, -1 do if list[i].id == id then table.remove(list, i) end end
        table.insert(list, 1, { id = id, how = how })
        list[MAX_PAST + 1] = nil
    end

    --- The user joins this pact again.
    function repo.Forget(id)
        local list = demo and {} or Past(true)
        for i = #list, 1, -1 do if list[i].id == id then table.remove(list, i) end end
    end

    -- Example ----------------------------------------------------------------------------------------------

    function repo.IsDemo() return demo ~= nil end
    --- isOn: whether the example is shown. pact may be nil, for a player without one.
    function repo.SetDemo(isOn, pact) demo = isOn and { pact = pact } or nil end

    return repo
end
