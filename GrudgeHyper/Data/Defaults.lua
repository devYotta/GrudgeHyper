-- GrudgeHyper Data/Defaults.lua
-- Every setting and its default, in one place. Missing keys are filled in when the database opens.
local _, ns = ...

ns.DEFAULTS = {
    language = "auto",        -- the language of the game, or an ID from Core/Locale.lua
    -- Retention and limits
    historyRetentionSeconds = 600,
    maxManualHistory = 300,
    maxGrudgeNotes = 20,
    maxDeathHistory = 200,
    maxKillHistory = 200,
    deathDebounceSeconds = 3,
    -- Alerts
    mouseoverDebounceSeconds = 0.4,
    alertCooldownSeconds = 30,
    maxAlertSoundSeconds = 3.0,
    showTargetBadge = true,
    targetBadgeSide = "RIGHT",  -- RIGHT | LEFT | ABOVE | BELOW
    targetBadgeSize = 80,       -- percent
    minTargetBadgeSize = 50,
    maxTargetBadgeSize = 130,
    playTargetSound = true,
    soundPreset = "marked",
    deathSound = true,        -- when a player on the Grudge List took part in killing the user
    grudgePrompt = true,      -- after a death: asks whether the killer should go on the Grudge List
    announceTargetInChat = true,
    announceMouseoverInChat = false,
    -- Every alert and notification outside the main window
    noticeSize = 100,         -- percent
    minNoticeSize = 70,
    maxNoticeSize = 150,
    quietCombat = true,       -- pop-ups, invitations and rewards wait until the fight is over
    rallySound = true,        -- when somebody nearby needs help
    popupSound = true,        -- for ranks, achievements, challenges and rewards
    -- Enemies nearby
    nearbyAlert = true,       -- a small window for enemies who matter to the user
    nearbySound = true,       -- also for the corpse warning
    nameplateIcons = true,
    nameplateIconSize = 100,  -- percent
    minNameplateIconSize = 60,
    maxNameplateIconSize = 200,
    corpseWarning = true,     -- enemies near the user's corpse, while running back as a ghost
    -- Other players
    sharingAsked = false,     -- whether the user has chosen what to share. Until then nothing is shared
    shareProfile = false,     -- rank, points and achievements for players who hover over or inspect the user
    shareGuild = false,       -- Most Wanted and the leaderboard, with guildmates who turned it on as well
    assistWindow = true,      -- the window for calls for assistance opens by itself
    shareKindred = false,     -- players nearby warn each other when an enemy player kills one of them
    trialNoticeShown = false,
    kindredWindow = true,     -- a small window for each warning
    kindredSound = true,
    pactInvites = true,       -- other players may invite the user to a pact
    pactSound = true,         -- for sightings and invitations
    -- World map
    mapPinSize = 100,         -- percent
    minMapPinSize = 60,
    maxMapPinSize = 200,
    -- Window and minimap
    windowSize = 100,         -- percent
    minWindowSize = 70,
    maxWindowSize = 130,
    minUiAlpha = 0.45,
    maxUiAlpha = 1.00,
    defaultUiAlpha = 0.94,
    minimapRimOffset = 8,
    minimapAngle = 225,
    showMinimapButton = true,
    -- Vengeance Hall
    vhNotifications = true,   -- toast for rank-ups / achievements / challenges / new debts
    vhTargetStatus = true,    -- the target badge also shows Blood Debts and rivalries
    vhShowChallenges = true,  -- daily / weekly challenges on the Overview
    -- Kill banner
    killBannerEnabled = true,
    killBannerSound = true,
    killScreenshot = true,    -- a picture of the user's own Hunt and pact kills
    killBannerTheme = true,   -- a short piece of music for the kind of kill, after the sound
}
