-- GrudgeHyper App/Bootstrap.lua
-- Composition root: the only file that knows which concrete module goes where. Runs once, after every
-- other file was loaded. Saved data is not available yet; it is opened at ADDON_LOADED (GameEvents.lua).
local _, ns = ...

local container = ns.CreateContainer()
local Register = container.Register

-- Platform -----------------------------------------------------------------------------------------
Register("safeApi", ns.CreateSafeApi)
Register("clock", ns.CreateClock)
Register("identity", function(deps)
    return ns.CreateIdentity({ toString = deps.safeApi.ToString })
end, { "safeApi" })
Register("log", ns.CreateLogger, { "safeApi", "clock", "identity" })
Register("bus", function(deps)
    return ns.CreateEventBus({
        onError = function(event, err) deps.log.ReportError("Bus " .. event, err) end,
    })
end, { "log" })
Register("units", ns.CreateUnitInspector, { "safeApi", "identity" })
Register("layers", ns.CreateLayerTracker, { "units", "clock", "bus" })
Register("environment", ns.CreatePvPEnvironment, { "safeApi" })
Register("deathRecap", ns.CreateDeathRecap, { "safeApi", "identity", "units" })
Register("meter", ns.CreateDamageMeter, { "safeApi", "identity", "units" })
Register("calendar", ns.CreateGuildCalendar, { "safeApi", "clock" })
Register("guildRoster", ns.CreateGuildRoster, { "safeApi", "identity", "units", "clock" })
Register("worldMap", ns.CreateWorldMap, { "safeApi" })
Register("groupActions", ns.CreateGroupActions, { "safeApi" })
Register("gameEvents", ns.CreateGameEvents, { "log" })
Register("questions", ns.CreateQuestionLimit, { "identity", "clock" })
Register("messages", ns.CreateAddonMessages, { "questions", "safeApi", "identity", "environment", "clock", "log" })

-- Data ---------------------------------------------------------------------------------------------
Register("database", function() return ns.CreateDatabase({ globals = _G }) end)
Register("settings", ns.CreateSettings, { "database", "bus" })
Register("servers", ns.CreateServerRepository, { "database", "identity", "units" })
Register("nameIndex", ns.CreateNameIndex, { "identity" })
Register("players", ns.CreatePlayerRepository, { "database", "servers", "identity", "nameIndex", "settings", "clock" })
Register("journal", ns.CreateJournalRepository, { "database", "servers", "settings" })
Register("vengeanceRepo", ns.CreateVengeanceRepository, { "servers", "clock", "log" })
Register("guildRepo", ns.CreateGuildRepository, { "servers", "units", "calendar" })
Register("pactRepo", ns.CreatePactRepository, { "servers", "units", "identity", "calendar" })
Register("encounteredGuilds", ns.CreateEncounteredGuilds, { "servers", "calendar" })

-- Services -----------------------------------------------------------------------------------------
Register("sounds", ns.CreateSoundPlayer, { "safeApi", "clock", "settings", "log" })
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
Register("progress", ns.CreateVengeanceProgress, { "vengeanceRepo", "clock", "bus" })
Register("vengeance", ns.CreateVengeanceService,
    { "vengeanceRepo", "progress", "identity", "environment", "servers", "safeApi", "clock", "bus", "log" })
Register("fights", ns.CreateFightService,
    { "meter", "units", "identity", "vengeanceRepo", "progress", "clock", "bus", "log" })
Register("rivals", ns.CreateRivalQueries, { "vengeanceRepo", "players", "identity" })
Register("killRecaps", ns.CreateKillRecapService,
    { "meter", "players", "identity", "units", "layers", "worldMap", "journal", "clock", "bus", "log" })
Register("alerts", ns.CreateAlertService,
    { "players", "queries", "identity", "units", "settings", "sounds", "clock", "bus", "log" })
Register("profiles", ns.CreateProfileService,
    { "messages", "questions", "vengeanceRepo", "progress", "identity", "units", "settings", "clock", "bus" })
Register("updateNotice", ns.CreateUpdateNoticeService, { "identity", "clock", "bus", "log" })
Register("networkTest", ns.CreateNetworkTestService,
    { "messages", "units", "identity", "safeApi", "settings", "clock", "log" })
Register("guildSync", ns.CreateGuildSyncService,
    { "messages", "guildRepo", "calendar", "identity", "units", "settings", "clock", "bus", "log" })
Register("guildHistory", ns.CreateGuildHistoryService,
    { "messages", "guildSync", "guildRepo", "guildRoster", "calendar", "identity", "units", "clock", "bus", "log" })
Register("wanted", ns.CreateWantedService,
    { "guildRepo", "guildSync", "guildRoster", "players", "calendar", "identity", "units", "clock", "bus", "log" })
Register("assist", ns.CreateAssistService,
    { "guildSync", "guildRepo", "wanted", "calendar", "identity", "units", "worldMap", "groupActions", "environment",
      "clock", "bus", "log" })
