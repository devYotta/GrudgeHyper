-- GrudgeHyper App/Bootstrap.lua
-- Composition root: the only file that knows which concrete module goes where. Runs once, after every
-- other file was loaded. Saved data is not available yet; it is opened at ADDON_LOADED (GameEvents.lua).
local _, ns = ...

local container = ns.CreateContainer()
local Register = container.Register

-- Platform -----------------------------------------------------------------------------------------
Register("safeApi", ns.CreateSafeApi)
Register("clock", ns.CreateClock)
Register("log", ns.CreateLogger, { "safeApi", "clock" })
Register("bus", function(deps)
    return ns.CreateEventBus({
        onError = function(event, err) deps.log.ReportError("Bus " .. event, err) end,
    })
end, { "log" })
Register("identity", function(deps)
    return ns.CreateIdentity({ toString = deps.safeApi.ToString })
end, { "safeApi" })
Register("units", ns.CreateUnitInspector, { "safeApi", "identity" })
Register("layers", ns.CreateLayerTracker, { "units", "clock", "bus" })
Register("environment", ns.CreatePvPEnvironment, { "safeApi" })
Register("deathRecap", ns.CreateDeathRecap, { "safeApi", "identity", "units" })
Register("meter", ns.CreateDamageMeter, { "safeApi", "identity", "units" })
Register("gameEvents", ns.CreateGameEvents, { "log" })

-- Data ---------------------------------------------------------------------------------------------
Register("database", function() return ns.CreateDatabase({ globals = _G }) end)
Register("settings", ns.CreateSettings, { "database", "bus" })
Register("servers", ns.CreateServerRepository, { "database", "identity", "units" })
Register("players", ns.CreatePlayerRepository, { "database", "servers", "identity", "settings", "clock" })
Register("journal", ns.CreateJournalRepository, { "database", "servers", "settings" })
Register("vengeanceRepo", ns.CreateVengeanceRepository, { "servers", "clock", "log" })

-- Services -----------------------------------------------------------------------------------------
Register("sounds", ns.CreateSoundPlayer, { "safeApi", "clock", "settings" })
Register("rulesets", ns.CreateRulesetService,
    { "database", "servers", "units", "identity", "safeApi", "clock", "bus", "log" })
Register("queries", ns.CreatePlayerQueries, { "players", "identity" })
Register("encounters", ns.CreateEncounterService,
    { "players", "identity", "units", "layers", "environment", "settings", "clock", "bus", "log" })
Register("grudges", ns.CreateGrudgeService,
    { "database", "players", "identity", "units", "environment", "encounters", "settings",
      "safeApi", "clock", "bus", "log" })
Register("kills", ns.CreateKillService,
    { "database", "journal", "servers", "players", "identity", "units", "environment", "encounters",
      "rulesets", "safeApi", "clock", "bus", "log" })
Register("deaths", ns.CreateDeathService,
    { "database", "journal", "servers", "players", "identity", "environment", "layers", "deathRecap", "rulesets",
      "units", "meter", "settings", "clock", "bus", "log" })
Register("sessions", ns.CreateCombatSessionService,
    { "database", "journal", "meter", "environment", "settings", "clock", "bus" })
Register("progress", ns.CreateVengeanceProgress, { "vengeanceRepo", "clock", "bus" })
Register("vengeance", ns.CreateVengeanceService,
    { "vengeanceRepo", "progress", "identity", "environment", "servers", "safeApi", "clock", "bus", "log" })
Register("fights", ns.CreateFightService,
    { "meter", "units", "identity", "vengeanceRepo", "progress", "clock", "bus", "log" })
Register("rivals", ns.CreateRivalQueries, { "vengeanceRepo", "players", "identity" })
Register("alerts", ns.CreateAlertService,
    { "players", "queries", "identity", "units", "settings", "sounds", "clock", "bus", "log" })
Register("maintenance", ns.CreateMaintenanceService,
    { "database", "servers", "players", "journal", "sessions", "rulesets", "environment", "vengeance", "bus", "log" })
Register("diagnostics", ns.CreateDiagnosticsService,
    { "database", "servers", "rulesets", "players", "units", "layers", "encounters", "environment", "deaths", "fights", "rivals",
      "vengeanceRepo", "gameEvents", "safeApi", "log" })

-- Presentation -------------------------------------------------------------------------------------
Register("widgets", ns.CreateWidgets)
Register("view", ns.CreateViewState, { "bus" })
Register("dialogs", ns.CreateDialogs, { "widgets", "grudges", "identity", "settings", "log" })
Register("badges", ns.CreateTargetBadges,
    { "widgets", "players", "queries", "rivals", "identity", "units", "settings", "database", "bus" })
Register("toast", ns.CreateToast, { "widgets", "settings", "clock", "bus" })
Register("killBanner", ns.CreateKillBanner,
    { "widgets", "players", "rivals", "identity", "environment", "settings", "sounds", "clock", "bus", "log" })
Register("encountersTab", ns.CreateEncountersTab,
    { "widgets", "dialogs", "view", "players", "queries", "grudges", "journal", "sessions", "servers",
      "identity", "environment", "clock" })
Register("deathsTab", ns.CreateDeathsTab,
    { "widgets", "dialogs", "view", "players", "queries", "grudges", "journal", "servers", "identity", "units", "log" })
Register("grudgeTab", ns.CreateGrudgeTab,
    { "widgets", "dialogs", "view", "players", "queries", "grudges", "servers", "identity" })
Register("vengeanceTab", ns.CreateVengeanceTab,
    { "widgets", "dialogs", "view", "vengeance", "progress", "rivals", "settings", "servers", "identity" })
Register("configTab", ns.CreateConfigTab,
    { "widgets", "dialogs", "settings", "servers", "rulesets", "sounds", "killBanner", "maintenance", "vengeance" })
Register("window", ns.CreateMainWindow,
    { "widgets", "dialogs", "view", "settings", "servers", "log",
      "vengeanceTab", "encountersTab", "deathsTab", "grudgeTab", "configTab" })
Register("refresh", ns.CreateRefreshScheduler, { "bus", "window", "view" })
Register("minimap", ns.CreateMinimapButton, { "window", "servers", "settings", "safeApi", "bus" })

-- App ----------------------------------------------------------------------------------------------
Register("slash", ns.CreateSlashCommands,
    { "database", "servers", "grudges", "window", "killBanner", "maintenance", "diagnostics",
      "vengeance", "identity", "log" })
Register("router", ns.CreateEventRouter,
    { "gameEvents", "maintenance", "rulesets", "encounters", "kills", "deaths", "sessions", "fights", "players",
      "servers", "units", "layers", "environment", "sounds", "minimap", "database", "clock", "bus", "log" })

container.ResolveAll()
