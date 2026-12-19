-- GrudgeHyper App/SlashCommands.lua
-- /ghyper <command> and /grudge "message". Destructive commands need a trailing "confirm".
local _, ns = ...

--- deps: database, servers, grudges, window, killBanner, maintenance, diagnostics, vengeance, identity, log
function ns.CreateSlashCommands(deps)
    local database, servers, grudges, window = deps.database, deps.servers, deps.grudges, deps.window
    local killBanner, maintenance, diagnostics = deps.killBanner, deps.maintenance, deps.diagnostics
    local vengeance, identity, log = deps.vengeance, deps.identity, deps.log

    local function OpenVengeanceHall()
        window.ShowTab("vengeance")
    end

    local function Import()
        if not maintenance.CanImport() then
            log.Print("No CamelGrudge data found. Enable CamelGrudge for one login (or copy its SavedVariables file), then try again.")
        else
            log.Print("|cffff6655Warning:|r This replaces ALL GrudgeHyper data with a copy of your CamelGrudge data. Type /ghyper import confirm to proceed.")
        end
    end

    local COMMANDS = {
        stats = diagnostics.Stats,
        probe = diagnostics.Probe,
        log = diagnostics.Log,
        trace = diagnostics.ToggleTrace,
        banner = killBanner.Preview,
        vp = vengeance.PrintSummary,
        vh = OpenVengeanceHall,
        vengeance = OpenVengeanceHall,
        clear = function()
            log.Print("To clear GrudgeHyper logs & addon combat sessions (while keeping lifetime tallies) on " .. servers.ActiveKey() .. ", type /ghyper clear confirm.")
        end,
        ["clear confirm"] = maintenance.ClearLogs,
        purgeall = function()
            log.Print("|cffff6655Warning:|r This purges ALL GrudgeHyper cached data, addon combat sessions, characters, logs, tallies, and settings. Type /ghyper purgeall confirm to proceed.")
        end,
        ["purgeall confirm"] = maintenance.PurgeAll,
        resetkeep = function()
            log.Print("This resets addon combat sessions, character data, logs, tallies, and settings for a fresh start while keeping your Grudge List. Type /ghyper resetkeep confirm to proceed.")
        end,
        ["resetkeep confirm"] = maintenance.FreshStart,
        import = Import,
        ["import confirm"] = function()
            if not maintenance.ImportLegacy() then Import() end
        end,
    }

    local function HandlePanelCommand(message)
        local command = string.lower(identity.Trim(message)):gsub("%s+", " ")
        if command == "debug" then
            diagnostics.Debug() -- works even when the database failed to open
        elseif not database.IsOpen() then
            log.Print("GrudgeHyper database is not ready yet.")
        elseif command == "" then
            window.Toggle()
        elseif COMMANDS[command] then
            COMMANDS[command]()
        else
            log.Print("Commands: /ghyper, /ghyper stats, /ghyper vp, /ghyper vh, /ghyper banner, /ghyper probe, /ghyper log, /ghyper trace, /ghyper debug, /ghyper import, /ghyper clear confirm, /ghyper resetkeep confirm, /ghyper purgeall confirm | Add target: /grudge \"message\"")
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
