-- GrudgeHyper Services/LogRecorder.lua
-- Records what the addon does and why, while the user repeats a problem. The recording is saved on this computer only,
-- so it goes on after a reload. The user copies it by hand; it is never sent. Names are hidden when it is copied.
local _, ns = ...

local L = ns.L
local MAX_LINES = 2000        -- the newest ones are kept
local MAX_SECONDS = 1800      -- a forgotten recording ends by itself
local KEEP_SECONDS = 86400    -- a finished one is deleted a day later
local MAX_NOTE = 200

--- deps: database, snapshot, players, guildRoster, guildSync, wanted, pactRepo, pactTargets, kindred, identity, units, clock, bus, log
function ns.CreateLogRecorder(deps)
    local database, players, identity, clock = deps.database, deps.players, deps.identity, deps.clock
    local bus, log = deps.bus, deps.log
    local lastText, lastCount -- of the newest line
    local timer
    local recorder = { MAX_LINES = MAX_LINES, MAX_NOTE = MAX_NOTE }

    -- { note, startedAt, endedAt, lines, dropped } in the saved data, or nil
    local function Saved()
        local db = database.Root()
        local saved = db and db.recording
        if type(saved) ~= "table" or type(saved.lines) ~= "table" or type(saved.startedAt) ~= "number" then return nil end
        return saved
    end

    local function Changed() bus.Publish(ns.Events.RECORDING_CHANGED) end

    local function Add(text)
        local saved = Saved()
        if not saved or saved.endedAt then return end
        local list = saved.lines
        if text == lastText and #list > 0 then
            lastCount = lastCount + 1
            list[#list] = log.Stamp(clock.ServerTime(), text, lastCount, true)
            return
        end
        lastText, lastCount = text, 1
        list[#list + 1] = log.Stamp(clock.ServerTime(), text, 1, true)
        if #list > MAX_LINES then
            table.remove(list, 1)
            saved.dropped = (tonumber(saved.dropped) or 0) + 1
        end
    end

    local function AddState(title)
        Add("--- " .. title)
        for _, line in ipairs(deps.snapshot.State()) do Add(line) end
        Add("---")
    end

    --- "off", "recording" or "done"
    function recorder.Status()
        local saved = Saved()
        return not saved and "off" or saved.endedAt and "done" or "recording"
    end

    --- Seconds since the start, and the number of lines.
    function recorder.Progress()
        local saved = Saved()
        if not saved then return 0, 0 end
        return math.max(0, (saved.endedAt or clock.ServerTime()) - saved.startedAt), #saved.lines
    end

    --- What the user wrote about the recording.
    function recorder.Note()
        local saved = Saved()
        return saved and saved.note or ""
    end

    function recorder.Stop()
        local saved = Saved()
        if not saved or saved.endedAt then return end
        AddState("situation at the end")
        saved.endedAt = clock.ServerTime()
        log.Listen(nil)
        if timer then timer.Cancel() end
        timer = nil
        Changed()
    end

    local function Listen()
        local saved = Saved()
        lastText = nil
        log.Listen(Add)
        timer = clock.After(math.max(1, saved.startedAt + MAX_SECONDS - clock.ServerTime()), function()
            timer = nil
            if recorder.Status() ~= "recording" then return end
            recorder.Stop()
            log.Print(L("The recording stopped after %d minutes. Type /ghyper record to see it.", MAX_SECONDS / 60))
        end)
    end

    --- Replaces the last recording. note: what the user is testing, may be empty.
    function recorder.Start(note)
        local db = database.Root()
        if not db then return end
        if timer then timer.Cancel() end
        db.recording = { note = ns.Util.Truncate(identity.Clean(note), MAX_NOTE), startedAt = clock.ServerTime(), lines = {} }
        Listen()
        AddState("situation at the start")
        Changed()
    end

    function recorder.Delete()
        local db = database.Root()
        if not db then return end
        db.recording = nil
        log.Listen(nil)
        if timer then timer.Cancel() end
        timer = nil
        Changed()
    end

    --- After logging in: goes on with a recording, and deletes an old one.
    function recorder.Resume()
        local saved, now, db = Saved(), clock.ServerTime(), database.Root()
        if not saved then
            if db then db.recording = nil end
        elseif saved.endedAt then
            if now - saved.endedAt >= KEEP_SECONDS then recorder.Delete() end
        elseif now - saved.startedAt >= MAX_SECONDS then
            saved.endedAt = saved.startedAt + MAX_SECONDS
            if now - saved.endedAt >= KEEP_SECONDS then recorder.Delete() end
        else
            Listen()
            AddState("the interface was loaded again")
            Changed()
        end
    end

    -- Copying ----------------------------------------------------------------------------------------

    local function CreateMask()
        local known, listed = {}, {}
        local function Learn(map)
            for key, entry in pairs(map) do
                if type(entry) == "table" then known[#known + 1] = identity.EntryCanonical(key, entry) end
            end
        end
        Learn(players.Grudges())
        Learn(players.Encounters())
        for key in pairs(players.AllTallies()) do known[#known + 1] = key end
        for _, entry in ipairs(deps.kindred.List()) do
            known[#known + 1], listed[entry.key] = entry.key, true
        end
        local pact = deps.pactRepo.Pact()
        for key in pairs(pact and pact.records or {}) do known[#known + 1] = key end
        for _, member in ipairs(deps.guildSync.Members()) do known[#known + 1] = member.key end
        return ns.CreateNameMask({
            identity = identity, ownName = deps.units.OwnFullName(), known = known,
            isEnemy = function(key)
                return players.FindGrudge(key) ~= nil or players.FindEncounter(key) ~= nil or deps.pactTargets.Find(key) ~= nil or deps.wanted.Find(key) ~= nil
            end,
            relations = function(key)
                local facts = {}
                if players.FindGrudge(key) then facts[#facts + 1] = "on the Grudge List" end
                if players.FindEncounter(key) then facts[#facts + 1] = "seen as an enemy lately" end
                if deps.pactTargets.Find(key) then facts[#facts + 1] = "a target of the pact" end
                if deps.wanted.Find(key) then facts[#facts + 1] = "on The Hunt" end
                if deps.guildSync.Member(key) then facts[#facts + 1] = "guild member with the addon" elseif deps.guildRoster.IsMember(key) then facts[#facts + 1] = "guild member" end
                if pact and pact.records[key] then facts[#facts + 1] = "in the pact" end
                if listed[key] then facts[#facts + 1] = "Kindred" end
                return facts
            end,
        })
    end

    local function Compose(about, lines)
        local text, mask = deps.snapshot.Header(), CreateMask()
        for _, line in ipairs(about) do text[#text + 1] = mask.Apply(line) end
        text[#text + 1] = "Times are UTC, the same for every player. Names are replaced."
        text[#text + 1] = ""
        for _, line in ipairs(lines) do text[#text + 1] = mask.Apply(line) end
        local legend = mask.Legend()
        if #legend > 0 then
            text[#text + 1] = ""
            text[#text + 1] = "Who is who:"
            for _, line in ipairs(legend) do text[#text + 1] = line end
        end
        return table.concat(text, "\n")
    end

    --- The recording as one text for copying, or nil.
    function recorder.Text()
        local saved = Saved()
        if not saved then return nil end
        local seconds, count = recorder.Progress()
        return Compose({
            "Testing: " .. (saved.note ~= "" and tostring(saved.note) or "(not told)"),
            string.format("Recorded: %s UTC, %d:%02d minutes, %d lines%s", clock.Date("!%Y-%m-%d %H:%M", saved.startedAt), math.floor(seconds / 60),
                seconds % 60, count, saved.dropped and ", " .. saved.dropped .. " older ones dropped" or ""),
        }, saved.lines)
    end

    --- The same for what the addon noted lately without a recording. It has fewer details.
    function recorder.RecentText()
        local lines = log.Recent()
        lines[#lines + 1] = "--- situation now"
        for _, line in ipairs(deps.snapshot.State()) do lines[#lines + 1] = line end
        return Compose({ "Recent log, not a recording: " .. clock.Date("!%Y-%m-%d %H:%M", clock.ServerTime()) .. " UTC" }, lines)
    end

    bus.Subscribe(ns.Events.DATA_RESET, function()
        log.Listen(nil)
        if timer then timer.Cancel() end
        timer = nil
        Changed()
    end)
    -- A slider changes its setting many times in a row. Only where it ends is of interest.
    local changed = {}
    bus.Subscribe(ns.Events.SETTING_CHANGED, function(key, value)
        local isPlanned = changed[key] ~= nil
        changed[key] = type(value) == "table" and "changed" or tostring(value)
        if isPlanned then return end
        local function Tell()
            log.Trace("setting: %s=%s", key, changed[key])
            changed[key] = nil
        end
        if not clock.After(1, Tell) then Tell() end
    end)

    return recorder
end