Register("rallyHistory", ns.CreateGuildRallies, { "guildRepo", "units", "identity", "calendar", "bus" })
Register("moderation", ns.CreateModerationService,
    { "guildSync", "guildHistory", "guildRepo", "guildRoster", "calendar", "identity", "units", "clock", "bus", "log" })
Register("rewards", ns.CreateRewardService,
    { "guildSync", "guildHistory", "guildRepo", "guildRoster", "moderation", "calendar", "identity", "units", "bus", "log" })
Register("summaries", ns.CreateGuildSummaryService,
    { "messages", "guildRepo", "guildSync", "guildHistory", "encounteredGuilds", "profiles", "rewards", "moderation", "groupActions", "identity", "units",
      "settings", "calendar", "clock", "bus", "log" })
Register("overview", ns.CreateGuildOverviewService,
    { "guildSync", "guildRepo", "guildRoster", "profiles", "wanted", "assist", "rallyHistory", "rewards", "identity", "units", "settings",
      "calendar", "bus" })
Register("kindred", ns.CreateKindredService,
    { "messages", "questions", "profiles", "players", "guildRoster", "pactRepo", "identity", "units", "worldMap", "environment", "settings", "sounds", "calendar", "clock",
      "bus", "log" })
Register("pactSync", ns.CreatePactSyncService, { "messages", "pactRepo", "guildRoster", "units", "calendar", "clock", "bus", "log" })
Register("pact", ns.CreatePactService,
    { "pactRepo", "pactSync", "identity", "units", "messages", "settings", "calendar", "clock", "bus", "log" })
Register("pactTargets", ns.CreatePactTargetService,
    { "pactRepo", "pactSync", "units", "identity", "worldMap", "environment", "messages", "settings", "sounds", "calendar",
      "clock", "bus", "log" })
Register("pactRally", ns.CreatePactRally,
    { "pactRepo", "pactSync", "calendar", "identity", "units", "worldMap", "groupActions", "environment", "clock", "bus", "log" })
Register("pactRallies", ns.CreatePactRallies, { "pactRepo", "units", "identity", "calendar", "bus" })
Register("pactRecord", ns.CreatePactRecord, { "pactRepo", "pactSync", "pactRallies", "profiles", "settings", "calendar" })
Register("enemyMarks", ns.CreateEnemyMarks, { "players", "rivals", "wanted", "pactTargets", "identity", "units" })
Register("nearby", ns.CreateNearbyService,
    { "enemyMarks", "units", "environment", "settings", "sounds", "database", "clock", "bus", "log" })
Register("corpse", ns.CreateCorpseService,
    { "units", "identity", "worldMap", "environment", "settings", "sounds", "clock", "bus", "log" })
Register("suggestions", ns.CreateNameSuggestions, { "kindred", "pact", "identity", "units", "safeApi" })
Register("bloodboundSummary", ns.CreateBloodboundSummary,
    { "kindred", "pact", "pactTargets", "pactRally", "pactRallies", "pactRecord", "units", "calendar" })
Register("maintenance", ns.CreateMaintenanceService,
    { "database", "servers", "players", "journal", "rulesets", "environment", "vengeance", "bus", "log" })
Register("diagnostics", ns.CreateDiagnosticsService,
    { "database", "servers", "rulesets", "players", "units", "layers", "encounters", "environment", "deaths", "fights", "rivals",
      "vengeanceRepo", "gameEvents", "safeApi", "log" })
Register("logSnapshot", ns.CreateLogSnapshot,
    { "safeApi", "settings", "servers", "rulesets", "players", "journal", "units", "layers", "environment", "messages", "gameEvents", "guildRepo",
      "guildSync", "pactRepo", "pactSync", "kindred", "log" })
Register("recorder", ns.CreateLogRecorder,
    { "database", "players", "guildRoster", "guildSync", "wanted", "pactRepo", "pactTargets", "kindred", "identity", "units", "clock", "bus", "log", snapshot = "logSnapshot" })

-- Presentation -------------------------------------------------------------------------------------
Register("widgets", ns.CreateWidgets, { "log" })
Register("view", ns.CreateViewState, { "bus" })
Register("dialogs", ns.CreateDialogs, { "widgets", "grudges", "identity", "settings", "clock", "log" })
Register("nominations", ns.CreateNominations, { "dialogs", "wanted", "view" })
Register("pactNaming", ns.CreatePactNaming, { "dialogs", "pactTargets", "wanted", "view", "log" })
Register("badges", ns.CreateTargetBadges,
    { "widgets", "players", "queries", "enemyMarks", "settings", "database", "safeApi", "clock", "bus" })
Register("noticeGroups", ns.CreateNoticeGroups, { "widgets", "settings", "bus" })
Register("notices", ns.CreateNotices, { "widgets", "noticeGroups", "settings", "units", "sounds", "clock", "log" })
Register("toast", ns.CreateToast, { "notices", "settings", "clock", "bus", "log" })
Register("killBanner", ns.CreateKillBanner,
    { "widgets", "noticeGroups", "players", "rivals", "wanted", "pactTargets", "identity", "environment", "settings", "sounds", "safeApi", "clock", "bus", "log" })
