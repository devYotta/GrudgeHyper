-- GrudgeHyper test suite. Plain Lua 5.1, no WoW client: `lua5.1 tests/run.lua` from the project root.
-- TEST_ROOT / TEST_OUTPUT may be set by a host that has no working directory or stdout. TEST_PART / TEST_PARTS run
-- every n-th test only, so several hosts can share the work.
local ROOT = TEST_ROOT or "."
local Mock = assert(loadfile(ROOT .. "/tests/wow_mock.lua"))()
-- Returns a fresh copy of what CamelGrudge 1.8.0 produced for the same session.
local LoadExpected = assert(loadfile(ROOT .. "/tests/expected_1.8.0.lua"))
local Samples = assert(loadfile(ROOT .. "/tests/samples.lua"))()
local lines, passed, failed, number = {}, 0, 0, 0
local shared = true -- the first tests use one session together, so one host runs them all

local function Say(text) lines[#lines + 1] = text end
local function Show(value) return type(value) == "string" and string.format("%q", value) or tostring(value) end
local function Equal(actual, expected, what)
    if actual ~= expected then
        error((what or "value") .. ": expected " .. Show(expected) .. ", got " .. Show(actual), 2)
    end
end
local function True(value, what) if not value then error(what or "expected a true value", 2) end end
local function Test(name, fn)
    number = number + 1
    if name:find("^every tooltip") then shared = false end
    if TEST_PARTS and ((shared or name:find("^every tooltip")) and 0 or number % TEST_PARTS) ~= TEST_PART then return end
    local ok, err = xpcall(fn, function(e) return tostring(e) .. " | " .. debug.traceback("", 2):gsub("%s*\n%s*", " < "):sub(1, 600) end)
    if ok then passed = passed + 1 else failed = failed + 1; Say("FAIL " .. name .. "\n     " .. err) end
end

local function ReadFile(path, isBinary)
    local file = assert(io.open(ROOT .. "/" .. path, "rb"))
    local text = file:read("*a")
    file:close()
    return isBinary and text or (text:gsub("\r", ""))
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
    local config = world.env.GrudgeHyperDB and world.env.GrudgeHyperDB.config or {}
    local isAnswered, profile, kindred = config.sharingAsked or config.profileNoticeShown, config.shareProfile, config.shareKindred
    world:Fire("ADDON_LOADED", addonName)
    -- Most tests are about users who share everything. isNewUser: nobody has answered the question yet.
    if world.env.GrudgeHyperDB and not world.isNewUser and not isAnswered then
        config = world.env.GrudgeHyperDB.config
        config.sharingAsked, config.shareProfile, config.shareKindred = true, profile ~= false, kindred ~= false
    end
    world:Fire("PLAYER_LOGIN")
    world:Fire("PLAYER_ENTERING_WORLD")
    return world
end

-- Services the tests ask directly: factory -> field of the world.
local CAPTURED = { CreateLogRecorder = "recorder", CreateLogger = "log", CreateNoticeGroups = "groups", CreateNotices = "notices", CreateToast = "toast", CreatePlayerRepository = "players", CreateIdentity = "identity", CreateUnitInspector = "inspector", CreateWorldMap = "worldMap", CreateKindredWindow = "kindredWindow", CreateSoundPlayer = "soundPlayer", CreateWantedService = "wanted", CreatePactRecord = "pactRecord", CreatePactRallies = "pactRallies", CreateGuildRallies = "guildRallies", CreateNameSuggestions = "suggestions", CreateGuildSyncService = "sync", CreateGuildHistoryService = "history", CreateGuildRepository = "repo", CreateGuildCalendar = "calendar", CreateAssistService = "assist", CreateModerationService = "moderation", CreateRewardService = "rewards", CreateGuildSummaryService = "summaries", CreateGuildOverviewService = "overview", CreateVengeanceRepository = "vengeanceRepo", CreateKindredService = "kindred", CreatePactService = "pact", CreatePactSyncService = "pactSync", CreatePactTargetService = "pactTargets", CreatePactRepository = "pactRepo", CreatePactRally = "pactRally" }

--- The new addon in a fresh world. world.ns is its private namespace.
local function New(configure)
    local world = NewWorld(configure)
    world.ns = setmetatable({}, { __newindex = function(ns, key, value)
        local field, factory = CAPTURED[key], value
        if field then value = function(deps) local service = factory(deps); world[field] = world[field] or service; return service end end -- the pact uses the guild's Rally again
        rawset(ns, key, value)
    end })
    world.HasFile = world.HasFile or function(path)
        local file = io.open(ROOT .. "/" .. path:gsub("^Interface\\AddOns\\", ""):gsub("\\", "/") .. ".tga", "rb")
        if file then file:close() end
        return file ~= nil
    end
    world:Load(ROOT .. "/GrudgeHyper", NEW_FILES, "GrudgeHyper", world.ns)
    return Start(world, "GrudgeHyper")
end

-- A message of another player.
local function Hear(world, sender, channel, ...)
    world:Fire("CHAT_MSG_ADDON", "GrudgeHyper", table.concat({ "1", ... }, "\t"), channel, sender, "", 0, 0, "", 0)
end
-- Gives a world a guild with history, a pact, met guilds and kills. isMaster: the user leads the guild. Three guildmates are
-- online with the same data, and record what the user sends.
local ONLINE = { "Mira Dawnfield", "Torvald Ironhand", "Corin Blackwell" }
local function Fill(world, isMaster)
    local own, server, board = Samples.OwnName(world), world.env.GrudgeHyperDB.servers[world.env.GrudgeHyperDB.lastServer], world.ns.GuildBoard
    world.units.player.guild = "Blood Oath"; world.roster = Samples.Roster(own, isMaster)
    world:Advance(16) -- a new roster is read after 15 seconds
    world.env.GrudgeHyperDB.config.shareGuild = true
    Samples.Fill(world, server, isMaster)
    local function Greet()
        for _, name in ipairs(ONLINE) do local total = world.repo.Summary(); Hear(world, name, "GUILD", "HI", 0, total.count, board.Digest(total), board.RULES_VERSION, "=") end
    end
    world.send = function(text, channel)
        local at, number = text:match("^1\tEV\t(%d+)\t(%d+)\t")
        world.env.C_Timer.After(0.5, function()
            if channel == "GUILD" then world:Fire("CHAT_MSG_ADDON", "GrudgeHyper", text, channel, own, "", 0, 0, "", 0) end
            if at then for _, name in ipairs(ONLINE) do Hear(world, name, "GUILD", "OK", own, at, number) end elseif text:find("^1\tHI\t") then Greet() end
        end)
        return 0
    end
    Greet(); world:Advance(2)
end
local function Filled(isMaster, configure)
    local world = New(function(w) w.units.player.realm = "Dawn"; w.place = { 10, 0.4, 0.5 }; if configure then configure(w) end end)
    Fill(world, isMaster)
    return world
end

-- For services that a test creates without the rest of the addon.
local function SilentLog()
    return setmetatable({}, { __index = function(_, name) return function(value) return (name == "Name" or name == "Text") and tostring(value) or nil end end })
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
-- Opens the dropdown of a Rally page and takes a line.
local function PickView(world, label)
    Click(world, label == "Rally History" and "Active Rallies" or "Rally History"); Click(world, label)
end
-- Picks a choice in the open choice dialog.
local function Pick(world, label)
    for _, group in ipairs(world.env.GrudgeHyperChoiceDialog.groups) do
        for _, row in ipairs(group.rows) do
            if row:IsVisible() and row.text:GetText() == label then row:Click(); return end
        end
    end
    error("no choice '" .. label .. "'")
end
local HISTORY_PAGES = { encounters = "Encounters", deaths = "Death Recaps", kills = "Kill Recaps" }
local function Bookmark(world, id)
    world.env["GrudgeHyperBookmark_" .. (HISTORY_PAGES[id] and "history" or id)]:Click()
    if HISTORY_PAGES[id] then Click(world, HISTORY_PAGES[id]) end
end
--- The visible widget below the main window whose tooltip has this title, and the lines of that tooltip.
local function Hovered(world, title)
    local tooltip = world.env.GameTooltip
    for _, widget in ipairs(world.widgets) do
        if widget.scripts.OnEnter and widget:IsVisible() then
            tooltip.lines, tooltip.shownText = {}, nil
            widget:Run("OnEnter")
            if tostring(tooltip.shownText):find(title, 1, true) then return widget, table.concat(tooltip.lines, " ") end
        end
    end
    error("no visible tooltip '" .. title .. "'", 2)
end
local function TurnOffGuild(world)
    world:Slash("/ghyper", "guild"); Bookmark(world, "config"); world:Button("Guild & Sharing"):Click(); Hovered(world, "Guild sharing"):Click(); world:Advance(1); Bookmark(world, "guild"); world:Advance(1)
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

-- Optional fields that 1.8.0 did not record.
local ADDED = { language = true, sharingAsked = true, killDay = true, grudgePrompt = true, seenAt = true, seenZone = true, place = true, ownLevel = true, players = true, fight = true, noticeSize = true, minNoticeSize = true, maxNoticeSize = true, quietCombat = true, rallySound = true, popupSound = true, nearbyAlert = true, nearbySound = true, nameplateIcons = true, nameplateIconSize = true, minNameplateIconSize = true, maxNameplateIconSize = true, corpseWarning = true, guild = true, faction = true, layerId = true, killingBlow = true, overkill = true, secondsBefore = true,
    levelGap = true, worstDeficit = true, revengeGuild = true, topRevengeGuild = true,
    giantRevenges = true, maxGuildRevenge = true, maxRevengeAttackers = true, revengeClasses = true, comebacks = true, streak = true, comeback = true, recapId = true,
    targetBadgeSide = true, targetBadgeSize = true, minTargetBadgeSize = true, maxTargetBadgeSize = true, shareProfile = true, shareGuild = true, assistWindow = true, ownSounds = true, deathSound = true, killBannerTheme = true, killScreenshot = true,
    shareKindred = true, trialNoticeShown = true, kindredWindow = true, kindredSound = true, pactInvites = true, pactSound = true, windowSize = true, minWindowSize = true, maxWindowSize = true, mapPinSize = true, minMapPinSize = true, maxMapPinSize = true }
local NEW_ACHIEVEMENTS = { "GIANT_SLAYER", "GUILD_GRIEVANCE", "GUILD_WAR", "GUILD_BREAKER", "AGAINST_ALL_ODDS", "CLASS_DISMISSED", "EVEN_SCORE", "RED_HARVEST", "DEATHS_EQUAL", "LONG_MEMORY", "VENGEANCE_INCARNATE" }
for _, id in ipairs(NEW_ACHIEVEMENTS) do ADDED[id] = true end

-- The list of fights was dropped after 1.8.0.
local REMOVED = { vhRankSound = true, combatSessions = true, sessionSeq = true, maxCombatSessions = true, minCombatDurationSeconds = true }

-- First difference between two saved tables, or nil.
local function Difference(a, b, path)
    if type(a) ~= type(b) then return path .. ": " .. Show(a) .. " vs " .. Show(b) end
    if type(a) ~= "table" then
        return a ~= b and (path .. ": " .. Show(a) .. " vs " .. Show(b)) or nil
    end
    for key, value in pairs(a) do
        local found = not REMOVED[key] and Difference(value, b[key], path .. "." .. tostring(key))
        if found then return found end
    end
    for key in pairs(b) do
        if a[key] == nil and not ADDED[key] then return path .. "." .. tostring(key) .. " exists only in the new data" end
    end
    return nil
end

local expected180, new = LoadExpected(), nil
Test("same evening, same saved data as 1.8.0", function()
    new = New()
    local config = DB(new).config -- the sounds 1.8.0 had
    config.soundPreset, config.killBannerSound, config.deathSound = "horn_queue", false, false
    local rules = new.ns.VengeanceRules -- and its scoring
    rules.SCORING.REVENGE_KILL, rules.SCORING.FIRST_VICTORY_BONUS = 20, 15
    for i, min in ipairs({ 0, 50, 150, 350, 700, 1200, 2000 }) do rules.RANKS[i].min = min end
    for _, goal in ipairs(rules.WEEKLY_POOL) do goal.reward = goal.reward / 2 end
    PlayEvening(new, "/ghyper")
    NoErrors(new)
    expected180.db.servers.PVP.vengeance.lastEpithet = "the Vengeful" -- reworded since
    local difference = Difference(expected180.db, new.env.GrudgeHyperDB, "db")
    if difference then error(difference) end
    local server = Server(new)
    Equal(server.stats.totalKills, 3, "kills")
    Equal(server.stats.totalDeaths, 5, "deaths")
    True(server.vengeance.profile.points > 0, "no Vengeance Points were earned")
end)

Test("same sounds as 1.8.0, and the kill banner", function()
    local heard = table.concat(new.sounds, ","):gsub(",?Triumph.ogg", ""):gsub(",?PactInvitation.ogg", ""):gsub("Marked 1.ogg", "8458") -- pop-ups were silent in 1.8.0, nobody was asked about killers, and the alert was a built-in sound
    Equal(heard:gsub("stop%d+,?", ""), (table.concat(expected180.sounds, ","):gsub("stop%d+,?", "")))
    local banner = new.env.GrudgeHyperKillBanner
    Equal(banner.titleText:GetText(), "GRUDGE SETTLED AGAIN")
    True(banner.victimText:GetText():find("Stabby-Razor|r  |cffe2ccaa(2 kills)|r", 1, true), banner.victimText:GetText())
    True(banner.subText:GetText():find("\"ganked me at the bridge\"", 1, true), banner.subText:GetText())
end)

-- Wording -------------------------------------------------------------------------------------------

-- Developer terms, machine plurals and raw class tokens that must never reach the player.
local BANNED = { "(s)", "(ies)", "confirmed", "ebounce", "andidate", "ddon combat", "local midnight", "rogression", "etention",
    "rimoire", "ROGUE", "MAGE ", "Unknown", "nil", "%d", "%s", " \226\128\148 " }
local function CheckWording(text, where)
    for _, word in ipairs(BANNED) do True(not text:find(word, 1, true), where .. " says \"" .. word .. "\": " .. text) end
    for number, noun in text:gmatch("(%d+) (%a+)") do
        if number == "1" then
            for _, plural in ipairs({ "kills", "deaths", "hits", "suspects", "fights", "wins", "losses" }) do
                True(noun ~= plural, where .. " has a wrong plural: " .. text)
            end
        end
    end
end

Test("wording: chat messages", function()
    for _, message in ipairs(new.chat) do CheckWording(message, "chat") end
    for _, text in ipairs({ "Stabby-Razor is now on your Grudge List: \"ganked me at the bridge\"", "Grudge spotted:|r Stabby-Razor",
        "Lifetime record (PVP): 3 kills, 5 deaths.", "Death logged. 3 suspects, 2 named by the death recap.", "Commands:" }) do
        True(ChatHas(new, text), "not in chat: " .. text)
    end
end)

-- Opens a page and checks its wording, tooltips included, and some of the values it must show.
local function CheckPage(name, open, values)
    Test("wording and values: " .. name, function()
        if not Frame(new) then new:Slash("/ghyper", "vh") end
        open(new)
        new:Advance(1)
        local texts = new:VisibleText(Frame(new))
        True(#texts > 10, "page looks empty")
        for _, text in ipairs(texts) do CheckWording(text, name) end
        for _, value in ipairs(values) do
            True(Shows(new, value), "not shown: " .. value .. "\n     " .. table.concat(texts, "\n     "))
        end
        NoErrors(new)
    end)
end
local function Section(label) return function(w) Bookmark(w, "vengeance"); Click(w, label) end end
CheckPage("Overview", Section("Overview"), { "HONORABLE KILLS", "OPEN BLOOD DEBTS", "Next rank: ", "Frosty-Razor", "0K / 1D", "Settle your first Blood Debt." })
CheckPage("Blood Debts", Section("Blood Debts"), { "Pardon", "Pact Target", "Guild Hunt", "Bounty: |cffff6655", "First fight: " })
CheckPage("Hall of Nemeses", Section("Hall of Nemeses"), { "Nemesis score: ", "2K / 2D" })
CheckPage("Achievements", Section("Achievements"), { "Get 100 honorable kills.", "3 / 100" })
CheckPage("Chronicle", Section("Chronicle"), { "You won your first fight against Stranger", "You settled 2 Blood Debts with Stabby" })
CheckPage("Encounters", function(w) Bookmark(w, "encounters") end, { "Level 59", "Mage", "targeted", "3 kills, 5 deaths", "3 enemies seen in the last 10 min",
    "On your Grudge List: 1  |  Owing you a Blood Debt: 1", "LAST SEEN GRUDGES", "\"ganked me at the bridge\"" })
CheckPage("Kill Recaps", function(w) Bookmark(w, "kills") end, { "KILLED", "No damage details for this kill", "Today: 3  |  Last 7 days: 3  |  Best zone: Duskwood (3)", "Most killed: Stabby-Razor (2)", "|cffff6655Revenge|r  |cffe8b85a+55 VP|r" })
CheckPage("Death Recaps", function(w) Bookmark(w, "deaths") end, { "3 suspects", "|cffc4b28ePage|r 1", "Evidence: death recap (Pyroblast), targeted", "Worst zone: " })
Test("dossiers: the class icon stands before the name", function()
    local function ClassIcon(world)
        for _, widget in ipairs(world.widgets) do
            if type(widget.texture) == "string" and widget.texture:find("UI-CharacterCreate-Classes", 1, true) and widget:IsVisible() then return widget end
        end
    end
    for _, open in ipairs({ function(w) Bookmark(w, "grudge") end, Section("Blood Debts"), Section("Hall of Nemeses") }) do
        open(new); new:Advance(1); local icon = ClassIcon(new); True(icon, "icon shown")
    end
    NoErrors(new)
end)

CheckPage("Grudge List", function(w) Bookmark(w, "grudge") end, { "Level 60 Rogue", "ganked me at the bridge", "named in 2 death recaps", "Showing 1 of 1 grudges" })
for name, texts in pairs({
    General = { "Playing on |cffe8b85aPVP|r", "Hero, Level 60 Mage", "Lifetime record: " }, ["Alerts & Sounds"] = { "Alert sound", "Sound when a grudge kills you" },
    ["Target Badge"] = { "Position", "80%" }, ["Kill Banner"] = { "Trophy screenshots" }, ["Vengeance Hall"] = { "Pop-ups" }, Notifications = { "Quiet in combat", "100%" },
    ["Guild & Sharing"] = { "Rally window" }, Bloodbound = { "Pact invitations" }, ["Saved Data"] = { "Remember seen players", "10 min" },
    About = { "keeps score until you get even", "Version 1.0.0-beta", "Fair play" },
}) do
    CheckPage("Settings, " .. name, function(w) Bookmark(w, "config"); w:Button(name):Click() end, texts)
end

-- New addon only ------------------------------------------------------------------------------------

Test("icons: every icon comes from UI/Icons.lua; names, file IDs and the addon icon work", function()
    local world = New(function(w) w.HasFile = function() return true end end)
    local Icons = world.ns.Icons
    HonorKill(world, "Foe-Razor"); DB(world).config.vhShowChallenges = true
    local item = Server(world).vengeance.challenges.daily.items[1]
    item.done = true
    world:Slash("/ghyper", "vh"); Click(world, "Achievements")
    local shown = {}
    for _, widget in ipairs(world.widgets) do if widget.texture then shown[widget.texture] = true end end
    local function Check(icon) True(shown[icon:find("\\", 1, true) and icon or "Interface\\Icons\\" .. icon], "not shown: " .. icon) end
    for _, group in ipairs({ Icons.TABS, Icons.SECTIONS, Icons.CARDS, Icons.CHALLENGE, Icons.MEDAL, { Icons.CHRONICLE, Icons.Rank("OUTCAST") } }) do
        for _, icon in pairs(group) do Check(icon) end
    end
    local texture = world.env.UIParent:CreateTexture()
    Icons.Apply(texture, 132333); Equal(texture.texture, 132333)
    for _, file in ipairs(NEW_FILES) do
        True(file == "UI/Icons.lua" or not ReadFile("GrudgeHyper/" .. file):find("Interface\\\\Icons", 1, true), file .. " names an icon")
    end
    NoErrors(world)
end)

local function OggSeconds(data)
    local function Number(at) local a, b, c = data:byte(at, at + 2); return a + b * 256 + c * 65536 end
    local header, page, last = data:find("\1vorbis", 1, true), 0, nil
    while true do page = data:find("OggS", page + 1, true); if not page then break end last = page end
    return Number(last + 6) / Number(header + 12)
end

Test("assets: sound and theme comments fit the 450 character prompt limit", function()
    local file = assert(io.open(ROOT .. "/GrudgeHyper/UI/Assets.lua", "rb"))
    local source = file:read("*a"):gsub("\r", ""); file:close()
    local comment, count = {}, 0
    for line in source:gmatch("([^\n]*)\n") do
        local key = line:match("^Assets%.([%u_]+) =")
        if key and (key:find("^SOUND_") or key:find("^THEME_")) then
            count = count + 1
            local length = #table.concat(comment, "\n")
            True(length > 0 and length <= 450, key .. " comment has " .. length .. " characters")
        end
        if line:find("^%-%-") then comment[#comment + 1] = line else comment = {} end
    end
    Equal(count, 18, "sounds and themes")
end)

Test("game icons: own icons once their files exist, the WoW icons until then", function()
    local function Shown(world, path)
        for _, widget in ipairs(world.widgets) do if widget.texture == path and widget:IsVisible() then return true end end
        return false
    end
    local without, with = New(function(w) w.HasFile = function() return false end end), New(function(w) w.HasFile = function() return true end end)
    for _, world in ipairs({ without, with }) do world:Slash("/ghyper", "vh"); world:Advance(1) end
    local Assets = with.ns.Assets
    True(Shown(with, Assets.IC_TAB_VENGEANCE)); True(Shown(with, Assets.IC_HALL_DEBTS)); True(not Shown(with, "Interface\\Icons\\ability_rogue_deadlybrew"))
    True(Shown(without, "Interface\\Icons\\ability_rogue_deadlybrew"), "stand-in"); True(Shown(without, "Interface\\Icons\\spell_shadow_lifedrain"))
    for _, icon in pairs(with.ns.Icons.GUILD_PAGES) do True(icon:find("UI\\Assets\\Icons\\", 1, true), "own icon: " .. icon) end
    NoErrors(without); NoErrors(with)
end)

-- Files that are described but not made yet. Until then a stand-in is shown, or nothing is heard.
local NOT_MADE_YET = {} -- keys of files that are still to come

Test("assets: every listed file exists and has the documented size", function()
    local world = New()
    local source, count = ReadFile("GrudgeHyper/UI/Assets.lua"), 0
    for width, height, key in source:gmatch("%-%- Dimensions: (%d+) x (%d+)\nAssets%.([%u%d_]+) =") do
        count = count + 1
        local path = world.ns.Assets[key]:gsub("^Interface\\AddOns\\", ""):gsub("\\", "/")
        local file = io.open(ROOT .. "/" .. path .. ".tga", "rb")
        if file then
            local header = file:read(18)
            file:close()
            Equal(header:byte(13) + header:byte(14) * 256, tonumber(width), key .. " width")
            Equal(header:byte(15) + header:byte(16) * 256, tonumber(height), key .. " height")
            True(header:byte(3) == 2 or header:byte(3) == 10, key .. " is a true-color TGA"); Equal(header:byte(17), 32, key .. " bits")
        else
            True(NOT_MADE_YET[key], "missing file for " .. key)
        end
    end
    for seconds, key in source:gmatch("%-%- Length: up to ([%d%.]+) seconds\nAssets%.([%u_]+) =") do
        count = count + 1
        local file = io.open(ROOT .. "/" .. world.ns.Assets[key]:gsub("^Interface\\AddOns\\", ""):gsub("\\", "/"), "rb")
        if file then
            local data = file:read("*a"); file:close()
            True(OggSeconds(data) <= tonumber(seconds), key .. " is too long")
        else
            True(NOT_MADE_YET[key], "missing file for " .. key)
        end
    end
    for seconds, key in source:gmatch("%-%- Length: ([%d%.]+) seconds\nAssets%.([%u_]+) =") do
        count = count + 1
        local file = io.open(ROOT .. "/" .. world.ns.Assets[key]:gsub("^Interface\\AddOns\\", ""):gsub("\\", "/"), "rb")
        if file then
            local data = file:read("*a"); file:close()
            Equal(string.format("%.1f", OggSeconds(data)), seconds, key .. " length")
        else
            True(NOT_MADE_YET[key], "missing file for " .. key)
        end
    end
    local shortest, longest = source:match("%-%- Length: ([%d%.]+) to ([%d%.]+) seconds\nfor i = 1, 7")
    for i = 1, 7 do
        local seconds = tonumber(string.format("%.1f", OggSeconds(ReadFile("GrudgeHyper/UI/Assets/Sounds/Marked " .. i .. ".ogg", true))))
        count = count + 1; True(seconds >= tonumber(shortest) and seconds <= tonumber(longest), "length of Mark " .. i)
        True(world.ns.Assets["SOUND_MARKED_" .. i]:find("Marked " .. i .. ".ogg", 1, true))
    end
    Equal(Count(world.ns.Assets), count, "assets with a documented size or length")
    Equal(ReadFile("GrudgeHyper/GrudgeHyper.toc"):match("## IconTexture: ([^\n]+)"), world.ns.Assets.ADDON_ICON, "icon in the AddOns list")
    for _, file in ipairs(NEW_FILES) do
        True(file == "UI/Assets.lua" or not ReadFile("GrudgeHyper/" .. file):find("MEDIA_PATH .. ", 1, true), file .. " names an asset path")
    end
    for _, rank in ipairs(world.ns.VengeanceRules.RANKS) do True(world.ns.Icons.Rank(rank.id), "emblem of " .. rank.id) end
    NoErrors(world)
end)

Test("Vengeance Hall: art is used when its file exists, stand-ins are shown until then", function()
    local function Visible(hasFile)
        local world = New(function(w) w.HasFile = function(path) return hasFile or not path:find("VengeanceHall", 1, true) end end)
        world:Slash("/ghyper", "vh")
        local shown, missing = {}, nil
        for _, widget in ipairs(world.widgets) do
            if widget.texture and widget:IsVisible() then
                shown[widget.texture] = true
                if not hasFile and widget.texture:find("VengeanceHall", 1, true) then missing = widget.texture end
            end
        end
        NoErrors(world)
        return shown, missing, world
    end
    local shown, _, world = Visible(true)
    for _, key in ipairs({ "BANNER", "RANK_GLOW", "RANK_OUTCAST", "BAR_FRAME", "CARD", "PANEL", "DIVIDER", "NAV_IDLE", "NAV_ACTIVE", "STAT_POINTS", "CHALLENGE_OPEN", "MEDAL_LOCKED", "CHRONICLE" }) do
        True(shown[world.ns.Assets["VH_" .. key]], "not shown: " .. key)
    end
    local missing
    shown, missing, world = Visible(false)
    Equal(missing, nil, "missing file left on screen")
    True(shown["Interface\\Icons\\INV_Misc_Coin_01"] and shown[world.ns.Assets.ADDON_ICON], "stand-ins")
end)

Test("Overview: at most five debt rows, the last one opens the full list", function()
    local world = New()
    for i = 1, 7 do
        local foe = Enemy("Foe" .. string.char(64 + i)); Target(world, foe); world:Advance(20)
        Die(world, { { sourceName = foe.name .. " Razor", amount = 900 } })
        if i == 5 then
            world:Slash("/ghyper", "vh"); world:Advance(1)
            True(not Shows(world, "View all"), "five fit")
        end
    end
    world:Advance(1); Click(world, "View all 7 Blood Debts")
    True(Shows(world, "Guild Hunt"), "Blood Debts opened")
    Click(world, "Overview"); Click(world, "10 VP"); True(Shows(world, "Guild Hunt"), "debt row opens its rival")
    NoErrors(world)
end)

Test("every tooltip opens without error", function()
    local count = 0
    for _, id in ipairs({ "vengeance", "history", "grudge", "guild", "config" }) do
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
    count = count + new:HoverAll(new.env.GrudgeHyperTargetBadge)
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
    Click(world, "All classes"); Click(world, "Mage")
    True(Shows(world, "Showing 7 of 15"), "class filter")
    Click(world, "Mage"); Click(world, "All classes")
    Click(world, "All zones")
    True(not world:Button("Zone 9"), "the 15th zone should need scrolling")
    for _, widget in ipairs(world.widgets) do
        if widget.scripts.OnMouseWheel and widget:IsVisible() then widget:Run("OnMouseWheel", -10) end
    end
    Click(world, "Zone 9")
    True(Shows(world, "Showing 1 of 15"), "zone filter after scrolling")
    Click(world, "Zone 9"); Click(world, "All zones")
    Click(world, "FoeC-Razor"); Click(world, "Edit Note")
    Equal(world.env.GrudgeHyperNoteEditBox:GetText(), "note 3")
    world.env.GrudgeHyperNoteEditBox:SetText("new reason"); Click(world, "Save Grudge")
    Equal(Server(world).grudgeList["foec-razor"].note, "new reason")
    Equal(#Server(world).grudgeList["foec-razor"].notes, 2, "note history")
    world:Advance(1); Click(world, "Pardon")
    Equal(Server(world).grudgeList["foec-razor"], nil)
    NoErrors(world)
end)

Test("dropdown: one field with caption, value and arrow; opens, closes and reports the choice", function()
    local world = New()
    local parent, chosen = world.env.CreateFrame("Frame", nil, world.env.UIParent), nil
    local widgets = world.ns.CreateWidgets({ log = SilentLog() })
    local field = widgets.CreateDropdown(parent, {
        width = 120, menuWidth = 200, caption = "Pick:", label = "One", current = function() return chosen or 1 end,
        options = function() return { { value = 1, label = "One" }, { value = 2, label = "Two" } } end,
        onSelect = function(value) chosen = value end,
    })
    local arrow
    for _, child in ipairs(field.children) do if child.kind == "Button" then arrow = child end end
    Equal(field.width, 120); Equal(field.height, 24); Equal(arrow.width, 18); Equal(arrow.height, 18); Equal(field.template, "BackdropTemplate")
    field:Click(); True(world:Button("Two"), "open"); Equal(arrow.state, "PUSHED")
    field:Click(); True(not world:Button("Two"), "a second click closes it"); Equal(arrow.state, "NORMAL")
    field:Click(); parent:Hide(); parent:Show(); True(not world:Button("Two"), "closes with its window")
    field:Click()
    for _, widget in ipairs(world.widgets) do if widget.scripts.OnMouseDown and widget:IsVisible() then widget:Run("OnMouseDown") end end
    True(not world:Button("Two"), "a click elsewhere closes it"); Equal(chosen, nil)
    field:Click(); Click(world, "Two"); Equal(chosen, 2); Equal(arrow.state, "NORMAL")
    True(world:Button("Two") == field, "the field shows the choice")
    NoErrors(world)
end)

Test("ruleset: follows the server of the character", function()
    local function Login(rules, db, early)
        local world = NewWorld(); world.ns = {}; world.env.GrudgeHyperDB = db
        world.env.Enum = world.env.Enum or {}; world.env.Enum.GameRule = { PvPRuleset = 1, RPRuleset = 2, HardcoreRuleset = 3 }
        local ready = not early
        world.env.C_GameRules = { IsGameRuleActive = function(rule) return ready and rules[rule] == true end }
        world:Load(ROOT .. "/GrudgeHyper", NEW_FILES, "GrudgeHyper", world.ns); world:Fire("ADDON_LOADED", "GrudgeHyper"); ready = true
        world:Fire("PLAYER_LOGIN"); world:Fire("PLAYER_ENTERING_WORLD"); NoErrors(world)
        return world, DB(world)
    end
    for expected, rules in pairs({ PVP = { true }, PVE = {}, RP = { false, true }, RPPVP = { true, true }, HARDCORE = { false, false, true } }) do
        for _, early in ipairs({ false, true }) do
            local _, db = Login(rules, { schema = 2, lastServer = "PVP", servers = {} }, early)
            Equal(db.lastServer, expected); local name = next(db.servers[expected].characters); True(name, "character filed under " .. expected)
            if expected ~= "PVP" then True(not db.servers.PVP or next(db.servers.PVP.characters) == nil, "not filed under PVP") end
        end
    end
    -- A choice lasts on the kind of server it was made on.
    local world, db = Login({ false, true }, nil)
    world:Slash("/ghyper", ""); Bookmark(world, "config"); Click(world, db.lastServer); Click(world, "HARDCORE"); Equal(db.lastServer, "HARDCORE")
    local _, again = Login({ false, true }, db, true); Equal(again.lastServer, "HARDCORE"); Equal(again.manualServerOverride, true)
    local _, other = Login({ true }, again); Equal(other.lastServer, "PVP"); Equal(other.manualServerOverride, false)
    world = Login({}, { schema = 2, lastServer = "PVP", manualServerOverride = true, servers = {} }); Equal(DB(world).lastServer, "PVE", "a choice from an older version")
    world:Slash("/ghyper", "debug"); NoErrors(world)
end)

Test("config: checkboxes for settings are only in the settings", function()
    local world = Filled(); world:Slash("/ghyper", "guild")
    local function Boxes() local n = 0; for _, widget in ipairs(world.widgets) do if widget.kind == "CheckButton" and widget:IsVisible() then n = n + 1 end end return n end
    Click(world, "Rally"); Equal(Boxes(), 0, "guild rally")
    for _, command in ipairs({ "kindred", "pact", "pact rally" }) do world:Slash("/ghyper", command); Equal(Boxes(), 0, command) end
    NoErrors(world)
end)

Test("config: every option is saved and takes effect", function()
    local world = New()
    Target(world, Enemy("Stabby")); world:Slash("/grudge", "x")
    True(world.env.GrudgeHyperTargetBadge.shown, "badge shown")
    world:Slash("/ghyper", ""); Bookmark(world, "config")
    -- Every setting that can be on or off has a box here. From the last to the first, because some need an earlier one.
    local defaults, SHARED = world.ns.DEFAULTS, { shareProfile = true, shareKindred = true } -- on in these tests
    for _, page in ipairs({ "General", "Alerts & Sounds", "Notifications", "Nearby Enemies", "Target Badge", "Kill Banner", "Vengeance Hall", "Guild & Sharing", "Bloodbound" }) do
        Click(world, page)
        for i = #world.widgets, 1, -1 do
            local widget = world.widgets[i]
            if widget.kind == "CheckButton" and widget:IsVisible() then True(widget:Click(), page) end
        end
    end
    for key, value in pairs(defaults) do
        if type(value) == "boolean" and key ~= "trialNoticeShown" then True(DB(world).config[key] ~= (SHARED[key] or value), key .. " can't be changed") end
    end
    Click(world, "Kill Banner"); local usable = 0
    for _, widget in ipairs(world.widgets) do if widget.kind == "CheckButton" and widget:IsVisible() and not widget.disabled then usable = usable + 1 end end
    Equal(usable, 2, "without the banner, its sound and theme are off")
    Click(world, "Alerts & Sounds")
    True(not world.env.GrudgeHyperTargetBadge.shown, "badge hidden")
    True(not world.env.GrudgeHyperMinimapButton.shown, "minimap button hidden")
    world.env.GrudgeHyperRetentionSlider:SetValue(305)
    Equal(DB(world).config.historyRetentionSeconds, 300)
    Click(world, "Mark 1"); for i = 1, 7 do True(world:Button("Mark " .. i), "choice " .. i) end; True(not world:Button("War Horn")); for _, preset in ipairs(world.ns.SOUND_PRESETS) do True(world.ns.Assets[preset.asset], preset.asset) end; Click(world, "Mark 5")
    Equal(DB(world).config.soundPreset, "marked_5"); Equal(world.sounds[#world.sounds], "Marked 5.ogg", "heard right away")
    Bookmark(world, "grudge"); Bookmark(world, "config"); True(Shows(world, "Mark 5"), "chosen sound shown")
    Click(world, "General"); Click(world, "PVP"); Click(world, world.ns.Rulesets.ALL[2])
    Equal(DB(world).lastServer, world.ns.Rulesets.ALL[2]); Equal(DB(world).manualServerOverride, true)
    Click(world, "Detect Automatically")
    Equal(DB(world).lastServer, "PVP"); Equal(DB(world).manualServerOverride, false)
    world.env.GrudgeHyperOpacitySlider:SetValue(0.6)
    Equal(DB(world).uiAlpha, 0.6)
    NoErrors(world)
end)

Test("dossiers: the hover picture of the large buttons stays behind the text and only shows on usable ones", function()
    local world = New(function(w) w.HasFile = function() return true end end)
    local group = world.ns.VengeanceUI.CreateButtonGroup(world.ns.CreateWidgets({ log = SilentLog() }), world.env.UIParent, 440,
        { { label = "Test", icon = world.ns.Assets.GL_PARDON, onClick = function() end, tip = function() return "Tip" end } }, function() end)
    local button, parts = group.buttons[1], {}
    for _, widget in ipairs(world.widgets) do if widget.parent == button and widget.texture == world.ns.Assets.BT_ACTION_HOVER then parts[#parts + 1] = widget end end
    local function Expect(isShown) for _, part in ipairs(parts) do Equal(part.shown, isShown) end end
    Equal(#parts, 3); for _, part in ipairs(parts) do Equal(part.layer, "BACKGROUND") end
    button:SetUsable(true); Expect(false); button:Run("OnEnter"); Expect(true); button:SetUsable(false); Expect(false)
    button:SetUsable(true); Expect(true); button:Run("OnLeave"); Expect(false)
    button:SetUsable(false); button:Run("OnEnter"); Expect(false); NoErrors(world)
end)

Test("dossiers of rivals: note, pact target and nomination, like on the Grudge List", function()
    for _, page in ipairs({ "Blood Debts", "Hall of Nemeses" }) do
        local world = New(); PlayEvening(world, "/ghyper"); world:Slash("/ghyper", "vengeance"); Click(world, page)
        local _, why = Hovered(world, "Guild Hunt"); True(why ~= "" and not why:find("a nomination is final", 1, true), why)
        _, why = Hovered(world, "Pact Target"); True(why:find("You need a pact", 1, true), why)
        True(not world:Button("Pact Target"):Click()); True(not world:Button("Guild Hunt"):Click())
        Fill(world); Bookmark(world, "vengeance"); Click(world, page); world:Advance(1)
        for _, id in ipairs(world:VisibleText(Frame(world))) do CheckWording(id, page) end
        Click(world, "Guild Hunt"); world.env.GrudgeHyperConfirmDialog.accept:Click(); world:Advance(1); Bookmark(world, "vengeance"); Click(world, page)
        True(not world:Button("Guild Hunt"):Click(), "nominated"); _, why = Hovered(world, "Guild Hunt"); True(why:find("one nomination at a time", 1, true), why)
        Click(world, "Pact Target"); Click(world, "Name Target"); world:Advance(1); Bookmark(world, "vengeance"); Click(world, page)
        True(not world:Button("Pact Target"):Click(), "named"); _, why = Hovered(world, "Pact Target"); True(why:find("already a pact target", 1, true), why)
        world:HoverAll(Frame(world)); NoErrors(world)
    end
end)

Test("commands: /grudge is left to another addon that uses it, /ghyper add always works", function()
    local function Owner(world) for id in pairs(world.env.SlashCmdList) do if world.env["SLASH_" .. id .. "1"] == "/grudge" then return id end end end
    local function Check(world, command)
        Equal(world.ns.ADD_COMMAND, command); True(ChatHas(world, command .. " \"note\""), "login line")
        world:Slash("/ghyper", "add"); True(ChatHas(world, "then type " .. command)); world:Slash("/ghyper", "help"); True(ChatHas(world, command .. " \"note\" puts"))
        Target(world, Enemy("Stabby")); world:Slash("/ghyper", "Add  \"Camped ME\"")
        world:Slash("/ghyper", ""); Bookmark(world, "grudge"); True(Shows(world, "Camped ME")); True(Shows(world, command .. " \"note\" marks"))
        Bookmark(world, "config"); Click(world, "About"); True(Shows(world, command .. " \"note\" puts")); NoErrors(world)
        for _, title in ipairs({ "Vengeance Hall", "Guild Vendetta", "Bloodbound", "PvP History", "Grudge List", "Settings" }) do True(Shows(world, title), title) end
        for _, text in ipairs(world:VisibleText(Frame(world))) do CheckWording(text, "about") end
    end
    local world = New(); Check(world, "/grudge"); Equal(Owner(world), "GRUDGEHYPER_ADD")
    world = New(function(w) w.env.SlashCmdList.OTHER = function() end; w.env.SLASH_OTHER1 = "/grudge" end); Check(world, "/ghyper add"); Equal(Owner(world), "OTHER")
    -- An addon that is loaded but registers its commands later.
    world = New(function(w) w.env.C_AddOns = w.env.C_AddOns or {}; w.env.C_AddOns.IsAddOnLoaded = function(name) return name == "Grudgekeeper" end end)
    Check(world, "/ghyper add"); Equal(Owner(world), nil)
end)

Test("window: size slider, menus and dialogs, command, screen limit", function()
    local world = New(); world:Slash("/ghyper", ""); Bookmark(world, "config")
    local frame, slider = Frame(world), world.env.GrudgeHyperWindowSizeSlider
    Equal(frame:GetScale(), 1); slider:SetValue(121); Equal(frame:GetScale(), 1, "not while dragging"); True(Shows(world, "120%"))
    slider:Run("OnMouseUp"); Equal(DB(world).config.windowSize, 120); Equal(frame:GetScale(), 1.2)
    -- A menu is as large as the window, and so is a dialog.
    Click(world, "PVP"); local menu; for _, widget in ipairs(world.widgets) do if widget.kind == "Frame" and widget.parent == world.env.UIParent and widget:IsVisible() and widget:GetScale() == 1.2 and widget ~= frame then menu = widget end end
    True(menu, "menu"); Click(world, "Saved Data"); Click(world, "Clear History"); Equal(world.env.GrudgeHyperConfirmDialog:GetScale(), 1.2)
    world:Slash("/ghyper", "size 85"); Equal(frame:GetScale(), 0.85); Equal(world.env.GrudgeHyperConfirmDialog:GetScale(), 0.85); True(ChatHas(world, "Window size: 85%"))
    world:Slash("/ghyper", "size 500"); Equal(DB(world).config.windowSize, 130); world:Slash("/ghyper", "size 1"); Equal(DB(world).config.windowSize, 70); world:Slash("/ghyper", "size"); True(ChatHas(world, "Window size: 70%"))
    -- Never larger than the screen.
    world.env.UIParent:SetSize(1200, 622.6); world:Slash("/ghyper", "size 130"); True(math.abs(frame:GetScale() - 1.1) < 0.001, tostring(frame:GetScale()))
    DB(world).config.windowSize = "big"; world.env.UIParent:SetSize(0, 0); world:Slash("/ghyper", ""); world:Slash("/ghyper", ""); Equal(frame:GetScale(), 1); NoErrors(world)
end)

Test("window: every background follows the opacity slider, texts and buttons don't", function()
    local world = New(function(w) w.HasFile = function() return true end end); world:Slash("/ghyper", "")
    local function Alphas()
        local list = {}
        for _, widget in ipairs(world.widgets) do if widget.kind == "Texture" and tostring(widget.texture):find("Panel", 1, true) then list[#list + 1] = widget.alpha or 1 end end
        return list
    end
    True(#Alphas() > 5, "panels"); world.env.GrudgeHyperOpacitySlider:SetValue(1); for _, alpha in ipairs(Alphas()) do Equal(alpha, 1, "solid") end
    world.env.GrudgeHyperOpacitySlider:SetValue(0.45); for _, alpha in ipairs(Alphas()) do True(alpha < 0.2, "faded") end
    for _, widget in ipairs(world.widgets) do if widget.kind == "FontString" then True((widget.alpha or 1) == 1, "text") end end
    NoErrors(world)
end)

Test("data management: clear, fresh start, purge, reset vengeance, pardon", function()
    local world = New()
    PlayEvening(world, "/ghyper")
    world:Slash("/ghyper", "vengeance"); Click(world, "Blood Debts"); Click(world, "Pardon"); world.env.GrudgeHyperConfirmDialog.accept:Click()
    Equal(Server(world).vengeance.profile.stats.pardonedDebts > 0, true, "pardoned")
    world:Slash("/ghyper", "clear"); Equal(#Server(world).kills, 3, "clear needs confirmation")
    Bookmark(world, "config"); Click(world, "Saved Data"); Click(world, "Clear History"); Click(world, "Clear It")
    local server = Server(world)
    Equal(#server.kills + #server.deaths + #server.combatSessions + Count(DB(world).manualHistory), 0, "logs left")
    Equal(server.stats.totalKills, 3, "lifetime kills kept")
    local points = server.vengeance.profile.points
    world:Slash("/ghyper", "resetkeep confirm")
    server = Server(world)
    Equal(server.stats.totalKills, 0); Equal(Count(server.grudgeList), 1); Equal(server.vengeance.profile.points, points)
    world:Advance(1); Click(world, "Reset Vengeance Hall"); Click(world, "Reset It")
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
    local config, expectedConfig = DB(newWorld).config, expected180.legacyDb.config
    Equal(config.soundPreset, "marked"); Equal(config.killBannerSound, true)
    expectedConfig.soundPreset, expectedConfig.killBannerSound = "marked", true -- new defaults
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
    local world = New(); local sounds = world.soundPlayer; world.env.PlaySoundFile = nil -- so that the built-in sounds are used
    sounds.Alert("rally"); world:Advance(2); sounds.Alert("rally"); world:Advance(2)
    Equal(world.sounds[#world.sounds], 8458, "second sound still playing")
    world:Advance(2)
    Equal(world.sounds[#world.sounds], "stop2")
end)

Test("the kill theme stays off for users who had turned the spoken word off", function()
    local function Root(config) local db = { config = config }; New().ns.Schema.EnsureRoot(db); return db.config end
    local config = Root({ killBannerVoice = false }); Equal(config.killBannerTheme, false); Equal(config.killBannerVoice, nil)
    config = Root({ killBannerVoice = true }); Equal(config.killBannerTheme, true); Equal(config.killBannerVoice, nil)
    Equal(Root({ killBannerTheme = false }).killBannerTheme, false)
end)

Test("own sounds: target, kill and death by a grudged player", function()
    local world = New(); DB(world).config.popupSound = false
    for name, path in pairs(world.ns.Assets) do
        if name:find("^SOUND_") and not path:find("Alerts", 1, true) then ReadFile("GrudgeHyper/UI/Assets/" .. path:gsub("\\", "/"):match("UI/Assets/(.+)$")) end
    end
    local function Heard(expected, what) Equal(table.concat(world.sounds, ","), expected, what); world.sounds = {} end
    local foe, stranger = Enemy("Foe"), Enemy("Stranger")
    Target(world, foe); world:Slash("/grudge", "x"); world:Advance(40)
    Target(world, stranger); world:Advance(1); Heard("", "stranger targeted")
    Target(world, foe); Heard("Marked 1.ogg", "grudge targeted"); world:Advance(10); Heard("", "plays to its end")
    Die(world, { { sourceName = "Stranger Razor", amount = 900 } }); Heard("", "killed by a stranger while the grudge was near"); world:Advance(20)
    Die(world, { { sourceName = "Foe Razor", amount = 900 } }); Heard("stop1,BloodDebt.ogg", "killed by the grudge"); world:Advance(20)
    HonorKill(world, "Passerby-Razor"); world:Advance(20); Heard("", "stranger killed")
    HonorKill(world, "Foe-Razor"); world:Advance(20); Heard("stop2,DebtPaid.ogg,Revenge.ogg", "grudge killed")
    DB(world).config.killBannerTheme = false; HonorKill(world, "Foe-Razor"); world:Advance(40); Heard("stop3,DebtPaid.ogg", "without theme"); DB(world).config.killBannerTheme = true
    -- Every kind has its own music, and the sound under it is not cut off.
    local themes = {}
    for _, kind in ipairs(world.ns.KillMoments.KINDS) do
        local path = world.ns.Assets["THEME_" .. kind.id]; True(path and not themes[path], "own theme for " .. kind.id); themes[path] = true; ReadFile("GrudgeHyper/UI/Assets/" .. path:gsub("\\", "/"):match("UI/Assets/(.+)$"))
    end
    local function Preview() world.sounds = {}; world:Slash("/ghyper", "banner") end
    Preview(); True(world.sounds[#world.sounds] == "DebtPaid.ogg", "the hit comes first"); True(not table.concat(world.sounds):find("Payback"), "the hit is not covered")
    world:Advance(1); Equal(world.sounds[#world.sounds], "Payback.ogg"); world:Advance(40)
    Preview(); world:Slash("/ghyper", "banner"); world:Advance(1); local heard = table.concat(world.sounds, ","); True(not heard:find("Revenge.ogg", 1, true), "replaced banner stays silent"); True(heard:find("Relentless.ogg", 1, true), heard); world:Advance(40); world.sounds = {}
    for _, key in ipairs({ "playTargetSound", "killBannerSound", "deathSound" }) do DB(world).config[key] = false end
    Target(world, stranger); world:Advance(60); Target(world, foe)
    Die(world, { { sourceName = "Foe Razor", amount = 900 } }); HonorKill(world, "Foe-Razor"); world:Advance(20); Heard("", "switched off")
    NoErrors(world)
    world = New(function(w) w.env.PlaySoundFile = nil end); world:Slash("/ghyper", "banner"); NoErrors(world)
end)

Test("kill banner: each kind of kill has its own look, rare ones first", function()
    local world = New(); local moments, emblems = world.ns.KillMoments, {}
    local function Kind(facts) return moments.Describe(facts).id end
    Equal(Kind({}), "GRUDGE"); Equal(Kind({ revenge = true, settled = 1 }), "REVENGE"); Equal(Kind({ revenge = true, streak = 3 }), "STREAK")
    Equal(Kind({ revenge = true, streak = 5, comeback = true }), "COMEBACK"); Equal(Kind({ levelGap = 5 }), "GIANT"); Equal(Kind({ levelGap = 4 }), "GRUDGE")
    Equal(Kind({ huntedBy = "X", revenge = true, streak = 4 }), "HUNT"); Equal(Kind({ huntedBy = "X", levelGap = 6 }), "GIANT")
    Equal(Kind({ revenge = true, deaths = 5, levelGap = 10 }), "NEMESIS"); Equal(Kind({ revenge = true, deaths = 5, kills = 5, comeback = true }), "COMEBACK"); Equal(Kind({ deaths = 9 }), "GRUDGE")
    for _, kind in ipairs(moments.KINDS) do
        local path = world.ns.Icons.KILL_EMBLEMS[kind.id]
        True(path and not emblems[path], "own emblem for " .. kind.id); emblems[path] = true
        local moment = moments.Describe(kind.sample); Equal(moment.id, kind.id, "sample"); CheckWording(moment.heading .. " " .. moment.line, kind.id)
    end
    -- The preview shows all of them, most common first.
    for i = #moments.KINDS, 1, -1 do
        world:Slash("/ghyper", "banner"); local banner = world.env.GrudgeHyperKillBanner
        Equal(banner.titleText:GetText(), moments.Describe(moments.KINDS[i].sample).heading); True(banner:IsVisible(), "shown")
        world:Advance(1)
    end
    world:Advance(12); True(not world.env.GrudgeHyperKillBanner:IsVisible(), "hidden again"); NoErrors(world)
end)

Test("Vengeance Points: revenge pays most, many ordinary kills a day pay less", function()
    local world = New(); local foe = Enemy("Foe")
    local function LastKill()
        local ledger = Server(world).vengeance.ledger
        for i = #ledger, 1, -1 do if ledger[i].type == "HONORABLE_KILL" then return ledger[i].vp end end
    end
    local function Beat(name) HonorKill(world, name .. "-Razor"); world:Advance(5); return LastKill() end
    Equal(Beat("Foe"), 15, "first victory"); world:Advance(3700); Equal(Beat("Foe"), 10); Equal(Beat("Foe"), 5, "again within an hour")
    for i = 4, 15 do Equal(Beat("Stranger" .. string.char(64 + i)), 15, "kill " .. i) end
    Equal(Beat("Late"), 5, "the 16th pays half and no first victory"); Equal(Server(world).vengeance.profile.killDay.count, 16)
    Target(world, foe); Die(world, { { sourceName = "Foe Razor", amount = 900 } }); world:Advance(3700)
    Equal(Beat("Foe"), 40, "revenge pays in full"); Equal(Server(world).vengeance.profile.killDay.count, 16, "revenge does not count")
    world:Advance(86400); Equal(Beat("Morning"), 15, "a new day")
    -- Long-term achievements, and broken data.
    local state = Server(world).vengeance; state.profile.stats.kills, state.profile.stats.revengeKills = 499, 49; Beat("Many")
    True(state.achievements.RED_HARVEST.unlocked); True(not state.achievements.DEATHS_EQUAL.unlocked); True(not state.achievements.LONG_MEMORY.unlocked)
    state.profile.killDay = "x"; world.ns.VengeanceState.Repair(state); Equal(state.profile.killDay.count, 0); Equal(Beat("Mended"), 15)
    NoErrors(world)
end)

Test("kill banner: grudges and revenge only, points count up, the next one waits", function()
    local world = New()
    local function Banner() return world.env.GrudgeHyperKillBanner end
    HonorKill(world, "Stranger-Razor"); world:Advance(5); Equal(Banner(), nil, "an ordinary kill shows nothing")
    local foe, other = Enemy("Foe"), Enemy("Other", { level = 66 })
    Target(world, foe); Die(world, { { sourceName = "Foe Razor", amount = 900 } }); world:Advance(20)
    HonorKill(world, "Foe-Razor")
    Equal(Banner().titleText:GetText(), "BLOOD DEBT SETTLED", "revenge on a player without a grudge"); True(Banner().victimText:GetText():find("Foe-Razor", 1, true), "victim")
    Equal(Banner().pointsText:GetText(), "+0 VP"); world:Advance(4); Equal(Banner().pointsText:GetText(), "+45 VP")
    Target(world, other); world:Slash("/grudge", "a |cffff0000red|r note"); HonorKill(world, "Other-Razor")
    Equal(Banner().titleText:GetText(), "BLOOD DEBT SETTLED", "still the first"); world:Advance(4)
    Equal(Banner().titleText:GetText(), "GIANT SLAIN"); Equal(Banner().subText:GetText(), "|cffead4a5They were 6 levels above you. Didn't help them.|r")
    world:Advance(20); True(not Banner():IsVisible(), "over")
    -- A comeback, then a streak.
    for _ = 1, 5 do Target(world, foe); Die(world, { { sourceName = "Foe Razor", amount = 900 } }); world:Advance(20) end
    for _ = 1, 4 do HonorKill(world, "Foe-Razor"); world:Advance(40) end
    HonorKill(world, "Foe-Razor"); Equal(Banner().titleText:GetText(), "THE SCORE IS EVEN"); Equal(Server(world).vengeance.profile.stats.comebacks, 1)
    DB(world).config.killBannerEnabled = false; world:Advance(40); HonorKill(world, "Other-Razor"); True(not Banner():IsVisible(), "switched off")
    NoErrors(world)
    -- Each one by its number, in the order the help text gives; then on from there.
    for number, title in ipairs({ "GRUDGE SETTLED", "BLOOD DEBT SETTLED", "REVENGE STREAK", "PACT TARGET SLAIN", "HUNT TARGET SLAIN", "GIANT SLAIN", "NEMESIS SLAIN", "THE SCORE IS EVEN" }) do
        world:Slash("/ghyper", "banner " .. number); True(Banner():IsVisible() and Banner().titleText:GetText():find(title, 1, true), "banner " .. number)
    end
    world:Slash("/ghyper", "banner 2"); world:Slash("/ghyper", "banner"); True(Banner().titleText:GetText():find("STREAK"), "the next one")
    world:Slash("/ghyper", "banner 9"); NoErrors(world)
    -- A failing banner never stops the kill from being counted.
    world = New(); Target(world, foe); world:Slash("/grudge", "x"); world.ns.Icons.KILL_EMBLEMS.GRUDGE = {}
    HonorKill(world, "Foe-Razor"); Equal(Server(world).stats.totalKills, 1); True(world.env.GrudgeHyperToast:IsVisible(), "text instead")
end)

Test("trophy screenshot: test command, missing function, refused by the game", function()
    local world = New(); local shots = 0
    world:Slash("/ghyper", "screenshot"); world:Advance(5); True(not ChatHas(world, "Trophy screenshot"), "no such function: nothing is said"); NoErrors(world)
    world.env.Screenshot = function() shots = shots + 1 end; DB(world).config.killScreenshot = false
    world:Slash("/ghyper", "banner"); world:Advance(6); Equal(shots, 0, "no picture of a preview")
    world:Slash("/ghyper", "screenshot"); Equal(world.env.GrudgeHyperKillBanner.titleText:GetText(), "HUNT TARGET SLAIN"); world:Advance(5); Equal(shots, 1); True(ChatHas(world, "Trophy screenshot saved"))
    world.env.Screenshot = function() error("blocked") end; world:Slash("/ghyper", "screenshot"); world:Advance(5); NoErrors(world)
    -- Pact targets as well, also without the banner; and nothing when switched off.
    for _, isOn in ipairs({ true, false }) do
        local pact = New(); shots = 0; pact.env.Screenshot = function() shots = shots + 1 end
        DB(pact).config.killBannerEnabled, DB(pact).config.killScreenshot = false, isOn
        pact.pactTargets.FindOpen = function(name) return name:find("Oath", 1, true) and { by = "Mira", slot = 1, byKey = "mira" } or nil end
        HonorKill(pact, "Nobody-Razor"); HonorKill(pact, "Oath-Razor"); pact:Advance(5); Equal(shots, isOn and 1 or 0); NoErrors(pact)
        True(not (pact.env.GrudgeHyperKillBanner and pact.env.GrudgeHyperKillBanner:IsVisible()))
    end
end)

Test("own sounds: old defaults are replaced once, choices are kept", function()
    local function Login(db) return DB(New(function(w) w.env.GrudgeHyperDB = db end)) end
    local db = DB(New()); db.ownSounds = nil
    db.config.soundPreset, db.config.killBannerSound, db.config.deathSound = "horn_queue", false, nil
    db = Login(db); Equal(db.config.soundPreset, "marked"); Equal(db.config.killBannerSound, true); Equal(db.config.deathSound, true)
    db.config.soundPreset, db.config.killBannerSound = "horn_queue", false
    db = Login(db); Equal(db.config.killBannerSound, false)
    local world = New(function(w) w.env.GrudgeHyperDB = db end); Equal(world.soundPlayer.Preset().id, "marked", "a sound that is gone")
    db.ownSounds, db.config.soundPreset = nil, "duel_gong"; Equal(Login(db).config.soundPreset, "duel_gong")
end)

Test("mouseover: only a settled player is recorded, once", function()
    local world = New()
    local before = #world.timers
    world.units.mouseover = Enemy("Passing"); world:Fire("UPDATE_MOUSEOVER_UNIT")
    world.units.mouseover = Enemy("Settled"); world:Fire("UPDATE_MOUSEOVER_UNIT"); world:Fire("UPDATE_MOUSEOVER_UNIT")
    Equal(#world.timers - before, 2, "timers")
    world:Advance(2)
    Equal(DB(world).manualHistory["passing-razor"], nil); True(DB(world).manualHistory["settled-razor"], "settled")
end)

-- WoW Forever characters have a first name and a surname. UnitName returns them as two values, while the
-- recap and chat lines write "First Surname".
Test("surnames: a grudged killer named by the recap is confirmed and counted", function()
    local world = New()
    local foe = Enemy("Foe", { realm = "Testname" })
    Target(world, foe); world:Slash("/grudge", "ganker")
    Die(world, { { sourceName = "Foe Testname", spellName = "Ambush", amount = 900 }, { sourceName = "Twilight Champion", amount = 100 } })
    local server = Server(world)
    Equal(server.deaths[1].players[1].recapConfirmed, true, "confirmed")
    Equal(server.deaths[1].recapEvents[2].sourceName, "Twilight Champion", "NPC name kept as shown")
    Equal(server.playerTallies["foe-testname"].deaths, 1, "death tally")
    Equal(server.vengeance.rivals["foe-testname"].deaths, 1, "Blood Debt")
    -- Expired from the recent list: the Grudge List alone must be enough.
    world:Slash("/ghyper", "clear confirm"); world:Advance(20)
    Die(world, { { sourceName = "Foe Testname", amount = 900 } })
    Equal(server.playerTallies["foe-testname"].deaths, 2, "death tally from the Grudge List")
    -- Same first name, other surname: a different player.
    world:Advance(20); Die(world, { { sourceName = "Foe Other", amount = 900 } })
    Equal(server.playerTallies["foe-testname"].deaths, 2, "another Foe")
    -- Chat and PARTY_KILL describe one kill.
    foe.dead = true; world:Advance(20)
    HonorKill(world, "Foe Testname"); world:Fire("PARTY_KILL", "Player-1-Hero", "Player-1-Foe")
    Equal(#server.kills, 1, "kills"); Equal(server.kills[1].victim, "Foe-Testname")
    NoErrors(world)
end)

Test("surnames: own characters are filed and shown with their full name", function()
    local function Login(db, surname, class, level)
        return New(function(w)
            w.env.GrudgeHyperDB = db
            local own = w.units.player; own.name, own.realm, own.class, own.level = "Hero", surname, class or "MAGE", level or 60
        end)
    end
    -- Records from before: filed under the first name alone.
    local world = Login(nil, nil, "MAGE", 59)
    Die(world, { { sourceName = "Foe Testname", amount = 900 } }); HonorKill(world, "Foe-Razor")
    local key = DB(world).lastServer
    True(Server(world).characters["Hero-" .. key], "old form")
    -- Same first name, other class: a different character, so nothing moves.
    world = Login(DB(world), "Other", "ROGUE"); local server = Server(world)
    Equal(server.deaths[1].characterFullName, "Hero-" .. key); True(server.characters["Hero-" .. key] and server.characters["Hero Other-" .. key], "both")
    world = Login(DB(world), "Long", "MAGE"); server = Server(world)
    Equal(server.deaths[1].characterFullName, "Hero Long-" .. key); Equal(server.kills[1].characterFullName, "Hero Long-" .. key)
    Equal(server.characters["Hero-" .. key], nil); Equal(server.characters["Hero Long-" .. key].name, "Hero Long")
    Equal(server.stats.byCharacter["Hero-" .. key], nil); Equal(server.stats.byCharacter["Hero Long-" .. key].deaths, 1); Equal(server.stats.byCharacter["Hero Long-" .. key].kills, 1)
    for _, event in ipairs(server.vengeance.ledger) do True(event.char ~= "Hero-" .. key, "ledger") end
    Target(world, Enemy("Foe", { realm = "Testname" })); Die(world, { { sourceName = "Foe Testname", amount = 900 } }); Equal(server.stats.byCharacter["Hero Long-" .. key].deaths, 2)
    if not (Frame(world) and Frame(world):IsShown()) then world:Slash("/ghyper", "") end
    Bookmark(world, "deaths"); True(Shows(world, "Hero Long  |cff9c907a" .. key), "death rows"); True(not Shows(world, "Hero Long-"), "no ruleset in the name")
    Bookmark(world, "config")
    True(Shows(world, "Current character: Hero Long") and Shows(world, "Hero Long, ") and Shows(world, "Hero Other, "), "settings")
    NoErrors(world)
    -- Mixed up by an earlier version: the kills are here, but the class is of a namesake who plays elsewhere.
    local function Record(class, ruleset) return { class = class, level = 1, name = "Hero", fullName = "Hero-" .. ruleset, lastPlayed = 1 } end
    local function Mixed()
        return { schema = 2, lastServer = "PVP", manualServerOverride = true, servers = {
            PVP = { talliesBackfilled = true, characters = { ["Hero-PVP"] = Record("SHAMAN", "PVP") }, stats = { totalKills = 3, totalDeaths = 0, byCharacter = { ["Hero-PVP"] = { kills = 3, deaths = 0 } } } },
            PVE = { characters = { ["Hero-PVE"] = Record("SHAMAN", "PVE") } }, RP = { characters = { ["Hero-RP"] = Record("ROGUE", "RP") } } } }
    end
    world = Login(Mixed(), "Long", "ROGUE"); local saved = DB(world).servers
    Equal(saved.PVP.stats.byCharacter["Hero Long-PVP"].kills, 3); Equal(saved.PVP.characters["Hero-PVP"], nil)
    True(saved.PVE.characters["Hero-PVE"], "the namesake stays"); Equal(saved.RP.characters["Hero Long-RP"].name, "Hero Long", "an empty entry gets the full name")
    -- The namesake, logged in on its own ruleset, does not take them.
    local db = Mixed(); db.lastServer = "PVE"; world = Login(db, "Other", "SHAMAN"); saved = DB(world).servers
    Equal(saved.PVP.stats.byCharacter["Hero-PVP"].kills, 3); True(saved.PVE.characters["Hero Other-PVE"], "renamed at home")
    NoErrors(world)
end)

Test("death list: five per page, newest first, with age and zone", function()
    local now, world = 1760000000
    local ages = { 30, 900, 21600, 86400, 3 * 86400, 40 * 86400, 400 * 86400 }
    world = New(function(w)
        local deaths = {}
        for i = 14, 1, -1 do -- saved oldest first
            deaths[#deaths + 1] = { id = "d" .. i, timestamp = now - (ages[i] or 500 * 86400 + i), zone = "Zone " .. i, server = "PVP", characterFullName = "Hero-PVP",
                players = {}, vhProcessed = true, recapEvents = { { sourceName = "Foe " .. i, killingBlow = true, amount = 1 } } }
        end
        w.env.GrudgeHyperDB = { schema = 2, lastServer = "PVP", servers = { PVP = { talliesBackfilled = true, deaths = deaths, stats = { totalKills = 0, totalDeaths = 14, byCharacter = {} } } } }
    end)
    world:Slash("/ghyper", ""); Bookmark(world, "deaths")
    local function Page(page, first, last)
        True(Shows(world, "Page|r " .. page .. " |cffc4b28eof|r 3"), "page " .. page)
        for i = 1, 14 do Equal(Shows(world, "Zone " .. i .. "|r"), i >= first and i <= last, "zone " .. i .. " on page " .. page) end
    end
    Page(1, 1, 5)
    for _, text in ipairs({ "30s ago", "15m ago", "6h ago", "1d ago", "3d ago", "Hero  |cff9c907aPVP", "Killing blow: Foe 1" }) do True(Shows(world, text), "not shown: " .. text) end
    -- Ages move on while the tab is open.
    world:Advance(31); True(not Shows(world, "30s ago") and Shows(world, "1m ago"), "renewed")
    local list, previous, next
    for _, widget in ipairs(world.widgets) do
        if widget.previous and widget.next and widget:IsVisible() then previous, next, list = widget.previous, widget.next, widget.parent end
    end
    True(not previous:Click(), "no page before the first"); next:Click(); Page(2, 6, 10); True(Shows(world, "1mo ago") and Shows(world, "1y ago"))
    list:Run("OnMouseWheel", -1); Page(3, 11, 14); True(not next:Click(), "no page after the last")
    list:Run("OnMouseWheel", 1); Page(2, 6, 10); Click(world, "Killing blow: Foe 9"); Page(2, 6, 10)
    world:HoverAll(Frame(world)); NoErrors(world)
end)

Test("target badge: the situation decides emblem, words and grudge mark", function()
    local world = New(function(w) w.HasFile = function(path) return not path:find("TargetBadge", 1, true) end end)
    local Marks, Assets = world.ns.TargetMarks, world.ns.Assets
    local function Badge() return world.env.GrudgeHyperTargetBadge end
    local function Says(heading, line, marked)
        True(Badge():IsVisible(), "badge for " .. heading); Equal(Badge().heading:GetText(), heading); Equal(Badge().line:GetText(), line); Equal(Badge().mark.shown, marked, "mark")
    end
    for _, kind in ipairs(Marks.KINDS) do
        Equal(Marks.Describe(kind.sample).id, kind.id, "sample"); True(Assets["TB_EMBLEM_" .. kind.id], "emblem of " .. kind.id)
    end
    Equal(Marks.Describe({ kills = 1 }), nil, "nothing special"); Equal(Marks.Describe({ title = "ETERNAL", kills = 15 }).line, "15K / 0D against them")
    local foe = Enemy("Foe"); Target(world, foe); True(not (Badge() and Badge().shown), "stranger")
    world:Slash("/grudge", "a|b"); Says("GRUDGE", "\"a||b\"", false); Equal(Badge().emblem.texture, Assets.KB_EMBLEM_GRUDGE, "stand-in")
    Die(world, { { sourceName = "Foe Razor", amount = 9 } }); Says("WANTED", "Bounty: " .. world.ns.VengeanceRules.SCORING.DEBT_VALUE_PER_DEATH .. " VP", true)
    True(Badge().breathe.playing, "breathes"); world:HoverAll(Badge())
    local played = world.played; world:Fire("PLAYER_REGEN_ENABLED"); Equal(world.played, played, "appears once only")
    Target(world, nil); True(not Badge().shown, "no target"); Target(world, foe); True(Badge().shown)
    DB(world).config.showTargetBadge = false; Target(world, foe); Equal(Badge().mark.shown, false, "grudge half is off")
    DB(world).config.vhTargetStatus = false; Target(world, foe); True(not Badge().shown, "both off")
    for number, heading in ipairs({ "THE HUNT", "PACT TARGET", "ARCH-NEMESIS", "WANTED", "BLOOD RIVAL", "GRUDGE", "AVENGED", "PARDONED" }) do
        world:Slash("/ghyper", "badge " .. number); Equal(Badge().heading:GetText(), heading); CheckWording(Badge().line:GetText(), "badge"); world:HoverAll(Badge())
    end
    world:Slash("/ghyper", "badge"); Equal(Badge().heading:GetText(), "THE HUNT", "next one"); world:Advance(7); True(not Badge().shown, "preview ends"); NoErrors(world)
    -- The user's own frame size is followed; a missing or secret one is ignored.
    world = New(function(w) w.env.TargetFrame.GetEffectiveScale = function() return Mock.Secret() end end)
    Target(world, foe); world:Slash("/grudge", "x"); True(Badge().shown); NoErrors(world)
end)

Test("target badge: size and position follow the settings", function()
    local place, scale, cvar = nil, nil, false
    local world = New(function(w) w.env.GetCVarBool = function() return cvar end end)
    local foe = Enemy("Foe"); Target(world, foe); world:Slash("/grudge", "x")
    local badge = world.env.GrudgeHyperTargetBadge
    badge.SetPoint = function(_, ...) place = { ... } end
    badge.SetScale = function(_, value) scale = value end
    world:Slash("/ghyper", ""); Bookmark(world, "config"); Click(world, "Target Badge")
    -- Distance from a corner of the target frame to the middle of the socket, in the frame's units.
    local function At(point, corner, x, y)
        Equal(place[1], point); Equal(place[3], corner)
        local socket = place[4] + (point == "LEFT" and 29.5 or -29.5)
        Equal(string.format("%.1f %.1f", socket * scale, place[5] * scale), string.format("%.1f %.1f", x, y), point .. " of " .. corner)
    end
    Click(world, "Right"); Click(world, "Left"); Equal(scale, 0.8, "default size"); At("RIGHT", "TOPLEFT", 18 - 19.2, -47)
    Click(world, "Left"); Click(world, "Above"); At("RIGHT", "TOPRIGHT", -55, 15.2)
    world.env.TargetFrame.buffsOnTop = true; Target(world, foe); At("RIGHT", "TOPRIGHT", -55, 61.2)
    Click(world, "Above"); Click(world, "Below"); At("LEFT", "TOPRIGHT", -19.8, -116.2)
    cvar = true; Target(world, foe); At("LEFT", "TOPRIGHT", -19.8, -162.2)
    Click(world, "Below"); Click(world, "Right"); At("LEFT", "TOPRIGHT", 3.2, -38)
    world.env.GrudgeHyperBadgeSizeSlider:SetValue(51); Equal(DB(world).config.targetBadgeSize, 50); Equal(scale, 0.5); At("LEFT", "TOPRIGHT", -4, -38)
    True(Shows(world, "50%"), "label")
    -- Nobody targeted: changing a setting shows a preview.
    Target(world, nil); True(not badge.shown); world.env.GrudgeHyperBadgeSizeSlider:SetValue(100); True(badge.shown, "preview"); world:Advance(7); True(not badge.shown, "preview ends")
    DB(world).config.targetBadgeSide, DB(world).config.targetBadgeSize = "NOWHERE", "big"; Target(world, foe); At("LEFT", "TOPRIGHT", 3.2, -38); NoErrors(world)
end)

-- Moves the mouse over the row of an enemy.
local function HoverEnemy(world, name)
    for _, widget in ipairs(world.widgets) do
        if widget.UpdateButton and widget:IsVisible() and widget.name:GetText():find(name, 1, true) then
            world.over = widget
            return widget:Run("OnEnter")
        end
    end
    error("no row of " .. name)
end

Test("PvP history: pages, skulls, expired enemies, fights saved earlier", function()
    local world = New()
    world:Slash("/ghyper", ""); Bookmark(world, "encounters")
    True(Shows(world, "Nobody around right now.") and Shows(world, "Your Grudge List is empty."), "empty lists")
    Bookmark(world, "deaths"); True(Shows(world, "No deaths yet")); Bookmark(world, "kills"); True(Shows(world, "No PvP kills yet"))
    world:HoverAll(Frame(world)); Bookmark(world, "encounters"); NoErrors(world)
    world.zone = "Duskwood / Raven Hill"
    for i = 1, 8 do
        local unit = Enemy("Foe" .. string.char(64 + i), { guild = "Night Watch", dead = true })
        Target(world, unit); world:Fire("PARTY_KILL", "Player-1-Hero", unit.guid); world:Advance(20)
    end
    world:Advance(2)
    True(Shows(world, "8 enemies seen in the last 10 min"), "summary")
    Bookmark(world, "kills"); True(Shows(world, "Best zone: Duskwood (8)") and Shows(world, "Nobody killed twice yet"), "summary of kills"); Bookmark(world, "encounters")
    True(Shows(world, "FoeH-Razor") and Shows(world, "|cff40e659<Night Watch>") and not Shows(world, "FoeA-Razor"), "first page")
    for _, widget in ipairs(world.widgets) do
        if widget.Turn and widget:IsVisible() then widget.next:Click() end
    end
    True(Shows(world, "FoeA-Razor") and not Shows(world, "FoeH-Razor"), "second page")
    -- The button shows on the hovered enemy only.
    True(not world:Button("Add to Grudge"), "no button without the mouse")
    HoverEnemy(world, "FoeB-Razor"); local tooltip, add = world.env.GameTooltip, world:Button("Add to Grudge")
    tooltip.shownText = nil; add:Run("OnEnter"); Equal(tooltip.shownText, nil, "the button has no tooltip"); add:Run("OnLeave"); Click(world, "Add to Grudge"); True(world.env.GrudgeHyperNoteDialog.shown, "note dialog"); world:HoverAll(Frame(world))
    world.over = nil
    -- Enemies are forgotten while the tab stays open; the kills stay.
    world:Advance(700); True(Shows(world, "0 enemies seen") and true, "expired")
    Bookmark(world, "kills"); True(Shows(world, "Today: 8"), "the kills stay"); Bookmark(world, "encounters"); Equal(Count(DB(world).manualHistory), 0)
    Server(world).combatSessions = { { name = "Combat (Duskwood)" } }
    world:Fire("PLAYER_REGEN_DISABLED"); world:Advance(30); world:Fire("PLAYER_REGEN_ENABLED"); Equal(#Server(world).combatSessions, 1, "no new fights")
    world:Slash("/ghyper", "clear confirm"); Equal(#Server(world).combatSessions, 0, "old fights are cleared"); NoErrors(world)
end)

Test("kill recaps: the fight is read after combat, with helpers, attackers and players nearby", function()
    local world = New()
    local function Hit(name, class, spell, amount, overkill, more)
        local details = { unitName = name, unitClassFilename = class, amount = amount }
        for key, value in pairs(more or {}) do details[key] = value end
        return { spellID = spell, totalAmount = amount, overkillAmount = overkill or 0, creatureName = "", combatSpellDetails = details }
    end
    world.env.C_Spell = { GetSpellName = function(id) return ({ [1] = "Eviscerate", [2] = "Smite", [3] = "Bite" })[id] end }
    local own = "Hero"
    world.place, world.combat = { 1431, 0.5, 0.25 }, true
    local vex, kor = Enemy("Vex", { class = "WARLOCK" }), Enemy("Kor", { class = "WARRIOR" })
    Target(world, kor); Target(world, Enemy("Zed")); vex.dead = true; Target(world, vex)
    world:Fire("PARTY_KILL", "Player-1-Hero", vex.guid)
    world.meter = { { sessionID = 4 } }
    world.enemyDamage = Mock.Secret(); world:Advance(5)
    local kill = Server(world).kills[1]
    Equal(kill.fight, nil, "nothing during combat"); Equal(#kill.players, 2, "two others nearby"); Equal(kill.place.mapId, 1431)
    world.combat = false; world:Advance(4); Equal(kill.fight, nil, "still secret"); NoErrors(world)
    world.damageTaken = { { unitName = "Vex Razor", unitClassFilename = "WARLOCK", amount = 300 }, { unitName = "Kor Razor", unitClassFilename = "WARRIOR", amount = 120 } }
    world.enemyDamage = {
        { name = "Boar", sourceGUID = "Creature-0-1-1-1-1-1", spells = {} },
        { name = "Vex Razor", sourceGUID = vex.guid, spells = { Hit(own, "ROGUE", 1, 900, 40), Hit("Mia Dawn", "PRIEST", 2, 300), Hit("Rex", "", 3, 100, 0, { isMob = true }) } },
    }
    world:Advance(3); True(kill.fight, "read"); Equal(kill.fight.seconds, 23); Equal(kill.fight.dealt[1].isYou, true); Equal(#kill.fight.taken, 2)
    world:Slash("/ghyper", "kills")
    for _, text in ipairs({ "Killing blow: |cffa3e635You|r (Eviscerate, 40 overkill)", "1,300 damage by you and 1 other player", "Fight: 23s", "Also damaged by: Rex 100",
        "HELPED YOU", "FOUGHT YOU", "SEEN NEARBY", "Did 300 damage to you before going down" }) do True(Shows(world, text), "not shown: " .. text) end
    Click(world, "Damage Log"); True(Shows(world, "Mia Dawn  |cffc4b28eSmite") and Shows(world, "Kor Razor  |cffc4b28e") and Shows(world, "|cffff6655You took"), "log")
    Click(world, "Show Players"); Click(world, "Mia-Dawn"); True(not world:Button("Add to Grudge"), "helpers can't be added")
    Click(world, "Grudge All"); Equal(Count(Server(world).grudgeList), 2); True(not Server(world).grudgeList["zed-razor"], "only those who fought")
    True(not world:Button("Grudge All"):Click(), "nobody left"); world:HoverAll(Frame(world)); NoErrors(world)
    -- A kill with broken or missing details still shows.
    for _, broken in ipairs({ 5, { dealt = 3, taken = { 1, { name = "x", spells = { 2, {} } } } } }) do
        kill.fight, kill.players, kill.place = broken, "bad", { mapId = "?" }
        Bookmark(world, "kills"); True(Shows(world, "KILLED")); NoErrors(world)
    end
    -- The meter stays silent: no endless reading.
    world.enemyDamage = nil; vex.dead = true; world:Advance(400); local timers = #world.timers; world:Advance(60); True(#world.timers <= timers, "stops"); NoErrors(world)
end)

Test("kill recaps: a page with fights of every kind", function()
    local world = Filled(); world:Slash("/ghyper", "kills")
    for _, text in ipairs({ "Skarn-Bloodeye", "Mira-Dawnfield", "HELPED YOU" }) do True(Shows(world, text), "not shown: " .. text) end
    for _, text in ipairs(world:VisibleText(Frame(world))) do CheckWording(text, "kills") end
    Click(world, "Damage Log"); Click(world, "Uzgar-Splitskull"); True(Shows(world, "There are no damage details for this kill.")); world:HoverAll(Frame(world))
    Click(world, "Skarn-Bloodeye"); Click(world, "Grudge All"); True(Server(world).grudgeList["skarn-bloodeye"]); NoErrors(world)
end)

Test("killer question: only for a confirmed killer who is not on the list", function()
    local world = New()
    local function Card() local card = world.env.GrudgeHyperKillerFrame; return card and card:IsVisible() and card or nil end
    local function DiesTo(name, more)
        local events = { { sourceName = name .. " Razor", spellName = "Ambush", amount = 900, overkill = 5, timestamp = 9 } }
        if more then events[2] = more end
        world:Advance(30); Die(world, events)
    end
    -- Nobody named, a creature, or an unconfirmed name.
    Target(world, Enemy("Watcher")); Die(world, {}); True(not Card(), "no recap")
    world:Advance(30); Die(world, { { sourceName = "Wolf", spellName = "Bite", amount = 9 } }); True(not Card(), "creature")
    Target(world, Enemy("Slayer")); Target(world, Enemy("Helper"))
    DiesTo("Slayer", { sourceName = "Helper Razor", spellName = "Stab", amount = 5, timestamp = 7 })
    True(Card(), "asked"); local texts = table.concat(world:VisibleText(Card()), " / "); CheckWording(texts, "question")
    True(texts:find("Slayer Razor", 1, true) and texts:find("Killed you with Ambush", 1, true) and not texts:find("Helper", 1, true), texts); world:HoverAll(Card())
    Click(world, "Accept"); True(not Card()); True(Server(world).grudgeList["slayer-razor"], "added"); Equal(Count(Server(world).grudgeList), 1)
    DiesTo("Slayer"); True(not Card(), "on the list already")
    -- Denied: not asked again about this one, but about others.
    DiesTo("Helper"); Click(world, "Deny"); True(not Card()); Equal(Count(Server(world).grudgeList), 1); DiesTo("Helper"); True(not Card(), "denied")
    DiesTo("Watcher"); True(Card(), "somebody else"); world:Advance(70); True(not Card(), "goes away"); DiesTo("Watcher"); True(Card(), "asked again")
    -- Added in another way while the question is open.
    world:Slash("/ghyper", "deaths"); Click(world, "Grudge All"); True(not Card(), "answered elsewhere"); NoErrors(world)
    -- A killer who becomes known later is asked about, unless the death is long ago.
    DiesTo("Late"); True(not Card(), "unknown"); Target(world, Enemy("Late")); True(Card(), "known now"); Click(world, "Deny")
    DiesTo("Older"); world:Advance(400); Target(world, Enemy("Older")); True(not Card(), "too old")
    DB(world).config.grudgePrompt = false; Target(world, Enemy("Quiet")); DiesTo("Quiet"); True(not Card(), "turned off")
    NoErrors(world)
end)

Test("last seen grudges: the five seen last, however long ago", function()
    local now = 1760000000
    local world = New(function(w)
        local list = {}
        for i, name in ipairs({ "Ann", "Bob", "Cid", "Dan", "Eve", "Fay" }) do
            list[name:lower() .. "-razor"] = { key = name:lower() .. "-razor", displayKey = name .. "-Razor", name = name, realm = "Razor", addedAt = now - i * 40 * 86400, zone = "Westfall" }
        end
        w.env.GrudgeHyperDB = { schema = 2, lastServer = "PVP", servers = { PVP = { talliesBackfilled = true, grudgeList = list } } }
    end)
    world:Slash("/ghyper", "history")
    True(Shows(world, "Ann-Razor") and Shows(world, "Eve-Razor") and not Shows(world, "Fay-Razor"), "the latest five")
    world.zone = "Duskwood"; Target(world, Enemy("Fay")); world:Advance(1)
    Equal(Server(world).grudgeList["fay-razor"].seenZone, "Duskwood"); True(not Shows(world, "Eve-Razor"), "pushed out")
    world:Advance(3600); True(Shows(world, "Fay-Razor") and Shows(world, "1h ago"), "stays after the enemy is forgotten")
    Click(world, "Fay-Razor"); True(Shows(world, "Duskwood") or Shows(world, "Westfall"), "dossier"); True(not Shows(world, "LAST SEEN GRUDGES")); NoErrors(world)
end)

Test("this death: opens the game's recap of the selected death only, damage log, grudge all attackers", function()
    local recaps, opened = {}, {}
    local function Setup(w)
        w.env.C_DeathRecap = {
            HasRecapEvents = function(id) return recaps[id or #recaps] ~= nil end,
            GetRecapEvents = function(id) return recaps[id or #recaps] or {} end,
            GetRecapLink = function(id) return "|cff71d5ff|Hdeath:" .. (id or #recaps) .. "|h[Death Recap]|h|r" end,
        }
        w.env.OpenDeathRecapUI = function(id) opened[#opened + 1] = id or "latest" end
    end
    local world = New(Setup)
    for i, name in ipairs({ "Ann", "Bob", "Cid" }) do
        Target(world, Enemy(name))
        recaps[i] = { { sourceName = name .. " Razor", spellName = "Stab", amount = 100 * i, overkill = 7, timestamp = 9 },
            { sourceName = "Wolf", spellName = "Bite", amount = 5, timestamp = 7 } }
        world:Fire("PLAYER_DEAD"); world:Advance(30)
        Equal(Server(world).deaths[i].recapId, i, "recap ID")
    end
    world:Slash("/ghyper", ""); Bookmark(world, "deaths")
    for i, name in ipairs({ "Ann", "Bob", "Cid" }) do
        Click(world, "Killing blow: " .. name .. " Razor"); Click(world, "Blizzard's Recap"); Equal(opened[#opened], i, "recap of " .. name)
        True(Shows(world, "(Stab, " .. 100 * i .. ", 7 overkill)"), "this death")
    end
    Click(world, "Damage Log")
    for _, text in ipairs({ "Cid Razor  |cffc4b28eStab", "Wolf  |cffc4b28eBite", "-2.0s", "|cffff6655300|r |cff9c907a(7 over)|r" }) do True(Shows(world, text), "not in the log: " .. text) end
    True(not Shows(world, "SUSPECTS"), "log instead of suspects"); Click(world, "Show Suspects"); True(Shows(world, "SUSPECTS"))
    True(Shows(world, "Cid Razor")); True(world:Button("Add to Grudge"), "a suspect to add")
    Click(world, "Grudge All"); Equal(Count(Server(world).grudgeList), 1); True(Server(world).grudgeList["cid-razor"], "only the attacker")
    True(not world:Button("Grudge All"):Click(), "nobody left"); True(not world:Button("Add to Grudge"), "on the Grudge List already"); world:HoverAll(Frame(world)); NoErrors(world)
    -- Next session: the same IDs belong to other deaths, so nothing wrong is opened.
    local saved = DB(world); recaps = { { { sourceName = "Dan Razor", spellName = "Stab", amount = 1, timestamp = 1 } } }; opened = {}
    world = New(function(w) Setup(w); w.env.GrudgeHyperDB = saved end)
    world:Slash("/ghyper", ""); Bookmark(world, "deaths"); Click(world, "Killing blow: Ann Razor")
    True(not world:Button("Blizzard's Recap"):Click(), "recap is gone"); Equal(#opened, 0)
    Click(world, "Damage Log"); True(Shows(world, "Ann Razor  |cffc4b28eStab"), "the log still works"); NoErrors(world)
    -- A client without the link still finds a death by its hits.
    recaps[2] = recaps[1]; recaps[1] = { { sourceName = "Ann Razor", spellName = "Stab", amount = 100 }, { sourceName = "Wolf", spellName = "Bite", amount = 5 } }
    world.env.C_DeathRecap.GetRecapLink = nil; Click(world, "Killing blow: Ann Razor"); Click(world, "Blizzard's Recap"); Equal(opened[1], 1); NoErrors(world)
end)

Test("surnames: deaths saved before the fix are counted once", function()
    local function Candidate(name, surname)
        return { key = (name .. "-" .. surname):lower(), displayKey = name .. "-" .. surname, name = name, realm = surname,
            recapConfirmed = false, sources = { "Manual Target (Possible)" }, source = "Manual Target (Possible)" }
    end
    local world = New(function(w)
        w.env.GrudgeHyperDB = { schema = 2, lastServer = "PVP", servers = { PVP = {
            talliesBackfilled = true, stats = { totalKills = 0, totalDeaths = 1, byCharacter = {} },
            deaths = { { id = "d1", timestamp = 1750000000, vhProcessed = true, players = { Candidate("Foe", "Testname"), Candidate("Bystander", "Near") },
                recapEvents = { { sourceName = "Foe Testname", amount = 5 }, { sourceName = "Foe Testname", amount = 5 } } } },
        } } }
    end)
    for _ = 1, 2 do
        local server = Server(world)
        Equal(server.playerTallies["foe-testname"].deaths, 1, "tally"); Equal(server.playerTallies["bystander-near"], nil)
        Equal(server.stats.totalDeaths, 1, "lifetime deaths unchanged")
        local saved = world.env.GrudgeHyperDB
        world = New(function(w) w.env.GrudgeHyperDB = saved end) -- next login
    end
end)

Test("death recap: killer, damage dealers, guild and layer are recorded and shown", function()
    local world = New()
    local function Npc(layer) return { name = "Wolf", player = false, guid = "Creature-0-5251-0-" .. layer .. "-69-00001A2B3C" } end
    Target(world, Enemy("Watcher", { guild = "Idle Hands" })); world:Advance(30)
    Target(world, Npc(77)); Target(world, Enemy("Helper")); world:Advance(2)
    Target(world, Enemy("Slayer", { guild = "Night Watch", class = "MAGE" })); world:Advance(2)
    world.units.nameplate3 = Npc(78)
    Die(world, {
        { sourceName = "Slayer Razor", spellName = "Fireball", amount = 1200, overkill = 150, timestamp = 500.0 },
        { sourceName = "Wolf", spellName = "Bite", amount = 300, timestamp = 499.1, overkill = -1 },
        { sourceName = "Helper Razor", spellName = "Stab", amount = 500, timestamp = 498.5 },
    })
    local death = Server(world).deaths[1]
    Equal(death.layerId, 78, "layer at death"); Equal(#death.players, 3)
    Equal(death.recapEvents[1].killingBlow, true); Equal(death.recapEvents[2].killingBlow, nil); Equal(death.recapEvents[2].overkill, nil)
    Equal(death.recapEvents[3].secondsBefore, 1.5)
    Equal(death.players[1].guild, "Night Watch"); Equal(death.players[1].layerId, 77); Equal(death.players[1].faction, "Horde")
    world:Slash("/ghyper", ""); Bookmark(world, "deaths")
    for _, text in ipairs({ "KILLER", "DAMAGED YOU", "SEEN NEARBY", "<Night Watch>", "1,200 damage (60%)", "500 damage (25%)", "seen 34s before",
        "Landed the killing blow (Fireball, 1,200, 150 overkill)", "2,000 damage from 3 attackers  |  Layer ID: 78", "Last seen on layer 77", "Also damaged by: Wolf 300" }) do
        True(Shows(world, text), "not shown: " .. text)
    end
    Click(world, "Helper-Razor"); True(Shows(world, "Last hit 1.5s before you died") and Shows(world, "Killing blow: |cffff5544Slayer Razor"), "helper details")
    Click(world, "Watcher-Razor"); True(Shows(world, "Not in the death recap, seen"), "watcher details")
    -- An unnamed killing blow (a fall, for example) makes nobody the killer.
    world:Advance(20); Target(world, Enemy("Slayer")); world.units.nameplate3 = nil
    world:Fire("ZONE_CHANGED_NEW_AREA")
    Die(world, { { environmentalType = "FALLING", amount = 900, timestamp = 9 }, { sourceName = "Slayer Razor", amount = 100, timestamp = 8 } })
    world:Advance(1)
    death = Server(world).deaths[2]
    Equal(death.recapEvents[1].killingBlow, nil); Equal(death.recapEvents[1].secondsBefore, 1); Equal(death.layerId, nil, "layer after a zone change")
    Click(world, "Killing blow not recorded"); True(Shows(world, "DAMAGED YOU"), "second death selected")
    for _, label in ipairs(world:VisibleText(Frame(world))) do True(not label:find("KILLER", 1, true), "nobody is the killer") end
    NoErrors(world)
end)

Test("death recap: a killer who was never targeted is still identified", function()
    local function Killer(world) local death = Server(world).deaths[1]; return death.players[1] and death.players[1].recapConfirmed and death.players[1] end
    local function Debts(world) local rival = Server(world).vengeance.rivals["sly-shade"]; return rival and rival.deaths or 0 end
    local function Hit(extra) local hit = { sourceName = "Sly Shade", spellName = "Ambush", amount = 900 }; for k, v in pairs(extra or {}) do hit[k] = v end; return hit end
    local rat, pet = { sourceName = "Big Rat", spellName = "Bite", amount = 50 }, { sourceName = "Kirk", amount = 20 }

    -- The recap event says so itself.
    local world = New(); world.byGUID["Player-1-Sly"] = { name = "Sly", class = "ROGUE", race = "Orc" }
    Die(world, { Hit({ sourceGUID = "Player-1-Sly" }), rat, pet })
    Equal(#Server(world).deaths[1].players, 1); Equal(Killer(world).displayKey, "Sly-Shade"); Equal(Killer(world).class, "ROGUE"); Equal(Killer(world).faction, "Horde")
    Equal(Server(world).playerTallies["sly-shade"].deaths, 1); Equal(Debts(world), 1)
    world:Slash("/ghyper", ""); Bookmark(world, "deaths"); True(Shows(world, "Sly-Shade") and Shows(world, "KILLER"), "shown as the killer"); NoErrors(world)
    world = New(); Die(world, { Hit({ sourceFlags = 0x548 }), rat }); Equal(Killer(world).displayKey, "Sly-Shade"); Equal(Debts(world), 1)
    world = New(); world.byGUID["Player-1-Sly"] = { name = "Sly", class = "ROGUE", race = "Human" }
    Die(world, { Hit({ sourceGUID = "Player-1-Sly" }), { sourceName = "Wolf", sourceGUID = "Creature-0-1", sourceFlags = 0xa48, amount = 5 } })
    Equal(#Server(world).deaths[1].players, 0, "own faction and NPCs are not suspects")

    -- The damage meter knows, some seconds later.
    world = New(); world.meter = { { sessionID = 1 } }; Die(world, { Hit(), rat, pet }); Equal(#Server(world).deaths[1].players, 0); Equal(Debts(world), 0)
    world.damageTaken = { { unitName = "Sly Shade", unitClassFilename = "ROGUE" }, { unitName = "Big Rat", unitClassFilename = "" }, { unitName = "Kirk", unitClassFilename = "HUNTER", isPet = true } }
    world:Advance(5); Equal(#Server(world).deaths[1].players, 1); Equal(Killer(world).class, "ROGUE"); Equal(Debts(world), 1); NoErrors(world)

    -- The user targets the killer afterwards.
    world = New(); Die(world, { Hit(), rat }); world:Advance(40); Equal(#Server(world).deaths[1].players, 0)
    local sly = Enemy("Sly", { realm = "Shade", guild = "Night Watch", level = 44 })
    Target(world, sly); world:Advance(1); Target(world, nil); Target(world, sly); world:Advance(1)
    Equal(#Server(world).deaths[1].players, 1); Equal(Killer(world).guild, "Night Watch"); Equal(Killer(world).level, 44)
    Equal(Server(world).playerTallies["sly-shade"].deaths, 1, "counted once"); Equal(Debts(world), 1); Equal(Server(world).stats.totalDeaths, 1)
    local vengeance = Server(world).vengeance
    Equal(vengeance.profile.stats.unresolvedDeaths, 0); Equal(vengeance.profile.stats.deaths, 1)
    for _, event in ipairs(vengeance.ledger) do True(event.type ~= "UNRESOLVED_DEATH", "still unresolved") end
    HonorKill(world, "Sly Shade"); Equal(vengeance.rivals["sly-shade"].settled, 1, "the debt can be settled"); NoErrors(world)

    -- After another fight with the same player the old death is named and counted, but opens no debt.
    world = New(); Die(world, { Hit(), rat }); world:Advance(40); HonorKill(world, "Sly Shade"); world:Advance(5); Target(world, sly)
    Equal(Killer(world).displayKey, "Sly-Shade"); Equal(Debts(world), 0); Equal(Server(world).playerTallies["sly-shade"].deaths, 1); NoErrors(world)

    -- A death saved earlier is corrected at the next login.
    world = New(); Die(world, { Hit(), rat }); world:Advance(40)
    DB(world).manualHistory["sly-shade"] = { key = "sly-shade", displayKey = "Sly-Shade", name = "Sly", realm = "Shade", class = "ROGUE", faction = "Horde", isPlayer = true, lastSeen = world.now }
    world:Fire("PLAYER_ENTERING_WORLD"); Equal(Killer(world).displayKey, "Sly-Shade"); Equal(Debts(world), 1); NoErrors(world)
end)

Test("grudge list: only opposing players can be added", function()
    local world = New()
    local function Listed() return Count(Server(world).grudgeList) end
    Target(world, { name = "Friend", realm = "Razor", class = "PRIEST", level = 60, faction = "Alliance", guid = "Player-1-F" })
    world:Slash("/grudge", "annoying"); Equal(Listed(), 0, "same faction")
    True(ChatHas(world, "is on your side (Alliance)"), "reason in chat")
    Target(world, Enemy("Duelist", { faction = "Alliance" })); world:Slash("/grudge", "lost a duel"); Equal(Listed(), 0, "hostile but same faction")
    Target(world, Enemy("Panda", { faction = "Neutral" })); world:Slash("/grudge", "x"); Equal(Listed(), 0, "neutral")
    -- The duelist is a known encounter; the window must refuse as well.
    world:Slash("/ghyper", ""); Bookmark(world, "encounters"); HoverEnemy(world, "Duelist-Razor"); True(not world:Button("Add to Grudge"), "own faction")
    True(not (world.env.GrudgeHyperNoteDialog and world.env.GrudgeHyperNoteDialog.shown), "note dialog stays closed")
    Target(world, Enemy("Foe", { guild = "Night Watch" })); world:Slash("/grudge", "ganker"); Equal(Listed(), 1, "opposing")
    Equal(Server(world).grudgeList["foe-razor"].guild, "Night Watch"); Equal(Server(world).grudgeList["foe-razor"].faction, "Horde")
    -- An entry that is already listed stays editable.
    Server(world).grudgeList["friend-razor"] = { name = "Friend", realm = "Razor", key = "friend-razor", displayKey = "Friend-Razor", note = "" }
    Target(world, { name = "Friend", realm = "Razor", faction = "Alliance", guid = "Player-1-F" }); world:Slash("/grudge", "edited")
    Equal(Server(world).grudgeList["friend-razor"].note, "edited")
    NoErrors(world)
end)

-- One lost fight against the unit, and one kill of it.
local function LoseTo(world, unit)
    unit.dead = nil
    Target(world, unit); world:Advance(20)
    Die(world, { { sourceName = unit.name .. " " .. unit.realm, spellName = "Stab", amount = 900 } })
end
local function Kill(world, unit)
    world:Advance(20); Target(world, unit); unit.dead = true
    world:Fire("PARTY_KILL", "Player-1-Hero", unit.guid)
end
local function Unlocked(world, id)
    local record = Server(world).vengeance.achievements[id]
    return record ~= nil and record.unlocked
end

Test("achievements: giant slayer needs a revenge kill 5 or more levels up", function()
    local world = New(function(w) w.units.player.level = 40 end)
    local low, high = Enemy("Low", { level = 44 }), Enemy("High", { level = 45 })
    Kill(world, high); True(not Unlocked(world, "GIANT_SLAYER"), "a kill without a debt is no revenge")
    LoseTo(world, low); Kill(world, low); Equal(Server(world).kills[2].levelGap, 4); True(not Unlocked(world, "GIANT_SLAYER"), "4 levels")
    LoseTo(world, high); Kill(world, high); True(Unlocked(world, "GIANT_SLAYER"), "5 levels")
    world = New(function(w) w.units.player.level = 40 end)
    local skull = Enemy("Skull", { level = -1 })
    LoseTo(world, skull); Kill(world, skull); True(Unlocked(world, "GIANT_SLAYER"), "hidden (skull) level")
    NoErrors(world)
end)

Test("achievements: guild members and classes", function()
    local world = New()
    local classes = world.ns.VengeanceRules.CLASSES
    for i = 1, 10 do
        local unit = Enemy("Foe" .. string.char(64 + i), { class = classes[(i - 1) % 9 + 1], guild = "Night Watch" })
        LoseTo(world, unit); Kill(world, unit)
        if i == 2 then LoseTo(world, unit); Kill(world, unit); Equal(Server(world).vengeance.profile.stats.maxGuildRevenge, 2, "the same player counts once") end
        Equal(Unlocked(world, "GUILD_GRIEVANCE"), i >= 3, "3 members at " .. i); Equal(Unlocked(world, "GUILD_WAR"), i >= 5, "5 members at " .. i)
        Equal(Unlocked(world, "GUILD_BREAKER"), i >= 10, "10 members at " .. i); Equal(Unlocked(world, "CLASS_DISMISSED"), i >= 9, "classes at " .. i)
        if i == 8 then
            local state, rules = Server(world).vengeance, world.ns.VengeanceRules
            local progress = world.ns.CreateVengeanceProgress({})
            for _, definition in ipairs(rules.ACHIEVEMENTS) do
                if definition.id == "CLASS_DISMISSED" then Equal(progress.AchievementHint(state, definition), "Still missing: Warrior") end
                if definition.id == "GUILD_WAR" then Equal(progress.AchievementHint(state, definition), "Best so far: <Night Watch>") end
            end
        end
    end
    local other = Enemy("Loner", { guild = "Others" }); LoseTo(world, other); Kill(world, other)
    Equal(Server(world).vengeance.profile.stats.maxGuildRevenge, 10, "other guild")
    -- Progress survives a login, and classes are filled in for data saved before they were collected.
    local saved = world.env.GrudgeHyperDB
    Server(world).vengeance.profile.revengeClasses = nil
    world = New(function(w) w.env.GrudgeHyperDB = saved end)
    world:Slash("/ghyper", "vh"); Click(world, "Achievements")
    Equal(Server(world).vengeance.profile.stats.revengeClasses, 9, "repaired classes"); True(Shows(world, "|cffffc864Class Dismissed|r"), "shown as unlocked")
    NoErrors(world)
end)

Test("achievements: even the score after being 5 kills behind", function()
    local world = New()
    local near, far = Enemy("Near"), Enemy("Far")
    for _ = 1, 4 do LoseTo(world, near) end
    for _ = 1, 4 do Kill(world, near) end
    True(not Unlocked(world, "EVEN_SCORE"), "4 behind")
    for _ = 1, 5 do LoseTo(world, far) end
    for i = 1, 5 do Kill(world, far); Equal(Unlocked(world, "EVEN_SCORE"), i == 5, "after kill " .. i) end
    Kill(world, far); Equal(Server(world).vengeance.profile.stats.comebacks, 1, "counted once")
    NoErrors(world)
end)

Test("achievements: revenge while 3 or more players damage you", function()
    local function Fight(attackers, configure, revenge)
        local world = New(configure)
        local foe = Enemy("Foe")
        LoseTo(world, foe); world:Advance(20)
        world.meter = { { sessionID = 7, name = "Fight" } }
        world:Fire("PLAYER_REGEN_DISABLED"); world:Advance(5)
        if revenge ~= false then Kill(world, foe) end
        world.damageTaken = attackers
        world:Fire("PLAYER_REGEN_ENABLED"); world:Advance(3)
        return world
    end
    local function By(name, class, extra) local d = { unitName = name, unitClassFilename = class }; for k, v in pairs(extra or {}) do d[k] = v end return d end
    local three = { By("Foe Razor", "ROGUE"), By("Foe Razor", "ROGUE"), By("Two Razor", "MAGE"), By("Three Razor", "PRIEST") }
    local world = Fight(three); True(Unlocked(world, "AGAINST_ALL_ODDS"), "three players"); NoErrors(world)
    world = Fight(three, nil, false); world:Advance(40); True(not Unlocked(world, "AGAINST_ALL_ODDS"), "no revenge in this fight")
    world = Fight({ By("Foe Razor", "ROGUE"), By("Two Razor", "MAGE"), By("Wolf", ""), By("Cat", "HUNTER", { isPet = true }), By("Hero", "MAGE"), {} })
    Equal(Server(world).vengeance.profile.stats.maxRevengeAttackers, 2, "NPCs, pets and yourself do not count"); NoErrors(world)
    -- Secret until some seconds after the fight.
    local S = Mock.Secret
    world = Fight({ By(S(), S()) }); world:Advance(6); True(not Unlocked(world, "AGAINST_ALL_ODDS"), "still secret")
    world.damageTaken = three; world:Advance(3); True(Unlocked(world, "AGAINST_ALL_ODDS"), "read after the restriction ended"); NoErrors(world)
    world = Fight({ S() }, function(w) w.env.C_DamageMeter = nil end); world:Advance(40)
    True(not Unlocked(world, "AGAINST_ALL_ODDS"), "no damage meter"); world:Slash("/ghyper", "debug"); True(ChatHas(world, "damage meter not readable"), "debug"); NoErrors(world)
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
    Target(world, Enemy("Shy", { guild = S() })); DB(world).manualHistory["shy-razor"] = nil
    Die(world, { { sourceName = S(), amount = S(), timestamp = S(), overkill = S() }, S(), { timestamp = S(), overkill = S(), sourceName = "Stabby", spellName = S(), amount = S(), event = S() } })
    Equal(#Server(world).deaths, 1); Equal(Server(world).deaths[1].players[1].recapConfirmed, true)
    world.meter = { S(), { sessionID = S(), name = S(), durationSeconds = S() }, { sessionID = 7, name = "Boss", durationSeconds = 30 } }
    world:Slash("/ghyper", ""); Bookmark(world, "encounters"); True(Shows(world, "Stabby-Razor"), "PvP History opens")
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

-- Several players --------------------------------------------------------------------------------------

--- Worlds that can send each other messages, one per name ("First Surname"). net.Step moves time in all of them.
local function Network(names)
    local net = { worlds = {} }
    for i, fullName in ipairs(names) do
        local first, surname = fullName:match("^(%S+) (%S+)$")
        local world = New(function(w)
            w.units.player = { name = first, realm = surname, class = "MAGE", level = 60, faction = "Alliance", guid = "Player-1-" .. i, guild = "Blood Oath" }
            w.roster = names
        end)
        net.worlds[i], net.worlds[fullName] = world, world
        world.send = function(text, channel, target)
            if channel == "WHISPER" and not net.worlds[target] then return 12 end
            for j, name in ipairs(names) do
                if (channel == "GUILD" and net.worlds[j].units.player.guild == world.units.player.guild) or name == target then
                    local receiver = net.worlds[j]
                    table.insert(receiver.timers, { at = receiver.now + 0.25, fn = function()
                        receiver:Fire("CHAT_MSG_ADDON", "GrudgeHyper", text, channel, fullName, "", 0, 0, "", 0)
                    end })
                end
            end
            return 0
        end
    end
    function net.Step(seconds)
        for _ = 1, seconds do
            for _, world in ipairs(net.worlds) do world:Advance(1) end
        end
    end
    --- Player i as another player sees them.
    function net.Unit(i)
        local copy = {}
        for key, value in pairs(net.worlds[i].units.player) do copy[key] = value end
        return copy
    end
    function net.Hover(i, unit)
        local world = net.worlds[i]
        world.units.mouseover = unit
        world.env.GameTooltip:SetOwner(world.env.UIParent)
        world.env.GameTooltip:Show()
        world:Fire("UPDATE_MOUSEOVER_UNIT")
    end
    return net
end
--- For tests that count messages.
local function WithoutKindred(net) for _, world in ipairs(net.worlds) do DB(world).config.shareKindred = false end return net end
--- The number on a page button's wax seal, or nil while it has none.
local function Seal(world, label)
    local button = world:Button(label)
    return button and button.count and button.count.seal:IsShown() and button.count.text.shownText or nil
end
local function TooltipText(world) return table.concat(world.env.GameTooltip.lines, " / ") end
local STRANGER = { name = "Thom", realm = "Plain", class = "ROGUE", level = 9, faction = "Alliance", guid = "Player-1-9" }

Test("update notice: three players with a newer version, once, nonsense ignored", function()
    local world = New(); local V = world.ns.Version
    local order = { "0.9.9", "1.0.0-alpha", "1.0.0-beta", "1.0.0-rc", "1.0.0", "1.0.2", "1.0.10", "1.2.0-alpha", "2.0.0" }
    for i = 2, #order do True(V.IsNewer(V.Read(order[i]), V.Read(order[i - 1])), order[i]); True(not V.IsNewer(V.Read(order[i - 1]), V.Read(order[i])), order[i]) end
    True(not V.IsNewer(V.Read("1.0.0"), V.Read("1.0.0")))
    for _, text in ipairs({ "", "1", "1.0", "x", "1.0.0-evil", "1.0.0|cffff0000", "1000.0.0", "1.0.0 www", "-1.0.0" }) do Equal(V.Read(text), nil, text) end
    Equal(V.Read(nil), nil); True(V.Read(world.ns.VERSION), "own version is readable")
    local function Tell(name, version) world:Fire("CHAT_MSG_ADDON", "GrudgeHyper", "1\tPROFILE\t5\t1\t" .. version, "WHISPER", name, "", 0, 0, "", 0) end
    local function Count() local n = 0; for _, message in ipairs(world.chat) do if message:find("is available", 1, true) then n = n + 1 end end; return n end
    Tell("Ann One", "9.0.0"); Tell("Ann One", "9.0.1"); Tell("Bob Two", "0.1.0"); Tell("Cid Three", world.ns.VERSION); Tell("Dan Four", "99.x"); world:Advance(30); Equal(Count(), 0, "one player alone is not believed, and no jump of several versions")
    Tell("Eve Five", "1.1.0"); Tell("Gil Ten", "1.1.0"); world:Advance(30); Equal(Count(), 0, "two are not enough"); Tell("Fay Six", "1.2.0"); world:Advance(10); Equal(Count(), 1)
    True(ChatHas(world, "Version 1.1.0 is available. You have " .. world.ns.VERSION .. "."), world.chat[#world.chat])
    Tell("Gus Seven", "3.0.0"); Tell("Hal Eight", "3.0.0"); world:Advance(30); Equal(Count(), 1, "once")
    for _, message in ipairs(world.chat) do CheckWording(message, "chat") end
    NoErrors(world)
    -- Guildmates tell it with their sign of life, without anybody being hovered.
    local net = Network({ "Hero Dawn", "Jaina Frost", "Thrall Stone", "Rexxar Wild" })
    for _, other in ipairs(net.worlds) do DB(other).config.shareGuild = true end
    for i = 2, 4 do net.worlds[i].ns.VERSION = "1.1.0" end; net.Step(280)
    True(ChatHas(net.worlds[1], "Version 1.1.0 is available.")); True(not ChatHas(net.worlds[2], "is available")); for _, other in ipairs(net.worlds) do NoErrors(other) end
end)

Test("profiles: hovering a player with the addon shows rank and points, for both", function()
    local net = WithoutKindred(Network({ "Hero Dawn", "Jaina Frost" }))
    local hero, jaina = net.worlds[1], net.worlds[2]
    Server(jaina).vengeance.profile.points = 5240
    net.Hover(1, net.Unit(2)); net.Step(3)
    True(TooltipText(hero):find("Executioner", 1, true) and TooltipText(hero):find("5,240 Vengeance Points", 1, true), TooltipText(hero))
    Equal(#hero.env.GameTooltip.lines, 2, "lines are added once")
    -- The next tooltip has them at once, for both sides, without another message.
    hero.env.GameTooltip:SetOwner(); hero.unitTooltip(hero.env.GameTooltip); Equal(#hero.env.GameTooltip.lines, 2)
    net.Hover(2, net.Unit(1)); net.Step(2); jaina.unitTooltip(jaina.env.GameTooltip)
    True(TooltipText(jaina):find("Unproven", 1, true), TooltipText(jaina))
    Equal(#hero.outbox, 1); Equal(#jaina.outbox, 1); Equal(hero.prefix, "GrudgeHyper")
    for _, world in ipairs(net.worlds) do NoErrors(world); CheckWording(TooltipText(world), "tooltip") end
end)

Test("profiles: who is asked, how often, and never with sharing off", function()
    local net = WithoutKindred(Network({ "Hero Dawn", "Jaina Frost" }))
    local hero, jaina = net.worlds[1], net.worlds[2]
    local function Hover(unit) net.Hover(1, nil); net.Hover(1, unit); net.Step(2); return #hero.outbox end
    Equal(Hover(Enemy("Foe")), 0, "enemy"); Equal(Hover(net.Unit(1)), 0, "yourself"); Equal(Hover({ name = "Wolf", player = false, faction = "Alliance" }), 0, "NPC")
    hero.combat = true; Equal(Hover(STRANGER), 0, "combat"); hero.combat = false
    hero.lockdown = true; Equal(Hover(STRANGER), 0, "lockdown"); hero.lockdown = false
    hero.instance = { true, "party" }; Equal(Hover(STRANGER), 0, "instance"); hero.instance = { false, "none" }
    Equal(Hover(STRANGER), 1); Equal(hero.outbox[1].target, "Thom Plain"); Equal(Hover(STRANGER), 1, "asked twice")
    net.Step(600); Equal(Hover(STRANGER), 2, "again after ten minutes")
    local settings = DB(jaina).config; settings.shareProfile = false
    Equal(Hover(net.Unit(2)), 3); Equal(#jaina.outbox, 0, "sharing off, no answer"); net.Hover(2, net.Unit(1)); net.Step(2); Equal(#jaina.outbox, 0, "sharing off, no question")
    jaina:Slash("/ghyper", "net"); net.Step(2); Equal(#jaina.outbox, 0); True(ChatHas(jaina, "sharing is turned off in Settings"))
    NoErrors(hero); NoErrors(jaina)
end)

Test("profiles: inspect button and window", function()
    local net = Network({ "Hero Dawn", "Jaina Frost" })
    local hero, jaina = net.worlds[1], net.worlds[2]
    local state = Server(jaina).vengeance
    state.profile.points, state.profile.stats.kills = 360, 37
    state.achievements.FIRST_BLOOD = { unlocked = true, progress = 1 }
    local inspect = hero.env.CreateFrame("Frame", "InspectFrame", hero.env.UIParent)
    inspect:Hide(); hero:Fire("ADDON_LOADED", "Blizzard_InspectUI")
    hero.units.target = net.Unit(2); inspect.unit = "target"; inspect:Show()
    True(not hero:Button("GrudgeHyper Profile"), "no answer yet"); net.Step(2); Click(hero, "GrudgeHyper Profile")
    local frame = hero.env.GrudgeHyperProfileFrame
    local function Text() return table.concat(hero:VisibleText(frame), " / ") end
    True(Text():find("Waiting for their achievements...", 1, true), Text()); net.Step(6)
    for _, text in ipairs({ "Jaina Frost", "Avenger", "360 Vengeance Points", "540 VP to Ravager", "1 of 22 unlocked", "37 / 100", "Unlocked" }) do
        True(Text():find(text, 1, true), text .. " missing in " .. Text())
    end
    True(not Text():find("Waiting", 1, true)); True(hero:HoverAll(frame) >= 22, "tooltips")
    for _, text in ipairs(hero:VisibleText(frame)) do CheckWording(text, "profile") end
    net.Step(10); inspect.unit = nil; inspect:Hide(); True(not frame.shown, "closes with the inspect window")
    hero.units.target = nil; hero:Slash("/ghyper", "profile"); True(Text():find("Hero Dawn", 1, true) and Text():find("0 of 22", 1, true), "own profile")
    frame:Hide(); hero.units.target = STRANGER; hero:Slash("/ghyper", "profile"); True(not frame.shown); True(ChatHas(hero, "No profile from your target yet"))
    NoErrors(hero); NoErrors(jaina)
end)

Test("messages: nonsense, floods and secrets are ignored", function()
    local net = WithoutKindred(Network({ "Hero Dawn", "Jaina Frost" }))
    local hero = net.worlds[1]
    local function Get(text, sender, channel, prefix)
        hero:Fire("CHAT_MSG_ADDON", prefix or "GrudgeHyper", text, channel or "WHISPER", sender or "Jaina Frost")
    end
    for _, text in ipairs({ "", "\t", "1", "1\tASK", "2\tASK\t0\t5\t1\tx", "1\tASK\t0\t-5\t1\tx", "1\tASK\t0\t5e9\t1\tx", "1\tASK\t0\t99999999\t1\tx",
        "1\tprofile\t1\t1\tx", "1\tUNKNOWN\t1", "1\tFEATS\t1*", "1\tPROFILE\t1", "1\tPROFILE" .. ("\t1"):rep(30), ("x"):rep(300) }) do Get(text) end
    local good = "1\tPROFILE\t2000\t2\tx"
    Get(good, nil, "GUILD"); Get(good, nil, nil, "Other"); Get(good, ""); Get(Mock.Secret()); Get(good, Mock.Secret()); Get(good, nil, nil, Mock.Secret())
    net.Step(2); Equal(#hero.outbox, 0, "no answer to nonsense")
    hero.units.mouseover = net.Unit(2); hero.env.GameTooltip:SetOwner(); hero.unitTooltip(hero.env.GameTooltip)
    Equal(#hero.env.GameTooltip.lines, 0, "nothing stored")
    Get(good); hero.env.GameTooltip:SetOwner(); hero.unitTooltip(hero.env.GameTooltip); True(TooltipText(hero):find("Warlord", 1, true), "a good one still works")
    for _ = 1, 100 do Get("1\tASK\t1\t5\t1\tx") end
    net.Step(20); Equal(#hero.outbox, 2, "one answer in 30 seconds, whatever is asked"); NoErrors(hero)
    -- Received text cannot carry color codes, links or line breaks.
    local _, fields = hero.ns.WireFormat.Decode("1\tPROFILE\t|cffff0000Red|r\na"); Equal(fields[1], "cffff0000Redra")
    local feats = hero.ns.Profile.ReadAchievements("9*,x,-1,3"); Equal(#feats, 22); Equal(feats[1].current, 1); Equal(feats[1].unlocked, true); Equal(feats[2].current + feats[3].current, 0); Equal(feats[4].current, 3)
end)

Test("messages: five at once, then one per second; throttled ones are repeated; nothing waits for a pause to end", function()
    local world = New()
    local ns = world.ns
    local messages = ns.CreateAddonMessages({ safeApi = ns.CreateSafeApi(), identity = ns.CreateIdentity({ toString = tostring }),
        environment = { PauseReason = function() return nil end }, clock = ns.CreateClock(), log = SilentLog() })
    local codes, results = {}, {}
    local function Result(status) results[#results + 1] = status end
    world.send = function() return table.remove(codes, 1) or 0 end
    for i = 1, 12 do True(messages.Whisper("A B", "text " .. i, Result)) end
    Equal(#world.outbox, 5); world:Advance(3); Equal(#world.outbox, 8); world:Advance(10); Equal(#world.outbox, 12); Equal(world.outbox[12].text, "text 12")
    world:Advance(10); codes, results, world.outbox = { 3, 3 }, {}, {}
    messages.Whisper("A B", "again", Result); world:Advance(6); Equal(#world.outbox, 3, "repeated"); Equal(table.concat(results, " "), "sent")
    codes = { 12 }; messages.Whisper("Gone Away", "x", Result); world:Advance(2); Equal(results[2], "offline")
    for _ = 1, 100 do messages.Guild("x") end
    Equal(messages.Waiting(), 30, "queue limit"); world.lockdown, world.outbox = true, {}; world:Advance(3)
    Equal(#world.outbox, 0); Equal(messages.Waiting(), 0); True(not messages.Guild("x"))
end)

Test("net test: names, world copies, answers and speed", function()
    local net = Network({ "Hero Dawn", "Jaina Frost", "Thrall Stone" })
    local hero = net.worlds[1]
    hero.units.party1, hero.units.party2 = net.Unit(2), net.Unit(3); hero.units.party2.phase = 2
    hero:Slash("/ghyper", "net burst"); True(ChatHas(hero, "Target a player who answered"))
    hero.units.target = net.Unit(2); hero:Slash("/ghyper", "net"); net.Step(6)
    for _, text in ipairs({ 'first "Hero", surname "Dawn", guild list "Hero Dawn"', "Jaina Frost: in the same world as you.", "Thrall Stone: in another copy of the world.",
        '"Jaina Frost" got your whisper and sees you as "Hero Dawn".',
        '"Thrall Stone" got your guild message and sees you as "Hero Dawn". In their guild list you are "Hero Dawn".' }) do
        True(ChatHas(hero, text), text .. " missing in " .. table.concat(hero.chat, " / "))
    end
    net.Step(10); hero:Slash("/ghyper", "net burst"); net.Step(10)
    True(ChatHas(hero, "accepted 20 of 20 messages at once.")); True(ChatHas(hero, "Jaina Frost received 20 messages."))
    hero:Slash("/ghyper", "net burst"); True(ChatHas(hero, "Please wait a minute"))
    for _, world in ipairs(net.worlds) do
        NoErrors(world)
        for _, message in ipairs(world.chat) do CheckWording(message, "chat") end
    end
end)

-- Guild -------------------------------------------------------------------------------------------

local GUILD = { "Hero Dawn", "Jaina Frost", "Thrall Stone", "Rexxar Wild", "Cairne Hoof" }
local function GuildNet(names)
    local net = Network(names or GUILD)
    for _, world in ipairs(net.worlds) do DB(world).config.shareGuild = true end
    function net.Store(i) return Server(net.worlds[i]).guilds["Blood Oath"] end
    function net.Summary(i) return net.worlds[i].wanted.Summary() end
    function net.Points(i, name)
        for _, score in ipairs(net.Summary(i).ranking) do if score.name == name then return score.points end end
        return nil
    end
    -- Nominates the target and says yes when asked.
    function net.Nominate(i, unit)
        Target(net.worlds[i], unit); net.worlds[i]:Slash("/ghyper", "nominate")
        local dialog = net.worlds[i].env.GrudgeHyperConfirmDialog
        if dialog and dialog.shown then dialog.accept:Click() end
    end
    function net.Kill(i, unit)
        Target(net.worlds[i], unit); net.worlds[i]:Fire("PARTY_KILL", net.worlds[i].units.player.guid, unit.guid)
    end
    --- Every member has the same list and the same scores.
    function net.CheckSame(first, last)
        local function Text(i)
            local parts, summary = {}, net.Summary(i)
            for _, entry in ipairs(summary.list) do parts[#parts + 1] = entry.enemy .. " by " .. entry.by end
            for _, score in ipairs(summary.ranking) do parts[#parts + 1] = score.name .. " " .. score.points .. " " .. score.kills .. " " .. score.assists end
            return table.concat(parts, ", ")
        end
        for i = (first or 1) + 1, last or #net.worlds do Equal(Text(i), Text(first or 1), "member " .. i) end
        return Text(first or 1)
    end
    function net.Finish()
        for _, world in ipairs(net.worlds) do
            NoErrors(world)
            for _, message in ipairs(world.chat) do CheckWording(message, "chat") end
        end
    end
    net.Step(150)
    return net
end

Test("guild rules: limits, weeks, months, level gap and own targets", function()
    local world = New()
    local Board, calendar = world.ns.GuildBoard, world.calendar
    local events, number, start = {}, 0, 1766404800 -- 2025-12-22 12:00 UTC
    local function Add(kind, author, at, ...)
        number = number + 1
        local event = Board.NewEvent(kind, author, author:lower(), start + at, number, { ... })
        events[event.id] = event
        return event.id
    end
    local function Replay() return Board.Replay(events, calendar) end
    local HOUR, DAY = 3600, 86400
    local first = Add("NOMINATE", "Ann", 0, "Foe A", "ROGUE", 60)
    local double = Add("NOMINATE", "Bob", 1, "foe a", "ROGUE", 60)
    local second = Add("NOMINATE", "Ann", 2, "Foe B", "ROGUE", 60)
    local board = Replay()
    Equal(board.ignored[first], nil); Equal(board.ignored[double].reason, "listed"); Equal(board.ignored[double].detail, "Ann")
    Equal(board.ignored[second].reason, "active"); Equal(board.Used("ann", start + 3), 1); Equal(board.Used("bob", start + 3), 0, "returned")
    -- Killed once, not again this month. Withdrawing uses a nomination up.
    Add("KILL", "Bob", 10, "Foe A", 60, 60, "Duskwood"); local again = Add("KILL", "Cid", 11, "Foe A", 60, 60, "Duskwood")
    local same = Add("NOMINATE", "Cid", 12, "Foe A", "ROGUE", 60)
    Add("NOMINATE", "Ann", 20, "Foe B", "ROGUE", 60); Add("WITHDRAW", "Ann", 21, "Foe B"); Add("NOMINATE", "Ann", 22, "Foe C", "ROGUE", 60); Add("WITHDRAW", "Ann", 23, "Foe C")
    local fourth = Add("NOMINATE", "Ann", 24, "Foe D", "ROGUE", 60)
    board = Replay()
    Equal(board.ignored[again].reason, "unlisted"); Equal(board.ignored[same].reason, "killed"); Equal(board.ignored[fourth].reason, "limit")
    Equal(board.Ranking("2025-12")[1].name, "Bob"); Equal(board.Ranking("2025-12")[1].points, 10)
    -- Not killed: gone at the weekly reset, and free to nominate again. Ann's own former target stays worthless to her.
    Add("NOMINATE", "Bob", HOUR, "Foe E", "ROGUE", 60); Equal(#Replay().List(start + 2 * HOUR), 1)
    local reset = calendar.WeekEnd(start) - start
    Equal(#Replay().List(start + reset - 1), 1); Equal(#Replay().List(start + reset), 0)
    Add("NOMINATE", "Ann", reset + 1, "Foe E", "ROGUE", 60); local own = Add("KILL", "Bob", reset + 2, "Foe E", 60, 60, "Duskwood")
    board = Replay(); Equal(board.ignored[own], nil); Equal(board.PointsOf(own), 0, "nominated earlier this month"); Equal(board.Used("ann", start + reset + 3), 1, "new week")
    -- A new month: new scores, and the killed enemy is back in the game.
    local january = 10 * DAY
    Equal(calendar.Month(start + january), "2026-01"); Equal(calendar.MonthBefore("2026-01"), "2025-12"); Equal(Samples.MonthStart(start + january), 1767225600)
    Add("NOMINATE", "Cid", january, "Foe A", "ROGUE", 60); local kill = Add("KILL", "Ann", january + 5, "Foe A", 60, 60, "Duskwood", "", "dan;cid;eve")
    local joined, late, self = Add("JOINED", "Dan", january + 50, kill, 60), Add("JOINED", "Eve", january + 500, kill, 60), Add("JOINED", "Ann", january + 6, kill, 60)
    Add("JOINED", "Cid", january + 51, kill, 60); local outsider = Add("JOINED", "Fay", january + 52, kill, 60)
    board = Replay()
    Equal(board.PointsOf(kill), 10); Equal(board.PointsOf(joined), 5); Equal(board.ignored[late].reason, "unlisted"); Equal(board.ignored[self].reason, "unlisted")
    Equal(board.ignored[outsider].reason, "unlisted", "the killer did not name them")
    Equal(#board.Ranking("2026-01"), 3); Equal(board.Ranking("2026-01")[3].points, 0, "nominator in the group")
    -- Same result in any order.
    local names = {}
    for id, event in pairs(events) do names[#names + 1] = { id = id, event = event } end
    table.sort(names, function(a, b) return a.id > b.id end)
    local other = {}
    for _, item in ipairs(names) do other[item.id] = item.event end
    local copy = Board.Replay(other, calendar)
    for _, month in ipairs({ "2025-12", "2026-01" }) do
        for place, score in ipairs(board.Ranking(month)) do Equal(copy.Ranking(month)[place].key, score.key); Equal(copy.Ranking(month)[place].points, score.points) end
    end
    for gap, points in pairs({ [0] = 10, [5] = 10, [6] = 5, [10] = 5, [11] = 0 }) do Equal(Board.PointsFor(10, 60, 60 - gap), points, gap .. " levels lower") end
    Equal(Board.NewEvent("PENALTY", "Fay", "fay", start, 1, { 5 }), nil, "no points are taken away")
    -- Two players who saw a kill are enough. Their words change no points.
    local before = board.PointsOf(kill); Add("WITNESS", "Gil", january + 60, kill); Add("WITNESS", "Ann", january + 61, kill); board = Replay()
    Equal(board.PointsOf(kill), before); Equal(board.Kill(kill).witnesses.gil, "Gil"); Equal(board.Kill(kill).witnesses.ann, nil, "not the killer")
    Equal(Board.PointsFor(10, 50, 60), 10, "higher"); Equal(Board.PointsFor(5, 60, 52), 2); Equal(Board.PointsFor(10, 60, 0), 10, "level hidden")
    for _, bad in ipairs({ { "NOPE" }, { "KILL", "X" }, { "NOMINATE", "Foe", "ROGUE", "abc" }, { "NOMINATE", ("x"):rep(81), "ROGUE", 1 } }) do
        Equal(Board.NewEvent(bad[1], "Ann", "ann", start, 1, { unpack(bad, 2) }), nil)
    end
end)

Test("guild: nominate, hunt, help and score, the same for every member", function()
    local net = GuildNet()
    local foe = Enemy("Gank"); Equal(net.worlds[1].sync.Available(), 4)
    net.Nominate(1, foe); net.Step(8)
    Equal(net.CheckSame(), "Gank Razor by Hero Dawn"); True(ChatHas(net.worlds[1], "Gank Razor is now on your guild's Hunt.")); True(ChatHas(net.worlds[4], "Hero Dawn put Gank Razor on The Hunt."))
    net.Nominate(2, foe); True(ChatHas(net.worlds[2], "Gank Razor is already on the list. Hero Dawn nominated them."))
    Equal(net.worlds[2].env.GrudgeHyperTargetBadge.heading:GetText(), "THE HUNT"); Equal(net.worlds[2].env.GrudgeHyperTargetBadge.line:GetText(), "Nominated by Hero Dawn")
    -- Jaina kills, Thrall is in her group.
    net.worlds[3].units.party1, net.worlds[2].units.party1 = net.Unit(2), net.Unit(3)
    net.Kill(2, foe); net.Step(15)
    Equal(net.CheckSame(), "Jaina Frost 10 1 0, Thrall Stone 5 0 1")
    True(ChatHas(net.worlds[2], "The Hunt pays 10 guild points for killing Gank Razor.")); True(ChatHas(net.worlds[3], "5 guild points for helping Jaina Frost kill Gank Razor."))
    True(not net.worlds[2].env.GrudgeHyperTargetBadge.shown, "bounty is gone")
    net.Nominate(1, foe); True(ChatHas(net.worlds[1], "Your guild already killed Gank Razor this month."))
    -- The nominator's own kill pays nothing, a friend cannot be nominated, and the Grudge List works too.
    net.Nominate(1, net.Unit(2)); True(ChatHas(net.worlds[1], "Target a player of the enemy faction first."))
    local second = Enemy("Sly", { level = 52 }); Target(net.worlds[1], second); net.worlds[1]:Slash("/grudge", "x"); net.worlds[1]:Slash("/ghyper", "")
    Bookmark(net.worlds[1], "grudge"); Click(net.worlds[1], "Guild Hunt"); net.worlds[1].env.GrudgeHyperConfirmDialog.accept:Click(); net.Step(8); net.Kill(1, second); net.Step(8)
    True(ChatHas(net.worlds[1], "You nominated them yourself this month, so you get no guild points.")); Equal(net.Points(5, "Hero Dawn"), 0)
    -- Eight levels lower: half.
    local third = Enemy("Weak", { level = 52 }); net.Nominate(1, third); net.Step(8); net.Kill(4, third); net.Step(8); Equal(net.Points(2, "Rexxar Wild"), 5)
    net.CheckSame()
    -- Personal numbers are untouched.
    Equal(Server(net.worlds[2]).stats.totalKills, 1)
    net.Finish()
end)

Test("kill banner: a kill from The Hunt has its own, while kills count", function()
    local net = GuildNet({ "Hero Dawn", "Jaina Frost", "Thrall Stone", "Rexxar Wild" })
    local function Banner(i) return net.worlds[i].env.GrudgeHyperKillBanner end
    net.Nominate(1, Enemy("Gank")); net.Nominate(3, Enemy("Mine")); net.Step(8); Equal(#net.Summary(2).list, 2)
    local shots = {}
    for i = 1, 4 do shots[i] = 0; net.worlds[i].env.Screenshot = function() shots[i] = shots[i] + 1 end end
    HonorKill(net.worlds[2], "Nobody-Razor"); net.Step(5); Equal(shots[2], 0, "no picture of an ordinary kill")
    net.Kill(2, Enemy("Gank")); Equal(shots[2], 0, "not before the banner is open"); Equal(Banner(2).titleText:GetText(), "HUNT TARGET SLAIN", "without a grudge of the killer")
    True(Banner(2).subText:GetText():find("Nominated by Hero Dawn. Your guild is avenged.", 1, true), Banner(2).subText:GetText())
    net.Step(15); Equal(#net.Summary(2).list, 1, "off the list"); Equal(table.concat(shots, ","), "0,1,0,0", "only the killer, once"); True(ChatHas(net.worlds[2], "Trophy screenshot saved")); True(not (Banner(1) and Banner(1).shown), "only the killer sees it")
    net.Kill(3, Enemy("Mine")); True(Banner(3).subText:GetText():find("You put them on The Hunt, and you ended it.", 1, true), Banner(3).subText:GetText())
    -- With too few guildmates online the kill does not count, so it is an ordinary one.
    net.Step(15); net.Nominate(4, Enemy("Late")); net.Step(8); Equal(#net.Summary(1).list, 1)
    net.worlds[4].send = function() return 0 end; net.Step(300); Equal((net.worlds[1].sync.Status()), false)
    net.Kill(1, Enemy("Late")); True(not (Banner(1) and Banner(1).shown), "no banner while closed")
    for _, world in ipairs(net.worlds) do NoErrors(world) end
end)

Test("guild: fewer than 3 others online, nothing counts and the bounty stays", function()
    local net = GuildNet({ "Hero Dawn", "Jaina Frost", "Thrall Stone", "Rexxar Wild" })
    local foe = Enemy("Gank"); net.Nominate(1, foe); net.Step(8); Equal(#net.Summary(2).list, 1)
    -- Rexxar leaves without a word: the kill is sent, two members answer, and it expires.
    local alive = net.worlds[4].send; net.worlds[4].send = function() return 0 end
    net.Kill(2, foe); net.Step(40)
    True(ChatHas(net.worlds[2], "You killed Gank Razor from The Hunt. Not enough guildmates online to record this (2 of 3). No guild points awarded."))
    Equal(net.CheckSame(1, 3), "Gank Razor by Hero Dawn"); Equal(Server(net.worlds[2]).stats.totalKills, 1, "personal kill counts")
    -- Later the others know that he is gone.
    net.Step(300); local isOpen, count = net.worlds[2].sync.Status(); Equal(isOpen, false); Equal(count, 2)
    net.worlds[2]:Slash("/ghyper", "guild"); True(Shows(net.worlds[2], "Hunt Closed")); local _, why = Hovered(net.worlds[2], "Hunt Closed"); True(why:find("2 of 3 guildmates with GrudgeHyper online.", 1, true), why)
    Target(net.worlds[2], foe); True(not net.worlds[2].env.GrudgeHyperTargetBadge.shown, "no badge while closed")
    net.Kill(3, foe); net.Step(2); True(ChatHas(net.worlds[3], "(2 of 3). No guild points awarded."))
    net.worlds[4].send = alive; net.Step(130); net.worlds[2]:Advance(1); True(Shows(net.worlds[2], "Hunt Open")); Equal(net.worlds[2].env.GrudgeHyperTargetBadge.shown, true, "badge is back")
    local _, open = Hovered(net.worlds[2], "Hunt Open"); True(open:find("guildmates can record your kills.", 1, true), open)
    -- Paused in an instance.
    net.worlds[2].instance = { true, "party" }; net.Nominate(2, Enemy("Other")); True(ChatHas(net.worlds[2], "Guild features are paused: you are in an instance."))
    net.Finish()
end)

Test("guild: two nominations of one enemy at the same moment", function()
    for seed = 1, 12 do
    math.randomseed(seed); local net = GuildNet()
    local foe = Enemy("Gank"); net.Nominate(1, foe); net.Nominate(2, foe); net.Step(40)
    Equal(net.CheckSame():match("^Gank Razor by"), "Gank Razor by"); Equal(#net.Summary(1).list, 1)
    local winner = net.Summary(1).list[1].by == "Hero Dawn" and 1 or 2
    Equal(#net.Summary(winner).nominations, 1); Equal(#net.Summary(3 - winner).nominations, 0, "returned")
    True(ChatHas(net.worlds[3 - winner], "is already on the list"), table.concat(net.worlds[3 - winner].chat, " / "))
    net.Finish()
    end
end)

Test("guild: a member who was away catches up once three others agree", function()
    local net = GuildNet()
    -- Cairne is offline: hears nothing and says nothing.
    local away, fire, send = net.worlds[5], net.worlds[5].Fire, net.worlds[5].send
    away.send = function() return 0 end; away.Fire = function(self, event, ...) if event ~= "CHAT_MSG_ADDON" then return fire(self, event, ...) end end
    for i, name in ipairs({ "One", "Two", "Three" }) do net.Nominate(i, Enemy(name)); net.Step(8); net.Kill(i % 3 + 1, Enemy(name)); net.Step(60) end
    net.Nominate(4, Enemy("Four")); net.Step(8)
    Equal(#net.Summary(5).ranking, 0); net.CheckSame(1, 4)
    away.send, away.Fire = send, fire
    net.Step(400)
    Equal(net.CheckSame(), "Four Razor by Rexxar Wild, Jaina Frost 10 1 0, Thrall Stone 10 1 0, Hero Dawn 10 1 0")
    Equal(away.history.Waiting(), 0); Equal(Count(net.Store(5).events), 10, "three of them from players who saw the enemy")
    net.Finish()
end)

Test("guild: forged, broken and secret messages change nothing", function()
    local net = GuildNet()
    local hero, now = net.worlds[1], net.worlds[1].now
    net.Nominate(1, Enemy("Gank")); net.Step(8)
    local before = net.CheckSame()
    local function Receive(text, channel, sender) hero:Fire("CHAT_MSG_ADDON", "GrudgeHyper", text, channel, sender, "", 0, 0, "", 0) end
    -- One member sends history that nobody else has, also about themself and with a changed copy of a real event.
    local real = next(net.Store(1).events); real = net.Store(1).events[real]
    Receive("1\tRE\tJaina Frost\t" .. now - 500 .. "\t7\tKILL\tGank Razor\t60\t60\tDuskwood", "WHISPER", "Jaina Frost")
    Receive("1\tRE\tThrall Stone\t" .. now - 400 .. "\t8\tNOMINATE\tFake Foe\tROGUE\t60", "WHISPER", "Jaina Frost")
    Receive("1\tRE\tHero Dawn\t" .. real.time .. "\t" .. real.number .. "\tNOMINATE\tOther Foe\tROGUE\t60", "WHISPER", "Jaina Frost")
    Equal(hero.history.Waiting(), 0, "nobody asked for them"); Equal(net.CheckSame(), before)
    Equal(hero.repo.Summary().count, 1, "unconfirmed events are not passed on")
    local stored = Count(net.Store(1).events)
    -- Strangers, old or future times, wrong channel, garbage.
    Receive("1\tRE\tA\t" .. now .. "\t1\tNOMINATE\tX Y\tROGUE\t60", "WHISPER", "Total Stranger"); Receive("1\tGET\t1", "WHISPER", "Total Stranger")
    for _, at in ipairs({ now - 500, now + 500, "nonsense", 12 }) do Receive("1\tEV\t" .. at .. "\t9\tNOMINATE\tLate Foe\tROGUE\t60", "GUILD", "Jaina Frost") end
    Receive("1\tEV\t" .. now .. "\t9\tNOMINATE\tWhisper Foe\tROGUE\t60", "WHISPER", "Jaina Frost")
    for _, text in ipairs({ "1\tEV", "1\tOK", "1\tOK\t\t\t", "1\tHI", "1\tHI\t1\tx\ty", "1\tDAYS", "1\tDAYS\t999999999999:1:1,a:b", "1\tGET\t-5", "1\tRE", "1\tPULL\tx", "1\tEV\t1\t1\tBAN\tx" }) do
        Receive(text, "GUILD", "Jaina Frost"); Receive(text, "WHISPER", "Jaina Frost")
    end
    Receive(Mock.Secret(), "GUILD", "Jaina Frost"); Receive("1\tHI\t1\t1\t1", "GUILD", Mock.Secret())
    -- One sender cannot stand in for three.
    Receive("1\tEV\t" .. now + 8 .. "\t20\tNOMINATE\tSolo Foe\tROGUE\t60", "GUILD", "Jaina Frost")
    Equal(Count(net.Store(1).events), stored)
    for _ = 1, 5 do Receive("1\tOK\tRexxar Wild\t" .. now + 8 .. "\t21", "GUILD", "Jaina Frost") end
    Receive("1\tEV\t" .. now + 8 .. "\t21\tNOMINATE\tSolo Too\tROGUE\t60", "GUILD", "Rexxar Wild"); Equal(Count(net.Store(1).events), stored, "one answer counts once")
    net.Finish()
end)

--- Puts an old event into one member's saved data, as an edited file would.
local function Plant(world, author, at, number, kind, ...)
    return world.repo.Add(world.ns.GuildBoard.NewEvent(kind, author, author:lower():gsub(" ", "-"), at, number, { ... }), true)
end

Test("guild: two members can't make up old events, bans need the guild master, authors deny what they never sent", function()
    local net = GuildNet({ "Hero Dawn", "Jaina Frost", "Thrall Stone", "Rexxar Wild", "Cairne Hoof", "Evil One", "Evil Two" })
    local now, month = math.floor(net.worlds[1].now) - 60, net.Summary(1).month
    for i = 6, 7 do
        Plant(net.worlds[i], "Evil One", now, 1, "AID", "Foe Name", "Thrall Stone", 60, 60, "Duskwood", "thrall-stone:1")
        Plant(net.worlds[i], "Evil One", now - 3 * 86400, 2, "AID", "Foe Older", "Thrall Stone", 60, 60, "Duskwood", "thrall-stone:2")
        Plant(net.worlds[i], "Hero Dawn", now, 3, "BAN", "jaina-frost", "Jaina Frost", month, 1, 1)
        Plant(net.worlds[i], "Jaina Frost", now, 4, "NOMINATE", "Innocent Player", "ROGUE", 60)
    end
    Equal(#net.Summary(6).ranking > 0, true); net.Step(1500)
    for i = 1, 5 do Equal(#net.Summary(i).ranking, 0, "member " .. i); Equal(#net.Summary(i).list, 0); Equal(#net.worlds[i].repo.Board().Banned(month), 0) end
    for i = 6, 7 do Equal(net.worlds[i].repo.Event("jaina-frost:" .. now .. ":4"), nil, "Jaina's own addon says no"); Equal(net.worlds[i].repo.Event("hero-dawn:" .. now .. ":3"), nil) end
    net.Finish()
end)

Test("guild: messages that never arrive and trial accounts are explained", function()
    local net = GuildNet(); local hero = net.worlds[1]; local send = hero.send
    hero.send = function(text, channel, target) if channel == "GUILD" then return 0 end return send(text, channel, target) end; net.Step(400); True(hero.sync.IsUnheard())
    hero:Slash("/ghyper", "guild"); True(Shows(hero, "The game doesn't seem to deliver your guild messages")); net.Nominate(1, Enemy("Gank")); net.Step(40); True(ChatHas(hero, "so nobody can record this"))
    hero:Slash("/ghyper", "net self"); hero:Advance(8); True(ChatHas(hero, "Whisper: |cffa3e635arrived.|r")); True(ChatHas(hero, "Guild message: |cffff9955accepted by the game, but it didn't come back.|r"))
    hero.send = send; net.Step(400); True(not hero.sync.IsUnheard()); hero:Slash("/ghyper", "net self"); hero:Advance(8); True(ChatHas(hero, "Guild message: |cffa3e635arrived.|r")); net.Finish()
    local trial = New(function(w) w.units.player.guild = "Blood Oath"; w.env.IsTrialAccount = function() return true end end); trial:Advance(60)
    Equal(#trial.outbox, 0); True(ChatHas(trial, "Trial accounts can't exchange messages")); trial:Slash("/ghyper", "net self"); True(ChatHas(trial, "Nothing can be sent: trial accounts")); NoErrors(trial)
end)

Test("messages: urgent ones first, silent players are asked less often, few answers to strangers", function()
    local world = New(); local ns = world.ns
    local messages = ns.CreateAddonMessages({ safeApi = ns.CreateSafeApi(), identity = ns.CreateIdentity({ toString = tostring }), environment = { PauseReason = function() return nil end },
        clock = ns.CreateClock(), log = SilentLog(), questions = ns.CreateQuestionLimit({ identity = ns.CreateIdentity({ toString = tostring }), clock = ns.CreateClock() }) })
    world.send = function() return 0 end; world.outbox = {}
    for i = 1, 20 do messages.Whisper("A B", "1\tRE\t" .. i) end; messages.Guild("1\tCALL\tx"); world:Advance(2)
    True(world.outbox[6].text:find("CALL", 1, true), "overtakes the others")
    for _ = 1, 40 do messages.Guild("1\tRE\tx") end; True(messages.Guild("1\tHELP\tx"), "still room for urgent ones"); True(not messages.Guild("1\tRE\tx")); True(messages.Stats().refused > 0)
    world:Advance(60); world.outbox = {}; messages.Whisper("A B", "1\tRE\tx"); for _ = 1, 9 do messages.Whisper("A B", "1\tRE\ty") end; messages.Guild("1\tHI\told"); messages.Guild("1\tHI\tnew"); world:Advance(20)
    local greetings = 0; for _, message in ipairs(world.outbox) do if message.text:find("HI", 1, true) then greetings = greetings + 1; Equal(message.text, "1\tHI\tnew") end end; Equal(greetings, 1)
    local questions = ns.CreateQuestionLimit({ identity = ns.CreateIdentity({ toString = tostring }), clock = ns.CreateClock() })
    local asked = {}; for minute = 0, 600, 5 do if questions.MayAsk("Si Lent") then questions.Asked("Si Lent"); asked[#asked + 1] = minute end; world:Advance(300) end
    Equal(asked[1], 0); Equal(asked[#asked] < 120, true, "then not any more"); questions.Heard("Si Lent"); True(questions.MayAsk("Si Lent"))
    local hero = New(); for i = 1, 60 do hero:Fire("CHAT_MSG_ADDON", "GrudgeHyper", "1\tASK\t0\t" .. i .. "\t1\t1.0.0", "WHISPER", "Str" .. string.char(97 + i % 26, 97 + math.floor(i / 26)) .. " Anger", "", 0, 0, "", 0) end; hero:Advance(40)
    local answers = 0; for _, message in ipairs(hero.outbox) do if message.text:find("PROFILE", 1, true) then answers = answers + 1 end end; Equal(answers, 10); NoErrors(hero)
end)

Test("guild: sharing off sends nothing; other guilds, broken saved data", function()
    local world = New(function(w) w.units.player.guild = "Blood Oath" end)
    world:Advance(300)
    for _, message in ipairs(world.outbox) do True(message.channel ~= "GUILD", message.text) end
    world:Slash("/ghyper", "guild"); True(Shows(world, "Guild sharing is off.")); Target(world, Enemy("Foe")); world:Slash("/ghyper", "nominate"); True(ChatHas(world, "Guild sharing is off. You can turn it on in the Guild Vendetta tab."))
    Click(world, "Turn On Guild Sharing"); world:Advance(2); Equal(DB(world).config.shareGuild, true); True(select(2, Hovered(world, "Hunt Closed")):find("0 of 3 guildmates", 1, true))
    True(#world.outbox > 0, "says hello"); TurnOffGuild(world); Equal(DB(world).config.shareGuild, false); True(Shows(world, "Turn On Guild Sharing"))
    world.units.player.guild = nil; world:Slash("/ghyper", "guild"); True(Shows(world, "You're not in a guild.")); NoErrors(world)
    -- Malformed saved events disappear, old ones too.
    world = New(function(w)
        w.units.player.guild = "Blood Oath"
        w.env.GrudgeHyperDB = { schema = 2, config = { shareGuild = true }, servers = { PVP = { guilds = { ["Blood Oath"] = { seen = 5, events = {
            a = 1, b = {}, c = { kind = "KILL" }, d = { kind = "NOMINATE", author = "Ann", authorKey = "ann", time = 1000000000, number = 1, enemy = "Old Foe", class = "ROGUE", level = 60 },
            e = { kind = "NOMINATE", author = "Ann", authorKey = "ann", time = w.now - 5, number = 1, enemy = "New Foe", class = "ROGUE", level = 60 } } } } } }, lastServer = "PVP" }
    end)
    world:Slash("/ghyper", "guild"); Click(world, "The Hunt"); True(Shows(world, "New Foe")); Equal(Count(Server(world).guilds["Blood Oath"].events), 1); NoErrors(world)
end)

Test("guild tab: overview, The Hunt and leaderboard of a guild with history", function()
    for _, at in ipairs({ 1766150000, 1767225700, 1772323300 }) do -- also minutes after a month began
        local world = Filled(false, function(w) w.now = at end)
        world:Slash("/ghyper", "guild"); world:Advance(1)
        for _, text in ipairs({ "Hunt Open", "MOST VENGEANCE POINTS", "GUILD VENDETTA", "Torvald Ironhand", "3,480", "Last Hour" }) do True(Shows(world, text), text) end
        local _, rules = Hovered(world, "|cfff0d394How Guild Points Work|r"); True(rules:find("+10 for killing a player from The Hunt", 1, true), rules)
        local _, page = Hovered(world, "Leaderboard"); True(page:find("race for guild points", 1, true), page)
        for _, entry in ipairs(world.overview.Top(10)) do True(entry.unlocked <= #world.ns.VengeanceRules.ACHIEVEMENTS, entry.name) end
        world:HoverAll(Frame(world)); for _, label in ipairs(world:VisibleText(Frame(world))) do CheckWording(label, "overview") end
        Click(world, "The Hunt"); True(not Shows(world, "Hunt Open"), "only on the overview")
        for _, text in ipairs({ "Vexa Gravewhisper", "Nominated by Corin Blackwell", "Empty Slot", "YOUR NOMINATIONS THIS WEEK" }) do True(Shows(world, text), text) end
        Click(world, "Leaderboard"); True(Shows(world, "Hunt Kills")); True(Shows(world, "Kills Helped")); True(not Shows(world, "Penalties")); Click(world, "Month:"); world:Advance(1)
        world:HoverAll(Frame(world)); for _, label in ipairs(world:VisibleText(Frame(world))) do CheckWording(label, "leaderboard") end
        Click(world, "The Hunt"); local foe = Enemy("Practice"); Target(world, foe); True(not world:Button("Nominate Your Target")); world:Slash("/ghyper", "nominate"); world.env.GrudgeHyperConfirmDialog.accept:Click(); world:Advance(1)
        True(Shows(world, "Nominated by you")); True(world.env.GrudgeHyperTargetBadge.shown, "badge")
        True(Shows(world, "Locked")); True(not world.wanted.CanNominate(nil, true), "no free slot while one is active")
        Target(world, Enemy("Vexa", { realm = "Gravewhisper" })); True(world.env.GrudgeHyperTargetBadge.heading:GetText() == "THE HUNT")
        world:HoverAll(Frame(world))
        for _, label in ipairs(world:VisibleText(Frame(world))) do CheckWording(label, "guild tab") end
        for _, message in ipairs(world.chat) do CheckWording(message, "chat") end
        NoErrors(world)
    end
end)

-- Calls for help: Hero, Jaina, Thrall and Cairne are on map 10, Rexxar is elsewhere.
local function AssistNet()
    local net = GuildNet()
    for i, world in ipairs(net.worlds) do world.place = { i == 4 and 20 or 10, 0.4 + i / 100, 0.5 } end
    function net.KillPlayer(i, unit)
        local world = net.worlds[i]
        Target(world, unit)
        world.recap = { { sourceName = unit.name .. " " .. unit.realm, spellName = "Ambush", amount = 900 } }
        world:Fire("PLAYER_DEAD"); net.Step(4)
    end
    function net.Window(i) local frame = net.worlds[i].env.GrudgeHyperAssistFrame; return frame and frame:IsVisible() and frame or nil end
    function net.Says(i, text)
        for _, label in ipairs(net.Window(i) and net.worlds[i]:VisibleText(net.Window(i)) or {}) do if label:find(text, 1, true) then return true end end
        return false
    end
    --- Two hours have passed since everybody's last call.
    function net.Rested() for i in ipairs(net.worlds) do net.Store(i).calledAt = {} end end
    function net.Score(i, name) for _, score in ipairs(net.Summary(i).ranking) do if score.name == name then return score end end end
    --- Hero was killed and calls; the others have received it.
    function net.Call(unit) net.Rested(); net.KillPlayer(1, unit); Click(net.worlds[1], "Rally Now"); net.Step(3) end
    return net
end

Test("assistance: from death to kill, with points for helpers only", function()
    local net = AssistNet(); local hero, jaina, thrall, rexxar = net.worlds[1], net.worlds[2], net.worlds[3], net.worlds[4]
    local foe = Enemy("Gank"); net.KillPlayer(1, foe)
    True(net.Says(1, "Rally Your Guild?")); True(net.Says(1, "|cffffc864Gank Razor|r, Level 60 Rogue")); True(net.Says(1, "Killed you just now.")); True(net.Says(1, "4:5"))
    hero:Slash("/ghyper", "assist"); hero:Advance(1); True(Shows(hero, "Gank Razor killed you.")); Click(hero, "Rally Your Guild"); net.Step(3)
    True(not hero:Button("Rally Your Guild"):Click(), "off after a rally"); True(Shows(hero, "You can rally again in"))
    True(ChatHas(hero, "You rallied your guild. 4 guildmates with GrudgeHyper can see it.")); True(net.Says(1, "Waiting for answers..."))
    for i = 2, 5 do True(ChatHas(net.worlds[i], "Hero Dawn needs help against Gank Razor in Duskwood.")) end
    True(net.Says(2, "Hero Dawn Needs Help")); True(net.Says(2, "Duskwood (41.0, 50.0)")); True(not net.Window(4), "another map: chat only")
    Click(net.worlds[5], "Hide"); True(not net.Window(5)); net.Step(3); True(not net.Window(5), "stays closed")
    -- The one on another map accepts in the tab.
    rexxar:Slash("/ghyper", "assist"); rexxar:Advance(1); Equal(Seal(rexxar, "Rally"), "1"); True(Shows(rexxar, "Nobody is helping yet."))
    Click(rexxar, "I'm Coming")
    Click(jaina, "I'm Coming"); net.Step(3)
    True(ChatHas(hero, "Jaina Frost is coming to help you.")); True(net.Says(2, "Join their group within")); True(net.Says(1, "Helping: "))
    Equal(#jaina.asked, 0, "nothing happens without a click"); Equal(#hero.invited, 0)
    Click(jaina, "Ask to Join"); Equal(jaina.asked[1], "Hero Dawn"); Click(hero, "Invite " .. (hero:Button("Invite Jaina") and "Jaina" or "Rexxar")); Equal(#hero.invited, 1)
    -- Grouped: no time limit. Another copy of the world gives a hint.
    jaina.units.party1 = net.Unit(1); jaina.units.party1.phase = 2; hero.units.party1 = net.Unit(2); net.Step(6)
    True(ChatHas(jaina, "You and Hero Dawn are in different copies of the world.")); local _, ready = Hovered(jaina, "Helping Hero Dawn"); True(ready:find("You're ready to help.", 1, true), ready); True(net.Says(2, "Duskwood"))
    -- Rexxar cannot join in time.
    net.Step(300); True(ChatHas(rexxar, "You didn't join Hero Dawn's group within 5 minutes")); True(ChatHas(hero, "Rexxar Wild didn't join your group in time")); Equal(#jaina.assist.Helpers(jaina.assist.Helping()), 1)
    -- A sighting is the helper's own position.
    Target(jaina, foe); net.Step(2); True(net.Says(1, "Seen at 42.0, 50.0"), table.concat(hero:VisibleText(net.Window(1)), " / ")); local _, tip = Hovered(hero, "Your Rally"); True(tip:find("by Jaina Frost", 1, true), tip)
    -- The kill: Jaina 8, Thrall in her group 4, the caller nothing.
    thrall.units.party1 = net.Unit(2); jaina.units.party2 = net.Unit(3)
    net.Kill(2, foe); net.Step(25)
    Equal(net.CheckSame(), "Jaina Frost 8 1 0, Thrall Stone 4 0 1")
    True(ChatHas(jaina, "8 guild points for avenging Hero Dawn.")); True(ChatHas(thrall, "4 guild points for helping Jaina Frost kill Gank Razor."))
    for i = 1, 5 do Equal(#net.worlds[i].assist.Calls(), 0); True(not net.Window(i)) end
    True(ChatHas(hero, "Jaina Frost killed Gank Razor. Your rally is over.")); True(ChatHas(jaina, "You killed Gank Razor. Hero Dawn's rally is over."))
    -- The history: everybody who was told about it has it.
    for i = 1, 5 do local past = net.worlds[i].guildRallies.List(); Equal(#past, 1); Equal(past[1].result, "killed"); Equal(past[1].killer, "Jaina Frost"); Equal(past[1].isOwn, i == 1); end
    True(jaina.guildRallies.List()[1].isAnswered); True(not net.worlds[5].guildRallies.List()[1].isAnswered)
    rexxar:Slash("/ghyper", "assist"); rexxar:Advance(1); True(Shows(rexxar, "Nobody needs help right now.")); PickView(rexxar, "Rally History"); True(Shows(rexxar, "Jaina Frost killed the enemy")); True(Shows(rexxar, "Hero Dawn |cffc4b28evs|r Gank Razor"))
    local kept = rexxar.ns.AssistCall.ReadHistory(select(2, next(Server(rexxar).guilds)).rallies, rexxar.now); Equal(Count(kept), 1, "saved"); Equal(Count(rexxar.ns.AssistCall.ReadHistory(kept, rexxar.now + 31 * 86400)), 0, "30 days")
    Equal(Count(rexxar.ns.AssistCall.ReadHistory({ a = 1, b = {}, c = { at = "x" }, [5] = { at = rexxar.now, caller = "A", enemy = "B" } }, rexxar.now)), 0, "broken data")
    Bookmark(rexxar, "deaths"); Bookmark(rexxar, "guild"); rexxar:Advance(1); True(Shows(rexxar, "Nobody needs help right now."), "active rallies first")
    Equal(net.Score(1, "Jaina Frost").answered, 1); Equal(net.Score(1, "Thrall Stone").answered, 1); Equal(net.Score(1, "Jaina Frost").bounties, 0)
    -- Not again for an hour, also after logging in again.
    net.KillPlayer(1, Enemy("Other")); True(not net.Window(1)); hero.assist.CallForHelp(); True(ChatHas(hero, "You can rally your guild again in 5"), hero.chat[#hero.chat])
    hero:Slash("/ghyper", "assist"); True(Shows(hero, "You can rally again in 5"))
    local again = New(function(w) w.now = hero.now; w.units.player = net.Unit(1); w.env.GrudgeHyperDB = DB(hero) end); True(again.assist.WaitLeft() > 3000, "saved"); NoErrors(again)
    net.Step(1800); True(hero.assist.WaitLeft() > 0, "not after half an hour"); net.Step(1800); Equal(hero.assist.WaitLeft(), 0); net.Call(Enemy("Later")); Equal(#jaina.assist.Calls(), 1)
    net.Finish()
end)

Test("assistance: cancel, full group, time limit, Most Wanted first, window setting", function()
    local net = AssistNet(); local hero, jaina = net.worlds[1], net.worlds[2]
    local foe = Enemy("Gank"); net.Nominate(3, foe); net.Step(8)
    hero.fullGroup = true; net.Call(foe); Click(jaina, "I'm Coming"); net.Step(3); True(ChatHas(jaina, "Hero Dawn's group is full, so you can help without joining it.")); net.Step(320); True(jaina.assist.Helping(), "no limit")
    net.Kill(2, foe); net.Step(12); Equal(net.CheckSame(), "Jaina Frost 10 1 0"); Equal(#hero.assist.Calls(), 0)
    for i = 1, 5 do Equal(net.Score(i, "Jaina Frost").answered, 1, "the bounty avenged the call too"); Equal(net.Score(i, "Jaina Frost").bounties, 1) end
    -- Canceled by the caller.
    hero.fullGroup = false; net.Step(300); local other = Enemy("Other"); net.Call(other); Click(jaina, "I'm Coming"); net.Step(2)
    Click(hero, "Cancel Call"); net.Step(2); True(ChatHas(jaina, "Hero Dawn canceled the rally.")); net.Kill(2, other); net.Step(10); Equal(net.Points(1, "Jaina Frost"), 10, "call was over")
    -- Nobody answers for 20 minutes. Closing the window, and the setting.
    net.Step(600); net.Call(Enemy("Third")); True(net.Window(2)); DB(jaina).config.assistWindow = false; net.Step(2); True(not net.Window(2))
    net.Step(1210); True(ChatHas(hero, "Your rally has ended after 20 minutes.")); Equal(#jaina.assist.Calls(), 0)
    -- Too late to call, and nobody to blame.
    net.KillPlayer(1, Enemy("Fourth")); net.Step(300); True(not hero.assist.Offer()); net.Rested(); hero.assist.CallForHelp(); True(ChatHas(hero, "You can rally your guild during the 5 minutes"))
    hero.units.target = nil; hero.recap = { { sourceName = "Wolf", amount = 5 } }; hero:Fire("PLAYER_DEAD"); net.Step(4); True(not hero.assist.Offer(), "killed by a beast")
    net.Finish()
end)

Test("guild: nominations are asked first, final, and need a free slot", function()
    local net = GuildNet(); local hero = net.worlds[1]; local foe = Enemy("Gank")
    Target(hero, foe); hero:Slash("/grudge", "x"); hero:Slash("/ghyper", "guild"); Click(hero, "The Hunt"); local _, hint = Hovered(hero, "Empty Slot"); True(hint:find("Grudge List", 1, true))
    Click(hero, "Empty Slot"); True(Shows(hero, "YOUR GRUDGES")); Click(hero, "Guild Hunt")
    -- Asked first; saying no changes nothing.
    local dialog = hero.env.GrudgeHyperConfirmDialog; local asked = table.concat(hero:VisibleText(dialog), " ")
    True(asked:find("Nominate Gank Razor?", 1, true)); True(asked:find("you can't take it back or change it", 1, true)); True(asked:find("2 nominations left", 1, true))
    for _, label in ipairs(hero:VisibleText(dialog)) do CheckWording(label, "nomination dialog") end
    dialog:Hide(); net.Step(8); Equal(#net.Summary(2).list, 0, "not without a yes"); True(Shows(hero, "YOUR GRUDGES"))
    -- Yes: nominated, and The Hunt opens.
    Click(hero, "Guild Hunt"); dialog.accept:Click(); net.Step(8); hero:Advance(1)
    True(Shows(hero, "YOUR NOMINATIONS THIS WEEK"), "back on The Hunt"); True(Shows(hero, "Gank Razor")); True(Shows(hero, "Locked")); True(not Shows(hero, "Empty Slot"))
    Click(hero, "Locked"); True(Shows(hero, "YOUR NOMINATIONS THIS WEEK"), "a locked slot does nothing"); True(not pcall(Hovered, hero, "Withdraw Nomination"), "final")
    True(not hero.wanted.CanNominate(nil, true), "no free slot")
    Bookmark(hero, "grudge"); True(not hero:Button("Guild Hunt"):Click(), "no free slot")
    local _, why = Hovered(hero, "Guild Hunt"); True(why:find("one nomination at a time", 1, true), why)
    -- Nobody takes it back, not even with a forged message.
    for i = 1, 5 do net.worlds[i]:Fire("CHAT_MSG_ADDON", "GrudgeHyper", ("1~EV~" .. math.floor(hero.now) .. "~2~WITHDRAW~Gank Razor"):gsub("~", "\t"), "GUILD", "Hero Dawn", "", 0, 0, "", 0) end
    net.Step(8); Equal(#net.Summary(2).list, 1, "still hunted")
    -- Killed: the next slot opens. After three, none is left.
    net.Kill(2, foe); net.Step(10); Bookmark(hero, "guild"); True(Shows(hero, "Killed by Jaina Frost")); True(Shows(hero, "Empty Slot"))
    local second = Enemy("Sly"); net.Nominate(1, second); net.Step(8); net.Kill(2, second); net.Step(10)
    net.Nominate(1, Enemy("Third")); net.Step(8); net.Kill(2, Enemy("Third")); net.Step(10); hero:Advance(1)
    True(not Shows(hero, "Empty Slot"), "all three used"); True(not Shows(hero, "Locked")); True(not hero.wanted.CanNominate(nil, true))
    Bookmark(hero, "grudge"); local _, used = Hovered(hero, "Guild Hunt"); True(used:find("used your 3 nominations", 1, true), used)
    net.Finish()
end)

Test("guild overview: Vengeance Points, calls for help and the month", function()
    local net = AssistNet(); local hero, jaina = net.worlds[1], net.worlds[2]
    local function Points(i, points, sharing) local world = net.worlds[i]; world.vengeanceRepo.State().profile.points = points; DB(world).config.shareProfile = sharing ~= false end
    Points(1, 100); Points(2, 1234); Points(3, 500); Points(4, 900, false); Points(5, 50); net.Step(250)
    local top, known = hero.overview.Top(5); Equal(known, 4, "Rexxar does not share"); Equal(top[1].name, "Jaina Frost"); Equal(top[1].points, 1234); Equal(top[3].isOwn, true); Equal(#hero.overview.Top(2), 2)
    hero:Slash("/ghyper", "guild"); True(Shows(hero, "1,234")); True(Shows(hero, "Told by 4 members themselves")); True(Shows(hero, "No guild points this month yet"))
    local guild = hero.overview.Guild(hero.overview.Summary()); Equal(guild.online, 4, "others online"); Equal(guild.users, 5, "you included")
    True(Shows(hero, "AVAILABLE TARGETS")); True(not Shows(hero, "ONLINE NOW")); True(Shows(hero, "4|r online now")); True(Shows(hero, "5|r with GrudgeHyper"))
    local _, why = Hovered(hero, "Guildmates with GrudgeHyper"); True(why:find("5 members in the guild have used GrudgeHyper", 1, true), why)
    Points(2, 1300, false); net.Step(130); Equal(select(2, hero.overview.Top(5)), 3, "turned off again")
    -- Calls: one avenged, one accepted only, one ignored, one canceled.
    local foe = Enemy("Gank"); net.Call(foe); Equal(jaina.overview.Calls()[1].count, 1); Equal(jaina.overview.Calls()[1].accepted, 0)
    Click(jaina, "I'm Coming"); net.Step(3); net.Kill(2, foe); net.Step(15)
    net.Call(Enemy("Two")); Click(jaina, "I'm Coming"); net.Step(1215); net.Call(Enemy("Three")); net.Step(1215); net.Call(Enemy("Four")); Click(hero, "Cancel Call"); net.Step(1300)
    for i = 1, 5 do
        local calls = net.worlds[i].overview.Calls(); Equal(calls[2].count, 3, "member " .. i); Equal(calls[2].accepted, 2); Equal(calls[2].avenged, 1); Equal(calls[4].count, 3)
        Equal(calls[1].count, 1, "last hour"); Equal(calls[1].accepted, 0)
    end
    jaina:Slash("/ghyper", "guild"); True(Shows(jaina, "2 (67%)")); True(Shows(jaina, "1 (33%)")); True(Shows(jaina, "1st")); True(Shows(jaina, "PLACE THIS MONTH")); True(Shows(jaina, "8 guild points")); True(Shows(jaina, "You're in the lead")); True(Shows(jaina, "Duskwood, 1 kill"))
    True(Shows(jaina, "1, with 0 from The Hunt and 1 rally avenged")); True(Shows(jaina, "3 of 3 left this week"))
    -- Nonsense from others and in the saved data.
    hero:Fire("CHAT_MSG_ADDON", "GrudgeHyper", "1\tHI\t0\t1\t0000000000000001\t2\tabc\t-5\tx", "GUILD", "Thrall Stone", "", 0, 0, "", 0); Equal(select(2, hero.overview.Top(5)), 2)
    local saved = Server(hero).guilds["Blood Oath"]; saved.standings = { a = 1, b = {}, c = { name = "Old One", points = 5, unlocked = 1, at = 5 }, d = { name = "Good One", points = 5, unlocked = 1, at = hero.now } }; saved.calls = { x = 3, y = {} }
    local again = New(function(w) w.now = hero.now; w.units.player = net.Unit(1); w.env.GrudgeHyperDB = DB(hero) end); Equal(select(2, again.overview.Top(5)), 2); Equal(again.overview.Calls()[4].count, 0); NoErrors(again)
    net.Finish()
end)

Test("guild: missing calls for help costs nothing, the overview counts the answers", function()
    local net = AssistNet(); local jaina, cairne = net.worlds[2], net.worlds[5]
    for i = 1, 6 do net.Call(Enemy("Foe" .. string.char(64 + i))); if i < 3 then Click(jaina, "I'm Coming") end
        for _, world in ipairs(net.worlds) do local hide = world:Button("Hide"); if hide then hide:Click() end end -- open cards make the long wait slow
        net.Step(1290)
    end
    for i = 1, 5 do Equal(#net.Summary(i).ranking, 0, "no points lost") end
    cairne:Slash("/ghyper", "guild"); True(Shows(cairne, "0 of 6 in the last 30 days")); jaina:Slash("/ghyper", "guild"); True(Shows(jaina, "2 of 6 in the last 30 days"))
    -- One the caller takes back does not count for those who did not answer.
    net.Call(Enemy("Back")); Click(net.worlds[1], "Cancel Call"); net.Step(5); cairne:Advance(2); True(Shows(cairne, "0 of 6 in the last 30 days"))
    net.Finish()
end)

Test("assistance: a helper alone can't end a rally, and members who log in hear of it", function()
    local net = AssistNet(); local hero, jaina, thrall = net.worlds[1], net.worlds[2], net.worlds[3]
    net.Call(Enemy("Gank")); Click(jaina, "I'm Coming"); net.Step(3); local id = hero.assist.Own().id
    jaina.send("1\tDONE\t" .. id .. "\tkilled", "GUILD"); net.Step(2); True(hero.assist.Own(), "still running"); Equal(#thrall.assist.Calls(), 1)
    True(ChatHas(hero, "Jaina Frost says they killed Gank Razor.")); True(not ChatHas(thrall, "killed Gank Razor"))
    -- Cairne logs in: the rally and its helper reach them.
    local cairne = net.worlds[5]; for key in pairs(net.Store(5).calledAt) do net.Store(5).calledAt[key] = nil end; net.Step(70)
    local again = New(function(w) w.now = cairne.now; w.units.player = net.Unit(5); w.roster = cairne.roster; w.place = cairne.place; w.env.GrudgeHyperDB = DB(cairne) end); again.send = cairne.send; net.worlds[5], net.worlds["Cairne Hoof"] = again, again
    net.Step(90); Equal(#again.assist.Calls(), 1); Equal(#again.assist.Helpers(again.assist.Calls()[1]), 1)
    -- In the caller's group, the caller's own addon agrees.
    hero.units.party1 = net.Unit(2); jaina.send("1\tDONE\t" .. id .. "\tkilled", "GUILD"); net.Step(4)
    for i = 1, 5 do Equal(#net.worlds[i].assist.Calls(), 0, "member " .. i); Equal(net.worlds[i].guildRallies.List()[1].killer, "Jaina Frost") end
    net.Finish()
end)

Test("assistance: forged and broken messages, missing functions, sharing off", function()
    local net = AssistNet(); local hero, jaina = net.worlds[1], net.worlds[2]
    net.Call(Enemy("Gank")); Click(jaina, "I'm Coming"); net.Step(3)
    local id, now = hero.assist.Own().id, jaina.now
    local function Receive(text, channel, sender) hero:Fire("CHAT_MSG_ADDON", "GrudgeHyper", text, channel or "GUILD", sender or "Thrall Stone", "", 0, 0, "", 0) end
    -- Thrall never accepted: cannot end the call, report sightings, speak for others or claim the kill.
    Receive("1\tDONE\t" .. id .. "\tkilled"); Receive("1\tDONE\t" .. id .. "\tcanceled"); Receive("1\tSEEN\t" .. id .. "\t10\t1\t1"); Receive("1\tDONE\t" .. id .. "\tcanceled", "GUILD", "Jaina Frost")
    Receive("1\tDONE\t" .. id .. "\tkilled", "WHISPER", "Jaina Frost"); Receive("1\tHELP\t" .. id, "WHISPER")
    True(hero.assist.Own()); Equal(hero.assist.Own().sighting, nil); Equal(#hero.assist.Helpers(hero.assist.Own()), 1)
    local sent = #hero.outbox
    Receive("1\tEV\t" .. now .. "\t5\tAID\tGank Razor\tHero Dawn\t60\t60\tDuskwood\t" .. id); net.Step(5)
    for i = sent + 1, #hero.outbox do True(not hero.outbox[i].text:find("^1\tOK"), "must not confirm the kill") end
    for _, text in ipairs({ "CALL", "CALL\tx\ty", "CALL\t" .. now .. "\tFoe\tROGUE\t60", "CALL\t" .. now - 1300 .. "\tFoe Old\tROGUE\t60\t0\tZone\t10\t5\t5", "HELP", "HELP\tnothing", "LEAVE\t" .. id,
        "SEEN\t" .. id, "SEEN\t" .. id .. "\t10\t9999\t1", "FULL", "FULL\t" .. id, "DONE" }) do Receive("1\t" .. text); Receive("1\t" .. text, "GUILD", "Jaina Frost") end
    Receive("1\tCALL\t" .. now .. "\tFoe New\tROGUE\t60\t0\tZone\t10\t5\t5"); Receive("1\tCALL\t" .. now + 5 .. "\tFoe New\tROGUE\t60\t0\tZone\t10\t5\t5")
    Equal(#hero.assist.Calls(), 2, "one call per player")
    -- The game offers no group functions.
    jaina.env.C_PartyInfo = nil
    jaina.assist.AskToJoin(jaina.assist.Helping()); True(ChatHas(jaina, "Try whispering them instead."))
    jaina.place = { Mock.Secret(), Mock.Secret(), 0.5 }; Target(jaina, Enemy("Gank")); jaina:Advance(1)
    hero.env.C_Map = nil; hero:Advance(2)
    DB(hero).config.shareGuild = true; TurnOffGuild(hero); Equal(DB(hero).config.shareGuild, false); Equal(#hero.assist.Calls(), 0); True(not net.Window(1))
    hero.recap = { { sourceName = "Gank Razor", amount = 5 } }; hero:Advance(10); hero:Fire("PLAYER_DEAD"); hero:Advance(4); True(not net.Window(1), "no offer while sharing is off")
    net.Finish()
end)

Test("assistance: points are paid once per call, never to the caller, never for own targets", function()
    local world = New(); local Board, number, events, start = world.ns.GuildBoard, 0, {}, 1766404800
    local function Add(kind, author, at, ...)
        number = number + 1
        local event = Board.NewEvent(kind, author, author:lower(), start + at, number, { ... }); events[event.id] = event
        return event.id
    end
    Add("NOMINATE", "Cid", 0, "Foe A", "ROGUE", 60); Add("WITHDRAW", "Cid", 1, "Foe A")
    local first, second = Add("AID", "Bob", 10, "Foe A", "Ann", 60, 60, "Z", "ann:1", "dan;ann"), Add("AID", "Dan", 11, "Foe A", "Ann", 60, 60, "Z", "ann:1")
    local own, target, low = Add("AID", "Ann", 12, "Foe A", "Ann", 60, 60, "Z", "ann:2"), Add("AID", "Cid", 13, "Foe A", "Ann", 60, 60, "Z", "ann:3"), Add("AID", "Eve", 14, "Foe B", "Ann", 60, 52, "Z", "ann:4")
    local again, tomorrow = Add("AID", "Bob", 15, "Foe C", "Ann", 60, 60, "Z", "ann:5"), Add("AID", "Bob", 86500, "Foe D", "Ann", 60, 60, "Z", "ann:6")
    local joined, caller = Add("JOINED", "Dan", 20, first, 60), Add("JOINED", "Ann", 21, first, 60)
    local board = Board.Replay(events, world.calendar)
    Equal(board.PointsOf(first), 8); Equal(board.ignored[second].reason, "unlisted"); Equal(board.ignored[own].reason, "unlisted"); Equal(board.PointsOf(target), 0); Equal(board.PointsOf(low), 4)
    Equal(board.PointsOf(again), 0, "the same two pay once a day"); True(board.Kill(again).isRepeated); Equal(board.PointsOf(tomorrow), 8)
    Equal(board.PointsOf(joined), 4); Equal(board.ignored[caller].reason, "unlisted"); Equal(#board.List(start + 30), 0)
end)

Test("assistance: map pins follow the map and keep their size", function()
    local world = New(function(w)
        w.units.player.realm = "Dawn"; w.place = { 10, 0.4, 0.5 }
        local canvas = w.env.CreateFrame("Frame"); canvas:SetSize(1000, 500); canvas.GetEffectiveScale = function() return w.zoom or 1 end
        w.canvas, w.map = canvas, 10
        w.env.WorldMapFrame = { GetCanvas = function() return canvas end, GetMapID = function() return w.map end }
    end)
    local function Pins()
        local pins = {}
        for _, overlay in ipairs(world.canvas.children) do for _, pin in ipairs(overlay.children) do if pin.shown then pins[#pins + 1] = pin end end end
        return pins
    end
    Fill(world); local at = math.floor(world.now); Hear(world, "Mira Dawnfield", "GUILD", "CALL", at, "Skarn Bloodeye", "HUNTER", 62, 1, "Duskwood", world.ns.AssistCall.PositionFields({ mapId = 10, x = 420, y = 520 }))
    world:Advance(1); Equal(#Pins(), 1, "without a click"); for _, child in ipairs(Pins()[1].children) do True(child.kind ~= "FontString", "no text on the map") end
    local tip = world.env.GameTooltip; Pins()[1]:Run("OnEnter"); local before = TooltipText(world); True(before:find("[12][90]:%d%d left, right%-click to remove"), before); world:Advance(3); True(TooltipText(world) ~= before, "counts down"); Pins()[1]:Run("OnLeave"); before = TooltipText(world); world:Advance(3); Equal(TooltipText(world), before); True(not tip:IsShown()); Equal(Pins()[1]:GetWidth(), 22)
    -- Quick rings first, a calm one every 3.2 seconds later, quick ones again when the map is opened again.
    local function Rings() local on = 0; for _ = 1, 16 do for _, frame in ipairs(world.updated) do if frame.scripts.OnUpdate and frame:IsVisible() then frame.scripts.OnUpdate(frame, 0.2) end end; if Pins()[1].ring:IsShown() then on = on + 1 end end return on end
    local overlay = Pins()[1].parent; overlay:Hide(); overlay:Show(); Rings(); world:Advance(3); local calm = Rings(); True(calm >= 5 and calm <= 9, "calm: " .. calm); overlay:Hide(); overlay:Show(); world:Advance(1); local quick = Rings(); True(quick >= 12, "quick: " .. quick)
    Click(world, "I'm Coming"); world:HoverAll(world.canvas); world:Advance(25); Hear(world, "Mira Dawnfield", "GUILD", "SEEN", "mira-dawnfield:" .. at, world.ns.AssistCall.PositionFields({ mapId = 10, x = 430, y = 500 })); world:Advance(1); Equal(#Pins(), 2, "sighting"); world:HoverAll(world.canvas)
    local x, scale; Pins()[1].SetPoint = function(_, _, _, _, value) x = value end; Pins()[1].SetScale = function(_, value) scale = value end
    world.zoom = 2; world:Advance(1); Equal(scale, 0.5); Equal(x, 840, "0.42 of 1000, in the pin's own scale")
    world.zoom = 1; world.map = 11; world:Advance(1); Equal(#Pins(), 0, "another map")
    -- Around the zone, the game tells where it lies.
    world.env.C_Map.GetMapRectOnMap = function(inner, outer) if inner == 10 and outer == 12 then return 0.5, 0.7, 0.2, 0.4 end return 0, 0, 0, 0 end
    world:Advance(1); Equal(#Pins(), 0, "a map elsewhere"); world.map = 12; world:Advance(1); Equal(#Pins(), 2, "the continent"); Equal(math.floor(x + 0.5), 584)
    world.map = Mock.Secret(); world:Advance(1); Equal(#Pins(), 0); world.map = 10; world:Advance(1)
    -- Size, right click, and the time limit of a sighting.
    world:Slash("/ghyper", "bloodbound"); world.env.GrudgeHyperBookmark_config:Click(); world.env.GrudgeHyperMapPinSizeSlider:SetValue(150); world:Advance(1); Equal(DB(world).config.mapPinSize, 150); Equal(Pins()[1]:GetWidth(), 33)
    Pins()[1]:Run("OnMouseUp", "LeftButton"); Equal(#Pins(), 2); Pins()[1]:Run("OnMouseUp", "RightButton"); Equal(#Pins(), 1, "removed"); world:Advance(2); Equal(#Pins(), 1); world:Advance(1300); Equal(#Pins(), 0, "over"); NoErrors(world)
end)

Test("assistance: the history of rallies, and the texts of the card on both sides", function()
    local world = Filled(); world:Slash("/ghyper", "assist")
    PickView(world, "Rally History"); for _, text in ipairs({ "Uzgar Splitskull", "Korzul Mudfist", "You |cffc4b28evs|r Skarn Bloodeye" }) do True(Shows(world, text), text) end
    world:HoverAll(Frame(world)); for _, label in ipairs(world:VisibleText(Frame(world))) do CheckWording(label, "history") end; NoErrors(world)
    local net = AssistNet(); local hero, jaina = net.worlds[1], net.worlds[2]
    local function Check(i, where) True(net.Window(i), where); for _, label in ipairs(net.worlds[i]:VisibleText(net.worlds[i].env.GrudgeHyperAssistFrame)) do CheckWording(label, where) end end
    net.KillPlayer(1, Enemy("Gank")); Check(1, "offer"); Click(hero, "Rally Now"); net.Step(3); Check(1, "caller"); Check(2, "asked")
    Click(jaina, "I'm Coming"); net.Step(3); Check(2, "helper"); Check(1, "helped")
    jaina:Slash("/ghyper", "assist"); jaina:Advance(1); jaina:HoverAll(Frame(jaina)); for _, label in ipairs(jaina:VisibleText(Frame(jaina))) do CheckWording(label, "calls page") end
    net.Finish()
end)

-- Hero is the guild master, Jaina an officer.
local function LeadNet(others)
    local net = GuildNet()
    local roster = { unpack(GUILD) }
    for i = 1, others or 0 do roster[#roster + 1] = "Extra Member" .. string.char(64 + i) end
    for _, world in ipairs(net.worlds) do world.roster = roster end
    --- Both clocks move on without running every second in between; then everybody is heard again.
    function net.Jump(seconds) for _, world in ipairs(net.worlds) do world.now = world.now + seconds end; net.Step(250) end
    local number = 100
    --- Points every member already agrees on.
    function net.Give(name, kills)
        for _ = 1, kills do
            number = number + 1
            for _, world in ipairs(net.worlds) do
                local key = name:lower():gsub(" ", "-")
                local event = world.ns.GuildBoard.NewEvent("AID", name, key, math.floor(net.worlds[1].now), number, { "Foe " .. number, "Victim " .. number, 60, 60, "Duskwood", "victim" .. number .. ":1" })
                Equal(world.repo.Add(event), "new")
            end
        end
    end
    function net.Forge(i, sender, text, channel) net.worlds[i]:Fire("CHAT_MSG_ADDON", "GrudgeHyper", (text:gsub("~", "\t")), channel or "GUILD", sender, "", 0, 0, "", 0) end
    function net.Month(i) return net.worlds[i].calendar.Month(net.worlds[i].now) end
    return net
end

Test("rewards: from the plan to the paid answer", function()
    local net = LeadNet(6); local hero, jaina, thrall = net.worlds[1], net.worlds[2], net.worlds[3]
    Equal(hero.rewards.ActiveMembers(), 5); Equal(hero.rewards.SetPlan(50, 30, 10), false); True(ChatHas(hero, "You have 5 so far."))
    for i = 1, 5 do Server(hero).guilds["Blood Oath"].seen["extra-member" .. string.char(96 + i)] = hero.now - 86400 end
    Server(hero).guilds["Blood Oath"].seen["former-member"] = hero.now; Server(hero).guilds["Blood Oath"].seen["extra-memberf"] = hero.now - 40 * 86400
    Equal(hero.rewards.ActiveMembers(), 10, "not who left, not who was away")
    -- Only the guild master. The running month has no rewards.
    Equal(jaina.rewards.SetPlan(0, 0, 0), false); True(ChatHas(jaina, "Only the guild master can do that."))
    hero:Slash("/ghyper", "guild"); Click(hero, "Leaderboard"); Click(hero, "Reports"); Click(hero, "Settings"); True(Shows(hero, "Not set yet."))
    for place, gold in ipairs({ "50", " 30 ", "10" }) do hero.env["GrudgeHyperRewardBox" .. place]:SetText(gold) end
    hero:Advance(1); Click(hero, "Save Rewards"); net.Step(8)
    local month = hero.calendar.MonthAfter(net.Month(1))
    for i = 1, 5 do Equal(net.worlds[i].rewards.PlanText(net.worlds[i].rewards.Plan(month)), "1st 50g, 2nd 30g, 3rd 10g"); Equal(net.worlds[i].rewards.Plan(net.Month(i)), nil) end
    True(ChatHas(thrall, "Guild rewards for " .. hero.ns.Theme.MonthName(month) .. ": 1st 50g, 2nd 30g, 3rd 10g.")); True(Shows(hero, "Saved: 1st 50g"))
    -- The month runs. The guild master is ranked, but cannot win. Rexxar has too few points.
    net.Jump(Samples.MonthStart(hero.now + 32 * 86400) - hero.now + 5 * 86400); Equal(net.Month(1), month)
    net.Give("Hero Dawn", 6); net.Give("Jaina Frost", 5); net.Give("Thrall Stone", 4); net.Give("Rexxar Wild", 1)
    Equal(hero.rewards.ToApprove(), nil, "not over")
    hero.rewards.SetPlan(0, 0, 0); net.Step(8); Equal(thrall.rewards.PlanText(thrall.rewards.Plan(month)), "1st 50g, 2nd 30g, 3rd 10g", "the running month stays")
    net.Jump(30 * 86400); Equal(net.CheckSame(), ""); True(ChatHas(hero, "are waiting for your approval.")); True(not ChatHas(jaina, "are waiting for your approval."))
    hero:Advance(1); Click(hero, "Approve " .. hero.ns.Theme.MonthName(month)); True(table.concat(hero:VisibleText(hero.env.GrudgeHyperConfirmDialog), " "):find("1st  Jaina Frost, 40 points: 50g\n2nd  Thrall Stone, 32 points: 30g\n\n", 1, true)); True(table.concat(hero:VisibleText(hero.env.GrudgeHyperConfirmDialog), " "):find("9 kills of the winners should be looked at first.", 1, true))
    hero.env.GrudgeHyperConfirmDialog.accept:Click(); net.Step(8); Equal(hero.rewards.ToApprove(), nil)
    for i = 1, 5 do Equal(#net.worlds[i].rewards.History(), 2); Equal(net.worlds[i].rewards.History()[1].name, "Jaina Frost") end
    -- Winners are asked, again after three days, until they say yes.
    local function Window(world) local frame = world.env.GrudgeHyperRewardFrame; return frame ~= nil and frame:IsVisible() end
    True(Window(jaina)); True(Window(thrall)); True(not Window(hero)); True(not Window(net.worlds[4]))
    True(table.concat(jaina:VisibleText(jaina.env.GrudgeHyperRewardFrame), " "):find("You finished 1st in ", 1, true))
    Click(jaina, "Not Yet"); net.Step(8); True(not Window(jaina)); Equal(hero.rewards.History()[1].answer, "unpaid"); True(ChatHas(hero, "Jaina Frost says their reward for "))
    net.Jump(86400); jaina:Fire("PLAYER_ENTERING_WORLD"); net.Step(12); True(not Window(jaina), "one day later"); net.Jump(2 * 86400); jaina:Fire("PLAYER_ENTERING_WORLD"); net.Step(12); True(Window(jaina), "three days later")
    Click(jaina, "Yes, I Was Paid"); net.Step(8); Equal(thrall.rewards.History()[1].answer, "paid"); Equal(jaina.rewards.Question(), nil); Equal(thrall.rewards.Question().gold, 30)
    -- Nobody answers for others, approves twice or makes up results.
    local at = math.floor(hero.now)
    for i = 1, 5 do
        net.Forge(i, "Rexxar Wild", "1~EV~" .. at .. "~1~PAID~" .. month .. "~2~1"); net.Forge(i, "Jaina Frost", "1~EV~" .. at .. "~2~PAID~" .. month .. "~1~0")
        net.Forge(i, "Jaina Frost", "1~EV~" .. at .. "~3~PLAN~" .. hero.calendar.MonthAfter(net.Month(1)) .. "~1~1~1")
        net.Forge(i, "Hero Dawn", "1~EV~" .. at .. "~4~RESULT~" .. month .. "~Cairne Hoof~50~~0~~0"); net.Forge(i, "Hero Dawn", "1~EV~" .. at .. "~5~PAID~2025-13~1~1"); net.Forge(i, "Hero Dawn", "1~EV~" .. at .. "~6~PLAN~" .. month .. "~9~9~9")
    end
    net.Step(40)
    for i = 1, 5 do local list = net.worlds[i].rewards.History(); Equal(list[1].answer, "paid"); Equal(list[2].answer, nil); Equal(#list, 2); Equal(net.worlds[i].rewards.Plan(hero.calendar.MonthAfter(net.Month(1))), nil) end
    -- A newcomer gets the old result and its plan from two others.
    local cairne = net.worlds[5]; Server(cairne).guilds["Blood Oath"] = nil
    Equal(#cairne.rewards.History(), 0); net.Step(900); Equal(#cairne.rewards.History(), 2); Equal(cairne.rewards.History()[1].answer, "paid")
    -- History page for everybody, without the Manage button.
    thrall:Slash("/ghyper", "guild"); Click(thrall, "Leaderboard"); Click(thrall, "Rewards"); True(Shows(thrall, "Says paid")); True(Shows(thrall, "No answer yet")); True(Shows(thrall, "You finished 2nd in ")); True(not thrall:Button("Reports"))
    Click(thrall, "Yes, I Was Paid"); net.Step(8); Equal(hero.rewards.History()[2].answer, "paid")
    -- A year later it is gone.
    local old = 0; for _, event in pairs(Server(hero).guilds["Blood Oath"].events) do if event.kind == "RESULT" and hero.repo.IsKept(event) then old = old + 1 end end; Equal(old, 1)
    hero.now = hero.now + 400 * 86400; for _, event in pairs(Server(hero).guilds["Blood Oath"].events) do True(not hero.repo.IsKept(event) or event.kind:find("BAN")) end; hero.now = hero.now - 400 * 86400
    net.Finish()
end)

Test("moderation: reports reach officers only, canceled kills, bans", function()
    local net = LeadNet(); local hero, jaina, thrall, rexxar, cairne = unpack(net.worlds)
    local foe = Enemy("Gank"); net.Nominate(4, foe); net.Step(8); net.worlds[5].units.party1, net.worlds[3].units.party1 = net.Unit(3), net.Unit(5); net.Kill(3, foe); net.Step(15)
    Equal(net.CheckSame(), "Thrall Stone 10 1 0, Cairne Hoof 5 0 1")
    -- Reported from the leaderboard. Nobody who may see it is online, so it waits.
    local heroSend, jainaSend = hero.send, jaina.send; hero.send, jaina.send = function() return 0 end, function() return 0 end; net.Step(300)
    rexxar:Slash("/ghyper", "guild"); Click(rexxar, "Leaderboard"); True(Shows(rexxar, "Click a player to report them.")); Click(rexxar, "Thrall Stone"); Click(rexxar, "Report:"); Click(rexxar, "Fake kills"); True(table.concat(rexxar:VisibleText(rexxar.env.GrudgeHyperConfirmDialog), " "):find("with your name", 1, true))
    rexxar.env.GrudgeHyperConfirmDialog.accept:Click(); net.Step(60); local month = net.Month(1)
    Equal(hero.ns.Util.Count(hero.moderation.Reports(month)), 0); hero.send, jaina.send = heroSend, jainaSend; net.Step(300)
    for _, world in ipairs({ hero, jaina }) do Equal(#world.moderation.Reports(month)["thrall-stone"], 1); Equal(world.moderation.Reports(month)["thrall-stone"][1].by, "Rexxar Wild"); True(ChatHas(world, "Rexxar Wild reported Thrall Stone.")) end
    for _, world in ipairs({ thrall, cairne }) do Equal(next(Server(world).guilds["Blood Oath"].reports), nil); True(not ChatHas(world, "reported")) end
    local function Sent() local count = 0; for _, message in ipairs(rexxar.outbox) do if message.text:find("REPORT") then count = count + 1 end end return count end
    Equal(Sent(), 2, "once each"); net.Step(300); Equal(Sent(), 2); rexxar.moderation.Report({ key = "thrall-stone", name = "Thrall Stone" }, month, 2); True(ChatHas(rexxar, "You already reported Thrall Stone"))
    -- A report about an officer goes only to the guild master.
    cairne.moderation.Report({ key = "jaina-frost", name = "Jaina Frost" }, month, 4); net.Step(5); Equal(#hero.moderation.Reports(month)["jaina-frost"], 1); True(not ChatHas(jaina, "reported Jaina")); Equal(jaina.moderation.Reports(month)["jaina-frost"], nil)
    -- Members have no Reports page. Settings is the guild master's alone.
    rexxar:Slash("/ghyper", "guild"); Click(rexxar, "Leaderboard"); True(not rexxar:Button("Reports"), "officers and the guild master only"); True(not rexxar:Button("Settings"))
    -- The officer cancels the kill: points gone, bounty open, friends do not earn later.
    jaina:Slash("/ghyper", "guild"); Click(jaina, "Leaderboard"); True(not jaina:Button("Settings"), "the guild master's"); Click(jaina, "Reports"); Click(jaina, "Thrall Stone"); True(Shows(jaina, "Fake kills")); True(Shows(jaina, "By Rexxar Wild, "))
    True(jaina:Button("Ban Player"), "officers ban too"); Click(jaina, "Gank Razor"); Click(jaina, "Cancel Kill")
    jaina.env.GrudgeHyperConfirmDialog.accept:Click(); net.Step(8); Equal(net.CheckSame(), "Gank Razor by Rexxar Wild"); True(ChatHas(thrall, "Jaina Frost canceled your kill of Gank Razor."))
    net.Kill(3, foe); net.Step(15); Equal(net.CheckSame(), "Thrall Stone 10 1 0, Cairne Hoof 5 0 1")
    -- Forged by lower ranks, in both directions.
    local at, id = math.floor(hero.now), thrall.repo.Board().KillsOf("thrall-stone", month)[1].id
    for i = 1, 5 do
        net.Forge(i, "Cairne Hoof", "1~EV~" .. at .. "~1~VOID~" .. id); net.Forge(i, "Jaina Frost", "1~EV~" .. at .. "~2~BAN~hero-dawn~Hero Dawn~" .. month .. "~1~1")
        net.Forge(i, "Hero Dawn", "1~EV~" .. at .. "~3~BAN~thrall-stone~Somebody Else~" .. month .. "~1~1"); net.Forge(i, "Hero Dawn", "1~EV~" .. at .. "~4~BAN~thrall-stone~Thrall Stone~" .. month .. "~1~9")
        net.Forge(i, "Cairne Hoof", "1~REPORT~" .. month .. "~rexxar-wild~Rexxar Wild~1", "GUILD"); net.Forge(i, "Stranger Danger", "1~REPORT~" .. month .. "~rexxar-wild~Rexxar Wild~1", "WHISPER")
        for _, text in ipairs({ "REPORT", "REPORT~" .. month, "REPORT~2020-01~rexxar-wild~Rexxar Wild~1", "REPORT~" .. month .. "~rexxar-wild~Other Name~1", "REPORT~" .. month .. "~rexxar-wild~Rexxar Wild~99", "GOT", "GOT~x", "GOT~x~y" }) do net.Forge(i, "Cairne Hoof", "1~" .. text, "WHISPER") end
    end
    net.Step(40); Equal(net.CheckSame(), "Thrall Stone 10 1 0, Cairne Hoof 5 0 1"); Equal(hero.moderation.Reports(month)["rexxar-wild"], nil)
    -- The guild master bans for the month, then until lifted.
    hero:Slash("/ghyper", "guild"); Click(hero, "Leaderboard"); Click(hero, "Reports"); Click(hero, "Thrall Stone"); Click(hero, "Ban Player"); Pick(hero, "Points from a second character"); hero.env.GrudgeHyperChoiceDialog.accept:Click(); net.Step(8)
    Equal(net.CheckSame(), "Cairne Hoof 5 0 1"); True(ChatHas(thrall, "Reason: Points from a second character.")); True(not ChatHas(cairne, "second character")); True(not ChatHas(cairne, "ranked"))
    thrall:Slash("/ghyper", "guild"); True(Shows(thrall, "Not ranked this month")); True(Shows(hero, "Banned for " .. hero.ns.Theme.MonthName(month)))
    Click(hero, "Lift Ban"); net.Step(8); Equal(net.CheckSame(), "Thrall Stone 10 1 0, Cairne Hoof 5 0 1"); True(ChatHas(thrall, "put you back on the leaderboard"))
    Click(hero, "Ban Player"); Pick(hero, "Until you lift the ban"); Pick(hero, "Fake kills"); hero.env.GrudgeHyperChoiceDialog.accept:Click(); net.Step(8); True(Shows(hero, "Banned until you lift the ban")); net.Jump(70 * 86400); net.Give("Thrall Stone", 1); net.Give("Cairne Hoof", 1); Equal(net.CheckSame(), "Cairne Hoof 8 1 0", "still banned")
    -- Without a readable guild list nobody has a rank.
    hero.roster = { "Somebody" }; hero:Advance(20); Equal(hero.moderation.IsMaster(), false); hero.roster = nil; hero:Advance(20); Equal(hero.moderation.IsMaster(), false)
    net.Finish()
end)

Test("rewards and moderation: rules", function()
    local world = New(); local Board, number, events, start = world.ns.GuildBoard, 0, {}, 1766404800 -- 2025-12-22
    local function Add(kind, author, at, ...)
        number = number + 1
        local event = Board.NewEvent(kind, author, author:lower(), start + at, number, { ... }); True(event, kind); events[event.id] = event
        return event.id
    end
    local function Ignored(id) local entry = Board.Replay(events, world.calendar).ignored[id]; return entry and entry.reason end
    local DAY = 86400
    Equal(Ignored(Add("PLAN", "Gm", 0, "2025-12", 1, 1, 1)), "month"); Add("PLAN", "Gm", 1, "2026-01", 50, 30, 0); Add("PLAN", "Gm", 2, "2026-01", 60, 30, 0)
    Equal(Ignored(Add("RESULT", "Gm", 3, "2026-01", "", 0, "", 0, "", 0)), "month", "not over"); Equal(Ignored(Add("RESULT", "Gm", 4, "2025-11", "", 0, "", 0, "", 0)), "noplan")
    -- A voided kill: the bounty returns unless its nominator has another one, and an equal score goes back in time.
    Add("NOMINATE", "Ann", 10, "Foe A", "ROGUE", 60); local kill = Add("KILL", "Bob", 20, "Foe A", 60, 60, "Z"); Add("JOINED", "Cid", 21, kill, 60); Add("NOMINATE", "Ann", 30, "Foe B", "ROGUE", 60)
    local void = Add("VOID", "Off", 40, kill); local again, late = Add("VOID", "Off", 41, kill), Add("JOINED", "Dan", 42, kill, 60)
    local board = Board.Replay(events, world.calendar); Equal(Ignored(void), nil); Equal(Ignored(again), "unlisted"); Equal(Ignored(late), "unlisted"); Equal(#board.Ranking("2025-12"), 0); Equal(#board.List(start + 50), 1, "only the newer bounty"); Equal(board.KillsOf("bob", "2025-12")[1].isVoid, true); Equal(board.PointsOf(kill), 0)
    Equal(Ignored(Add("NOMINATE", "Eve", 60, "Foe A", "ROGUE", 60)), nil, "free to nominate")
    -- Results freeze the month.
    local inJanuary = Add("AID", "Bob", 12 * DAY, "Foe C", "Ann", 60, 60, "Z", "ann:1"); local result = Add("RESULT", "Gm", 41 * DAY, "2026-01", "Bob", 60, "Cid", 30, "", 0)
    Equal(Ignored(result), nil); Equal(Ignored(Add("VOID", "Off", 42 * DAY, inJanuary)), "approved"); Equal(Ignored(Add("RESULT", "Gm", 43 * DAY, "2026-01", "", 0, "", 0, "", 0)), "approved")
    Equal(Ignored(Add("PAID", "Cid", 44 * DAY, "2026-01", 1, 1)), "unlisted"); Add("PAID", "Bob", 44 * DAY, "2026-01", 1, 0); Add("PAID", "Bob", 45 * DAY, "2026-01", 1, 1); Equal(Ignored(Add("PAID", "Bob", 46 * DAY, "2026-01", 1, 0)), "unlisted", "yes is final")
    -- Bans.
    Add("BAN", "Gm", 47 * DAY, "bob", "Bob", "2026-01", 0, 1); Equal(Ignored(Add("BAN", "Gm", 48 * DAY, "bob", "Bob", "2026-01", 0, 1)), "banned"); Equal(Ignored(Add("UNBAN", "Gm", 48 * DAY, "cid", "Cid")), "unlisted")
    board = Board.Replay(events, world.calendar); True(board.BanOf("bob", "2026-01")); Equal(board.BanOf("bob", "2026-02"), nil); Equal(#board.Ranking("2026-01"), 0); Equal(#board.Ranking("2026-01", true), 1)
    Equal(Ignored(Add("BAN", "Gm", 49 * DAY, "bob", "Bob", "2026-01", 1, 2)), nil, "from month to open"); True(Board.Replay(events, world.calendar).BanOf("bob", "2026-07")); Equal(Board.Replay(events, world.calendar).BanOf("bob", "2025-12"), nil)
    for _, bad in ipairs({ { "PLAN", "2026-1", 1, 1, 1 }, { "PLAN", "2026-01", 100000, 1, 1 }, { "PLAN", "2026-01", -1, 1, 1 }, { "PAID", "2026-01", 4, 1 }, { "PAID", "2026-01", 0, 1 }, { "PAID", "2026-01", 1, 2 }, { "BAN", "bob", "Bob", "2026-01", 1, 0 }, { "RESULT", "2026-01", "X", 1 } }) do
        Equal(Board.NewEvent(bad[1], "Gm", "gm", start, 1, { unpack(bad, 2) }), nil, bad[1])
    end
    for month, expected in pairs({ ["2025-12"] = "2026-01", ["2026-01"] = "2026-02" }) do Equal(world.calendar.MonthAfter(month), expected) end
end)

Test("rewards and moderation: broken saved data", function()
    local net = LeadNet(); local hero = net.worlds[1]; local store, month = net.Store(1), net.Month(1)
    local good = { by = "Cairne Hoof", month = month, playerKey = "thrall-stone", player = "Thrall Stone", reason = 1, at = 5 }
    local saved = { events = { x = { kind = "PLAN", author = "Hero Dawn", authorKey = "hero-dawn", time = math.floor(hero.now), number = 1, month = "nonsense" }, y = { kind = "BAN" } }, seen = 5, asked = "x", ownReports = { a = 1, b = { reason = 1 } },
        reports = { good = good, a = 1, b = {}, c = { reason = 77 }, d = { by = 5, month = month, playerKey = "x", player = "x", reason = 1, at = 1 }, e = { by = "x", month = "2020-01", playerKey = "x", player = "x", reason = 1, at = 1 } } }
    Server(hero).guilds["Blood Oath"] = saved; hero:Slash("/ghyper", "guild"); Click(hero, "Leaderboard"); Click(hero, "Reports"); hero:Advance(70)
    Equal(hero.ns.Util.Count(saved.reports), 1); Equal(#hero.moderation.Reports(month)["thrall-stone"], 1); Equal(next(saved.ownReports), nil); Equal(next(saved.events), nil); Equal(type(saved.seen), "table"); Equal(type(saved.asked), "table"); True(store ~= saved)
    net.Finish()
end)

Test("guild overview: the guild's own tabard replaces the crest, mirrored into a whole", function()
    local net = GuildNet(); local hero = net.worlds[1]
    local function Pieces(world)
        local shown = {}
        for _, widget in ipairs(world.widgets) do
            if type(widget.texture) == "number" and widget.texture >= 9000 and widget:IsVisible() then shown[#shown + 1] = widget end
        end
        return shown
    end
    local function Crest(world)
        for _, widget in ipairs(world.widgets) do
            if widget.texture == world.ns.Assets.GV_CREST and widget:IsVisible() then return true end
        end
        return false
    end
    hero.env.GetGuildTabardFiles = function() return 9001, 9002, 9003, 9004, 9005, 9006 end
    hero:Slash("/ghyper", "guild"); hero:Advance(1)
    local pieces = Pieces(hero); Equal(#pieces, 12, "each half shown twice"); True(not Crest(hero), "no crest under the tabard")
    local uses = {}
    for _, piece in ipairs(pieces) do uses[piece.texture] = (uses[piece.texture] or 0) + 1 end
    for file = 9001, 9006 do Equal(uses[file], 2, "image " .. file .. " as it is and mirrored") end
    for _, broken in ipairs({ function() return nil end, function() return 9001, 9002, 9003 end, function() return 9001, 9002, 9003, 9004, 9005, 0 end,
        function() error("not in this client") end, "not a function" }) do
        hero.env.GetGuildTabardFiles = broken; Bookmark(hero, "vengeance"); Bookmark(hero, "guild"); hero:Advance(1)
        Equal(#Pieces(hero), 0); True(Crest(hero), "crest without a whole tabard")
    end
    NoErrors(hero)
end)

Test("guild pages: Rewards and Manage open from the leaderboard and lead back to it", function()
    local world = Filled(true); world:Slash("/ghyper", "guild"); Click(world, "Leaderboard"); Click(world, "Reports")
    True(Shows(world, "PLAYERS")); True(world:Button("Rewards")); True(world:Button("Reports"))
    Click(world, "Rewards"); True(Shows(world, "MONTHLY REWARDS")); True(not Shows(world, "PLAYERS"))
    local _, tip = Hovered(world, "Leaderboard"); True(tip:find("race for guild points", 1, true), tip)
    Click(world, "Leaderboard"); True(Shows(world, "Hunt Kills")); True(not Shows(world, "MONTHLY REWARDS"))
    for _, page in ipairs({ "Overview", "The Hunt", "Rally", "Guild Scout" }) do
        Click(world, page); True(not world:Button("Rewards"), page); True(not world:Button("Reports"), page)
    end
    Click(world, "Leaderboard"); Click(world, "Reports"); True(Shows(world, "PLAYERS")); Click(world, "Overview"); Click(world, "Leaderboard"); True(Shows(world, "Hunt Kills"))
    NoErrors(world); world = Filled(); world:Slash("/ghyper", "guild"); Click(world, "Leaderboard"); True(world:Button("Rewards")); True(not world:Button("Reports"), "only officers and the guild master")
    NoErrors(world)
end)

Test("rewards and reports: the winner's and the guild master's side", function()
    for _, at in ipairs({ 1766150000, 1767225700, 1772323300 }) do
        local function At(w) w.now = at end; local world = Filled(false, At)
        local function Check() world:HoverAll(Frame(world)); for _, label in ipairs(world:VisibleText(Frame(world))) do CheckWording(label, "guild tab") end end
        local function Confirm() local dialog = world.env.GrudgeHyperConfirmDialog; for _, label in ipairs(world:VisibleText(dialog)) do CheckWording(label, "dialog") end; dialog.accept:Click(); world:Advance(1) end
        world:Slash("/ghyper", "guild"); world:Fire("PLAYER_ENTERING_WORLD"); world:Advance(15); local window = world.env.GrudgeHyperRewardFrame; True(window:IsVisible())
        for _, label in ipairs(world:VisibleText(window)) do CheckWording(label, "window") end
        Equal(Seal(world, "Leaderboard"), "1"); Click(world, "Leaderboard"); Equal(Seal(world, "Rewards"), "1"); Click(world, "Rewards"); Check(); Equal(#world.rewards.History(), 3); True(Shows(world, "You finished 2nd in")); True(not world:Button("Reports")); True(Shows(world, "1st 60g, 2nd 30g, 3rd 10g"))
        Click(world, "Yes, I Was Paid"); world:Advance(1); True(ChatHas(world, "Enjoy your reward!")); True(not window.shown); Equal(world.rewards.Question(), nil)
        Click(world, "Leaderboard"); Click(world, "Month:"); Click(world, world.ns.Theme.MonthName(world.calendar.MonthBefore(world.calendar.Month(at)))); Click(world, "Selene Ashwood"); Click(world, "Report:"); Click(world, "Something else"); Confirm(); True(ChatHas(world, "You reported Selene Ashwood."))
        -- The same guild, as its master.
        NoErrors(world); world = Filled(true, At); world:Slash("/ghyper", "guild"); world:Advance(1); Equal(Seal(world, "Leaderboard"), "2"); Click(world, "Leaderboard"); Equal(Seal(world, "Reports"), "1"); Click(world, "Reports"); Equal(Seal(world, "Settings"), "1"); Check(); Click(world, "Mira Dawnfield"); Click(world, "Ban Player"); True(not world.env.GrudgeHyperChoiceDialog.accept:Click(), "no reports, so a reason first")
        world.env.GrudgeHyperChoiceDialog:Hide(); Click(world, "Torvald Ironhand"); Check(); True(Shows(world, "2 open reports")); True(Shows(world, "2 reports"))
        True(Shows(world, "By Corin Blackwell, ")); True(Shows(world, "By Selene Ashwood, ")); True(Shows(world, "Kills arranged with the enemy"))
        Click(world, "Uzgar Splitskull"); Click(world, "Cancel Kill"); Confirm(); True(Shows(world, "Canceled")); Click(world, "Ban Player"); for _, label in ipairs(world:VisibleText(world.env.GrudgeHyperChoiceDialog)) do CheckWording(label, "ban dialog") end
        True(table.concat(world:VisibleText(world.env.GrudgeHyperChoiceDialog), " "):find("Torvald Ironhand will be banned for ", 1, true)); world.env.GrudgeHyperChoiceDialog.accept:Click(); world:Advance(1); True(Shows(world, "Banned")); Check()
        Click(world, "Dismiss Reports"); world:Advance(1); Equal(Seal(world, "Reports"), nil); Equal(Seal(world, "Leaderboard"), "1")
        Click(world, "Settings"); Check(); Click(world, "Approve "); Confirm(); Equal(world.rewards.History()[1].name, "Mira Dawnfield"); Equal(world.rewards.History()[2].name, "Corin Blackwell"); Equal(world.rewards.History()[3].name, "Selene Ashwood"); True(Shows(world, "Nothing to approve"))
        world.env.GrudgeHyperRewardBox1:SetText("abc"); world.env.GrudgeHyperRewardBox2:SetText("25"); Click(world, "Save Rewards"); world:Advance(1); True(ChatHas(world, ": 2nd 25g, 3rd 10g."))
        Click(world, "Rewards"); Check();
        for _, message in ipairs(world.chat) do CheckWording(message, "chat") end
        NoErrors(world)
    end
end)

-- Three members of Blood Oath, three of Silver Hand, and Wanda without a guild.
local function MeetNet()
    local net = Network({ "Hero Dawn", "Jaina Frost", "Thrall Stone", "Uther Light", "Tirion Ford", "Mora Gray", "Wanda Lone" })
    for i, world in ipairs(net.worlds) do
        world.units.player.guild = i <= 3 and "Blood Oath" or i <= 6 and "Silver Hand" or nil
        if i <= 6 then DB(world).config.shareGuild = true end
    end
    function net.Met(i) return net.worlds[i].summaries.List("name") end
    net.Step(100)
    return net
end

Test("moderation: witnesses, kills to look at, and who is an officer", function()
    local net = LeadNet(); local hero, jaina, thrall, rexxar = unpack(net.worlds); local month = net.Month(1)
    -- One kill was seen by a guildmate, the other by nobody.
    net.Nominate(4, Enemy("Gank")); net.Nominate(5, Enemy("Quiet")); net.Step(700); Target(rexxar, Enemy("Gank")); net.Step(2); net.Kill(3, Enemy("Gank")); net.Kill(3, Enemy("Quiet")); net.Step(40)
    local list = hero.moderation.Review(month); Equal(#list, 1); Equal(list[1].kill.entry.enemy, "Quiet Razor"); Equal(list[1].reasons[1], "nobody")
    hero:Slash("/ghyper", "guild"); Click(hero, "Leaderboard"); Click(hero, "Reports"); True(Shows(hero, "1 to check")); True(Shows(hero, "Nobody saw it")); True(Shows(hero, "Seen by Rexxar Wild"))
    hero:HoverAll(Frame(hero)); for _, label in ipairs(hero:VisibleText(Frame(hero))) do CheckWording(label, "reports") end
    -- The guild master decides which ranks are officers.
    Equal((thrall.moderation.OfficerRank()), 1); thrall.moderation.SetOfficerRank(3); net.Step(8); Equal((hero.moderation.OfficerRank()), 1, "only the guild master")
    True(jaina.moderation.MayReview()); True(not thrall.moderation.MayReview()); hero.moderation.SetOfficerRank(9); net.Step(8); for i = 1, 5 do Equal((net.worlds[i].moderation.OfficerRank()), 9) end; True(thrall.moderation.MayReview())
    Click(hero, "Settings"); True(Shows(hero, "OFFICERS")); hero:HoverAll(Frame(hero)); for _, label in ipairs(hero:VisibleText(Frame(hero))) do CheckWording(label, "settings") end
    net.Finish()
end)

Test("met guilds: shown by the game, told by its member, counted and dated", function()
    local net = MeetNet(); local hero, uther, wanda = net.worlds[1], net.worlds[4], net.worlds[7]
    local store = Server(uther).guilds["Silver Hand"]
    store.calls = { a = { at = uther.now, isOver = true, isAvenged = true }, b = { at = uther.now, isOver = true, isAvenged = false }, c = { at = uther.now - 40 * 86400, isOver = true, isAvenged = true } }
    net.Hover(1, net.Unit(4)); net.Step(5)
    local entry = net.Met(1)[1]; Equal(#net.Met(1), 1); Equal(entry.name, "Silver Hand"); Equal(entry.summary.active, 3); Equal(entry.summary.avenged, 1); Equal(entry.summary.finished, 2); Equal(entry.contact, "Uther Light"); Equal(entry.backedBy, 1)
    Equal(#net.Met(4), 0, "Uther does not see Hero, so nothing proves his guild")
    uther.units.nameplate3 = net.Unit(1); net.Step(1900); net.Hover(1, net.Unit(4)); net.Step(5); Equal(net.Met(4)[1].name, "Blood Oath", "seen by his nameplate")
    -- More members agree. The own guild is never listed.
    net.Hover(1, net.Unit(5)); net.Step(5); net.Hover(1, net.Unit(6)); net.Step(5); net.Hover(1, net.Unit(2)); net.Step(5)
    Equal(#net.Met(1), 1); Equal(net.Met(1)[1].met, 3); Equal(net.Met(1)[1].backedBy, 3)
    -- A player without a guild finds them in their tab. Recruiting allows one click to whisper.
    net.Hover(7, net.Unit(4)); net.Step(5); wanda:Slash("/ghyper", "guild"); True(Shows(wanda, "Find a Guild")); True(Shows(wanda, "Silver Hand")); True(Shows(wanda, "1 of 2 (50%)")); True(Shows(wanda, "Only one report so far")); True(not wanda:Button("Whisper"))
    True(not Shows(wanda, "The Hunt")); True(not Shows(wanda, "Hunt")); wanda:HoverAll(Frame(wanda)); for _, label in ipairs(wanda:VisibleText(Frame(wanda))) do CheckWording(label, "finder") end
    Equal(#net.Met(4), 1, "Wanda has no guild to tell about")
    net.worlds[5].units.player.guild = "Silver Hand"; uther.roster = { "Uther Light", "Tirion Ford", "Mora Gray", "Thrall Stone" }
    for i = 5, 6 do net.worlds[i].roster = uther.roster end
    local fourth = net.worlds[3]; fourth.units.player.guild = "Silver Hand"; fourth.roster = uther.roster; DB(fourth).config.shareGuild = true; net.Step(150)
    net.worlds[5].summaries.SetRecruiting(true); True(ChatHas(net.worlds[5], "Only the guild master can do that."))
    uther:Slash("/ghyper", "guild"); Click(uther, "Leaderboard"); Click(uther, "Reports"); Click(uther, "Settings"); for _, widget in ipairs(uther.widgets) do if widget.kind == "CheckButton" and widget:IsVisible() then widget:Click() end end; net.Step(8)
    True(ChatHas(uther, "now shown as recruiting")); True(net.worlds[6].repo.Board().IsRecruiting())
    net.Step(700); net.Hover(7, net.Unit(6)); net.Step(5); True(Shows(wanda, "Recruiting")); Click(wanda, "Whisper Mora Gray"); Equal(wanda.whispers[1], "Mora Gray"); Equal(#wanda.whispers, 1)
    -- Sorting, gray after 30 days, gone after 90.
    for _, order in ipairs({ "Active members", "Rallies avenged", "Rewards paid", "Name", "Last met" }) do Click(wanda, "Sort by:"); Click(wanda, order); True(Shows(wanda, "Silver Hand")) end
    wanda.now = wanda.now + 31 * 86400; wanda:Slash("/ghyper", "guild"); wanda:Slash("/ghyper", "guild"); True(Shows(wanda, "more than 30 days old")); True(not wanda:Button("Whisper")); wanda.now = wanda.now + 60 * 86400; Equal(#net.Met(7), 0)
    for _, world in ipairs(net.worlds) do NoErrors(world); for _, message in ipairs(world.chat) do CheckWording(message, "chat") end end
end)

Test("met guilds: lies, nonsense, limits, settings and broken data", function()
    local net = MeetNet(); local hero, uther = net.worlds[1], net.worlds[4]
    local function Receive(text, channel, sender) hero:Fire("CHAT_MSG_ADDON", "GrudgeHyper", (text:gsub("~", "\t")), channel or "WHISPER", sender or "Uther Light", "", 0, 0, "", 0) end
    local good = "1~GUILD~Silver Hand~9~1~2~0~0~0~0"
    Receive(good); Equal(#net.Met(1), 0, "never seen"); hero.units.target = net.Unit(4); hero:Fire("PLAYER_TARGET_CHANGED")
    for _, text in ipairs({ "1~GUILD", "1~GUILD~Other Guild~9~1~2~0~0~0~0", "1~GUILD~Silver Hand~0~1~2~0~0~0~0", "1~GUILD~Silver Hand~9~3~2~0~0~0~0", "1~GUILD~Silver Hand~9~1~2~5~5~9~0", "1~GUILD~Silver Hand~9~1~2~0~0~0~2",
        "1~GUILD~Silver Hand~99999~1~2~0~0~0~0", "1~GUILD~Silver Hand~9~1~2", "1~GUILD~~9~1~2~0~0~0~0" }) do Receive(text) end
    Receive(good, "GUILD"); Equal(#net.Met(1), 0)
    Receive(good); Equal(#net.Met(1), 1)
    -- Different numbers do not back each other.
    hero.units.target = net.Unit(5); hero:Fire("PLAYER_TARGET_CHANGED"); Receive("1~GUILD~Silver Hand~90~1~2~0~0~0~0", nil, "Tirion Ford"); Equal(net.Met(1)[1].met, 2); Equal(net.Met(1)[1].backedBy, 1)
    -- 200 guilds, the oldest goes first. 20 members.
    local store = Server(hero).encounteredGuilds; local summary = store["Silver Hand"].members["uther-light"].summary
    for i = 1, 205 do store["Guild " .. i] = { at = hero.now - 1000 - i, members = { x = { name = "X", at = hero.now - 1000 - i, summary = summary } } } end
    for i = 1, 30 do store["Silver Hand"].members["m" .. i] = { name = "M" .. i, at = hero.now - 5000, summary = summary } end
    Receive(good); Equal(#net.Met(1), 200); Equal(store["Guild 205"], nil); True(store["Guild 1"]); Equal(hero.ns.Util.Count(store["Silver Hand"].members), 20); True(store["Silver Hand"].members["uther-light"])
    -- Broken saved data.
    Server(hero).encounteredGuilds = { a = 1, b = { members = 5 }, c = { members = { x = { name = 5 } } }, [7] = {}, ["Good One"] = { at = "x", members = { x = { name = "X", at = hero.now, summary = summary }, y = { name = "Y", at = hero.now, summary = { active = -1 } } } } }
    Equal(#net.Met(1), 1); Equal(net.Met(1)[1].met, 1); Server(hero).encounteredGuilds = "x"; Equal(#net.Met(1), 0)
    -- Without guild sharing nothing is told; without profile sharing nothing is received either.
    local function Told(world) for _, message in ipairs(world.outbox) do if message.text:find("\tGUILD\t") then return true end end return false end
    uther.outbox = {}; DB(uther).config.shareGuild = false; net.Hover(2, net.Unit(4)); net.Step(5); True(not Told(uther)); Equal(#net.Met(2), 0)
    DB(hero).config.shareProfile = false; Server(hero).encounteredGuilds = {}; hero.units.target = net.Unit(4); hero:Fire("PLAYER_TARGET_CHANGED"); Receive(good); Equal(#net.Met(1), 0)
    hero:Slash("/ghyper", "guild"); Click(hero, "Guild Scout"); Click(hero, "Look for Guilds Nearby"); True(ChatHas(hero, "Turn on profile sharing in Settings first."))
    for _, world in ipairs(net.worlds) do NoErrors(world) end
end)

Test("met guilds: looking around asks everybody nearby once", function()
    local net = WithoutKindred(MeetNet()); local wanda = net.worlds[7]
    for i = 1, 6 do wanda.units["nameplate" .. i] = net.Unit(i) end
    wanda.units.nameplate7 = Enemy("Gank"); wanda.units.nameplate8 = { name = "Guard", player = false }; wanda.units.party1 = net.Unit(1)
    wanda:Slash("/ghyper", "guild"); True(Shows(wanda, "No guilds yet.") and Shows(wanda, "because their members use GrudgeHyper")); local sent = #wanda.outbox; Click(wanda, "Look for Guilds Nearby"); True(Shows(wanda, "Looking... 30s")); True(not wanda:Button("Looking..."):Click(), "off")
    net.Step(10); True(Shows(wanda, "Looking... 20s"), "counts down"); net.Step(25); True(Shows(wanda, "Look for Guilds Nearby"), "ready again")
    Equal(#wanda.outbox - sent, 6); True(ChatHas(wanda, "Asked 6 players nearby.")); Equal(#net.Met(7), 2); True(Shows(wanda, "Blood Oath")); True(Shows(wanda, "3 members reported about the same this week."))
    Click(wanda, "Look for Guilds Nearby"); net.Step(35); Equal(#wanda.outbox - sent, 6, "not again"); True(ChatHas(wanda, "Nobody new is close enough."))
    wanda.units.player.combat = true; wanda.env.UnitAffectingCombat = function() return true end; Click(wanda, "Look for Guilds Nearby"); True(ChatHas(wanda, "during combat"))
    -- Secret names and missing functions.
    local hero = net.worlds[1]; hero.units.nameplate1 = { name = Mock.Secret(), realm = Mock.Secret(), guild = Mock.Secret(), faction = Mock.Secret(), guid = Mock.Secret() }; hero.env.ChatFrameUtil = nil
    hero.summaries.Scan(); net.Step(35); hero.summaries.Contact({ contact = "Jaina Frost" }); True(ChatHas(hero, "You can whisper Jaina Frost yourself."))
    for _, world in ipairs(net.worlds) do NoErrors(world); for _, message in ipairs(world.chat) do CheckWording(message, "chat") end end
end)

Test("met guilds: finished calls are counted by every member, and the page with guilds", function()
    local net = AssistNet(); local foe = Enemy("Gank"); net.Call(foe); Click(net.worlds[2], "I'm Coming"); net.Step(3); net.Kill(2, foe); net.Step(15)
    for i = 1, 5 do local own = net.worlds[i].summaries.Own(); Equal(own.finished, 1); Equal(own.avenged, 1); Equal(own.active, 5) end
    net.Step(600); net.Call(Enemy("Other")); Click(net.worlds[1], "Cancel Call"); net.Step(5); Equal(net.worlds[3].summaries.Own().finished, 1, "canceled")
    net.Step(600); net.Call(Enemy("Third")); net.Step(1215); Equal(net.worlds[3].summaries.Own().finished, 2); Equal(net.worlds[3].summaries.Own().avenged, 1)
    net.Finish()
    local world = Filled(); world:Slash("/ghyper", "guild"); Click(world, "Guild Scout"); world:Advance(1); True(Shows(world, "Silver Vanguard"))
    for _, name in ipairs({ "Silver Vanguard", "Ashen Covenant", "Northgate Wardens", "Last Light" }) do Click(world, name); world:HoverAll(Frame(world)); for _, label in ipairs(world:VisibleText(Frame(world))) do CheckWording(label, "guilds page") end end
    for _, message in ipairs(world.chat) do CheckWording(message, "chat") end
    NoErrors(world)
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
            local isMessenger = file == "Platform/AddonMessages.lua" and (word == "C_ChatInfo" or word == "SendAddonMessage")
            True(isMessenger or not source:find(word, 1, true), file .. " uses " .. word)
        end
    end
end)

-- Kindred: everybody is on map 10 and layer 7, and nobody has a guild. Ann, Bob and Cid see each other when told to.
local function KinNet(names)
    local net = Network(names or { "Ann Dawn", "Bob Frost", "Cid Stone" })
    for i, world in ipairs(net.worlds) do
        world.units.player.guild = nil
        world.place = { 10, 0.4 + i / 100, 0.5 }
        net.Layer = function(j, layer)
            net.worlds[j].units.nameplate9 = layer and { name = "Wolf", player = false, guid = "Creature-0-5251-0-" .. layer .. "-69-00001A2B3C" } or nil
        end
        net.Layer(i, 7)
    end
    function net.See(i, j) net.worlds[i].units.nameplate1 = j and net.Unit(j) or nil end
    function net.Names(i)
        local list = {}
        for _, entry in ipairs(net.worlds[i].kindred.List()) do list[#list + 1] = entry.name end
        table.sort(list)
        return table.concat(list, ", ")
    end
    function net.Die(i, unit)
        local world = net.worlds[i]
        Target(world, unit)
        world.recap = { { sourceName = unit.name .. " " .. unit.realm, spellName = "Ambush", amount = 900 } }
        world:Fire("PLAYER_DEAD"); net.Step(5)
    end
    function net.Sent(i, kind)
        local n = 0
        for _, message in ipairs(net.worlds[i].outbox) do
            if message.text:find("^1\t" .. kind .. "\t?") then
                Equal(message.channel, "WHISPER", "only whispers")
                if message.text:match("^1\t(%u+)") == kind then n = n + 1 end
            end
        end
        return n
    end
    function net.Window(i) local frame = net.worlds[i].env.GrudgeHyperKindredFrame; return frame and frame:IsVisible() and frame or nil end
    function net.Finish()
        for _, world in ipairs(net.worlds) do
            NoErrors(world)
            for _, message in ipairs(world.chat) do CheckWording(message, "chat") end
        end
    end
    return net
end
local GANK = Enemy("Gank")

Test("kindred: meeting, warning and forgetting", function()
    local net = KinNet(); local ann, bob, cid = net.worlds[1], net.worlds[2], net.worlds[3]
    net.See(1, 2); net.Step(12); Equal(net.Names(1), "Bob Frost"); Equal(net.Names(2), "Ann Dawn", "both sides"); Equal(net.Names(3), "")
    net.Step(120); Equal(net.Sent(1, "KIN"), 1, "asked once"); Equal(net.Sent(2, "KIN"), 1, "answered once")
    ann:Slash("/ghyper", "kindred"); True(Shows(ann, "Bob Frost")); True(Shows(ann, "1 of 15"))
    net.Die(1, GANK); Equal(net.Sent(1, "WARN"), 1); Equal(net.Sent(3, "WARN"), 0)
    True(ChatHas(ann, "1 Kindred nearby is being warned about your killer.")); True(ChatHas(bob, "Ann Dawn was killed by |cffffc864Gank Razor|r, Level 60 Rogue in Duskwood."), bob.chat[#bob.chat])
    True(net.Window(2), "window"); True(not ChatHas(cid, "Gank"))
    local warning = bob.kindred.Active()[1]; Equal(warning.position.x, 410)
    bob:Slash("/ghyper", "kindred"); True(Shows(bob, "Ann Dawn")); True(Shows(bob, "Died in Duskwood (41.0, 50.0)")); Equal(#bob.kindred.Active(), 1)
    net.Step(31); True(not net.Window(2), "closes by itself")
    net.Die(1, GANK); Equal(net.Sent(1, "WARN"), 1, "once in five minutes"); net.Step(300); Equal(#bob.kindred.Active(), 0); net.Die(1, GANK); Equal(net.Sent(1, "WARN"), 2); Equal(#bob.kindred.Warnings(), 2)
    net.See(1, nil); net.Step(3700); Equal(net.Names(1), "", "an hour later"); Equal(net.Names(2), "")
    net.Finish()
end)

-- The visible emblem above a nameplate, or nil.
local function PlateIcon(world, n)
    for _, icon in ipairs(world.plates["nameplate" .. n].children) do if icon:IsVisible() then return icon.children[1].texture, icon.width end end
end
local function Listed(world, name)
    local frame, list = world.env["GrudgeHyper" .. name], {}
    if not frame or not frame:IsVisible() then return "" end
    for _, text in ipairs(world:VisibleText(frame)) do list[#list + 1] = text end
    return table.concat(list, " / ")
end

Test("encounters: enemies are also noticed by their nameplate", function()
    local world = New(); local foe = Enemy("Foe", { level = 58 })
    local function Entry(name) return DB(world).manualHistory[name .. "-razor"] end
    local Plate = world.Plate
    Plate(1, foe); Plate(2, Enemy("Pal", { faction = "Alliance", enemy = false }))
    Equal(Entry("foe").lastSource, "Nameplate"); Equal(Entry("foe").level, 58); Equal(Entry("pal"), nil, "own faction")
    world:Slash("/ghyper", "history"); True(Shows(world, "Foe-Razor") and Shows(world, "nameplate"), "listed")
    world:Advance(20); True(world.now - Entry("foe").lastSeen <= 5, "still in view"); world:Advance(900); True(Entry("foe"), "kept while in view")
    -- What the user did himself says more than a nameplate.
    Target(world, foe); Equal(Entry("foe").lastSource, "Manual Target"); world:Advance(60); Equal(Entry("foe").lastSource, "Manual Target")
    -- The rows keep their place while the mouse is over one of them.
    HoverEnemy(world, "Foe-Razor"); True(world:Button("Add to Grudge"), "button"); True(not Shows(world, "targeted") and not Shows(world, "0K / 0D"), "texts on the right are hidden")
    world:Advance(1); Plate(3, Enemy("New")); world:Advance(1)
    True(world.over.name:GetText():find("Foe-Razor", 1, true), "same row"); True(Shows(world, "New-Razor")); world.over = nil; NoErrors(world)
    -- A crowd: the death keeps the targeted enemy and the ten seen last.
    Plate(1, nil); Target(world, nil)
    for i = 1, 14 do Plate(10 + i, Enemy("Crowd" .. string.char(64 + i))) end
    world:Advance(1); Die(world, {}); Equal(#Server(world).deaths[1].players, 11)
    Bookmark(world, "deaths"); True(Shows(world, "Foe-Razor") and Shows(world, "Evidence: targeted"), "targeted first"); NoErrors(world)
    world.inInstance = true; Plate(30, { name = Mock.Secret(), realm = Mock.Secret(), guid = Mock.Secret(), player = true, enemy = true }); world:Advance(6); NoErrors(world)
end)

Test("nearby: alert once, icon on the nameplate, no alert for enemies already in view", function()
    local world = New(); local Assets, foe = world.ns.Assets, Enemy("Stabby")
    world.Plate(1, foe); world.Plate(2, Enemy("Other")); world.Plate(3, { name = "Wolf", player = false, guid = "Creature-0-1-0-7-69-0001" }); world:Advance(6)
    Equal(PlateIcon(world, 1), nil); Equal(Listed(world, "NearbyFrame"), "")
    Target(world, foe); world:Slash("/grudge", "x"); world:Advance(1); Equal(PlateIcon(world, 1), Assets.TB_EMBLEM_GRUDGE); Equal(PlateIcon(world, 2), nil); Equal(Listed(world, "NearbyFrame"), "", "in view already")
    world.Plate(1, nil); Equal(PlateIcon(world, 1), nil); world.Plate(1, foe); Equal(PlateIcon(world, 1), Assets.TB_EMBLEM_GRUDGE); Equal(Listed(world, "NearbyFrame"), "", "just added")
    world.Plate(1, nil); Target(world, nil); world:Advance(301); local sounds, chat = #world.sounds, #world.chat
    world.Plate(4, foe); local shown = Listed(world, "NearbyFrame"); True(shown:find("Enemy Nearby", 1, true), shown); True(shown:find("Stabby Razor", 1, true), shown); Equal(#world.sounds, sounds + 1)
    Target(world, foe); Equal(#world.chat, chat, "targeting right after it is quiet"); Equal(#world.sounds, sounds + 1)
    world:Advance(13); Equal(Listed(world, "NearbyFrame"), "", "closes by itself"); world.Plate(4, nil); world.Plate(4, foe); Equal(Listed(world, "NearbyFrame"), "", "once in five minutes")
    -- A Blood Debt alone gets an icon but no alert.
    Target(world, world.units.nameplate2); Die(world, { { sourceName = "Other Razor", amount = 9 } }); Target(world, nil); world:Advance(301); world.Plate(2, nil); world.Plate(2, Enemy("Other")); Equal(PlateIcon(world, 2), Assets.TB_EMBLEM_WANTED); Equal(Listed(world, "NearbyFrame"), "")
    -- Hidden names, dead enemies, battlegrounds and the settings.
    world.Plate(4, nil); world:Advance(301); world.Plate(4, Enemy("Stabby", { secret = true })); Equal(PlateIcon(world, 4), nil); Equal(Listed(world, "NearbyFrame"), "")
    world.Plate(4, Enemy("Stabby", { dead = true })); Equal(Listed(world, "NearbyFrame"), "", "dead")
    world.instance = { true, "pvp" }; world.Plate(4, foe); Equal(Listed(world, "NearbyFrame"), "", "battleground"); world.instance = { false, "none" }
    DB(world).config.nameplateIcons = false; DB(world).config.nearbyAlert = false; world.Plate(4, foe); Equal(PlateIcon(world, 4), nil); Equal(Listed(world, "NearbyFrame"), "")
    DB(world).config.nameplateIcons = true; world:Slash("/ghyper", ""); Bookmark(world, "config"); Click(world, "Nearby Enemies"); world.env.GrudgeHyperNameplateIconSizeSlider:SetValue(200); local _, size = PlateIcon(world, 4); Equal(size, 60)
    NoErrors(world)
end)

Test("edit mode: four groups with examples, dragged, saved, put back and heard", function()
    local world = New(function(w) w.env.UIParent.width, w.env.UIParent.height = 1000, 800 end)
    local groups, env = world.groups, world.env; Equal(#groups.List(), 4)
    local FRAMES = { "AssistFrame", "PactFrame", "RewardFrame", "KillerFrame", "Toast", "KindredFrame", "NearbyFrame", "CorpseFrame", "KillBanner" }
    local function AreShown(isShown) for _, name in ipairs(FRAMES) do local frame = env["GrudgeHyper" .. name]; Equal(frame ~= nil and frame:IsVisible(), isShown, name) end end
    world:Slash("/ghyper", ""); Bookmark(world, "config"); Click(world, "Notifications"); Click(world, "Open Edit Mode")
    True(not Frame(world):IsVisible()); True(env.GrudgeHyperEditMode:IsVisible()); CheckWording(table.concat(world:VisibleText(env.UIParent), " "):gsub("|", ""), "edit mode"); AreShown(true)
    for i, group in ipairs(groups.List()) do
        Equal(#group.examples, ({ 4, 3, 1, 1 })[i]); local cover, text = Hovered(world, group.label); CheckWording(text, "tooltip")
        for _, example in ipairs(group.examples) do world.sounds = {}; cover:Click(); True(#world.sounds >= 1, "sound of " .. example.label) end
        cover:Run("OnDragStart"); groups.Anchor(group.id).place = { 300, 700 }; cover:Run("OnDragStop"); local x, y = groups.Place(group.id); Equal(x, -200); Equal(y, -100)
    end
    world:Advance(30); AreShown(true)
    local cover = Hovered(world, "Needs Your Answer"); groups.Anchor("action").place = { 505, 700 }; cover:Run("OnDragStop"); Equal((groups.Place("action")), 0, "snaps to the middle")
    cover:Click("RightButton"); Equal(select(2, groups.Place("action")), -150, "put back"); Equal(DB(world).noticePlaces.action, nil); Equal(DB(world).noticePlaces.warning.x, -200)
    -- An alert that comes meanwhile is shown at the end.
    world.toast.Show("Came meanwhile", "text"); Click(world, "Done"); True(Frame(world):IsVisible(), "back to the settings"); True(Listed(world, "Toast"):find("Came meanwhile", 1, true)); Equal(Listed(world, "AssistFrame"), ""); True(not env.GrudgeHyperKillBanner:IsVisible())
    world:Slash("/ghyper", "edit"); Click(world, "Reset All"); Equal(next(DB(world).noticePlaces), nil); env.GrudgeHyperEditMode:Hide(); Equal(Listed(world, "KindredFrame"), "", "Escape")
    DB(world).noticePlaces = { action = "x", banner = { x = "a" } }; Equal(select(2, groups.Place("action")), -150); Equal(select(2, groups.Place("banner")), -46); DB(world).noticePlaces = 5; groups.Place("banner")
    NoErrors(world)
    -- Together with the game's own Edit Mode.
    local events = {}; world = New(function(w) w.env.EventRegistry = { RegisterCallback = function(_, event, fn) events[event] = fn end } end)
    events["EditMode.Enter"](); True(world.env.GrudgeHyperNearbyFrame:IsVisible()); Equal(world.env.GrudgeHyperEditMode, nil); events["EditMode.Exit"](); True(not world.env.GrudgeHyperNearbyFrame:IsVisible()); NoErrors(world)
end)

Test("notifications: a new one goes below the others, they close up, and too many wait", function()
    local world = New(function(w) w.env.UIParent.width, w.env.UIParent.height = 1000, 800 end); local groups = world.groups
    local function Item(height, isForced)
        local item = { group = "action", isForced = isForced, admitted = 0 }
        function item.Height() return height end
        function item.Move(offset) item.at = offset end
        function item.Admit() item.admitted = item.admitted + 1 end
        return item
    end
    local a, b, c, d, late, later = Item(58), Item(92), Item(58), Item(58), Item(58), Item(58)
    True(groups.Enter(a)); True(groups.Enter(b)); True(groups.Enter(c)); True(groups.Enter(d)); Equal(a.at, 0); Equal(b.at, -66); Equal(c.at, -166); Equal(d.at, -232)
    True(not groups.Enter(late), "full"); True(not groups.Enter(later)); True(not groups.Enter(late), "asks again"); True(Listed(world, "ActionNotices"):find("+2 more", 1, true))
    groups.Leave(a); Equal(late.admitted, 1, "first come, first served"); Equal(later.admitted, 0); Equal(late.at, -232 + 0, "at the end"); True(b.at == -66, "slides, it doesn't jump"); world:Advance(3); Equal(b.at, 0); Equal(c.at, -100); Equal(d.at, -166)
    groups.Leave(later); Equal(Listed(world, "ActionNotices"), ""); True(groups.Enter(Item(20, true)), "never waits")
    -- In the lower half of the screen the column grows upwards.
    groups.Leave(b); groups.Leave(c); DB(world).noticePlaces = { warning = { x = 0, y = -600 } }
    local low, high = Item(58), Item(40); low.group, high.group = "warning", "warning"; groups.Enter(low); groups.Enter(high); Equal(low.at, 0); Equal(high.at, 48); NoErrors(world)
end)

Test("notifications: warnings below each other, achievements and banners one by one", function()
    local world = New(); local env = world.env
    local function Popups() local list = {}; for i = 1, 12 do local text = Listed(world, "Toast" .. (i > 1 and i or "")); if text ~= "" then list[#list + 1] = text:match("Title %d+") end end; return table.concat(list, ",") end
    for i = 1, 3 do world.toast.Show("Title " .. i, "text", nil, "achievement") end
    local heard = #world.sounds; Equal(Popups(), "Title 1"); Equal(Listed(world, "PopupNotices"), "", "no number"); world:Advance(4); Equal(Popups(), "Title 1"); world:Advance(1); Equal(Popups(), "Title 2"); True(#world.sounds > heard, "each with its sound"); world.toast.Show("Title 4", "text")
    world:Advance(4); Equal(Popups(), "Title 3"); world:Advance(5); Equal(Popups(), "Title 4"); world:Advance(5); Equal(Popups(), "")
    for i = 1, 14 do world.toast.Show("Title " .. i, "text") end; Equal(env.GrudgeHyperToast11, nil, "not more than ten"); world:Advance(42); Equal(Popups(), "Title 10"); world:Advance(6); Equal(Popups(), "")
    -- Each banner is shown to its end before the next one.
    for _, name in ipairs({ "Ann", "Bob", "Cid" }) do Target(world, Enemy(name)); world:Slash("/grudge", "x"); HonorKill(world, name .. "-Razor") end; local banner, seen = env.GrudgeHyperKillBanner, {}
    for _ = 1, 100 do world:Advance(0.25); local title = banner:IsVisible() and table.concat(world:VisibleText(banner), " "):match("(%a+)[ %-]Razor"); if title and seen[#seen] ~= title then seen[#seen + 1] = title end; if title then seen[title] = (seen[title] or 0) + 1 end end
    Equal(#seen, 3, table.concat(seen, ",")); for _, title in ipairs(seen) do True(seen[title] >= 12, title .. " " .. seen[title]) end; True(not banner:IsVisible()); world = New(); env = world.env
    local function Warn(caller, enemy) world.kindredWindow.Show({ caller = caller, enemy = enemy, class = "ROGUE", level = 60, others = 0, zone = "Duskwood", at = world.now }) end
    Warn("Mira Dawn", "Foe One"); world:Advance(2); Warn("Sel Ash", "Foe Two"); True(Listed(world, "KindredFrame"):find("Foe One", 1, true)); True(Listed(world, "KindredFrame2"):find("Foe Two", 1, true))
    Warn("Mira Dawn", "Foe Three"); True(Listed(world, "KindredFrame"):find("Foe Three", 1, true), "the same player keeps the card"); Equal(env.GrudgeHyperKindredFrame3, nil)
    world:Advance(25); Equal(Listed(world, "KindredFrame"), ""); Equal(Listed(world, "KindredFrame2"), ""); NoErrors(world)
end)

Test("notifications: many different ones at once, the offer to rally never waits", function()
    local world = Filled(); world:Fire("PLAYER_ENTERING_WORLD"); world:Advance(15); True(Listed(world, "RewardFrame") ~= "", "RewardFrame"); local at = math.floor(world.now)
    for i, name in ipairs({ "Mira Dawnfield", "Torvald Ironhand", "Selene Ashwood", "Corin Blackwell" }) do Hear(world, name, "GUILD", "CALL", at, "Foe Number" .. ("abcd"):sub(i, i), "ROGUE", 60, 0, "Duskwood", world.ns.AssistCall.PositionFields({ mapId = 10, x = 400, y = 500 })) end; world:Advance(1)
    for _, name in ipairs({ "AssistFrame", "AssistFrame2", "AssistFrame3" }) do True(Listed(world, name) ~= "", name) end
    Equal(Listed(world, "AssistFrame4"), "", "a fifth answer waits"); True(Listed(world, "ActionNotices"):find("+1 more", 1, true)); Click(world, "Hide"); world:Advance(2); True(not Listed(world, "ActionNotices"):find("more", 1, true), "has room now")
    NoErrors(world); world = New()
    local notice = world.notices.Create({ group = "action", label = "Test", frameName = "TestFrame", Sample = function() end }); local function Show(id, isFirst) notice.Show({ id = id, key = id, rgb = { 1, 1, 1 }, title = "Card " .. id, isFirst = isFirst }) end
    for i = 1, 5 do Show(i) end; True(Listed(world, "TestFrame4"):find("Card 4", 1, true)); Equal(Listed(world, "TestFrame5"), "", "waits"); True(Listed(world, "ActionNotices"):find("+1 more", 1, true)); Show(6, true); True(Listed(world, "TestFrame6"):find("Card 6", 1, true))
    notice.Hide(1); Equal(Listed(world, "TestFrame5"), "", "still full"); notice.Hide(6); True(Listed(world, "TestFrame5"):find("Card 5", 1, true), "gets its turn"); Equal(notice.Count(), 4); NoErrors(world)
end)

Test("assistance: two rallies at once, the hide button, and buttons that glow", function()
    local net = AssistNet(); local hero, thrall, jaina = net.worlds[1], net.worlds[3], net.worlds[2]
    local function Glows(world, label) local button = world:Button(label); True(button, label); return button.glow ~= nil and button.glow:IsShown() and button.glow.pulse.playing == true end
    net.Rested(); net.KillPlayer(1, Enemy("Gank")); True(Glows(hero, "Rally Now")); True(not Glows(hero, "Hide")); Click(hero, "Rally Now"); net.Step(3)
    net.KillPlayer(3, Enemy("Brute")); Click(thrall, "Rally Now"); net.Step(3)
    True(Listed(jaina, "AssistFrame"):find("Hero Dawn Needs Help", 1, true)); True(Listed(jaina, "AssistFrame2"):find("Thrall Stone Needs Help", 1, true)); True(Glows(jaina, "I'm Coming"))
    -- While helping one, the others step back, and return afterwards.
    Click(jaina, "I'm Coming"); net.Step(2); True(Listed(jaina, "AssistFrame"):find("Helping Hero Dawn", 1, true)); Equal(Listed(jaina, "AssistFrame2"), ""); True(Glows(jaina, "Ask to Join")); True(not Glows(jaina, "Stop Helping"))
    True(Glows(hero, "Invite Jaina")); True(not Glows(hero, "Cancel Call")); Click(jaina, "Stop Helping"); net.Step(2); True(Listed(jaina, "AssistFrame2"):find("Thrall Stone Needs Help", 1, true))
    Click(jaina, "Hide"); net.Step(3); Equal((Listed(jaina, "AssistFrame") ~= "" and 1 or 0) + (Listed(jaina, "AssistFrame2") ~= "" and 1 or 0), 1, "only that one"); Click(jaina, "Hide"); net.Step(3); True(not net.Window(2)); Equal(#jaina.assist.Calls(), 2, "still on the page")
    net.Finish()
end)

Test("notifications: quiet in combat, stand-in sounds, mouse holds a card open", function()
    local world = New(); world.combat = true
    Hear(world, "Mira Dawnfield", "WHISPER", "PACTINV", "1-1", "M", 5, "PRIEST"); True(not (world.env.GrudgeHyperPactFrame and world.env.GrudgeHyperPactFrame:IsVisible()), "waits"); Equal(#world.sounds, 0)
    world.combat = false; world:Advance(3); True(world.env.GrudgeHyperPactFrame:IsVisible()); Equal(world.sounds[#world.sounds], "PactInvitation.ogg"); Click(world, "Decline")
    world.combat = true; world.kindredWindow.Show({ caller = "Mira Dawn", enemy = "Foe One", class = "ROGUE", level = 60, others = 0, zone = "Duskwood", at = world.now }); world:Advance(1); local card = world.env.GrudgeHyperKindredFrame; True(card:IsVisible(), "urgent")
    world.over = card; world:Advance(40); True(card:IsVisible(), "held open"); world.over = nil; world:Advance(21); True(not card:IsVisible())
    world.combat = false; world.env.PlaySoundFile = function() return false end; world.sounds = {}
    for id, sound in pairs(world.ns.ALERT_SOUNDS) do if sound.fallbackId then world.soundPlayer.Alert(id); Equal(world.sounds[#world.sounds], sound.kitKey == "PVP_ENTERQUEUE" and 8458 or sound.fallbackId) end end
    NoErrors(world)
end)

Test("nearby: names that load late, and the example", function()
    local world = New(function(w) w.env.UNKNOWNOBJECT = "Unknown" end); local foe = Enemy("Stabby")
    Target(world, foe); world:Slash("/grudge", "x"); Target(world, nil); world:Advance(301)
    local late = Enemy("Unknown"); late.realm = nil; world.Plate(1, late); Equal(Listed(world, "NearbyFrame"), ""); world.units.nameplate1 = foe; world:Advance(6); True(Listed(world, "NearbyFrame"):find("Stabby Razor", 1, true)); world:Advance(15)
    world.Plate(2, { name = "Wolf", player = false }); world:Slash("/ghyper", "nearby"); True(PlateIcon(world, 2), "example"); local text = Listed(world, "NearbyFrame"); True(text:find("Enemies Nearby", 1, true)); True(text:find("ARCH-NEMESIS", 1, true)); CheckWording(text, "window")
    world:Advance(16); Equal(PlateIcon(world, 2), nil); True(PlateIcon(world, 1)); Equal(Listed(world, "NearbyFrame"), "")
    world.Plate(1, nil); world.Plate(2, nil); world:Slash("/ghyper", "nearby"); True(ChatHas(world, "No nameplates on screen")); NoErrors(world)
end)

Test("corpse: own sightings, reports of Kindred, distance and coming back to life", function()
    local net = KinNet(); local ann, bob = net.worlds[1], net.worlds[2]
    ann.place, bob.place = { 10, 0.4, 0.5 }, { 10, 0.405, 0.5 }; net.See(1, 2); net.Step(12)
    ann.dead = true; ann.Plate(3, Enemy("Buddy")); net.Die(1, GANK); Equal(Listed(ann, "CorpseFrame"), "", "not released yet"); Equal(net.Sent(1, "WARN"), 1)
    ann.Plate(3, nil); ann.ghost, ann.place = true, { 10, 0.8, 0.8 }; net.Step(6); True(Listed(ann, "CorpseFrame"):find("Buddy Razor", 1, true), "own sighting"); True(Listed(ann, "CorpseFrame"):find("by you", 1, true))
    ann.Plate(3, Enemy("Faraway")); True(not Listed(ann, "CorpseFrame"):find("Faraway", 1, true), "at the graveyard")
    local function Warnings() return select(2, table.concat(ann.sounds, ","):gsub("CorpseWarning", "")) end
    local sounds = Warnings(); bob.Plate(1, GANK); net.Step(3); Equal(net.Sent(2, "KINSAW"), 1); True(Listed(ann, "CorpseFrame"):find("Gank Razor", 1, true)); True(Listed(ann, "CorpseFrame"):find("by Bob Frost", 1, true)); Equal(Warnings(), sounds + 1); CheckWording(Listed(ann, "CorpseFrame"), "window")
    net.Step(30); True(net.Sent(2, "KINSAW") <= 3, "every 20 seconds"); Equal(Warnings(), sounds + 1, "one sound")
    local sent = net.Sent(2, "KINSAW"); bob.place = { 10, 0.6, 0.5 }; net.Step(30); Equal(net.Sent(2, "KINSAW"), sent, "too far away")
    net.Step(130); Equal(Listed(ann, "CorpseFrame"), "", "old sightings"); bob.place = { 10, 0.405, 0.5 }; net.Step(8); True(Listed(ann, "CorpseFrame"):find("Gank", 1, true))
    ann.dead, ann.ghost = false, false; net.Step(6); Equal(Listed(ann, "CorpseFrame"), "", "alive"); net.Step(25); Equal(Listed(ann, "CorpseFrame"), "")
    net.Step(300); sent = net.Sent(2, "KINSAW"); net.Step(30); Equal(net.Sent(2, "KINSAW"), sent, "five minutes after the death")
    -- Strangers are ignored, and the window can be closed.
    ann.Plate(3, nil); bob.Plate(1, nil); ann.dead, ann.ghost = true, true; ann.place = { 10, 0.4, 0.5 }; ann:Fire("PLAYER_DEAD"); net.Step(6)
    ann:Fire("CHAT_MSG_ADDON", "GrudgeHyper", "1\tKINSAW\tSly Shade\t10\t400\t500", "WHISPER", "Some Stranger", "", 0, 0, "", 0); Equal(Listed(ann, "CorpseFrame"), "")
    ann:Fire("CHAT_MSG_ADDON", "GrudgeHyper", "1\tKINSAW\tSly Shade\t10\t400\t500", "WHISPER", "Bob Frost", "", 0, 0, "", 0); True(Listed(ann, "CorpseFrame"):find("Sly Shade", 1, true))
    for _, widget in ipairs(ann.env.GrudgeHyperCorpseFrame.children) do if widget.label == "Close" then widget:Click() end end
    net.Step(6); Equal(Listed(ann, "CorpseFrame"), "", "closed");
    net.Finish()
end)

Test("kindred: a warning from another map is dropped without telling the sender", function()
    for _, case in ipairs({ { map = 20 }, { layer = 8, shown = true }, { shown = true }, { map = false } }) do
        local net = KinNet(); local bob = net.worlds[2]
        net.See(1, 2); net.Step(12); Equal(net.Names(2), "Ann Dawn"); net.See(1, nil)
        if case.map ~= nil then bob.place = case.map and { case.map, 0.4, 0.5 } or nil end
        if case.layer then net.Layer(2, case.layer); net.Step(130) end
        local sent = #bob.outbox; net.Die(1, GANK); Equal(net.Sent(1, "WARN"), 1)
        Equal(ChatHas(bob, "Kindred warning:"), case.shown == true); Equal(net.Window(2) ~= nil, case.shown == true)
        Equal(net.Names(2), "Ann Dawn"); Equal(net.Names(1), "Bob Frost"); Equal(#bob.outbox, sent, "no answer")
        net.Finish()
    end
end)

Test("kindred: only players the user saw learn the exact place", function()
    local net = KinNet(); local ann, bob = net.worlds[1], net.worlds[2]
    ann.roster = { "Ann Dawn" } -- nobody has a guild here
    -- Ann sees Bob. Cid only asks by himself, from anywhere.
    net.See(1, 2); net.Step(12); ann:Fire("CHAT_MSG_ADDON", "GrudgeHyper", "1\tKIN\t1\tMAGE\t60", "WHISPER", "Cid Stone", "", 0, 0, "", 0); net.Step(3); Equal(net.Names(1), "Bob Frost, Cid Stone")
    net.Die(1, GANK); Equal(net.Sent(1, "WARN"), 2)
    for _, message in ipairs(ann.outbox) do
        if message.text:find("WARN", 1, true) then Equal(message.text:find("\t10\t410\t500", 1, true) ~= nil, message.target == "Bob Frost", message.target); True(message.text:find("Duskwood", 1, true)) end
    end
    net.Finish()
end)

Test("kindred: off, cities, instances, combat and enemies", function()
    local net = KinNet(); local ann, bob = net.worlds[1], net.worlds[2]
    net.See(1, 2); ann.env.IsResting = function() return true end; net.Step(30); Equal(net.Sent(1, "KIN"), 0, "city")
    ann:Slash("/ghyper", "kindred"); True(Shows(ann, "while you are in a city or an inn")); ann.env.IsResting = nil
    ann.instance = { true, "party" }; net.Step(30); Equal(net.Sent(1, "KIN"), 0, "instance"); ann.instance = { false, "none" }
    ann.combat = true; net.Step(30); Equal(net.Sent(1, "KIN"), 0, "combat"); ann.combat = false
    ann.units.nameplate1 = Enemy("Gank"); net.Step(30); Equal(net.Sent(1, "KIN"), 0, "enemy"); net.See(1, 2)
    bob.env.IsResting = function() return true end; net.Step(12); Equal(net.Sent(1, "KIN"), 1); Equal(net.Names(1) .. net.Names(2), "", "a resting player does not answer"); bob.env.IsResting = nil
    net.Step(600); Equal(net.Names(2), "Ann Dawn")
    -- Turning it off removes the player everywhere, and nothing is sent or answered any more.
    bob:Slash("/ghyper", ""); Bookmark(bob, "config"); Click(bob, "Bloodbound"); local box
    for _, widget in ipairs(bob.widgets) do if widget.kind == "CheckButton" and widget:IsVisible() and widget.scripts.OnEnter then box = widget end end
    box:Click(); net.Step(3); Equal(DB(bob).config.shareKindred, false); bob:Slash("/ghyper", "kindred"); Equal(net.Names(1) .. net.Names(2), ""); True(Shows(bob, "Kindred is off."))
    local sent = #bob.outbox; net.See(2, 1); net.Step(700); Equal(#bob.outbox, sent); Equal(net.Names(1), "")
    net.Die(2, GANK); Equal(net.Sent(2, "WARN"), 0); net.Finish()
end)

Test("kindred: full list, strangers and nonsense", function()
    local net = KinNet({ "Ann Dawn" }); local ann = net.worlds[1]
    local function Get(sender, ...) ann:Fire("CHAT_MSG_ADDON", "GrudgeHyper", table.concat({ "1", ... }, "\t"), "WHISPER", sender, "", 0, 0, "", 0) end
    local function Name(i) return "Kin " .. string.char(64 + i) .. "x" end
    Get("Sly Shade", "KIN", "0", "MAGE", "60"); Equal(net.Names(1), "", "an answer nobody asked for")
    for _, fields in ipairs({ { "KIN" }, { "KIN", "1" }, { "KIN", "1", "MAGE", "-1" }, { "KIN", "1", "MAGE", "x" }, { "KIN", "1", "MAGE", "100" }, { "KINBYE" }, { "WARN" } }) do Get("Sly Shade", unpack(fields)) end
    Get("Ann Dawn", "KIN", "1", "MAGE", "60"); Equal(net.Names(1), "")
    for i = 1, 16 do Get(Name(i), "KIN", "1", "MAGE", "60"); net.Step(1) end; Equal(#ann.kindred.List(), 15); True(not net.Names(1):find(Name(16), 1, true))
    net.Step(20); Equal(net.Sent(1, "KIN"), 15, "no answer without a place")
    -- Somebody the user sees replaces the oldest one, but only after ten minutes.
    ann.units.nameplate1 = STRANGER; net.Step(12); Equal(net.Sent(1, "KIN"), 15)
    net.Step(600); Equal(net.Sent(1, "KIN"), 16); Get("Thom Plain", "KIN", "0", "ROGUE", "9"); Equal(#ann.kindred.List(), 15); True(net.Names(1):find("Thom Plain", 1, true)); True(not net.Names(1):find(Name(1) .. ",", 1, true))
    -- Warnings: only from the list, with sound fields, and once in five minutes.
    local at = ann.now
    local function Warn(sender, change, value)
        local fields = { tostring(at), "Gank Razor", "ROGUE", "60", "0", "Duskwood", "10", "410", "500" }
        if change then fields[change] = value end
        Get(sender, "WARN", unpack(fields))
        return #ann.kindred.Warnings()
    end
    Equal(Warn("Sly Shade"), 0, "stranger")
    for i, value in pairs({ [1] = tostring(at - 500), [2] = "", [4] = "-1", [5] = "x", [7] = "ten" }) do Equal(Warn(Name(2), i, value), 0, "field " .. i) end
    Equal(Warn(Name(2)), 1); Equal(Warn(Name(2)), 1, "again"); Equal(Warn(Name(3), 6, "|cffff0000Red|r"), 2); True(not ann.kindred.Warnings()[1].zone:find("|", 1, true))
    Equal(Warn(Name(4)), 3)
    ann.instance = { true, "party" }; Equal(Warn(Name(5)), 3, "paused"); ann.instance = { false, "none" }
    net.Finish()
end)

Test("kindred page: empty, filled and after a warning", function()
    local canvas
    local world = New(function(w) w.units.player.realm = "Dawn"; w.place = { 10, 0.4, 0.5 } end); local sent = #world.outbox
    world:Slash("/ghyper", "kindred"); world:Advance(1)
    for _, text in ipairs({ "KINDRED NEARBY", "0 of 15", "Nobody yet.", "No warnings yet." }) do True(Shows(world, text), text) end
    Click(world, "Pact"); True(Shows(world, "WHAT A PACT IS")); for _, label in ipairs(world:VisibleText(Frame(world))) do CheckWording(label, "pact") end
    world:Slash("/ghyper", "net offline"); world:Advance(3); Equal(#world.outbox, sent + 1); Equal(world.outbox[#world.outbox].target, "Nobody Nowhere"); True(ChatHas(world, "The game answered: "))
    NoErrors(world)
    local net = KinNet(); local bob = net.worlds[2]; canvas = bob.env.CreateFrame("Frame"); canvas:SetSize(1000, 600)
    bob.env.WorldMapFrame = { GetCanvas = function() return canvas end, GetMapID = function() return 10 end }
    net.See(1, 2); net.Step(12); net.Die(1, GANK); local window = bob.env.GrudgeHyperKindredFrame; True(window:IsVisible())
    local text = table.concat(bob:VisibleText(window), " / "); True(text:find("Ann Dawn Was Killed", 1, true) and text:find("Gank Razor", 1, true), text); CheckWording(text, "window")
    bob:Slash("/ghyper", "kindred"); bob:Advance(1); for _, shown in ipairs({ "Ann Dawn", "1 of 15", "was killed" }) do True(Shows(bob, shown), shown) end
    local _, pin = Hovered(bob, "Ann Dawn died here"); True(pin and pin:find("Killed by", 1, true), tostring(pin))
    bob:HoverAll(Frame(bob)); for _, label in ipairs(bob:VisibleText(Frame(bob))) do CheckWording(label, "kindred") end
    Click(bob, "Dismiss"); True(not window:IsVisible()); for _, message in ipairs(bob.chat) do CheckWording(message, "chat") end
    net.Finish()
end)

-- Pacts: everybody is on map 10, nobody has a guild, and Kindred is off so that only pact messages count.
local PACT_NAMES = { "Ann Dawn", "Bob Frost", "Cid Stone", "Dan Hill", "Eve Lake" }
local function PactNet(names)
    local net = KinNet(names or PACT_NAMES)
    WithoutKindred(net)
    net.away = {}
    for i, world in ipairs(net.worlds) do
        local send = world.send
        world.send = function(text, channel, target)
            for j, name in ipairs(names or PACT_NAMES) do if name == target and (net.away[j] or net.away[i]) then return 12 end end
            return send(text, channel, target)
        end
    end
    function net.Invite(i, j)
        local world = net.worlds[i]
        Target(world, net.Unit(j)); world:Slash("/ghyper", "pact invite")
        if world.env.GrudgeHyperPactInviteName:IsVisible() then world.env.GrudgeHyperPactInviteName:SetText("Night Oath") end
        Click(world, "Invite"); world.env.GrudgeHyperPactInviteFrame:Hide(); net.Step(2)
    end
    function net.Yes(i) net.worlds[i].pact.Answer(true); net.Step(3) end
    function net.Found() net.Invite(1, 2); net.Invite(1, 3); net.Yes(2); net.Yes(3); net.Step(20) end
    function net.Add(i) net.Invite(1, i); net.Yes(i); net.Step(30) end
    --- "Ann Dawn F, Bob Frost C, ..." as one player sees it.
    function net.Roster(i)
        local list = {}
        for _, member in ipairs(net.worlds[i].pact.Members()) do list[#list + 1] = member.name .. " " .. member.role end
        return table.concat(list, ", ")
    end
    --- Everybody given sees the same members and the same targets. Returns the members.
    function net.Same(...)
        local first, targets
        for _, i in ipairs({ ... }) do
            local list = {}
            for _, target in ipairs(net.worlds[i].pactTargets.List()) do list[#list + 1] = target.enemy .. "/" .. target.by .. "/" .. target.reason end
            local text = table.concat(list, ", ")
            first, targets = first or net.Roster(i), targets or text
            Equal(net.Roster(i), first, "members for " .. i); Equal(text, targets, "targets for " .. i)
        end
        return first, targets
    end
    function net.Name(i, enemy, reason, slot) return net.worlds[i].pactTargets.Name({ name = enemy, class = "ROGUE", level = 60 }, reason, slot) end
    --- The player logs in again: a new world with the saved data of the old one.
    function net.Relog(i)
        local old = net.worlds[i]
        local world = New(function(w)
            w.units.player, w.now, w.place = old.units.player, old.now, old.place
            w.env.GrudgeHyperDB = DB(old)
        end)
        world.send, net.worlds[i], net.worlds[(names or PACT_NAMES)[i]], net.away[i] = old.send, world, world, nil
        return world
    end
    return net
end

Test("pact: founding needs both co-founders", function()
    local net = PactNet(); local ann, bob, cid, dan = net.worlds[1], net.worlds[2], net.worlds[3], net.worlds[4]
    ann:Slash("/ghyper", "pact"); True(Shows(ann, "FOUND YOUR PACT")); Target(ann, Enemy("Gank")); ann:Slash("/ghyper", "pact invite"); Equal(ann.env.GrudgeHyperPactInvitePlayer:GetText(), "", "no enemies"); ann.env.GrudgeHyperPactInviteFrame:Hide()
    net.Invite(1, 2); True(bob.env.GrudgeHyperPactFrame:IsVisible()); True(ChatHas(bob, "Ann Dawn asks you to found a pact together.")); True(Shows(ann, "Bob Frost")); True(Shows(ann, "Asked..."))
    Click(bob, "Accept"); net.Step(3); True(Shows(ann, "Accepted")); True(not ann.pact.Has(), "two are not enough"); True(not bob.env.GrudgeHyperPactFrame:IsVisible())
    net.Invite(4, 2); True(ChatHas(dan, "Bob Frost is already in a pact"), "busy"); dan.pact.CancelFounding()
    net.Invite(1, 3); Click(cid, "Decline"); net.Step(3); True(ChatHas(ann, "Cid Stone declined.")); net.Invite(1, 3); True(not cid.pact.Question(), "not again for a while"); ann:Advance(1)
    ann.pact.CancelFounding(); net.Step(3); Equal(bob.pact.WaitingFor(), nil); True(ChatHas(bob, "Ann Dawn took the invitation back."))
    net.Step(601); net.Found(); Equal(net.Same(1, 2, 3), "Ann Dawn F, Bob Frost C, Cid Stone C"); True(ChatHas(bob, "You're now in the pact |cffcfa6ffNight Oath|r with 2 other players."))
    True(not dan.pact.Has()); net.Add(4); Equal(net.Same(1, 2, 3, 4), "Ann Dawn F, Bob Frost C, Cid Stone C, Dan Hill M"); True(ChatHas(cid, "Dan Hill joined your pact."))
    -- Time runs out.
    local late = PactNet(); late.Invite(1, 2); late.Yes(2); late.Step(620); True(not late.worlds[1].pact.Founding()); Equal(late.worlds[2].pact.WaitingFor(), nil); True(ChatHas(late.worlds[1], "within 10 minutes"))
    net.Finish(); late.Finish()
end)

Test("pact: roles, leaving, removing and disbanding", function()
    local net = PactNet(); net.Found(); net.Add(4); net.Add(5); local ann, bob, cid, dan, eve = unpack(net.worlds)
    dan:Slash("/ghyper", "pact"); Click(dan, "Members"); True(not dan:Button("Remove"), "members cannot remove"); Equal(dan.pact.CanInvite(), false); Equal(bob.pact.CanRemove(bob.pact.Member("cid-stone")), false)
    -- A forged record of a member does not count.
    local id = ann.pactRepo.Pact().id
    ann:Fire("CHAT_MSG_ADDON", "GrudgeHyper", string.format("1\tPACTMEN\t%s\t1\t1\tBob Frost;MAGE;c;%d;%d", id, ann.now - 50, ann.now + 5), "WHISPER", "Dan Hill", "", 0, 0, "", 0)
    True(ann.pact.Member("bob-frost"), "one member alone")
    ann.pact.Promote(ann.pact.Member("dan-hill"), ann.pact.Member("bob-frost")); net.Step(5); Equal(net.Same(1, 2, 3, 4, 5), "Ann Dawn F, Cid Stone C, Dan Hill C, Bob Frost M, Eve Lake M")
    dan.pact.Remove(dan.pact.Member("eve-lake")); net.Step(5); Equal(net.Same(1, 2, 3, 4), "Ann Dawn F, Cid Stone C, Dan Hill C, Bob Frost M"); True(not eve.pact.Has()); True(ChatHas(eve, "You're no longer in your pact."))
    -- The founder leaves: the longest-standing co-founder follows, and the third player gets the empty place.
    ann:Slash("/ghyper", "pact"); Click(ann, "Members"); Click(ann, "Leave Pact"); ann.env.GrudgeHyperConfirmDialog.accept:Click(); net.Step(70)
    Equal(net.Same(2, 3, 4), "Cid Stone F, Bob Frost C, Dan Hill C"); True(ChatHas(cid, "You're now the founder of your pact.")); True(not ann.pact.Has())
    -- Both must agree to disband.
    net.Step(5); cid.pact.AskDisband(); net.Step(3); True(ChatHas(bob, "Cid Stone wants to disband your pact.")); True(cid.pact.Has()); Click(bob, "Disband"); net.Step(1); True(cid.pact.Has(), "asks for a second click"); Click(bob, "Disband"); net.Step(5)
    for i = 2, 4 do True(not net.worlds[i].pact.Has(), "over for " .. i); True(ChatHas(net.worlds[i], "Your pact is disbanded.") or ChatHas(net.worlds[i], "disbanded")) end
    net.Finish()
    -- Three players: one goes, and it is over for everybody.
    local three = PactNet(); three.Found(); three.worlds[2].pact.Leave(); three.Step(5)
    True(not three.worlds[1].pact.Has() and not three.worlds[2].pact.Has() and not three.worlds[3].pact.Has()); True(ChatHas(three.worlds[1], "fewer than 3 players")); three.Finish()
end)

Test("pact: an empty co-founder's place after seven days, and 15 players at most", function()
    local world = New(); local B, now = world.ns.PactBoard, 1766150000
    local function Records(list)
        local records = {}
        for i, line in ipairs(list) do records[line[1]] = { key = line[1], name = line[1], class = "MAGE", role = line[2], joinedAt = line[3] or i, at = line[4] or i } end
        return records
    end
    local function Roles(records, at)
        local texts, list, beyond, filledAt = {}, B.Members(records, at or now)
        for i, member in ipairs(list) do texts[i] = member.key .. member.role end
        return table.concat(texts, " "), beyond, filledAt
    end
    local records = Records({ { "a", "F" }, { "b", "c", 2, now }, { "c", "C" }, { "d", "M" }, { "e", "M" } })
    local text, _, filledAt = Roles(records, now + 7 * 86400 - 1); Equal(text, "aF cC dM eM"); Equal(filledAt, now + 7 * 86400); Equal((Roles(records, now + 7 * 86400)), "aF cC dC eM")
    records.e.role = "m"; Equal((Roles(records, now)), "aF cC dC", "three players: at once")
    local many = {}; for i = 1, 17 do many[i] = { string.char(96 + i), i == 1 and "F" or i < 4 and "C" or "M", 100 + i } end
    local _, beyond = Roles(Records(many)); Equal(#beyond, 2); Equal(#B.Members(Records(many), now), 15)
    for _, bad in ipairs({ "", "x", "Ann;MAGE;F;1;2", "Ann;MAGE;X;1766150000;1766150000", "Ann;MAGE;F;1766150000;1766159999", ";MAGE;F;1766150000;1766150000", "A;b;MAGE;F;1766150000;1766150000" }) do
        Equal(B.ReadRecord(bad, string.lower, now), nil, bad)
    end
end)

Test("pact: whoever was away catches up", function()
    local net = PactNet(); net.Found(); net.Add(4); net.Add(5)
    net.away[4] = true; net.Name(1, "Gank Razor", "Camps the same place"); net.Step(10); net.worlds[1].pact.Remove(net.worlds[1].pact.Member("eve-lake")); net.Step(10)
    net.Name(2, "Stab Razor", ""); net.Step(5); net.Kill = nil; HonorKill(net.worlds[1], "Stab-Razor"); net.Step(5)
    Equal(net.worlds[4].pact.Has(), true); Equal(#net.worlds[4].pactTargets.List(), 0)
    net.Relog(4); net.Step(90); Equal((net.Same(1, 2, 3, 4)), "Ann Dawn F, Bob Frost C, Cid Stone C, Dan Hill M"); local _, targets = net.Same(1, 4); Equal(targets, "Gank Razor/Ann Dawn/Camps the same place"); Equal(#net.worlds[4].pactTargets.Cooldowns(), 1)
    -- The owner is away: two others pass their target on. One alone is not believed, unless it is the founder.
    net.away[4] = true; net.away[1] = true; net.Name(3, "Late Razor", ""); net.Step(5); net.away[3] = true; net.Step(5); net.away[1], net.away[4] = nil, nil
    net.Relog(4); net.Step(90); Equal(net.worlds[4].pactTargets.Find("Late Razor"), nil, "one member"); net.Relog(1); net.Step(700); net.Relog(4); net.Step(400)
    net.Relog(3); net.Step(90); True(net.worlds[4].pactTargets.Find("Late Razor"), "from its owner"); net.Same(1, 2, 3, 4)
    -- Removed while away.
    net.away[2] = true; net.worlds[1].pact.Remove(net.worlds[1].pact.Member("bob-frost")); net.Step(5); True(net.worlds[2].pact.Has()); net.Relog(2); net.Step(60); True(not net.worlds[2].pact.Has()); Equal(net.Same(1, 3, 4), "Ann Dawn F, Cid Stone C, Dan Hill C")
    -- Disbanded while away.
    net.away[4] = true; net.worlds[3].pact.Leave(); net.Step(5); True(not net.worlds[1].pact.Has()); net.Relog(4); net.Step(60); True(not net.worlds[4].pact.Has(), "learns it at login")
    net.Finish()
end)

Test("pact targets: slots, received, cooldown and revenge", function()
    local net = PactNet(); net.Found(); net.Add(4); local ann, bob, cid, dan = net.worlds[1], net.worlds[2], net.worlds[3], net.worlds[4]
    net.away[4] = true; True(net.Name(1, "Gank Razor", "Camps |cffff0000the bridge")); net.Step(5)
    local slot = ann.pactTargets.Slots()[1]; Equal(slot.received, 2); Equal(slot.others, 3); Equal(slot.misses[1].name, "Dan Hill"); True(not slot.target.reason:find("|", 1, true))
    True(ChatHas(bob, "Ann Dawn named Gank Razor a target of your pact.")); ann:Slash("/ghyper", "pact"); True(Shows(ann, "Received by 2 of 3"))
    net.away[4] = nil; net.Relog(4); dan = net.worlds[4]; net.Step(60); Equal(ann.pactTargets.Slots()[1].received, 3); Equal(dan.pactTargets.Find("Gank Razor").by, "Ann Dawn")
    ann.pactTargets.SetReason(1, "Kills low levels"); Equal(ann.pactTargets.Slots()[1].received, 3, "a reason keeps the count"); net.Step(5); Equal(cid.pactTargets.Find("Gank Razor").reason, "Kills low levels")
    -- One listing per enemy, five slots.
    Equal(net.Name(2, "Gank Razor", ""), false); True(ChatHas(bob, "Gank Razor is already a pact target, named by Ann Dawn."))
    for i = 1, 5 do True(net.Name(2, "Foe" .. string.char(64 + i) .. " Razor", "")) end; Equal(net.Name(2, "FoeX Razor", ""), false); net.Step(20); True(net.Name(2, "FoeX Razor", "", 5)); bob.pactTargets.Remove(1); net.Step(40)
    Equal(#ann.pactTargets.List(), 5); net.Same(1, 2, 3, 4); Equal(cid.pactTargets.Find("FoeE Razor"), nil)
    -- Badge, sighting with the finder's position, and the kill.
    local gank = Enemy("Gank"); Target(cid, gank); Equal(cid.env.GrudgeHyperTargetBadge.heading:GetText(), "PACT TARGET"); Equal(cid.env.GrudgeHyperTargetBadge.line:GetText(), "\"Kills low levels\""); net.Step(3)
    True(ChatHas(ann, "|r in Duskwood (43.0, 50.0).")); Equal(ann.pactTargets.Find("Gank Razor").seen.by, "Cid Stone"); Equal(net.Sent(3, "PACTSAW"), 3); Target(cid, gank); Equal(net.Sent(3, "PACTSAW"), 3, "once in three minutes")
    cid.played = 0; HonorKill(cid, "Gank-Razor"); net.Step(1); Equal(cid.env.GrudgeHyperKillBanner.titleText:GetText(), "PACT TARGET SLAIN"); net.Step(5)
    True(ChatHas(ann, "Cid Stone killed Gank Razor, a target of your pact. You named them.")); Equal(ann.pactTargets.Slots()[1].target, nil, "free again"); Equal(ann.pactTargets.Find("Gank Razor"), nil)
    Equal(net.Name(4, "Gank Razor", ""), false); True(ChatHas(dan, "Your pact killed Gank Razor.")); Equal(#dan.pactTargets.Cooldowns(), 1)
    -- They kill a member: the wait ends for everybody.
    net.Die(2, gank); net.Step(3); True(ChatHas(dan, "Gank Razor killed Bob Frost. The pact can name them again now.")); True(net.Name(4, "Gank Razor", "")); net.Step(5); net.Same(1, 2, 3, 4)
    -- Another kill: a day later they can be named without that.
    HonorKill(dan, "Gank-Razor"); net.Step(5); Equal(net.Name(1, "Gank Razor", ""), false); for _, world in ipairs(net.worlds) do world.now = world.now + 86400 end; net.Step(60); True(net.Name(1, "Gank Razor", ""))
    -- Two at the same moment: the first counts for all, and the other gets the slot back.
    net.Step(10); net.Name(1, "Twin Razor", ""); net.Name(3, "Twin Razor", ""); net.Step(70); net.Same(1, 2, 3, 4); Equal(ann.pactTargets.Find("Twin Razor").by, "Ann Dawn"); True(ChatHas(cid, "Twin Razor was named by another member first"))
    -- Targets leave with their owner.
    bob.pact.Leave(); net.Step(10); for _, target in ipairs(ann.pactTargets.List()) do True(target.by ~= "Bob Frost") end; net.Same(1, 3, 4); net.Finish()
end)

Test("pact: false kills, mass removal, lost data and logging in alone", function()
    local net = PactNet(); net.Found(); net.Add(4); net.Add(5); local ann, bob, cid = net.worlds[1], net.worlds[2], net.worlds[3]
    -- The owner of a target takes a kill back. A kill of somebody who is no target needs a second member.
    net.Name(1, "Gank Razor", "Kills low levels"); net.Step(8); HonorKill(cid, "Gank-Razor"); net.Step(8); Equal(#ann.pactTargets.List(), 0); Equal(#ann.pactTargets.Kills(), 1)
    True(not bob.pactTargets.MayTakeBack(bob.pactTargets.Cooldowns()[1].kill)); ann:Slash("/ghyper", "pact"); Click(ann, "Gank Razor"); ann.env.GrudgeHyperConfirmDialog.accept:Click(); net.Step(8)
    for i = 1, 5 do Equal(net.worlds[i].pactTargets.Find("Gank Razor").reason, "Kills low levels", "member " .. i); Equal(#net.worlds[i].pactTargets.Kills(), 0); Equal(#net.worlds[i].pactTargets.Cooldowns(), 0) end
    True(ChatHas(cid, "Ann Dawn took back the kill of Gank Razor that Cid Stone reported.")); Equal(cid.pactRecord.Of(cid.pact.Own()).kills, 0)
    cid.send("1\tPACTKILL\tNever Named\tROGUE\t60\t" .. math.floor(cid.now) .. "\tCid Stone\t0", "WHISPER", "Ann Dawn"); net.Step(5); Equal(#ann.pactTargets.Cooldowns(), 0)
    -- The founder removes two players alone. For the third, a co-founder must agree.
    ann.pact.Remove(ann.pact.Member("eve-lake")); net.Step(5); ann.pact.Remove(ann.pact.Member("dan-hill")); net.Step(5); Equal(#bob.pact.Members(), 3)
    net.Finish()

    net = PactNet(); net.Found(); for i = 4, 6 do if net.worlds[i] then net.Add(i) end end; ann, bob, cid = net.worlds[1], net.worlds[2], net.worlds[3]
    local id, text = ann.pactRepo.Pact().id, {}
    for i, key in ipairs({ "cid-stone", "dan-hill", "eve-lake" }) do local record = ann.pactRepo.Pact().records[key]; text[i] = ann.ns.PactBoard.WriteRecord({ name = record.name, class = record.class, role = record.role:lower(), joinedAt = record.joinedAt, at = record.at + 5 }) end
    ann.send("1\tPACTMEN\t" .. id .. "\t1\t1\t" .. table.concat(text, "\t"), "WHISPER", "Bob Frost"); net.Step(5); Equal(#bob.pact.Members(), 5, "not all at once")
    -- Everybody else is offline: one is asked after the other. Somebody who is online ends the search.
    for i = 2, 5 do net.away[i] = true end; for i = 1, 5 do net.worlds[i].pactRepo.Pact().lastSeen = {} end
    ann = net.Relog(1); ann:Advance(22); local first = net.Sent(1, "PACTHI"); True(first >= 1 and first <= 2, "one after the other: " .. first); ann:Advance(200); Equal(net.Sent(1, "PACTHI"), 4); ann:Advance(600); Equal(net.Sent(1, "PACTHI"), 4, "not again")
    for i = 2, 5 do net.away[i] = nil end; net.Step(1000); ann = net.Relog(1); ann.pactRepo.Pact().lastSeen = {}; net.Step(60); Equal(ann.pactSync.OnlineCount(), 4)
    -- Lost data: one stranger is not believed, two members are. Without invitations nobody asks.
    local lost = New(function(w) w.units.player = net.Unit(5); w.now = ann.now end); lost.send = net.worlds[5].send
    local function Greet(world, sender) world:Fire("CHAT_MSG_ADDON", "GrudgeHyper", "1\tPACTHI\t" .. id .. "\t1\t1\t0\t0\t0\t0\t0\t0\t-\t0\t0:0", "WHISPER", sender, "", 0, 0, "", 0) end
    Greet(lost, "Sly Shade"); Equal(lost.pact.Question(), nil); DB(lost).config.pactInvites = false; Greet(lost, "Ann Dawn"); Equal(lost.pact.Question(), nil); lost:Advance(70); DB(lost).config.pactInvites = true
    Greet(lost, "Ann Dawn"); Equal(lost.pact.Question() ~= nil, true); NoErrors(lost); net.Finish()
end)

Test("pact rally: only the pact hears it, without points", function()
    local net = PactNet(); net.Found(); local ann, bob, cid, dan = net.worlds[1], net.worlds[2], net.worlds[3], net.worlds[4]
    net.Die(1, Enemy("Gank")); True(ann.env.GrudgeHyperAssistFrame:IsVisible())
    ann:Slash("/ghyper", "pact rally"); ann:Advance(1); Click(ann, "Rally Your Pact"); net.Step(3); True(not ann:Button("Rally Your Pact"):Click(), "off after a rally")
    True(ChatHas(ann, "You rallied your pact. 2 members with GrudgeHyper can see it.")); True(ChatHas(bob, "Ann Dawn needs help against Gank Razor in Duskwood. Type /ghyper pact rally to see the rally.")); True(not ChatHas(dan, "Gank"))
    bob:Slash("/ghyper", "pact rally"); Click(bob, "I'm Coming"); net.Step(3); True(ChatHas(ann, "Bob Frost is coming to help you.")); Equal(#cid.pactRally.Helpers(cid.pactRally.Calls()[1]), 1); Equal(#bob.assist.Calls(), 0)
    HonorKill(bob, "Gank-Razor"); net.Step(3); True(ChatHas(ann, "Bob Frost killed Gank Razor. Your rally is over.")); Equal(#cid.pactRally.Calls(), 0); True(not ChatHas(bob, "guild point")); True(ann.pactRally.WaitLeft() > 0)
    -- Again after 15 minutes. Another map: chat only. The same map: chat and window.
    net.Step(600); True(ann.pactRally.WaitLeft() > 200, "not after ten minutes"); net.Step(270); cid.place = { 20, 0.4, 0.5 }; net.Die(1, Enemy("Late")); True(not ann.env.GrudgeHyperAssistFrame:IsVisible(), "still waiting"); net.Step(20); Click(ann, "Rally Now"); net.Step(3)
    for _, world in ipairs({ bob, cid }) do True(ChatHas(world, "|cffb880ffPact rally:|r Ann Dawn needs help against Late Razor in Duskwood.")) end
    True(bob.env.GrudgeHyperAssistFrame:IsVisible(), "same map"); True(not (cid.env.GrudgeHyperAssistFrame and cid.env.GrudgeHyperAssistFrame:IsVisible()), "another map"); Equal(#cid.pactRally.Calls(), 1)
    net.Finish()
end)

Test("pact: nonsense and strangers change nothing", function()
    local net = PactNet(); net.Found(); local ann = net.worlds[1]; local id = ann.pactRepo.Pact().id
    local function Get(sender, ...) ann:Fire("CHAT_MSG_ADDON", "GrudgeHyper", table.concat({ "1", ... }, "\t"), "WHISPER", sender, "", 0, 0, "", 0) end
    local before = net.Roster(1); local now = tostring(ann.now)
    for _, sender in ipairs({ "Sly Shade", "Bob Frost" }) do
        for _, kind in ipairs({ "HI", "GET", "MEN", "END", "OUT", "ACK", "TGT", "VER", "NEED", "KILL", "DIED", "SAW", "INV", "YES", "NO", "ASK", "CALL", "HELP", "LEAVE", "FULL", "SEEN", "DONE" }) do
            Get(sender, "PACT" .. kind); Get(sender, "PACT" .. kind, "x", "-1", "1e9", "", "|cff", ";;;"); if kind ~= "OUT" or sender ~= "Bob Frost" then Get(sender, "PACT" .. kind, id, "99", "1", "1", "1") end -- a member may leave
        end
    end
    Get("Sly Shade", "PACTOUT", id); Get("Sly Shade", "PACTEND", id); Get("Sly Shade", "PACTTGT", "Bob Frost", "1", now, now, "Hero Dawn", "MAGE", "60", "0"); Get("Sly Shade", "PACTSAW", "Gank Razor", "Duskwood", "1", "1", "1")
    Get("Bob Frost", "PACTTGT", "Cid Stone", "1", now, now, "Hero Dawn", "MAGE", "60", "forged"); Get("Bob Frost", "PACTTGT", "Bob Frost", "1", "1966150000", "1966150000", "Hero Dawn", "MAGE", "60", "")
    net.Step(5); Equal(net.Roster(1), before); Equal(#ann.pactTargets.List(), 0); net.Same(1, 2, 3)
    -- Invitations can be turned off. In an instance nothing is sent.
    DB(net.worlds[4]).config.pactInvites = false; net.Invite(1, 4); net.Step(2); True(ChatHas(ann, "Dan Hill doesn't accept pact invitations.")); Equal(net.worlds[4].pact.Question(), nil)
    ann.instance = { true, "party" }; local sent = #ann.outbox; net.Name(1, "Gank Razor", ""); net.Step(5); Equal(#ann.outbox, sent); net.Step(3000); True(not net.worlds[2].pactSync.IsOnline("ann-dawn")); ann.instance = { false, "none" }; net.Step(90); net.Same(1, 2, 3); True(net.worlds[2].pactTargets.Find("Gank Razor"), "sent after a long dungeon")
    -- Broken saved data.
    local key = ann.pactRepo.OwnKey(); local saved = Server(ann).pacts[key]; saved.records.x = "bad"; saved.records.y = { name = 5 }; saved.targets = { [key] = { "bad", { version = "x" } }, nobody = 7 }; saved.kills = { a = 1 }; saved.seen = 5; saved.got = { 1 }
    net.Relog(1); net.Step(60); Equal(net.Roster(1), before); net.Same(1, 2, 3); NoErrors(net.worlds[1]); net.Finish()
end)

Test("pact pages: targets, slots and members", function()
    local world = New(function(w) w.units.player.realm = "Dawn"; w.place = { 10, 0.4, 0.5 } end)
    local function Read(where) world:HoverAll(Frame(world)); for _, label in ipairs(world:VisibleText(Frame(world))) do CheckWording(label, where) end end
    world:Slash("/ghyper", "pact"); Read("start"); Fill(world); world:Slash("/ghyper", "pact"); world:Advance(1)
    for _, text in ipairs({ "Vexa Gravewhisper", "Received by 6 of 6", "Received by 4 of 6", "Skarn Bloodeye", "Nominated by Mira Dawnfield", "Uzgar Splitskull", "8h left" }) do True(Shows(world, text), text) end
    Read("targets"); Target(world, Enemy("Practice")); world:Slash("/grudge", "x"); Click(world, "Empty Slot")
    True(Shows(world, "YOUR GRUDGES"), "a slot opens the Grudge List"); True(not world:Button("Name Target"), "the targeted player is not taken")
    Click(world, "Practice"); Click(world, "Pact Target"); Pick(world, "Kills low levels"); Click(world, "Name Target"); world:Advance(1); True(Shows(world, "Practice")); Equal(world.env.GrudgeHyperTargetBadge.heading:GetText(), "PACT TARGET")
    local slot = Hovered(world, "Vexa Gravewhisper"); True(not slot.remove:IsShown()); world.over = slot; slot:Run("OnEnter"); True(slot.remove:IsShown(), "X on hover"); world.over = nil; slot:Run("OnLeave"); True(not slot.remove:IsShown())
    Click(world, "Vexa Gravewhisper"); Click(world, "Continue"); Pick(world, "Attacks with a group"); Click(world, "Save"); Equal(world.pactTargets.Find("Vexa Gravewhisper").reason, "Attacks with a group")
    HonorKill(world, "Practice-Razor"); world:Advance(1); Equal(world.env.GrudgeHyperKillBanner.titleText:GetText(), "PACT TARGET SLAIN"); True(ChatHas(world, "You killed Practice Razor"))
    Click(world, "Members"); Read("members"); for _, text in ipairs({ "Selene Ashwood", "Co-founder", "7 of 15 places taken" }) do True(Shows(world, text), text) end
    Click(world, "Selene Ashwood"); Click(world, "Make Co-founder"); Pick(world, "Torvald Ironhand"); Click(world, "Promote"); world:Advance(1); Equal(world.pact.Member("selene-ashwood").role, "C"); Equal(world.pact.Member("torvald-ironhand").role, "M")
    Click(world, "Selene Ashwood"); Click(world, "Remove"); world.env.GrudgeHyperConfirmDialog.accept:Click(); world:Advance(1); True(not world.pact.Member("selene-ashwood"))
    Click(world, "Members"); Click(world, "Disband Pact"); world.env.GrudgeHyperConfirmDialog.accept:Click(); True(ChatHas(world, "No co-founder is online."))
    for _, message in ipairs(world.chat) do CheckWording(message, "chat") end
    NoErrors(world)
end)

Test("pact name: only members learn it", function()
    local net = PactNet(); local ann, bob, cid, dan = net.worlds[1], net.worlds[2], net.worlds[3], net.worlds[4]; local B = ann.ns.PactBoard
    for text, name in pairs({ ["  Night   Oath "] = "Night Oath", ["a|cffb"] = "acffb", ["\195\137t\195\169"] = "\195\137t\195\169" }) do Equal(B.ReadPactName(text), name) end
    for _, text in ipairs({ "", "ab", "12345", string.rep("x", 25) }) do Equal(B.ReadPactName(text), nil, text) end
    Equal(#B.Tag("1-1"), 4); True(B.Tag("1760000000-1111") ~= B.Tag("1760000000-1112"))
    -- Without a name nobody is asked.
    ann:Slash("/ghyper", "pact"); Click(ann, "Invite Player to Pact"); ann.env.GrudgeHyperPactInvitePlayer:SetText("Bob Frost"); True(ann:Button("Invite").disabled or ann:Button("Invite").isOff, "needs a name"); Equal(ann.pact.Invite("Bob Frost"), false); Equal(#ann.outbox, 0)
    net.Invite(1, 2); net.Invite(1, 3); net.Invite(4, 5)
    for _, message in ipairs(ann.outbox) do True(not message.text:find("Night Oath", 1, true), "an invitation keeps the name secret") end
    net.Yes(2); net.Yes(3); net.Step(20); for i = 1, 3 do Equal(net.worlds[i].pact.Name(), "Night Oath"); Equal(net.worlds[i].pact.Tag(), ann.pact.Tag()) end; Equal(dan.pact.Name(), nil)
    -- A new name: at once, for whoever was away, and only from the founder.
    net.away[3] = true; ann:Slash("/ghyper", "pact"); Click(ann, "Members"); True(Shows(ann, "Night Oath")); Click(ann, "Rename"); ann.env.GrudgeHyperReasonEditBox:SetText("Red Dawn"); Click(ann, "Save"); net.Step(5)
    Equal(bob.pact.Name(), "Red Dawn"); True(ChatHas(bob, "Your pact is now called |cffcfa6ffRed Dawn|r.")); Equal(cid.pact.Name(), "Night Oath"); net.Relog(3); cid = net.worlds[3]; net.Step(90); Equal(cid.pact.Name(), "Red Dawn", "catches up")
    bob.pactSync.SetName("Bob's Own"); net.Step(3); Equal(bob.pact.Name(), "Red Dawn"); cid:Slash("/ghyper", "pact"); Click(cid, "Members"); True(not cid:Button("Rename"))
    local id = ann.pactRepo.Pact().id
    for _, sender in ipairs({ "Bob Frost", "Dan Hill" }) do ann:Fire("CHAT_MSG_ADDON", "GrudgeHyper", table.concat({ "1", "PACTNAME", id, "Forged", tostring(ann.now + 5) }, "\t"), "WHISPER", sender, "", 0, 0, "", 0) end
    Equal(ann.pact.Name(), "Red Dawn"); for _, message in ipairs(ann.outbox) do if message.text:find("PACTNAME", 1, true) then True(message.target == "Bob Frost" or message.target == "Cid Stone", message.target) end end
    net.Finish()
end)

Test("pact members: numbers, invitations by name and suggestions", function()
    local net = PactNet(); net.Found(); local ann, bob = net.worlds[1], net.worlds[2]
    local gank = Enemy("Gank"); net.Name(1, "Gank Razor", ""); net.Step(5); net.Die(1, gank); Click(ann, "Rally Now"); net.Step(3); bob:Slash("/ghyper", "pact rally"); Click(bob, "I'm Coming"); net.Step(3); HonorKill(bob, "Gank-Razor"); net.Step(320)
    local stats = ann.pactRecord.Of(ann.pact.Member("bob-frost")); Equal(stats.kills, 1); Equal(stats.told, 1); Equal(stats.helped, 1); Equal(stats.percent, 100); True(stats.rank and stats.points, "rank")
    Equal(ann.pactRecord.Of(ann.pact.Member("cid-stone")).percent, 0); Equal(ann.pactRecord.Of(ann.pact.Own()).percent, nil, "own rally")
    ann:Slash("/ghyper", "pact"); Click(ann, "Members"); True(Shows(ann, "1 of 1 (100%)")); True(Shows(ann, "0 of 1 (0%)")); True(Shows(ann, stats.rank.label))
    local past = ann.pactRallies.List()[1]; Equal(past.result, "killed"); Equal(past.killer, "Bob Frost"); Equal(past.helpers[1], "Bob Frost"); Equal(bob.pactRallies.List()[1].killer, "Bob Frost")
    ann:Slash("/ghyper", "pact rally"); PickView(ann, "Rally History"); for _, text in ipairs({ "RALLIES", "You |cffc4b28evs|r Gank Razor", "Bob Frost killed the enemy", "Helpers: Bob Frost" }) do True(Shows(ann, text), text) end; PickView(ann, "Active Rallies"); True(Shows(ann, "Nobody needs help right now."))
    DB(bob).config.shareProfile = false; net.Step(320); stats = ann.pactRecord.Of(ann.pact.Member("bob-frost")); Equal(stats.points, nil); Equal(stats.kills, 1)
    net.Relog(1); ann = net.worlds[1]; Equal(ann.pactRecord.Of(ann.pact.Member("bob-frost")).kills, 1, "saved"); Equal(#ann.pactRallies.List(), 1)
    -- Suggestions: whispers, and what the game suggests. No members, not the user.
    ann.env.GetAutoCompleteResults = function(text) return { { name = "Dora-Lake" }, { name = "Dan-Hill" }, { name = "Bob-Frost" }, { name = "Ann-Dawn" }, { bnetID = 4 } } end
    ann:Fire("CHAT_MSG_WHISPER", "secret words", "Dan-Hill"); ann:Fire("CHAT_MSG_WHISPER_INFORM", "hi", "Bob-Frost"); ann:Fire("CHAT_MSG_WHISPER", ann.secret or "x", nil)
    local function Names(text) local list = {}; for i, item in ipairs(ann.suggestions.For(text, 6)) do list[i] = item.name .. ":" .. item.source end; return table.concat(list, ", ") end
    Equal(Names(""), "Dan Hill:Whisper"); Equal(Names("d"), "Dan Hill:Whisper, Dora Lake:"); Equal(Names("dan hi"), "Dan Hill:Whisper"); Equal(Names("bo"), ""); Equal(Names("LAK"), "Dora Lake:"); Equal(Names("%"), "")
    ann:Slash("/ghyper", "pact"); Click(ann, "Members"); Click(ann, "Invite Player to Pact"); local edit = ann.env.GrudgeHyperPactInvitePlayer; edit:SetText("d"); edit:Run("OnArrowPressed", "DOWN"); edit:Run("OnEnterPressed"); Equal(edit:GetText(), "Dora Lake")
    edit:SetText("d"); edit:Run("OnTabPressed"); edit:Run("OnTabPressed"); edit:Run("OnEnterPressed"); Equal(edit:GetText(), "Dan Hill"); edit:Run("OnEnterPressed"); True(not ann.env.GrudgeHyperPactInviteFrame:IsVisible()); net.Step(3); net.Yes(4); net.Step(5); Equal(ann.pact.Member("dan-hill").class, "MAGE", "only the name was typed"); net.Step(90); Equal(bob.pact.Member("dan-hill").class, "MAGE")
    ann.pact.Invite("Nobody Here"); net.Step(3); True(ChatHas(ann, "Nobody Here isn't online, or the name is wrong.")); True(not ann.pact.IsTaken("nobody-here")); Equal(ann.pact.Invite("Ann Dawn"), false)
    net.Finish()
end)

Test("kindred: menu, profiles and the place of a death", function()
    local net = KinNet(); local ann, bob = net.worlds[1], net.worlds[2]; local opened = {}
    for _, world in ipairs(net.worlds) do
        world.env.C_Map.OpenWorldMap = function(id) opened[#opened + 1] = id end; world.map = 10
        world.canvas = world.env.CreateFrame("Frame"); world.canvas:SetSize(1000, 600); world.env.WorldMapFrame = { GetCanvas = function() return world.canvas end, GetMapID = function() return world.map end }
    end
    net.See(1, 2); net.Step(80); local entry = ann.kindred.List()[1]; True(entry.profile and entry.profile.achievements, "their profile is kept")
    ann:Slash("/ghyper", "kindred"); ann:Button("Bob Frost"):Click("RightButton"); True(ann:Button("Invite to Group")); Click(ann, "Invite to Group"); Click(ann, "Bob Frost"); ann:Button("Bob Frost"):Click("RightButton"); Click(ann, "Whisper")
    ann:Button("Bob Frost"):Click("RightButton"); Click(ann, "View GrudgeHyper Profile"); ann:Button("Bob Frost"):Click("RightButton"); Click(ann, "Invite to Pact"); True(ann.env.GrudgeHyperPactInviteName:IsVisible()); Equal(ann.env.GrudgeHyperPactInvitePlayer:GetText(), "Bob Frost")
    net.Die(1, Enemy("Gank")); bob:Slash("/ghyper", "kindred"); net.Step(400); Equal(#bob.kindred.Active(), 0); bob:Advance(1)
    local row = bob:Button("was killed"); row:Click(); Equal(opened[1], 10); bob:Advance(1); local pin = Hovered(bob, "Ann Dawn died here"); True(pin, "old deaths are shown again"); True(pin.glow:IsShown())
    bob:Advance(70); True(not pin:IsVisible(), "for a minute"); bob.combat = true; row:Click(); Equal(#opened, 1); True(ChatHas(bob, "while you're in combat")); bob.combat = false
    for _, world in ipairs(net.worlds) do NoErrors(world) end
end)

Test("bloodbound overview: empty, with history, a new pact", function()
    local world = New(function(w) w.units.player.realm = "Dawn"; w.place = { 10, 0.4, 0.5 } end); local sent = #world.outbox
    local function Read(where) world:HoverAll(Frame(world)); for _, label in ipairs(world:VisibleText(Frame(world))) do CheckWording(label, where) end end
    world:Slash("/ghyper", "bloodbound"); world:Advance(1)
    for _, text in ipairs({ "BLOODBOUND", "NO PACT YET", "No pact yet", "Quiet so far.", "|cffa3e6350|r Kindred nearby, |cffcfa6ff0|r pact members online" }) do True(Shows(world, text), text) end
    Read("empty"); Equal(#world.outbox, sent); Fill(world); world:Slash("/ghyper", "bloodbound"); world:Advance(1)
    for _, text in ipairs({ "Founder", "7 members", "1/7", "Vexa Gravewhisper", "Uzgar Splitskull", "The Last Lantern", "2 of 5 used", "2 in 30 days", "2 of 3 answered (67%)", "4 of 6 members have all your targets" }) do True(Shows(world, text), text) end
    Read("pact"); local card = Hovered(world, "Pact Targets"); True(card); card:Run("OnMouseUp", "LeftButton"); world:Advance(1); True(Shows(world, "ON COOLDOWN")); NoErrors(world)
    local net = PactNet(); net.Found(); net.Name(1, "Gank Razor", ""); net.Step(5); local ann = net.worlds[1]; ann:Slash("/ghyper", "bloodbound"); ann:Advance(1)
    True(Shows(ann, "3/3")); True(Shows(ann, "Everybody has your targets")); HonorKill(net.worlds[2], "Gank-Razor"); net.Step(5); True(Shows(ann, "Bob Frost killed Gank Razor")); True(Shows(ann, "Kindred Off")); net.Finish()
end)

Test("no examples: made-up guilds, pacts and rallies are gone, the previews of the settings save nothing", function()
    local world = New(function(w) w.units.player.realm = "Dawn"; w.place = { 10, 0.4, 0.5 } end); local sent = #world.outbox
    for _, command in ipairs({ "guild demo", "guild master", "assist demo", "assist death", "kills demo", "kindred demo", "kindred death", "bloodbound demo", "pact demo", "pact rally demo", "pact death",
        "pact found", "pact invitation", "pact sighting", "alerts", "corpse", "killer" }) do
        world:Slash("/ghyper", command); world:Advance(2)
        for _, name in ipairs({ "AssistFrame", "PactFrame", "RewardFrame", "KillerFrame", "Toast", "KindredFrame", "NearbyFrame", "CorpseFrame" }) do Equal(Listed(world, name), "", command) end
    end
    True(not world.pact.Has())
    for _, command in ipairs({ "", "guild", "assist", "kills", "deaths", "bloodbound", "kindred", "pact", "pact rally" }) do
        world:Slash("/ghyper", command); if Frame(world):IsVisible() then for _, text in ipairs(world:VisibleText(Frame(world))) do True(not text:lower():find("example", 1, true), command .. ": " .. text) end end
    end
    local before = Count(Server(world).grudgeList or {})
    for _, command in ipairs({ "banner", "badge", "nearby", "edit" }) do world:Slash("/ghyper", command); world:Advance(1) end; Click(world, "Done")
    Equal(Count(Server(world).grudgeList or {}), before); Equal(#(Server(world).kills or {}), 0); Equal(Server(world).guilds, nil); Equal(Server(world).pacts, nil); Equal(#world.outbox, sent); NoErrors(world)
end)

-- Translations --------------------------------------------------------------------------------------

local LANGUAGES = { deDE = 2, frFR = 2, esES = 2, ptBR = 2, ruRU = 3, koKR = 1 } -- plural forms
local function InLanguage(id, configure)
    return New(function(world) world.env.GetLocale = function() return id end; if configure then configure(world) end end)
end
local function Texts(id)
    local texts
    assert(loadfile(ROOT .. "/GrudgeHyper/Locales/" .. id .. ".lua"))("GrudgeHyper", { language = id, AddTexts = function(list) texts = list end })
    return assert(texts, id .. " has no texts")
end
-- The text constants among the arguments that start at a place in the source, by position.
local function Constants(source, at)
    local found, argument, depth, first = {}, 1, 0, at
    while at <= #source do
        local char = source:sub(at, at)
        if char == '"' then
            local close = at + 1
            while source:sub(close, close) ~= '"' do close = close + (source:sub(close, close) == "\\" and 2 or 1) end
            local after = source:match("^%s*([,%)])", close + 1)
            if after and source:sub(first, at - 1):find("^%s*$") then found[argument] = assert(loadstring("return " .. source:sub(at, close)))() end
            at = close
        elseif char:find("[%(%[{]") then depth = depth + 1
        elseif char:find("[%)%]}]") then depth = depth - 1; if depth < 0 then return found end
        elseif char == "," and depth == 0 then argument = argument + 1; first = at + 1 end
        at = at + 1
    end
    return found
end
-- English text -> true, or the text for many
local function SourceTexts()
    local texts = { ["1st"] = true, ["2nd"] = true }
    for _, path in ipairs(NEW_FILES) do
        if not path:find("^Locales") and not path:find("Core/Locale") then
            local source = "\n" .. ReadFile("GrudgeHyper/" .. path):gsub("\n%s*%-%-[^\n]*", "\n"):gsub("ns%.L", "L"):gsub('"%s*%.%.%s*"', "") -- joins a text split over two lines
            for _, call in ipairs({ "[^%w_%.:]L%(()", "[^%w_]L%.Mark%(()" }) do
                for at in source:gmatch(call) do local text = Constants(source, at)[1]; if text then texts[text] = texts[text] or true end end
            end
            for at in source:gmatch("[^%w_]L%.Count%(()") do local list = Constants(source, at); if list[2] then texts[list[2]] = list[3] end end
            for at in source:gmatch("CountOf%(()") do local list = Constants(source, at); if list[2] then texts["%d " .. list[2]] = "%d " .. (list[3] or list[2] .. "s") end end
        end
    end
    return texts
end
-- What string.format gets, in the order of the values: "1:s 2:d"
local function Values(text)
    local list, count = {}, 0
    for position, spec in text:gsub("%%%%", ""):gmatch("%%(%d?%$?)([-+.%d]*%a)") do
        if not position:find("%$") then spec, position = position .. spec, "" end
        count = count + 1; list[count] = (position:match("%d") or count) .. ":" .. spec
    end
    table.sort(list); return table.concat(list, " ")
end
local function Marks(text)
    local list = {}
    for code in text:gmatch("|c%x%x%x%x%x%x%x%x") do list[#list + 1] = code end
    for _ in text:gmatch("|r") do list[#list + 1] = "|r" end
    for _ in text:gmatch("\n") do list[#list + 1] = "\\n" end
    table.sort(list); return table.concat(list, " ")
end

for id, forms in pairs(LANGUAGES) do
    Test("translations " .. id .. ": complete, with the same values and colors", function()
        local source, texts = SourceTexts(), Texts(id); True(Count(source) > 1500, "found the texts of the source")
        for english, many in pairs(source) do
            local text = texts[english]; True(text, "missing: " .. english)
            Equal(type(text), many == true and "string" or "table", english)
            if type(text) == "table" then Equal(#text, forms, "plural forms of " .. english) end
            for _, form in ipairs(type(text) == "table" and text or { text }) do
                if english ~= "1st" and english ~= "2nd" then Equal(Values(form), Values(english), "values of " .. form) end
                Equal(Marks(form), Marks(english), "colors and lines of " .. form); True(form ~= "", "empty: " .. english)
                if form:find("%%%d%$") then True(not form:gsub("%%%%", ""):gsub("%%%d%$", ""):find("%%"), "numbered and plain values: " .. form) end
            end
        end
        for english in pairs(texts) do True(source[english], "not used any more: " .. english) end
    end)
    Test("language " .. id .. ": pages, previews and notices", function()
        local world = InLanguage(id); local L = world.ns.L; Equal(world.ns.language, id)
        local function Open(label) Click(world, L(label)); world:Advance(1); world:HoverAll(Frame(world)) end
        Die(world, { { sourceName = "Gank-Razor", amount = 900, spellName = "Ambush" } }); HonorKill(world, "Gank-Razor"); world:Advance(5)
        world:Slash("/ghyper", "vh"); for _, page in ipairs({ "Blood Debts", "Hall of Nemeses", "Achievements", "Chronicle", "Overview" }) do Open(page) end
        world:Slash("/ghyper", "history"); for _, page in ipairs({ "Death Recaps", "Kill Recaps", "Encounters" }) do Open(page) end
        for _, command in ipairs({ "nearby", "banner", "badge", "edit", "help", "stats", "vp", "language" }) do world:Slash("/ghyper", command); world:Advance(3) end
        for _, isMaster in ipairs({ false, true }) do
            Fill(world, isMaster); world:Slash("/ghyper", "guild"); for _, page in ipairs({ "The Hunt", "Rally", "Guild Scout", "Overview", "Leaderboard" }) do Open(page) end
            if isMaster then Open("Reports"); Open("Settings") else Open("Rewards") end
        end
        for _, command in ipairs({ "bloodbound", "kindred", "pact", "pact rally", "kills" }) do world:Slash("/ghyper", command); world:Advance(1); world:HoverAll(Frame(world)) end
        world:Slash("/ghyper", "pact"); Open("Members")
        True(ChatHas(world, L("Commands:")), "help is translated"); True(L("Commands:") ~= "Commands:")
        Bookmark(world, "config"); for _, page in ipairs({ "Notifications", "Saved Data", "About", "General" }) do Open(page) end
        NoErrors(world)
    end)
end

Test("languages: plurals, other order, capitals and what is missing", function()
    local function Plural(id, list) local L = InLanguage(id).ns.L; for n, text in pairs(list) do Equal(L.Count(n, "%d kill", "%d kills"), text) end end
    Plural("ruRU", { [1] = "1 убийство", [3] = "3 убийства", [5] = "5 убийств", [11] = "11 убийств", [12] = "12 убийств", [21] = "21 убийство", [24] = "24 убийства", [112] = "112 убийств" })
    Plural("koKR", { [1] = "1회 처치", [7] = "7회 처치" }); Plural("enUS", { [0] = "0 kills", [1] = "1 kill", [2] = "2 kills" })
    local french = InLanguage("frFR").ns.L; Equal(french.Count(0, "%d kill", "%d kills"):find("s$"), nil, "0 is singular in French")
    local korean = InLanguage("koKR").ns; Equal(korean.L("%1$s %2$s", "12월", 2026), "2026년 12월"); Equal(korean.L.Ordinal(3), "3위")
    Equal(korean.L("Not translated: %d", 5), "Not translated: 5"); Equal(New().ns.L.Ordinal(22), "22nd")
    local russian = InLanguage("ruRU").ns; Equal(russian.Util.Upper("Соратники ёж"), "СОРАТНИКИ ЁЖ"); Equal(russian.Util.Letters("Ёж"), 2)
    Equal(russian.Util.Shorten("Караулил меня", 13), "Караулил меня"); Equal(russian.Util.Shorten("Караулил меня", 12), "Караулил ..."); Equal(russian.Util.Shorten(nil, 5), "")
    for shared, id in pairs({ esMX = "esES", ptPT = "ptBR", enGB = "enUS", zhCN = "enUS" }) do Equal(InLanguage(shared).ns.language, id, shared) end
end)

Test("language choice: follows the game, the user decides, asks before the reload", function()
    local function Saved(language) return function(world) world.env.GrudgeHyperDB = { config = { language = language } } end end
    Equal(InLanguage("deDE", Saved("frFR")).ns.language, "frFR"); Equal(InLanguage("deDE", Saved("auto")).ns.language, "deDE"); Equal(InLanguage("deDE", Saved("??")).ns.language, "deDE")
    local world, reloads = New(), 0; Equal(DB(world).config.language, "auto")
    world:Slash("/ghyper", "language xx"); True(ChatHas(world, "auto, en, de, fr, es, pt, ru, ko")); world:Slash("/ghyper", "language en"); Equal(reloads, 0, "already English"); Equal(DB(world).config.language, "enUS")
    world:Slash("/ghyper", "language ru"); Equal(reloads, 0); Equal(DB(world).config.language, "enUS", "not before the answer")
    world.env.ReloadUI = function() reloads = reloads + 1; Equal(DB(world).config.language, "ruRU", "saved first"); True(world:Button("Reload Now"), "the dialog is still open") end; Click(world, "Reload Now")
    Equal(reloads, 1); Equal(DB(world).config.language, "ruRU")
    local body = world.env.GrudgeHyperConfirmDialog.body; True(not body:GetText():find("Type /reload", 1, true)); world:Advance(2); True(body:GetText():find("Type /reload", 1, true), "the game did not reload"); NoErrors(world)
end)

-- Log Recorder ---------------------------------------------------------------------------------------

local function StartRecording(world, note)
    world:Slash("/ghyper", "record"); world.env.GrudgeHyperRecorderNote:SetText(note or ""); Click(world, "Start Recording")
end
local function Has(text, part) True(text:find(part, 1, true), "not in the log: " .. part) end
local function HasNot(text, part) True(not text:find(part, 1, true), "should not be in the log: " .. part) end

Test("log recorder: from the first click to the copied text, without names, notes and IDs", function()
    local world = New()
    world:Slash("/ghyper", ""); Bookmark(world, "config"); Click(world, "About"); Click(world, "Log Recorder")
    local window, note = world.env.GrudgeHyperRecorderFrame, world.env.GrudgeHyperRecorderNote
    True(window:IsVisible()); note:SetText("Kills are not counted"); Click(world, "Start Recording"); True(not window:IsVisible())
    local bar = world.env.GrudgeHyperRecorderBar; True(bar:IsVisible()); Equal(world.recorder.Status(), "recording")
    Target(world, Enemy("Stabby")); Die(world, { { sourceName = "Stabby-Razor", spellName = "Ambush", amount = 900 }, { sourceName = "Dire Wolf", amount = 100 } })
    HonorKill(world, "Stabby Razor"); world:Fire("CHAT_MSG_COMBAT_HOSTILE_DEATH", "You have slain Stabby Razor!")
    world:Fire("CHAT_MSG_COMBAT_HONOR_GAIN", "Secretperson falls and you are glad")
    world:Slash("/grudge", "my private words"); world:Slash("/ghyper", "my mistyped secret"); world:Advance(65)
    local shown = table.concat(world:VisibleText(bar), " "); Has(shown, "1:0"); Has(shown, "of 2000 lines")
    Click(world, "Stop"); True(not bar:IsVisible()); True(window:IsVisible()); Has(table.concat(world:VisibleText(window), " "), "Your Recording")
    local edit = world.env.GrudgeHyperRecorderText; local text = edit:GetText(); Equal(text, world.recorder.Text())
    Has(text, "GrudgeHyper " .. world.ns.VERSION); Has(text, "Testing: Kills are not counted"); Has(text, "Who is who:")
    Has(text, "Enemy 1: first name and surname, on the Grudge List"); Has(text, "situation at the start"); Has(text, "situation at the end")
    Has(text, "death recorded: candidates=1 recapConfirmed=1"); Has(text, "recap source of 2 words"); Has(text, "kill recorded: stored as Enemy 1")
    Has(text, "duplicate of the kill of Enemy 1"); Has(text, "honor message without a victim: ? ? ? ? ? ?"); Has(text, "game's own text: %s dies")
    Has(text, 'chat: Enemy 1 is now on your Grudge List: "<text>"'); Has(text, "command: /ghyper <unknown>"); Has(text, "guild rally: not offered after this death: not in a guild or pact")
    for _, secret in ipairs({ "Stabby", "Razor", "Hero", "Secretperson", "private", "mistyped", "Dire", "Player-1", "\1", "\2", "|c" }) do HasNot(text, secret) end
    edit.shownText = "changed"; edit:Run("OnTextChanged", true); Equal(edit:GetText(), text, "only for copying"); Click(world, "Select All")
    for _, label in ipairs(world:VisibleText(window)) do CheckWording(label, "log recorder") end
    Click(world, "Record Again"); True(world.env.GrudgeHyperRecorderNote:IsVisible()); Equal(world.recorder.Status(), "done", "the old one stays until the next begins")
    world:Slash("/ghyper", "record"); Click(world, "Delete"); Equal(world.recorder.Status(), "off"); Equal(DB(world).recording, nil); True(note:IsVisible())
    Click(world, "Copy Recent Log"); Has(edit:GetText(), "Recent log"); Has(edit:GetText(), "kill recorded: stored as Enemy 1"); HasNot(edit:GetText(), "Stabby"); Click(world, "Back"); True(note:IsVisible())
    -- The user's own chat still tells the names.
    Has(table.concat(world.log.Lines(), "\n"), "stored as Stabby"); world:Slash("/ghyper", "log"); for _, message in ipairs(world.chat) do HasNot(message, "\1") end
    NoErrors(world)
end)

Test("log recorder: limits, reload, end by itself, deleted after a day", function()
    local world = New(); StartRecording(world); local saved = DB(world).recording
    for i = 1, 2100 do world.log.Trace("line %d", i) end
    Equal(#saved.lines, 2000); True(saved.lines[2000]:find("line 2100", 1, true)); True(saved.dropped > 100); Equal(#world.log.Recent(), 300)
    for _ = 1, 5 do world.log.Trace("again") end; Equal(#saved.lines, 2000); True(saved.lines[2000]:find("again (x5)", 1, true)); True(saved.lines[1999]:find("line 2100", 1, true), "one line for repeats")
    world.recorder.Stop(); world:Slash("/ghyper", "record"); local text = world.recorder.Text(); Has(text, "older ones dropped")
    local edit, parts = world.env.GrudgeHyperRecorderText, {}
    True(#text > 40000); parts[1] = edit:GetText(); True(#parts[1] <= 40000); True(parts[1]:find("\n$"), "whole lines")
    while world.env.GrudgeHyperRecorderFrame.pager.next:Click() do parts[#parts + 1] = edit:GetText() end
    Equal(table.concat(parts), text, "all pages together")

    local function Relog(old, seconds) return New(function(w) w.now, w.env.GrudgeHyperDB = old.now + (seconds or 0), DB(old) end) end
    world = New(); StartRecording(world, "reload"); world:Advance(60); world = Relog(world, 20)
    Equal(world.recorder.Status(), "recording"); True(world.env.GrudgeHyperRecorderBar:IsVisible()); world.log.Trace("after the reload"); Has(world.recorder.Text(), "the interface was loaded again"); Has(world.recorder.Text(), "after the reload")
    world:Advance(1690); Equal(world.recorder.Status(), "recording"); world:Advance(40); Equal(world.recorder.Status(), "done"); True(ChatHas(world, "stopped after 30 minutes"))
    True(not world.env.GrudgeHyperRecorderBar:IsVisible()); local count = #DB(world).recording.lines; world.log.Trace("too late"); Equal(#DB(world).recording.lines, count)
    world = Relog(world, 80000); Equal(world.recorder.Status(), "done"); world = Relog(world, 7000); Equal(world.recorder.Status(), "off"); Equal(DB(world).recording, nil)
    world = New(); StartRecording(world); world = Relog(world, 4000); Equal(world.recorder.Status(), "done", "forgotten"); Has(world.recorder.Text(), "30:00 minutes")
    world = New(); StartRecording(world); world = Relog(world, 90000 + 1800); Equal(world.recorder.Status(), "off")
    for _, broken in ipairs({ 5, {}, { lines = {} }, { startedAt = 5 } }) do
        world = New(function(w) w.env.GrudgeHyperDB = { schema = 2, recording = broken } end); Equal(world.recorder.Status(), "off"); world:Slash("/ghyper", "record"); NoErrors(world)
    end
    world = New(); StartRecording(world); world:Slash("/ghyper", "purgeall confirm"); Equal(world.recorder.Status(), "off"); True(not world.env.GrudgeHyperRecorderBar:IsVisible())
    world.log.Trace("nowhere"); NoErrors(world)
end)

Test("log recorder: errors of timers and buttons, blocked actions, sounds the game doesn't play", function()
    local world = New(function(w)
        w.env.debugstack = function() return "File.lua:12: in function A\n  File.lua:20: in function B\n" end
        -- The client's version passes values on.
        w.env.xpcall = function(fn, handler, ...) local values, count = { ... }, select("#", ...); return xpcall(function() return fn(unpack(values, 1, count)) end, handler) end
    end); StartRecording(world)
    local clock = world.ns.CreateClock(); clock.OnError(function(err) world.log.ReportError("Timer", err) end)
    clock.After(1, function() error("timer broke for Stabby Razor") end); world:Advance(2)
    local widgets = world.ns.CreateWidgets({ log = world.log }); widgets.CreateButton(world.env.UIParent, 50, world.ns.L("Stop"), function() error("button broke") end):Click()
    Equal(#world.errors, 2, "error addons still see them"); True(world.errors[1]:find("timer broke", 1, true))
    world:Fire("ADDON_ACTION_FORBIDDEN", "GrudgeHyper", "Reload()"); world:Fire("ADDON_ACTION_BLOCKED", "OtherAddon", "Something()")
    world.env.PlaySoundFile = function() return false end; world.soundPlayer.Play()
    Target(world, Enemy("Stabby")); Target(world, Enemy("Vexa", { realm = "Grave" })); world:Slash("/ghyper", "nearby"); for i = 1, 2 do world.toast.Show("Title " .. i, "text", nil, "achievement") end; world:Advance(3); world.recorder.Stop()
    local text = world.recorder.Text()
    Has(text, "ERROR Timer: "); Has(text, "timer broke for Enemy 1"); Has(text, "click: Stop"); Has(text, "ERROR Button: "); Has(text, "at File.lua:12: in function A < File.lua:20")
    Has(text, "ADDON_ACTION_FORBIDDEN: the game refused Reload()"); HasNot(text, "Something()"); Has(text, "sound SOUND_MARKED_1: the game did not play it"); HasNot(text, "Stabby"); HasNot(text, "Vexa")
    Has(text, "waits for a free place"); Has(text, "alert NearbyFrame: shown")
end)

Test("log recorder: names in every spelling and alphabet, and English lines in every language", function()
    local ns = New().ns; local identity = ns.CreateIdentity({ toString = ns.CreateSafeApi().ToString })
    local mask = ns.CreateNameMask({ identity = identity, ownName = "Hero Dawn", known = { identity.Canonical("Vexa Grave"), identity.Canonical("Жан Мороз"), identity.Canonical("Élodie Noir"), "ab" },
        isEnemy = function(key) return key:find("vexa", 1, true) ~= nil end, relations = function() return { "known" } end })
    local function Mark(name) return ns.NameMask.Mark(name) end
    Equal(mask.Apply(Mark("Vexa Grave") .. " and " .. Mark("Vexa-Grave") .. ", " .. Mark("Vexa") .. ", " .. Mark("Hero Dawn")), "Enemy 1 and Enemy 1, Enemy 1 (first name only), You")
    Equal(mask.Apply(Mark("Bob Frost") .. " " .. Mark("Bob Stone")), "Player 1 Player 2")
    Equal(mask.Apply("error: Vexa Grave, Vexa-Grave, Жан Мороз! Élodie-Noir; Hero"), "error: Enemy 1, Enemy 1, Player 3! Player 4; You (first name only)"); Equal(mask.Apply("grave ab hero in vexation"), "grave ab hero in vexation")
    Equal(mask.Apply("Player-1234-00AB12CD |cffffffffx|r"), "<player ID> /cffffffffx/r")
    Has(table.concat(mask.Legend(), "\n"), "Player 3: first name and surname, with letters outside of English, known")
    for _, language in ipairs({ "deDE", "frFR", "esES", "ptBR", "ruRU", "koKR" }) do
        local world = New(function(w) w.env.GetLocale = function() return language end end); world.recorder.Start("")
        Target(world, Enemy("Stabby")); Die(world, { { sourceName = "Stabby-Razor", spellName = "Ambush", amount = 900 } }); world:Slash("/grudge", "Geheimnis"); world.pvp.battleground = true; world:Fire("PVP_MATCH_ACTIVE")
        world.recorder.Stop(); local text = world.recorder.Text()
        Has(text, "Language: " .. language); Has(text, 'chat: Enemy 1 is now on your Grudge List: "<text>"'); Has(text, "PAUSED - battleground or arena"); Has(text, "chat: Death logged. 1 suspect, 1 named by the death recap. Lifetime deaths: 1.")
        Has(text, "alert KillerFrame: shown, Add to Your Grudge List?"); HasNot(text, "Stabby"); HasNot(text, "Geheimnis"); True(not text:find("[\128-\255]"), language .. " in the log"); NoErrors(world)
    end
end)

Test("log recorder: both sides of a rally, and why a call was ignored", function()
    local net = AssistNet(); local hero, jaina = net.worlds[1], net.worlds[2]
    for _, world in ipairs(net.worlds) do world.recorder.Start("") end
    net.Call(Enemy("Gank")); Click(jaina, "I'm Coming"); net.Step(3); hero.assist.Cancel(); net.Step(3)
    local own, other = hero.recorder.Text(), jaina.recorder.Text()
    Has(own, "guild rally: offered after this death: killer=Enemy 1"); Has(own, "guild rally: You calls for help against Enemy 1 in Duskwood"); Has(own, "players who should receive it=4"); Has(own, "sent CALL to the guild")
    Has(other, "received CALL from Player"); Has(other, "alert AssistFrame: shown, Player"); Has(other, "sound SOUND_RALLY: playing"); Has(other, "sent HELP to the guild"); Has(other, "canceled, own part=helping")
    local store = net.Store(2); store.calledAt["hero-dawn"] = jaina.now - 60
    hero.assist.DismissOffer(); net.Store(1).calledAt = {}; net.KillPlayer(1, Enemy("Gank")); hero.assist.CallForHelp(); net.Step(3)
    Has(jaina.recorder.Text(), "was ignored: the last one of this player was"); jaina:Fire("CHAT_MSG_ADDON", "GrudgeHyper", "1\tNEWKIND\tsecretfield", "GUILD", "Hero Dawn", "", 0, 0, "", 0)
    Has(jaina.recorder.Text(), "received NEWKIND from Player"); Has(jaina.recorder.Text(), "ignored, unknown kind"); HasNot(jaina.recorder.Text(), "secretfield")
    for _, world in ipairs(net.worlds) do
        local text = world.recorder.Text(); for _, name in ipairs({ "Hero", "Jaina", "Gank", "Razor", "Dawn" }) do HasNot(text, name) end
        NoErrors(world)
    end
end)

-- Speed, patch 1.60.2, zones and races ------------------------------------------------------------------

-- A world of a player with this many saved records.
local function Veteran(deathCount, grudgeCount, tallyCount)
    local world = New(); local server, now = Server(world), world.env.time()
    for i = 1, deathCount do
        local recap, players = {}, {}
        for k = 1, 5 do recap[k] = { sourceName = "Foe" .. (i + k) % 60 .. " Surname", spellName = "Hit", amount = k } end
        for k = 1, 2 do local name = "Foe" .. (i + k) % 60; players[k] = { key = name:lower() .. "-surname", displayKey = name .. "-Surname", name = name, realm = "Surname", class = "ROGUE", recapConfirmed = true, sources = {}, lastSeen = now - i } end
        server.deaths[i] = { id = "d" .. i, timestamp = now - 1000 - i, players = players, recapEvents = recap, vhProcessed = true, zone = "Duskwood" }
    end
    for i = 1, tallyCount do local key = "foe" .. i .. "-surname"; server.playerTallies[key] = { key = key, name = "Foe" .. i, realm = "Surname", kills = 1, deaths = 1 } end
    for i = 1, grudgeCount do local key = "foe" .. i .. "-surname"; server.grudgeList[key] = { key = key, name = "Foe" .. i, realm = "Surname", notes = {}, addedAt = now } end
    return world
end

-- Counts function calls instead of seconds, so the result is the same on every computer.
local function Calls(fn)
    local count = 0
    debug.sethook(function() count = count + 1 end, "c"); fn(); debug.sethook()
    return count
end

Test("speed: long lists cost hardly more than short ones", function()
    local function Measure(...)
        local world, cost = Veteran(...), {}
        local function Meet(i) world.units.nameplate1 = Enemy("Plate" .. i, { realm = "Seen" }); world:Fire("NAME_PLATE_UNIT_ADDED", "nameplate1") end
        Meet(1); world:Slash("/ghyper", ""); Bookmark(world, "vengeance"); Bookmark(world, "history"); Bookmark(world, "config") -- the first time prepares the lists
        cost.enemy = Calls(function() Meet(2) end)
        cost.mouseover = Calls(function() world.units.mouseover = world.units.nameplate1; world:Fire("UPDATE_MOUSEOVER_UNIT"); world:Advance(1) end)
        cost.kill = Calls(function() HonorKill(world, "Plate2 Seen") end); world:Advance(20)
        cost.death = Calls(function() Die(world, { { sourceName = "Plate2 Seen", spellName = "Hit", amount = 3 } }) end)
        cost.history = Calls(function() Bookmark(world, "history") end)
        NoErrors(world)
        return cost
    end
    local short, long = Measure(20, 10, 40), Measure(200, 100, 400)
    for what, calls in pairs(short) do True(long[what] < (what == "history" and 3 or 2) * calls, -- the page also goes once through the Grudge List
         string.format("%s: %d calls with short lists, %d with long ones", what, calls, long[what])) end
end)

Test("names: the index finds the same players as reading the whole list", function()
    local world = New(); local players, identity = world.players, world.identity
    math.randomseed(7)
    local function Name() return "Foe" .. math.random(6), ({ "", "Dark", "Razor", "Bloom" })[math.random(4)] end
    local function Compare(round)
        for i = 1, 6 do
            for _, surname in ipairs({ "", "Dark", "Razor", "Bloom", "Other" }) do
                local canonical = identity.Canonical(nil, "Foe" .. i, surname)
                local function HasOther(own) -- the rule of the repository, read from all three lists
                    local name, realm = identity.SplitCanonical(own)
                    for _, list in ipairs({ players.Grudges(), players.AllTallies(), players.Encounters() }) do
                        for key, entry in pairs(list) do
                            local other = identity.EntryCanonical(key, entry); local otherName, otherRealm = identity.SplitCanonical(other)
                            if realm ~= "" and otherName == name and otherRealm ~= "" and other ~= own then return true end
                        end
                    end
                    return false
                end
                for field, list in pairs({ FindGrudge = players.Grudges(), FindEncounter = players.Encounters() }) do
                    local _, expected = identity.FindEntry(list, canonical, HasOther); local _, found = players[field](canonical)
                    Equal(found, expected, "round " .. round .. " " .. field .. " " .. canonical)
                end
                Equal(players.DeathCount(canonical), players.DeathCounts()[canonical] or 0, "deaths by " .. canonical)
            end
        end
    end
    for round = 1, 60 do
        local name, surname = Name(); local key = identity.Canonical(nil, name, surname); local what = math.random(5)
        if what == 1 then
            local entry, old = players.FindGrudge(key); entry = entry or {}; entry.key, entry.name, entry.realm = key, name, surname; players.SaveGrudge(key, entry, old)
        elseif what == 2 then
            local _, old = players.FindGrudge(key); if old then players.DeleteGrudge(old) end
        elseif what == 3 then
            players.CountTally("deaths", key, name, surname, world.env.time())
        elseif what == 4 then
            local entry, old = players.FindEncounter(key); entry = entry or {}; old = old or key; entry.key, entry.displayKey, entry.name, entry.lastSeen = old, key, name, world.env.time()
            if surname ~= "" or not entry.realm then entry.realm = surname end
            players.SaveEncounter(old, entry)
        elseif round % 20 == 0 then
            players.ClearEncounters()
        end
        Compare(round)
    end
end)

Test("patch 1.60.2: a hidden own name does not become another character", function()
    local world = New(function(w) w.units.player.realm = "Dawn" end)
    local open = world.env.UnitNameUnmodified
    Equal(world.inspector.OwnFullName(), "Hero Dawn")
    for _, hidden in ipairs({ function() return Mock.Secret(), Mock.Secret() end, function() return "Hero", Mock.Secret() end, function() end }) do
        world.env.UnitNameUnmodified = hidden
        Equal(world.inspector.OwnFullName(), "Hero Dawn"); HonorKill(world, "Rogue" .. #Server(world).kills .. " Dark"); world:Advance(20)
    end
    for _, kill in ipairs(Server(world).kills) do Equal(kill.characterFullName, "Hero Dawn-PVP") end
    Equal(#Server(world).kills, 3); Equal(Count(Server(world).characters), 1); world.env.UnitNameUnmodified = open; NoErrors(world)
    -- Never readable: nothing is filed under a made-up character.
    local other = New(function(w) w.units.player.name = Mock.Secret() end)
    True(not other.inspector.KnowsOwnName()); Equal(Count(Server(other).characters), 0); NoErrors(other)
end)

-- The Barrens is map 10 with the cave 11 in it, Duskwood is map 20. Continents have no zone.
local function Maps(barrens, duskwood)
    return { [10] = { mapType = 3, parentMapID = 1, name = barrens }, [11] = { mapType = 5, parentMapID = 10, name = "Cave" }, [20] = { mapType = 3, parentMapID = 1, name = duskwood }, [1] = { mapType = 2, parentMapID = 0, name = "Continent" } }
end
local function Travel(world, mapId, zone, maps)
    world.maps, world.env.C_Map.GetMapInfo = maps, function(id) return maps[id] end
    world.zone, world.place = zone, { mapId }; world:Fire("ZONE_CHANGED_NEW_AREA")
end

Test("zones: the map decides, not the name in one language", function()
    local world = New(); local worldMap, Same = world.worldMap, world.ns.AssistCall.IsSameZone
    local maps = Maps("The Barrens", "Duskwood")
    for mapId, zoneId in pairs({ [10] = 10, [11] = 10, [20] = 20 }) do Travel(world, mapId, "X", maps); Equal(worldMap.CurrentZoneId(), zoneId) end
    Travel(world, 1, "X", maps); Equal(worldMap.CurrentZoneId(), nil); Travel(world, 99, "X", maps); Equal(worldMap.CurrentZoneId(), nil)
    Equal(worldMap.Name(10), "The Barrens"); Equal(worldMap.Name(99), nil); Equal(worldMap.Name(nil), nil)
    True(Same({ zone = "The Barrens", zoneId = 10 }, "Brachland", 10)); True(not Same({ zone = "The Barrens", zoneId = 10 }, "The Barrens", 20))
    True(Same({ zone = "The Barrens" }, "The Barrens", 10), "an earlier version sends the name only"); True(not Same({ zone = "The Barrens" }, "Brachland", 10)); True(not Same({ zone = "" }, "", nil))
end)

Test("zones: Kindred and rallies work between two languages", function()
    -- Ann never saw Bob, so her warning only tells the zone.
    for _, case in ipairs({ { map = 10, zone = "Brachland", isShown = true }, { map = 11, zone = "Brachland", isShown = true }, { map = 20, zone = "Dämmerwald" } }) do
        local net = KinNet(); local ann, bob = net.worlds[1], net.worlds[2]; ann.roster = { "Ann Dawn" }
        ann.zone = "The Barrens"; Travel(ann, 10, "The Barrens", Maps("The Barrens", "Duskwood")); Travel(bob, case.map, case.zone, Maps("Brachland", "Dämmerwald"))
        net.See(2, 1); net.Step(12); net.See(2, nil); net.Die(1, GANK); Equal(net.Sent(1, "WARN"), 1)
        for _, message in ipairs(ann.outbox) do if message.text:find("WARN", 1, true) then True(message.text:find("The Barrens\t0\t0\t0\t10", 1, true), message.text) end end
        Equal(ChatHas(bob, "was killed by") and ChatHas(bob, "in Brachland."), case.isShown == true)
        NoErrors(ann); NoErrors(bob)
    end
    local net = AssistNet(); local hero, jaina, thrall = net.worlds[1], net.worlds[2], net.worlds[3]
    Travel(hero, 10, "The Barrens", Maps("The Barrens", "Duskwood")); Travel(jaina, 10, "Brachland", Maps("Brachland", "Dämmerwald")); Travel(thrall, 20, "Dämmerwald", Maps("Brachland", "Dämmerwald"))
    net.Call(Enemy("Gank"))
    True(ChatHas(jaina, "Hero Dawn needs help against Gank Razor in Brachland.")); True(ChatHas(thrall, "in Brachland."))
    Equal(jaina.assist.IsOnSameMap(jaina.assist.Calls()[1]), true); Equal(thrall.assist.IsOnSameMap(thrall.assist.Calls()[1]), false)
    for _, world in ipairs(net.worlds) do NoErrors(world) end
end)

Test("races: a Skyborne of the user's faction is no suspect", function()
    local function DieTo(prepare)
        local world = New(); local foe = { name = "Sky", realm = "Bloom", class = "DRUID", race = "Skyborne", guid = "Player-1-Sky" }
        world.byGUID[foe.guid] = foe; prepare(world, foe)
        Die(world, { { sourceName = "Sky Bloom", sourceGUID = foe.guid, spellName = "Wrath", amount = 500 } }); NoErrors(world)
        return #Server(world).deaths[1].players
    end
    local function Seen(faction) return function(world, foe) world.units.nameplate7 = foe; foe.faction = faction end end
    Equal(DieTo(Seen("Alliance")), 0, "in view, own faction"); Equal(DieTo(Seen("Horde")), 1, "in view, enemy"); Equal(DieTo(function() end), 1, "not in view: most likely an enemy")
    Equal(DieTo(function(world, foe) world.units.party1 = foe; foe.faction = "Alliance"; world.env.UnitTokenFromGUID = nil end), 0, "group member")
end)

-- Sharing question ----------------------------------------------------------------------------------------

Test("sharing: a new user shares nothing before they answer", function()
    local world = New(function(w) w.isNewUser = true; w.combat = true end); local config = DB(world).config
    local function Window() local frame = world.env.GrudgeHyperSharingFrame; return frame and frame:IsVisible() and frame or nil end
    world:Advance(30); Equal(Window(), nil, "not during a fight"); world.combat = false; world:Advance(10); True(Window(), "after the fight")
    Equal(config.shareProfile, false); Equal(config.shareKindred, false); Equal(config.shareGuild, false)
    world.units.nameplate1 = STRANGER; world.units.mouseover = STRANGER; world:Fire("UPDATE_MOUSEOVER_UNIT"); world:Advance(20)
    Hear(world, "Thom Plain", "WHISPER", "ASK", 0, 100, 1, "1.0.0"); Hear(world, "Thom Plain", "WHISPER", "KIN", 1, "ROGUE", 9); world:Advance(5)
    Equal(#(world.outbox or {}), 0, "nothing is sent")
    local boxes = Window().boxes; Equal(#boxes, 2); for _, box in ipairs(boxes) do Equal(box:GetChecked(), true, "suggested") end
    Window():Hide(); Equal(config.shareProfile, false, "closed without an answer"); Equal(config.sharingAsked, false)
    world:Slash("/ghyper", "sharing"); boxes[1]:Click(); Click(world, "Save")
    Equal(Window(), nil); Equal(config.shareProfile, false); Equal(config.shareKindred, true); Equal(config.sharingAsked, true)
    world:Slash("/ghyper", "sharing"); Equal(boxes[1]:GetChecked(), false, "shows the settings"); Equal(boxes[2]:GetChecked(), true); Window():Hide()
    world:Slash("/ghyper", "clear confirm"); world:Advance(5); Equal(Window(), nil, "clearing the history keeps the answer")
    world:Slash("/ghyper", "resetkeep confirm"); Equal(DB(world).config.shareKindred, false); world:Advance(5); True(Window(), "asks again after a reset"); NoErrors(world)
end)

Test("sharing: earlier users keep their choice and are not asked", function()
    for _, isOn in ipairs({ true, false }) do
        local world = New(function(w) w.isNewUser = true; w.env.GrudgeHyperDB = { schema = 2, config = { profileNoticeShown = true, kindredNoticeShown = true, shareProfile = isOn, shareKindred = isOn } } end)
        world:Advance(30); local config = DB(world).config
        Equal(world.env.GrudgeHyperSharingFrame, nil); Equal(config.sharingAsked, true); Equal(config.shareProfile, isOn); Equal(config.shareKindred, isOn); Equal(config.profileNoticeShown, nil); NoErrors(world)
    end
    local world = New(function(w) w.isNewUser = true; w.env.GrudgeHyperDB = { schema = 2, config = {} } end)
    world:Advance(5); True(world.env.GrudgeHyperSharingFrame:IsVisible(), "never told"); NoErrors(world)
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
