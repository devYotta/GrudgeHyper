-- GrudgeHyper App/SlashCommands.lua
-- /ghyper <command>, and /grudge "message" unless another addon uses that one. Destructive commands need a trailing "confirm".
local _, ns = ...

local L = ns.L

-- Whether another addon already uses /grudge. The ones known to do so load first, see OptionalDeps in the .toc file.
local function IsGrudgeTaken()
    if type(C_AddOns) == "table" and type(C_AddOns.IsAddOnLoaded) == "function" then
        local ok, isLoaded = pcall(C_AddOns.IsAddOnLoaded, "Grudgekeeper")
        if ok and isLoaded then return true end
    end
    for id in pairs(SlashCmdList) do
        local number = 1
        local command = _G["SLASH_" .. tostring(id) .. number]
        while type(command) == "string" do
            if command:lower() == "/grudge" then return true end
            number = number + 1
            command = _G["SLASH_" .. tostring(id) .. number]
        end
    end
    return false
end

--- The command that puts the target on the Grudge List, for texts. /ghyper add always works.
ns.ADD_COMMAND = IsGrudgeTaken() and "/ghyper add" or "/grudge"

local HELP = {
    L("Commands:"),
    L("%s \"note\" puts your target on the Grudge List", ns.ADD_COMMAND),
    L("/ghyper opens or closes the window, /ghyper vh goes straight to the Vengeance Hall"),
    L("/ghyper size 100 sets the size of the window, from 70 to 130 percent"),
    L("/ghyper language de shows GrudgeHyper in German. The others are en, fr, es, pt, ru and ko, and auto follows the game"),
    L("/ghyper stats and /ghyper vp show your record and your rank"),
    L("/ghyper banner previews the kill banner, a different one each time. Pick one with a number:"),
    L("/ghyper banner 1 Grudge, 2 Revenge, 3 Streak, 4 Pact, 5 The Hunt, 6 Giant, 7 Nemesis, 8 Comeback"),
    L("/ghyper screenshot tries out the trophy screenshot of a kill from The Hunt"),
    L("/ghyper badge previews the target badge for a few seconds. Pick one with a number:"),
    L("/ghyper badge 1 The Hunt, 2 Pact, 3 Nemesis, 4 Wanted, 5 Rival, 6 Grudge, 7 Avenged, 8 Pardoned"),
    L("/ghyper edit lets you move the groups of alerts to where you want them"),
    L("/ghyper nearby shows an example of the nearby alert and the nameplate icons"),
    L("/ghyper history shows the enemies you've come across, /ghyper deaths and /ghyper kills the recaps"),
    L("/ghyper guild opens the Guild Vendetta tab, /ghyper assist shows the rallies of your guild"),
    L("/ghyper bloodbound opens the overview of Kindred and your pact, /ghyper kindred shows players nearby"),
    L("/ghyper pact shows your pact, /ghyper pact invite opens the invitation, /ghyper pact target names your enemy target"),
    L("/ghyper nominate puts your target on your guild's Hunt"),
    L("/ghyper profile shows the GrudgeHyper profile of your target, or your own"),
    L("/ghyper sharing asks again what you want to share with other players"),
    L("/ghyper clear, resetkeep, purgeall and import manage your data (each one asks first)"),
    L("/ghyper record opens the Log Recorder, for when something doesn't work"),
    L("/ghyper debug, probe, log and trace help with troubleshooting"),
    L("/ghyper net self tests alone whether hidden messages arrive, /ghyper net tests it with your target and your guild"),
    L("/ghyper net offline tests what the game does with a message to a player who is not online"),
}