Register("playerTooltip", ns.CreatePlayerTooltip, { "safeApi", "units", "profiles", "bus" })
Register("profilePanel", ns.CreateProfilePanel,
    { "widgets", "profiles", "units", "safeApi", "clock", "log", "bus" })
Register("assistWindow", ns.CreateAssistWindow, { "notices", "assist", "pactRally", "calendar", "settings", "bus" })
Register("kindredWindow", ns.CreateKindredWindow, { "notices", "calendar", "settings", "bus" })
Register("nearbyWindow", ns.CreateNearbyWindow, { "notices", "corpse", "settings", "bus" })
Register("corpseWindow", ns.CreateCorpseWindow, { "notices", "corpse", "bus" })
Register("nameplateIcons", ns.CreateNameplateIcons, { "nearby", "safeApi", "settings", "clock", "bus" })
Register("pactWindow", ns.CreatePactWindow, { "notices", "pact", "bus" })
Register("grudgePrompt", ns.CreateGrudgePrompt, { "notices", "grudges", "identity", "settings", "clock", "bus", "log" })
Register("pactInvite", ns.CreatePactInvite, { "widgets", "pact", "suggestions", "units", "bus" })
Register("assistMapPins", ns.CreateAssistMapPins,
    { "widgets", "assist", "pactRally", "pactTargets", "kindred", "units", "worldMap", "safeApi", "settings", "calendar", "bus",
      "log" })
Register("rewardWindow", ns.CreateRewardWindow, { "notices", "rewards", "clock", "bus" })
Register("noticeEditor", ns.CreateNoticeEditor, { "widgets", "noticeGroups", "sounds", "safeApi", "view" })
Register("historyTab", ns.CreateHistoryTab,
    { "widgets", "dialogs", "view", "players", "queries", "grudges", "rivals", "wanted", "pactTargets", "journal", "killRecaps", "servers",
      "identity", "units", "layers", "environment", "settings", "assistMapPins", "log", "clock", "deathRecap" })
Register("grudgeTab", ns.CreateGrudgeTab,
    { "widgets", "dialogs", "view", "players", "queries", "grudges", "wanted", "nominations", "pactTargets", "pactNaming", "servers", "identity" })
Register("guildTab", ns.CreateGuildTab,
    { "widgets", "dialogs", "view", "wanted", "nominations", "assist", "rallyHistory", "moderation", "rewards", "summaries", "overview", "guildRepo", "guildRoster",
      "guildSync", "guildHistory", "calendar", "settings" })
Register("bloodboundTab", ns.CreateBloodboundTab,
    { "widgets", "dialogs", "view", "kindred", "pact", "pactTargets", "pactNaming", "pactRally", "bloodboundSummary",
      "pactRallies", "pactRecord", "pactInvite", "groupActions", "profilePanel", "assistMapPins", "clock", "calendar", "settings", "log" })
Register("vengeanceTab", ns.CreateVengeanceTab,
    { "widgets", "dialogs", "view", "vengeance", "progress", "rivals", "settings", "servers", "identity",
      "grudges", "wanted", "nominations", "pactTargets", "pactNaming" })
Register("recorderWindow", ns.CreateLogRecorderWindow, { "widgets", "recorder", "bus" })
Register("sharingWindow", ns.CreateSharingWindow, { "widgets", "settings", "units", "clock", "bus", "log" })
Register("languageChoice", ns.CreateLanguageChoice, { "settings", "dialogs", "log" })
Register("configTab", ns.CreateConfigTab,
    { "widgets", "languageChoice", "dialogs", "view", "settings", "servers", "rulesets", "sounds", "killBanner", "badges", "nearbyWindow", "nameplateIcons",
      "noticeEditor", "recorderWindow", "maintenance", "vengeance", "log" })
Register("window", ns.CreateMainWindow,
    { "widgets", "dialogs", "view", "settings", "servers", "bus", "log",
      "vengeanceTab", "historyTab", "grudgeTab", "guildTab", "bloodboundTab", "configTab" })
Register("refresh", ns.CreateRefreshScheduler, { "bus", "window", "view" })
Register("minimap", ns.CreateMinimapButton, { "window", "servers", "settings", "safeApi", "bus" })

-- App ----------------------------------------------------------------------------------------------
Register("slash", ns.CreateSlashCommands,
    { "database", "servers", "grudges", "window", "killBanner", "badges", "profilePanel", "networkTest", "nominations", "pactNaming", "pactInvite", "view",
      "nearbyWindow", "nameplateIcons", "noticeEditor", "recorderWindow", "sharingWindow", "maintenance", "diagnostics", "languageChoice", "vengeance", "identity", "log" })
Register("router", ns.CreateEventRouter,
    { "gameEvents", "maintenance", "rulesets", "encounters", "kills", "deaths", "fights", "players",
      "servers", "units", "layers", "environment", "sounds", "minimap", "messages", "profiles", "guildSync", "guildHistory", "moderation", "rewards",
      "kindred", "pactSync", "pactTargets", "suggestions", "nearby", "corpse",
      "profilePanel", "networkTest", "sharingWindow", "recorder", "safeApi", "database", "clock", "bus", "log" })

container.ResolveAll()
