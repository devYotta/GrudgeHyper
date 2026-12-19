-- GrudgeHyper test suite. Plain Lua 5.1, no WoW client: `lua5.1 tests/run.lua` from the project root.
-- TEST_ROOT / TEST_OUTPUT may be set by a host that has no working directory or stdout.
local ROOT = TEST_ROOT or "."
local Mock = assert(loadfile(ROOT .. "/tests/wow_mock.lua"))()
-- Returns a fresh copy of what CamelGrudge 1.8.0 produced for the same session.
local LoadExpected = assert(loadfile(ROOT .. "/tests/expected_1.8.0.lua"))
local lines, passed, failed = {}, 0, 0

local function Say(text) lines[#lines + 1] = text end
local function Show(value) return type(value) == "string" and string.format("%q", value) or tostring(value) end
local function Equal(actual, expected, what)
    if actual ~= expected then
        error((what or "value") .. ": expected " .. Show(expected) .. ", got " .. Show(actual), 2)
    end
end
local function True(value, what) if not value then error(what or "expected a true value", 2) end end
local function Test(name, fn)
    local ok, err = xpcall(fn, function(e) return tostring(e) .. " | " .. debug.traceback("", 2):gsub("%s*\n%s*", " < "):sub(1, 600) end)
    if ok then passed = passed + 1 else failed = failed + 1; Say("FAIL " .. name .. "\n     " .. err) end
end

local function ReadFile(path)
    local file = assert(io.open(ROOT .. "/" .. path, "rb"))
    local text = file:read("*a")
    file:close()
    return (text:gsub("\r", ""))
end
local function TocFiles(path)
    local files = {}
    for line in ReadFile(path):gmatch("[^\n]+") do
        if line:match("%.lua$") then files[#files + 1] = (line:gsub("\\", "/")) end
    end
    return files
end
local NEW_FILES = TocFiles("GrudgeHyper/GrudgeHyper.toc")

-- World setup ---------------------------------------------------------------------------------------

local function Enemy(name, fields)
    local unit = { name = name, realm = "Razor", class = "ROGUE", level = 60, faction = "Horde", guid = "Player-1-" .. name, enemy = true }
    for key, value in pairs(fields or {}) do unit[key] = value end
    return unit
end

local function NewWorld(configure)
    local world = Mock.NewWorld()
    world.units.player = { name = "Hero", class = "MAGE", level = 60, faction = "Alliance", guid = "Player-1-Hero" }
    if configure then configure(world) end
    return world
end

local function Start(world, addonName)
    world:Fire("ADDON_LOADED", "SomethingElse")
    world:Fire("ADDON_LOADED", addonName)
    world:Fire("PLAYER_LOGIN")
    world:Fire("PLAYER_ENTERING_WORLD")
    return world
end

--- The new addon in a fresh world. world.ns is its private namespace.
local function New(configure)
    local world = NewWorld(configure)
    world.ns = {}
    world:Load(ROOT .. "/GrudgeHyper", NEW_FILES, "GrudgeHyper", world.ns)
    return Start(world, "GrudgeHyper")
end

local function DB(world) return world.env.GrudgeHyperDB end
local function Server(world) return DB(world).servers[DB(world).lastServer] end
local function Target(world, unit) world.units.target = unit; world:Fire("PLAYER_TARGET_CHANGED") end
local function ChatHas(world, text)
    for _, message in ipairs(world.chat) do if message:find(text, 1, true) then return true end end
    return false
end
local function Count(map) local n = 0 for _ in pairs(map) do n = n + 1 end return n end
local function Frame(world) return world.env.GrudgeHyperFrame end
local function Die(world, recap) world.recap = recap or {}; world:Fire("PLAYER_DEAD"); world:Advance(4) end
local function HonorKill(world, name) world:Fire("CHAT_MSG_COMBAT_HONOR_GAIN", name .. " dies, honorable kill Rank: Scout (Estimated Honor Points: 10)") end
local function Shows(world, text)
    for _, label in ipairs(world:VisibleText(Frame(world))) do if label:find(text, 1, true) then return true end end
    return false
end
local function Click(world, text)
    local button = world:Button(text)
    True(button, "no visible button '" .. text .. "'")
    True(button:Click(), "button '" .. text .. "' is disabled")
end
local function Bookmark(world, id)
    world.env["GrudgeHyperBookmark_" .. id]:Click()
end
local function NoErrors(world)
    Equal(#world.errors, 0, "reported errors (" .. tostring(world.errors[1]) .. ")")
end

-- Same behavior as 1.8.0 ----------------------------------------------------------------------------

--- Everything a player might do in one evening. Avoids the situations 1.8.0 got wrong.
local function PlayEvening(world, slash)
    local function Step(seconds) world:Advance(seconds or 5) end
    Target(world, Enemy("Stabby")); Step()
    world:Slash("/grudge", "\"ganked me at the bridge\""); Step()
    Target(world, Enemy("Frosty", { class = "MAGE", level = 58 })); Step()
    Target(world, { name = "Friend", class = "PRIEST", level = 60, faction = "Alliance", guid = "Player-1-Friend" }); Step()
    Target(world, { name = "Wolf", player = false, guid = "Creature-0-1", level = 20 }); Step()
    world.units.mouseover = Enemy("Sneaky", { class = "DRUID" }); world:Fire("UPDATE_MOUSEOVER_UNIT"); Step()
    world.units.mouseover = nil

    Die(world, { { sourceName = "Stabby", spellName = "Ambush", amount = 900 }, { sourceName = "Wolf", amount = 100 } }); Step(20)
    Die(world, { { sourceName = "Stabby-Razor", spellName = "Eviscerate", amount = 500 }, { sourceName = "Frosty", spellName = "Frostbolt", amount = 400 } }); Step(20)
    Die(world, { { sourceName = "Wolf", spellName = "Bite", amount = 800 } }); Step(20)
    Die(world); Step(20)

    Target(world, Enemy("Stabby", { dead = true })); Step()
    world:Fire("PARTY_KILL", "Player-1-Hero", "Player-1-Stabby")
    HonorKill(world, "Stabby")
    world:Fire("CHAT_MSG_COMBAT_HOSTILE_DEATH", "You have slain Stabby!")
    world:Fire("PLAYER_PVP_KILLS_CHANGED"); Step(60)
    HonorKill(world, "Stabby"); Step(60)
    HonorKill(world, "Stranger"); Step(10)
    world:Fire("CHAT_MSG_COMBAT_HOSTILE_DEATH", "You have slain Kobold Miner!"); Step()
    world:Fire("PARTY_KILL", "Player-1-Friend", "Player-1-Frosty"); Step()

    world.zone = "Stranglethorn Vale"; world:Fire("ZONE_CHANGED_NEW_AREA")
    world:Fire("PLAYER_REGEN_DISABLED"); Step(30); world:Fire("PLAYER_REGEN_ENABLED")
    world:Fire("PLAYER_REGEN_DISABLED"); Step(3); world:Fire("PLAYER_REGEN_ENABLED")

    world.pvp.battleground = true; world:Fire("PVP_MATCH_ACTIVE")
    HonorKill(world, "Arenaguy"); Die(world)
    Target(world, Enemy("Bgplayer")); Step()
    world.pvp.battleground = false; world:Fire("PVP_MATCH_INACTIVE")

    Target(world, Enemy("Frosty", { class = "MAGE", level = 59 })); Step()
    Die(world, { { sourceName = "Frosty", spellName = "Pyroblast", amount = 1500 } }); Step(40)
    world:Fire("PLAYER_LEVEL_UP")
    world:Slash(slash, "stats"); world:Slash(slash, "vp"); world:Slash(slash, "nonsense")
end

local function Normalize(text)
    return (text:gsub("CamelGrudge", "GrudgeHyper"):gsub("/cgrudge", "/ghyper"):gsub("1%.8%.0", "1.0.0-alpha"))
end

-- First difference between two saved tables, or nil.
local function Difference(a, b, path)
    if type(a) ~= type(b) then return path .. ": " .. Show(a) .. " vs " .. Show(b) end
    if type(a) ~= "table" then
        return a ~= b and (path .. ": " .. Show(a) .. " vs " .. Show(b)) or nil
    end
    for key, value in pairs(a) do
        local found = Difference(value, b[key], path .. "." .. tostring(key))
        if found then return found end
    end
    for key in pairs(b) do
        if a[key] == nil then return path .. "." .. tostring(key) .. " exists only in the new data" end
    end
    return nil
end

local expected180, new = LoadExpected(), nil
Test("same evening, same saved data as 1.8.0", function()
    new = New()
    PlayEvening(new, "/ghyper")
    NoErrors(new)
    local difference = Difference(expected180.db, new.env.GrudgeHyperDB, "db")
    if difference then error(difference) end
    local server = Server(new)
    Equal(server.stats.totalKills, 3, "kills")
    Equal(server.stats.totalDeaths, 5, "deaths")
    True(server.vengeance.profile.points > 0, "no Vengeance Points were earned")
end)

Test("same chat output as 1.8.0", function()
    local expected, actual = {}, {}
    for _, message in ipairs(expected180.chat) do expected[#expected + 1] = Normalize(message) end
    for _, message in ipairs(new.chat) do actual[#actual + 1] = message end
    for i = 1, math.max(#expected, #actual) do
        if not (expected[i] and expected[i]:find("Commands:", 1, true)) then
            Equal(actual[i], expected[i], "chat line " .. i)
        end
    end
end)

Test("same sounds and kill banner text as 1.8.0", function()
    Equal(table.concat(new.sounds, ","):gsub("stop%d+,?", ""), (table.concat(expected180.sounds, ","):gsub("stop%d+,?", "")))
    local banner = new.env.GrudgeHyperKillBanner
    Equal(banner.titleText:GetText() .. banner.victimText:GetText() .. banner.subText:GetText(), expected180.banner, "banner")
end)

local function CompareTab(name, prepare)
    Test("same visible text as 1.8.0: " .. name, function()
        if not Frame(new) then new:Slash("/ghyper", "vh") end
        prepare(new)
        new:Advance(1)
        local expected, actual = expected180.tabs[name], new:VisibleText(Frame(new))
        local want, extra, missing = {}, {}, {}
        for _, text in ipairs(expected) do text = Normalize(text); want[text] = (want[text] or 0) + 1 end
        for _, text in ipairs(actual) do
            if (want[text] or 0) > 0 then want[text] = want[text] - 1 else extra[#extra + 1] = text end
        end
        for text, n in pairs(want) do if n > 0 then missing[#missing + 1] = text end end
        if #extra + #missing > 0 then
            error("\n  missing: " .. table.concat(missing, "\n           ") .. "\n  extra:   " .. table.concat(extra, "\n           "))
        end
        True(#actual > 10, "tab looks empty")
        NoErrors(new)
    end)
end
CompareTab("overview", function(w) Bookmark(w, "vengeance") end)
for _, section in ipairs({ "Blood Debts", "Hall of Nemeses", "Achievements", "Chronicle" }) do
    CompareTab(section, function(w) Bookmark(w, "vengeance"); Click(w, section) end)
end
CompareTab("PvP History", function(w) Bookmark(w, "encounters") end)
CompareTab("Death Recaps", function(w) Bookmark(w, "deaths") end)
CompareTab("Grudge List", function(w) Bookmark(w, "grudge") end)
CompareTab("Config", function(w) Bookmark(w, "config") end)

-- New addon only ------------------------------------------------------------------------------------

Test("every tooltip opens without error", function()
    local count = 0
    for _, id in ipairs({ "vengeance", "encounters", "deaths", "grudge", "config" }) do
        Bookmark(new, id)
        if id == "vengeance" then
            for _, section in ipairs({ "Overview", "Blood Debts", "Hall of Nemeses", "Achievements", "Chronicle" }) do
                Click(new, section)
                count = count + new:HoverAll(Frame(new))
            end
        end
        count = count + new:HoverAll(Frame(new))
    end
    Target(new, Enemy("Stabby"))
    count = count + new:HoverAll(new.env.GrudgeHyperTargetBadge) + new:HoverAll(new.env.GrudgeHyperVengeanceBadge)
    count = count + new:HoverAll(new.env.GrudgeHyperMinimapButton)
    True(count > 60, "only " .. count .. " tooltips found")
    NoErrors(new)
end)

Test("grudge tab: filters offer real values, search, edit note, remove", function()
    local world = New()
    for i = 1, 15 do
        Target(world, Enemy("Foe" .. string.char(64 + i), { class = i % 2 == 0 and "MAGE" or "ROGUE" }))
        world.zone = "Zone " .. i; world:Fire("ZONE_CHANGED")
        world:Slash("/grudge", "note " .. i)
        world:Advance(1)
    end
    world:Slash("/ghyper", ""); Bookmark(world, "grudge")
    Click(world, "Class: All"); Click(world, "MAGE")
    True(Shows(world, "Showing 7 of 15"), "class filter")
    Click(world, "Class: MAGE"); Click(world, "All Classes")
    Click(world, "Zone: All")
    True(not world:Button("Zone 9"), "the 15th zone should need scrolling")
    for _, widget in ipairs(world.widgets) do
        if widget.scripts.OnMouseWheel and widget:IsVisible() then widget:Run("OnMouseWheel", -10) end
    end
    Click(world, "Zone 9")
    True(Shows(world, "Showing 1 of 15"), "zone filter after scrolling")
    Click(world, "Zone: Zone 9"); Click(world, "All Zones")
    Click(world, "FoeC-Razor"); Click(world, "Edit Note")
    Equal(world.env.GrudgeHyperNoteEditBox:GetText(), "note 3")
    world.env.GrudgeHyperNoteEditBox:SetText("new reason"); Click(world, "Save Grudge")
    Equal(Server(world).grudgeList["foec-razor"].note, "new reason")
    Equal(#Server(world).grudgeList["foec-razor"].notes, 2, "note history")
    world:Advance(1); Click(world, "Remove Grudge")
    Equal(Server(world).grudgeList["foec-razor"], nil)
    NoErrors(world)
end)

Test("config: every option is saved and takes effect", function()
    local world = New()
    Target(world, Enemy("Stabby")); world:Slash("/grudge", "x")
    True(world.env.GrudgeHyperTargetBadge.shown, "badge shown")
    world:Slash("/ghyper", ""); Bookmark(world, "config")
    local boxes = 0
    for _, widget in ipairs(world.widgets) do if widget.kind == "CheckButton" then boxes = boxes + 1; widget:Click() end end
    Equal(boxes, 11, "checkboxes")
    local changed, defaults = 0, world.ns.DEFAULTS
    for key, value in pairs(DB(world).config) do if value ~= defaults[key] then changed = changed + 1 end end
    Equal(changed, 11, "changed settings")
    True(not world.env.GrudgeHyperTargetBadge.shown, "badge hidden")
    True(not world.env.GrudgeHyperMinimapButton.shown, "minimap button hidden")
    world.env.GrudgeHyperRetentionSlider:SetValue(305)
    Equal(DB(world).config.historyRetentionSeconds, 300)
    Click(world, "Alert Sound:"); Click(world, "Arena / Duel Bell")
    Equal(DB(world).config.soundPreset, "duel_gong")
    Click(world, "Ruleset: PVP"); Click(world, world.ns.Rulesets.ALL[2])
    Equal(DB(world).lastServer, world.ns.Rulesets.ALL[2]); Equal(DB(world).manualServerOverride, true)
    Click(world, "Auto-Detect Ruleset")
    Equal(DB(world).lastServer, "PVP"); Equal(DB(world).manualServerOverride, false)
    world.env.GrudgeHyperOpacitySlider:SetValue(0.6)
    Equal(DB(world).uiAlpha, 0.6)
    NoErrors(world)
end)

Test("data management: clear, fresh start, purge, reset vengeance, pardon", function()
    local world = New()
    PlayEvening(world, "/ghyper")
    world:Slash("/ghyper", "vengeance"); Click(world, "Blood Debts"); Click(world, "Pardon Blood Debt(s)"); Click(world, "Pardon")
    Equal(Server(world).vengeance.profile.stats.pardonedDebts > 0, true, "pardoned")
    world:Slash("/ghyper", "clear"); Equal(#Server(world).kills, 3, "clear needs confirmation")
    Bookmark(world, "config"); Click(world, "Clear Logs & Sessions"); Click(world, "Clear Logs")
    local server = Server(world)
    Equal(#server.kills + #server.deaths + #server.combatSessions + Count(DB(world).manualHistory), 0, "logs left")
    Equal(server.stats.totalKills, 3, "lifetime kills kept")
    local points = server.vengeance.profile.points
    world:Slash("/ghyper", "resetkeep confirm")
    server = Server(world)
    Equal(server.stats.totalKills, 0); Equal(Count(server.grudgeList), 1); Equal(server.vengeance.profile.points, points)
    world:Advance(1); Click(world, "Reset Vengeance Hall"); Click(world, "Reset Vengeance")
    Equal(Server(world).vengeance.profile.points, 0); Equal(Count(Server(world).grudgeList), 1)
    world:Slash("/ghyper", "purgeall confirm")
    Equal(Count(Server(world).grudgeList), 0); Equal(Count(Server(world).characters), 1)
    world:Advance(1)
    NoErrors(world)
end)

Test("import: first run, manual, and schema 1", function()
    local source = LoadExpected().db
    local world = New(function(w) w.env.CamelGrudgeDB = source end)
    Equal(Server(world).stats.totalKills, 3, "imported kills")
    True(ChatHas(world, "Imported your CamelGrudge data"), "import message")
    HonorKill(world, "Newguy")
    Equal(source.servers.PVP.stats.totalKills, 3, "the original must not change")
    world:Slash("/ghyper", "import"); Equal(Server(world).stats.totalKills, 4)
    world:Slash("/ghyper", "import confirm"); Equal(Server(world).stats.totalKills, 3)

    local legacy = function(w)
        w.env.CamelGrudgeDB = {
            grudgeList = { ["Oldfoe-Razor"] = { name = "Oldfoe", realm = "Razor", note = "from 2020" } },
            deaths = { { timestamp = 1700000000, players = { { key = "Oldfoe-Razor", name = "Oldfoe", realm = "Razor" } } } },
        }
    end
    local newWorld = New(legacy)
    local difference = Difference(expected180.legacyDb, newWorld.env.GrudgeHyperDB, "db")
    if difference then error(difference) end
    Equal(Server(newWorld).playerTallies["oldfoe-razor"].deaths, 1)
    NoErrors(world); NoErrors(newWorld)
end)

-- Fixed bugs ----------------------------------------------------------------------------------------

Test("a kill counter change never credits a living target", function()
    local world = New()
    Target(world, Enemy("Alive")); world:Fire("PLAYER_PVP_KILLS_CHANGED")
    Equal(#Server(world).kills, 0)
    world.units.target.dead = true; world:Fire("PLAYER_PVP_KILLS_CHANGED")
    Equal(#Server(world).kills, 1)
end)

Test("kill signals: one kill per victim, in any order", function()
    local signals = {
        function(w) w:Fire("PARTY_KILL", "Player-1-Hero", "Player-1-Stabby") end,
        function(w) HonorKill(w, "Stabby") end,
        function(w) w:Fire("CHAT_MSG_COMBAT_HOSTILE_DEATH", "You have slain Stabby!") end,
        function(w) w:Fire("PLAYER_PVP_KILLS_CHANGED") end,
    }
    for first = 1, 4 do
        local world = New()
        Target(world, Enemy("Stabby", { dead = true }))
        for i = 0, 3 do signals[(first + i - 1) % 4 + 1](world) end
        Equal(#Server(world).kills, 1, "kills when signal " .. first .. " comes first")
        Equal(Server(world).kills[1].victimGuid, "Player-1-Stabby", "guid")
        Equal(Server(world).vengeance.profile.stats.kills, 1, "scored once")
        NoErrors(world)
    end
    local world = New()
    world.byGUID = { a = {}, ["Player-1-A"] = { name = "Twin", realm = "Razor" }, ["Player-2-B"] = { name = "Twin", realm = "Razor" } }
    Target(world, Enemy("Twin")); Target(world, nil)
    world:Fire("PARTY_KILL", "Player-1-Hero", "Player-1-A"); world:Fire("PARTY_KILL", "Player-1-Hero", "Player-2-B")
    Equal(#Server(world).kills, 2, "different GUIDs are different players")
end)

Test("localized honor message with reordered arguments", function()
    local world = New(function(w) w.env.COMBATLOG_HONORGAIN = "Rang %2$s: %1$s stirbt, ehrenhafter Sieg (%3$d)" end)
    world:Fire("CHAT_MSG_COMBAT_HONOR_GAIN", "Rang Scout: Feind-Razor stirbt, ehrenhafter Sieg (12)")
    Equal(Server(world).kills[1].victim, "Feind-Razor")
end)

Test("alert sound: an older stop timer does not cut a newer sound", function()
    local world = New()
    world:Slash("/ghyper", ""); Bookmark(world, "config")
    Click(world, "Test Sound"); world:Advance(2); Click(world, "Test Sound"); world:Advance(2)
    Equal(world.sounds[#world.sounds], 8458, "second sound still playing")
    world:Advance(2)
    Equal(world.sounds[#world.sounds], "stop2")
end)

Test("mouseover: only a settled player is recorded, once", function()
    local world = New()
    world.units.mouseover = Enemy("Passing"); world:Fire("UPDATE_MOUSEOVER_UNIT")
    world.units.mouseover = Enemy("Settled"); world:Fire("UPDATE_MOUSEOVER_UNIT"); world:Fire("UPDATE_MOUSEOVER_UNIT")
    Equal(#world.timers, 2, "timers")
    world:Advance(2)
    Equal(DB(world).manualHistory["passing-razor"], nil); True(DB(world).manualHistory["settled-razor"], "settled")
end)

-- Safety --------------------------------------------------------------------------------------------

Test("secret values never raise an error and never lose a death", function()
    local S = Mock.Secret
    local world = New()
    Target(world, Enemy("Stabby")); world:Advance(5)
    Target(world, { name = S(), realm = S(), class = S(), level = S(), faction = S(), guid = S(), enemy = true })
    Target(world, Enemy("Hidden", { secret = true }))
    world.units.mouseover = { name = S(), guid = S(), enemy = true }; world:Fire("UPDATE_MOUSEOVER_UNIT"); world:Advance(1)
    world:Fire("PARTY_KILL", S(), S()); world:Fire("PARTY_KILL", "Player-1-Hero", S())
    world:Fire("CHAT_MSG_COMBAT_HONOR_GAIN", S()); world:Fire("CHAT_MSG_COMBAT_HOSTILE_DEATH", S())
    world:Fire("PLAYER_PVP_KILLS_CHANGED")
    world:Slash("/grudge", "cannot read"); world:Slash("/ghyper", "probe"); world:Slash("/ghyper", "debug"); world:Slash("/ghyper", "log")
    Equal(#Server(world).kills, 0); Equal(Count(DB(world).manualHistory), 1); Equal(Count(Server(world).grudgeList), 0)
    Die(world, { { sourceName = S(), amount = S() }, S(), { sourceName = "Stabby", spellName = S(), amount = S(), event = S() } })
    Equal(#Server(world).deaths, 1); Equal(Server(world).deaths[1].players[1].recapConfirmed, true)
    world.meter = { S(), { sessionID = S(), name = S(), durationSeconds = S() }, { sessionID = 7, name = "Boss", durationSeconds = 30 } }
    world:Slash("/ghyper", ""); Bookmark(world, "encounters")
    True(Shows(world, "Boss (30s)"), "readable meter session"); True(Shows(world, "Combat Session #?"), "secret meter session")
    NoErrors(world)
end)

Test("missing client APIs are tolerated", function()
    local world = New(function(w)
        for _, name in ipairs({ "C_Secrets", "issecretvalue", "canaccessvalue", "C_RestrictedActions", "Enum", "C_PvP", "C_DeathRecap",
            "C_DamageMeter", "C_Timer", "PlaySound", "TargetFrame", "geterrorhandler", "GetPlayerInfoByGUID" }) do w.env[name] = nil end
        w.unknownEvents.PARTY_KILL = true; w.unknownEvents.ADDON_RESTRICTION_STATE_CHANGED = true
    end)
    Target(world, Enemy("Stabby", { dead = true })); world:Slash("/grudge", "x")
    HonorKill(world, "Stabby"); Die(world)
    Equal(#Server(world).kills, 1); Equal(#Server(world).deaths, 1)
    for _, command in ipairs({ "", "debug", "probe", "log", "stats" }) do world:Slash("/ghyper", command) end
    True(ChatHas(world, "PARTY_KILL=unavailable"), "debug shows the missing event")
    True(ChatHas(world, "lastError=none"), "no contained error")
end)

Test("nothing is recorded while logging is paused", function()
    for name, pause in pairs({
        battleground = function(w) w.pvp.battleground = true end, arena = function(w) w.instance = { true, "arena" } end,
        match = function(w) w.pvp.match = true end, restriction = function(w) w.restrictions[3] = 1 end, map = function(w) w.restrictions[4] = 2 end,
    }) do
        local world = New()
        pause(world)
        Target(world, Enemy("Stabby", { dead = true })); HonorKill(world, "Stabby")
        world:Fire("PARTY_KILL", "Player-1-Hero", "Player-1-Stabby"); world:Fire("PLAYER_PVP_KILLS_CHANGED"); Die(world)
        Equal(#Server(world).kills + #Server(world).deaths + Count(DB(world).manualHistory), 0, name)
    end
end)

Test("a failing subscriber cannot stop a kill from being stored and scored", function()
    local world = New()
    Target(world, Enemy("Stabby", { dead = true })); world:Slash("/grudge", "x")
    world.env.CreateFrame = function() error("no frames today") end
    HonorKill(world, "Stabby"); world:Advance(1)
    Equal(#Server(world).kills, 1); Equal(Server(world).vengeance.profile.stats.kills, 1)
    True(#world.errors > 0, "the failure must be reported")
end)

Test("container and bus: wrong wiring fails loudly", function()
    local ns = New().ns
    local container = ns.CreateContainer()
    container.Register("a", function() return {} end, { "b" }); container.Register("b", function() return {} end, { "a" })
    True(not pcall(container.Get, "a"), "cycle"); True(not pcall(container.Get, "nope"), "unknown service")
    True(not pcall(container.Register, "a", function() end), "registered twice")
    local seen = {}
    local bus = ns.CreateEventBus({ onError = function() seen[#seen + 1] = "error" end })
    bus.Subscribe("TOAST", function() seen[#seen + 1] = "low" end)
    bus.Subscribe("TOAST", function() error("boom") end, 5)
    local remove = bus.Subscribe("TOAST", function() seen[#seen + 1] = "high" end, 10)
    bus.Publish("TOAST"); remove(); bus.Publish("TOAST")
    Equal(table.concat(seen, " "), "high error low error low")
    True(not pcall(bus.Publish, "TYPO"), "unknown event")
end)

Test("globals, names and protected actions", function()
    local world = New()
    world:Slash("/ghyper", "")
    local allowed = { _G = true, GrudgeHyperDB = true }
    local clean = NewWorld().env
    for key in pairs(world.env) do
        True(allowed[key] or clean[key] ~= nil or key:find("^GrudgeHyper") or key:find("^SLASH_GRUDGEHYPER"), "unexpected global " .. key)
    end
    Equal(world.ns.VERSION, ReadFile("GrudgeHyper/GrudgeHyper.toc"):match("## Version: ([^\n]+)"), "version")
    for _, file in ipairs(NEW_FILES) do
        local source = ReadFile("GrudgeHyper/" .. file)
        for _, word in ipairs({ "SendChatMessage", "C_ChatInfo", "TargetUnit", "CastSpell", "RunMacro", "SetOverrideBinding", "SecureActionButton",
            "StartAttack", "MoveForward", "SetAttribute", "SendAddonMessage", "RunScript", "loadstring" }) do
            True(not source:find(word, 1, true), file .. " uses " .. word)
        end
    end
end)

Say(string.format("%d passed, %d failed", passed, failed))
local report = table.concat(lines, "\n") .. "\n"
if TEST_OUTPUT then
    local file = assert(io.open(TEST_OUTPUT, "w"))
    file:write(report)
    file:close()
else
    print(report)
    os.exit(failed == 0 and 0 or 1)
end