--- deps: database, servers, grudges, window, killBanner, badges, profilePanel, networkTest, nominations, pactNaming, pactInvite, view,
---       nearbyWindow, nameplateIcons, noticeEditor, recorderWindow, sharingWindow, maintenance, diagnostics, languageChoice, vengeance, identity, log
function ns.CreateSlashCommands(deps)
    local database, servers, grudges, window = deps.database, deps.servers, deps.grudges, deps.window
    local killBanner, maintenance, diagnostics = deps.killBanner, deps.maintenance, deps.diagnostics
    local badges = deps.badges
    local vengeance, identity, log = deps.vengeance, deps.identity, deps.log

    local function OpenVengeanceHall()
        window.ShowTab("vengeance")
    end

    local function OpenBloodbound()
        deps.view.bloodboundPage = "overview"
        window.ShowTab("bloodbound")
    end

    local function OpenHistory(page)
        return function()
            deps.view.historyPage = page
            window.ShowTab("history")
        end
    end

    local function OpenKindred()
        deps.view.bloodboundPage = "kindred"
        window.ShowTab("bloodbound")
    end

    local function OpenPact(page)
        return function()
            deps.view.bloodboundPage, deps.view.pactPage = "pact", page
            window.ShowTab("bloodbound")
        end
    end

    local function Import()
        if not maintenance.CanImport() then
            log.Print(L("No CamelGrudge data found. Log in once with CamelGrudge enabled (or copy over its SavedVariables file), then try again."))
        else
            log.Print(L("|cffff6655Warning:|r This replaces everything in GrudgeHyper with a copy of your CamelGrudge data. Type /ghyper import confirm if you're sure."))
        end
    end

    local COMMANDS = {
        stats = diagnostics.Stats,
        size = function() window.SetSize() end,
        probe = diagnostics.Probe,
        log = diagnostics.Log,
        trace = diagnostics.ToggleTrace,
        record = function() deps.recorderWindow.Open() end,
        sharing = function() deps.sharingWindow.Open() end,
        banner = killBanner.Preview,
        screenshot = killBanner.TestScreenshot,
        badge = badges.Preview,
        nearby = function()
            deps.nearbyWindow.Preview()
            if deps.nameplateIcons.Preview() == 0 then
                log.Print(L("No nameplates on screen. Turn them on and stand near other players or creatures to see the icons."))
            end
        end,
        edit = function() deps.noticeEditor.Open() end,
        profile = deps.profilePanel.Run,
        history = OpenHistory("encounters"),
        deaths = OpenHistory("deaths"),
        kills = OpenHistory("kills"),
        guild = function() window.ShowTab("guild") end,
        assist = function()
            deps.view.guildPage = "assist"
            window.ShowTab("guild")
        end,
        kindred = OpenKindred,
        bloodbound = OpenBloodbound,
        pact = OpenPact("targets"),
        ["pact rally"] = OpenPact("rally"),
        ["pact invite"] = deps.pactInvite.OpenForTarget,
        ["pact target"] = deps.pactNaming.AskTarget,
        nominate = deps.nominations.AskTarget,
        net = deps.networkTest.Run,
        ["net self"] = deps.networkTest.Self,
        ["net burst"] = deps.networkTest.Burst,
        ["net offline"] = deps.networkTest.Offline,
        vp = vengeance.PrintSummary,
        vh = OpenVengeanceHall,
        vengeance = OpenVengeanceHall,
        clear = function()
            log.Print(L("This clears your PvP history, kill log and death recaps on %s. Lifetime totals stay. Type /ghyper clear confirm to go ahead.", servers.ActiveKey()))
        end,
        ["clear confirm"] = maintenance.ClearLogs,
        purgeall = function()
            log.Print(L("|cffff6655Warning:|r This deletes everything on every ruleset: Grudge List, Vengeance Hall, logs, totals and settings. Type /ghyper purgeall confirm if you're sure."))
        end,
        ["purgeall confirm"] = maintenance.PurgeAll,
        resetkeep = function()
            log.Print(L("This deletes logs, totals, characters and settings on every ruleset, but keeps your Grudge List and Vengeance Hall. Type /ghyper resetkeep confirm to go ahead."))
        end,
        ["resetkeep confirm"] = maintenance.FreshStart,
        import = Import,
        ["import confirm"] = function()
            if not maintenance.ImportLegacy() then Import() end
        end,
    }

    for number = 1, #ns.KillMoments.KINDS do
        COMMANDS["banner " .. number] = function() killBanner.Preview(number) end
    end

    for number = 1, #ns.TargetMarks.KINDS do
        COMMANDS["badge " .. number] = function() badges.Preview(number) end
    end

    local function HandlePanelCommand(message)
        local command = string.lower(identity.Trim(message)):gsub("%s+", " ")
        -- Only what is known: the rest could be a note.
        log.Trace("command: /ghyper %s", (COMMANDS[command] or command == "" or command == "debug") and command or command:match("^add%f[%s%z]") and "add <text>"
            or command:match("^language ?%a*$") or command:match("^size %d+%%?$") or "<unknown>")
        if command == "debug" then
            diagnostics.Debug() -- works even when the database failed to open
        elseif not database.IsOpen() then
            log.Print(L("Still loading. Try again in a moment."))
        elseif command == "" then
            window.Toggle()
        elseif command:match("^%S+") == "add" then
            grudges.AddTarget(identity.Trim(message):match("^%S+%s*(.*)$")) -- the note keeps its capital letters
        elseif COMMANDS[command] then
            COMMANDS[command]()
        elseif command:match("^language ?%a*$") then
            deps.languageChoice.Select(command:match("^language (%a+)$"))
        elseif command:match("^size %d+%%?$") then
            window.SetSize(tonumber(command:match("%d+")))
        else
            for _, line in ipairs(HELP) do log.Show(line) end
        end
    end

    -- The client looks for these globals; they cannot live in the addon namespace.
    _G.SLASH_GRUDGEHYPER_PANEL1 = "/ghyper"
    _G.SLASH_GRUDGEHYPER_PANEL2 = "/grudgehyper"
    if not _G.SLASH_CAMELGRUDGE_PANEL1 then
        _G.SLASH_GRUDGEHYPER_PANEL3 = "/cgrudge" -- old habit; left to CamelGrudge while that is loaded
    end
    SlashCmdList["GRUDGEHYPER_PANEL"] = HandlePanelCommand
    if ns.ADD_COMMAND == "/grudge" then
        _G.SLASH_GRUDGEHYPER_ADD1 = "/grudge"
        SlashCmdList["GRUDGEHYPER_ADD"] = grudges.AddTarget
    end

    return { Run = HandlePanelCommand }
end
