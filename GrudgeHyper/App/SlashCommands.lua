-- GrudgeHyper App/SlashCommands.lua
-- /ghyper <command> and /grudge "message". Destructive commands need a trailing "confirm".
local _, ns = ...

local HELP = {
    "Commands:",
    "/grudge \"note\" puts your target on the Grudge List",
    "/ghyper opens or closes the window, /ghyper vh goes straight to the Vengeance Hall",
    "/ghyper stats and /ghyper vp show your record and your rank",
    "/ghyper banner previews the kill banner, a different one each time. Pick one with a number:",
    "/ghyper banner 1 Grudge, 2 Revenge, 3 Streak, 4 Giant, 5 Nemesis, 6 Comeback",
    "/ghyper badge previews the target badge for a few seconds. Pick one with a number:",
    "/ghyper badge 1 Guild Bounty, 2 Nemesis, 3 Wanted, 4 Rival, 5 Grudge, 6 Avenged, 7 Pardoned",
    "/ghyper guild opens the Guild Vendetta tab, /ghyper guild demo fills it with an example",
    "/ghyper guild master is the same example from the guild master's side",
    "/ghyper assist shows calls for help. To try it alone: /ghyper assist demo and /ghyper assist death",
    "/ghyper nominate puts your target on your guild's Most Wanted list",
    "/ghyper profile shows the GrudgeHyper profile of your target, or your own",
    "/ghyper clear, resetkeep, purgeall and import manage your data (each one asks first)",
    "/ghyper debug, probe, log and trace help with troubleshooting",
    "/ghyper net tests the connection to your target and your guild, /ghyper net burst tests its speed",
}

--- deps: database, servers, grudges, window, killBanner, badges, profilePanel, networkTest, wanted, assist, view, maintenance,
---       diagnostics, vengeance, identity, log
function ns.CreateSlashCommands(deps)
    local database, servers, grudges, window = deps.database, deps.servers, deps.grudges, deps.window
    local killBanner, maintenance, diagnostics = deps.killBanner, deps.maintenance, deps.diagnostics
    local badges = deps.badges
    local vengeance, identity, log = deps.vengeance, deps.identity, deps.log

    local function OpenVengeanceHall()
        window.ShowTab("vengeance")
    end

    local function Import()
        if not maintenance.CanImport() then
            log.Print("No CamelGrudge data found. Log in once with CamelGrudge enabled (or copy over its SavedVariables file), then try again.")
        else
            log.Print("|cffff6655Warning:|r This replaces everything in GrudgeHyper with a copy of your CamelGrudge data. Type /ghyper import confirm if you're sure.")
        end
    end

    local COMMANDS = {
        stats = diagnostics.Stats,
        probe = diagnostics.Probe,
        log = diagnostics.Log,
        trace = diagnostics.ToggleTrace,
        banner = killBanner.Preview,
        badge = badges.Preview,
        profile = deps.profilePanel.Run,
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
            deps.view.guildPage = "manage"
            window.ShowTab("guild")
        end,
        nominate = deps.wanted.NominateTarget,
        net = deps.networkTest.Run,
        ["net burst"] = deps.networkTest.Burst,
        vp = vengeance.PrintSummary,
        vh = OpenVengeanceHall,
        vengeance = OpenVengeanceHall,
        clear = function()
            log.Print("This clears your PvP history, kill log and death recaps on " .. servers.ActiveKey() .. ". Lifetime totals stay. Type /ghyper clear confirm to go ahead.")
        end,
        ["clear confirm"] = maintenance.ClearLogs,
        purgeall = function()
            log.Print("|cffff6655Warning:|r This deletes everything on every ruleset: Grudge List, Vengeance Hall, logs, totals and settings. Type /ghyper purgeall confirm if you're sure.")
        end,
        ["purgeall confirm"] = maintenance.PurgeAll,
        resetkeep = function()
            log.Print("This deletes logs, totals, characters and settings on every ruleset, but keeps your Grudge List and Vengeance Hall. Type /ghyper resetkeep confirm to go ahead.")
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
            log.Print("Still loading. Try again in a moment.")
        elseif command == "" then
            window.Toggle()
        elseif COMMANDS[command] then
            COMMANDS[command]()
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
    _G.SLASH_GRUDGEHYPER_ADD1 = "/grudge"
    SlashCmdList["GRUDGEHYPER_ADD"] = grudges.AddTarget

    return { Run = HandlePanelCommand }
end
