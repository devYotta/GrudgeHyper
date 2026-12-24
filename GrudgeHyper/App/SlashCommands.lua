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
    L("/ghyper edit lets you move the groups of alerts to where you want them, /ghyper alerts shows several of each at once"),
    L("/ghyper nearby shows an example of the nearby alert and the nameplate icons, /ghyper corpse one of the corpse warning"),
    L("/ghyper history shows the enemies you've come across, /ghyper deaths and /ghyper kills the recaps"),
    L("/ghyper kills demo fills the Kill Recaps with an example, /ghyper killer shows the question after a death"),
    L("/ghyper guild opens the Guild Vendetta tab, /ghyper guild demo fills it with an example"),
    L("/ghyper guild master is the same example from the guild master's side"),
    L("/ghyper assist shows rallies. To try it alone: /ghyper assist demo and /ghyper assist death"),
    L("/ghyper bloodbound opens the overview of Kindred and your pact, /ghyper bloodbound demo shows an example"),
    L("/ghyper kindred shows players nearby. To try it alone: /ghyper kindred demo and /ghyper kindred death"),
    L("/ghyper pact shows your pact, /ghyper pact invite opens the invitation, /ghyper pact target names your enemy target"),
    L("To try a pact alone: /ghyper pact demo, then /ghyper pact found, invitation, sighting, rally demo or death"),
    L("/ghyper nominate puts your target on your guild's Hunt"),
    L("/ghyper profile shows the GrudgeHyper profile of your target, or your own"),
    L("/ghyper clear, resetkeep, purgeall and import manage your data (each one asks first)"),
    L("/ghyper debug, probe, log and trace help with troubleshooting"),
    L("/ghyper net self tests alone whether hidden messages arrive, /ghyper net tests it with your target and your guild"),
    L("/ghyper net offline tests what the game does with a message to a player who is not online"),
}

--- deps: database, servers, grudges, killRecaps, grudgePrompt, window, toast, killBanner, badges, profilePanel, networkTest, wanted, nominations,
---       assist, kindred, pact, pactTargets, pactNaming, pactRally, pactInvite, bloodboundSummary, view,
---       nearbyWindow, nameplateIcons, corpse, noticeEditor, maintenance, diagnostics, languageChoice, vengeance, identity, log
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

    -- Opens a page of the pact; run is called first.
    local function OpenPact(page, run)
        return function()
            if run then run() end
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
        banner = killBanner.Preview,
        screenshot = killBanner.TestScreenshot,
        badge = badges.Preview,
        nearby = function()
            deps.nearbyWindow.RunDemo()
            if deps.nameplateIcons.RunDemo() == 0 then
                log.Print(L("No nameplates on screen. Turn them on and stand near other players or creatures to see the icons."))
            end
        end,
        corpse = deps.corpse.RunDemo,
        edit = function() deps.noticeEditor.Open() end,
        alerts = function()
            for _, demo in ipairs({ deps.assist.RunDemoTwo, deps.pact.RunDemoInvitation, deps.grudgePrompt.RunDemo, deps.kindred.RunDemoWarning,
                deps.kindred.RunDemoWarning, deps.nearbyWindow.RunDemo, deps.toast.RunDemo, killBanner.RunDemo }) do demo() end
        end,
        profile = deps.profilePanel.Run,
        history = OpenHistory("encounters"),
        deaths = OpenHistory("deaths"),
        kills = OpenHistory("kills"),
        killer = deps.grudgePrompt.RunDemo,
        ["kills demo"] = function()
            deps.killRecaps.ToggleDemo()
            OpenHistory("kills")()
        end,
        guild = function() window.ShowTab("guild") end,
        assist = function()
            deps.view.guildPage = "assist"
            window.ShowTab("guild")
        end,
        ["assist demo"] = deps.assist.RunDemo,
        ["assist death"] = deps.assist.RunDemoDeath,
        ["guild demo"] = function()
            deps.wanted.ToggleDemo()
            window.ShowTab("guild")
        end,
        ["guild master"] = function()
            deps.wanted.ToggleDemo(true)
            deps.view.guildPage = "reports"
            window.ShowTab("guild")
        end,
        kindred = OpenKindred,
        bloodbound = OpenBloodbound,
        ["bloodbound demo"] = function()
            deps.bloodboundSummary.ToggleDemo()
            OpenBloodbound()
        end,
        ["kindred demo"] = function()
            deps.kindred.ToggleDemo()
            OpenKindred()
        end,
        ["kindred death"] = deps.kindred.RunDemoWarning,
        pact = OpenPact("targets"),
        ["pact demo"] = OpenPact("targets", deps.pact.ToggleDemo),
        ["pact found"] = OpenPact("members", deps.pact.RunDemoFounding),
        ["pact invitation"] = deps.pact.RunDemoInvitation,
        ["pact sighting"] = deps.pactTargets.RunDemoSighting,
        ["pact rally"] = OpenPact("rally"),
        ["pact rally demo"] = OpenPact("rally", deps.pactRally.RunDemo),
        ["pact death"] = deps.pactRally.RunDemoDeath,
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
            for _, line in ipairs(HELP) do log.Print(line) end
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
