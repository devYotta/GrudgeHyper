-- GrudgeHyper UI/Icons.lua
-- Every icon the addon shows. Change icons here only. An icon is one of the addon's own images from UI/Assets.lua
-- (Assets.ADDON_ICON), a WoW icon name ("inv_misc_note_01") or a file ID (132333). Only class icons and the
-- stand-ins below are WoW's own.
local _, ns = ...

local Assets = ns.Assets

local Icons = {}
ns.Icons = Icons

Icons.FALLBACK = "INV_Misc_QuestionMark" -- used when the client rejects an icon

-- Class icons: one sheet of the game, cut by the game's own table when it has one.
local CLASS_SHEET = "Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes"
local CLASS_CUTS = {
    WARRIOR = { 0, 0.25, 0, 0.25 }, MAGE = { 0.25, 0.49609375, 0, 0.25 }, ROGUE = { 0.49609375, 0.7421875, 0, 0.25 },
    DRUID = { 0.7421875, 0.98828125, 0, 0.25 }, HUNTER = { 0, 0.25, 0.25, 0.5 }, SHAMAN = { 0.25, 0.49609375, 0.25, 0.5 },
    PRIEST = { 0.49609375, 0.7421875, 0.25, 0.5 }, WARLOCK = { 0.7421875, 0.98828125, 0.25, 0.5 }, PALADIN = { 0, 0.25, 0.5, 0.75 },
}

--- Shows the icon of a class ("ROGUE"). Hides the texture and returns false for an unknown class.
function Icons.ApplyClass(texture, class)
    local cuts = type(CLASS_ICON_TCOORDS) == "table" and CLASS_ICON_TCOORDS[class or ""] or CLASS_CUTS[class or ""]
    if type(cuts) ~= "table" or texture:SetTexture(CLASS_SHEET) == false then
        texture:Hide()
        return false
    end
    texture:SetTexCoord(cuts[1], cuts[2], cuts[3], cuts[4])
    texture:Show()
    return true
end

-- Main window tabs
Icons.TABS = {
    vengeance = Assets.IC_TAB_VENGEANCE,
    history = Assets.IC_TAB_HISTORY,
    grudge = Assets.IC_TAB_GRUDGES,
    guild = Assets.IC_TAB_GUILD,
    config = Assets.IC_TAB_SETTINGS,
    bloodbound = Assets.IC_TAB_BLOODBOUND,
}

-- PvP History page buttons
Icons.HISTORY_PAGES = { encounters = Assets.IC_TAB_HISTORY, deaths = Assets.IC_TAB_DEATHS, kills = Assets.IC_FACT_OWN_KILLS }

-- Vengeance Hall section buttons
Icons.SECTIONS = {
    overview = Assets.IC_HALL_OVERVIEW,
    debts = Assets.IC_HALL_DEBTS,
    nemeses = Assets.IC_HALL_NEMESES,
    achievements = Assets.IC_HALL_ACHIEVEMENTS,
    chronicle = Assets.IC_HALL_CHRONICLE,
}

-- Vengeance Hall pages: own assets only
Icons.CARDS = {
    points = Assets.VH_STAT_POINTS,
    kills = Assets.VH_STAT_VICTORIES,
    debts = Assets.VH_STAT_DEBTS,
    nemeses = Assets.VH_STAT_NEMESES,
}
Icons.CHALLENGE = { open = Assets.VH_CHALLENGE_OPEN, done = Assets.VH_CHALLENGE_DONE }
Icons.MEDAL = { unlocked = Assets.VH_MEDAL_UNLOCKED, locked = Assets.VH_MEDAL_LOCKED }
Icons.CHRONICLE = Assets.VH_CHRONICLE

--- Emblem of a rank from VengeanceRules.RANKS.
function Icons.Rank(rankId)
    return Assets["VH_RANK_" .. rankId]
end

-- Shown while an asset's file does not exist yet.
local STAND_INS = {
    [Assets.VH_STAT_POINTS] = "INV_Misc_Coin_01",
    [Assets.VH_STAT_VICTORIES] = "Ability_Warrior_Revenge",
    [Assets.VH_STAT_DEBTS] = "INV_Misc_Note_01",
    [Assets.VH_STAT_NEMESES] = "INV_Sword_27",
    [Assets.VH_CHALLENGE_OPEN] = "Interface\\Buttons\\UI-CheckBox-Up",
    [Assets.VH_CHALLENGE_DONE] = "Interface\\Buttons\\UI-CheckBox-Check",
    [Assets.VH_MEDAL_UNLOCKED] = "INV_Jewelry_Talisman_07",
    [Assets.VH_MEDAL_LOCKED] = "INV_Misc_Key_03",
    [Assets.VH_CHRONICLE] = "INV_Misc_Book_11",
    [Assets.KB_EMBLEM_GRUDGE] = "INV_Misc_Bone_HumanSkull_01",
    [Assets.KB_EMBLEM_REVENGE] = "Ability_Warrior_Revenge",
    [Assets.KB_EMBLEM_STREAK] = "Ability_Warrior_BattleShout",
    [Assets.KB_EMBLEM_COMEBACK] = "INV_Sword_27",
    [Assets.KB_EMBLEM_GIANT] = "ability_hunter_snipershot",
    [Assets.KB_EMBLEM_NEMESIS] = "ability_rogue_deadlybrew",
    [Assets.KB_EMBLEM_HUNT] = Assets.TB_EMBLEM_GUILD,
    [Assets.TB_EMBLEM_GUILD] = Assets.KB_EMBLEM_GIANT,
    [Assets.TB_EMBLEM_NEMESIS] = Assets.KB_EMBLEM_NEMESIS,
    [Assets.TB_EMBLEM_WANTED] = Assets.KB_EMBLEM_REVENGE,
    [Assets.TB_EMBLEM_RIVAL] = Assets.KB_EMBLEM_STREAK,
    [Assets.TB_EMBLEM_GRUDGE] = Assets.KB_EMBLEM_GRUDGE,
    [Assets.TB_EMBLEM_AVENGED] = Assets.KB_EMBLEM_COMEBACK,
    [Assets.TB_EMBLEM_PARDONED] = Assets.VH_MEDAL_LOCKED,
    [Assets.TB_GRUDGE_MARK] = Assets.KB_EMBLEM_GRUDGE,
    [Assets.GV_CREST] = "inv_shirt_guildtabard_01",
    [Assets.GV_STAT_KILLS] = "Ability_Warrior_BattleShout",
    [Assets.GV_STAT_WANTED] = "ability_hunter_snipershot",
    [Assets.GV_STAT_CALLS] = "INV_Misc_Horn_01",
    [Assets.GV_STAT_MEMBERS] = "INV_Shield_06",
    [Assets.GV_STAT_TARGETS] = Assets.IC_GUILD_HUNT,
    [Assets.GV_HUNT_OPEN] = "Interface\\FriendsFrame\\StatusIcon-Online",
    [Assets.GV_HUNT_CLOSED] = "Interface\\FriendsFrame\\StatusIcon-DnD",
    [Assets.IC_TAB_VENGEANCE] = "ability_rogue_deadlybrew",
    [Assets.IC_TAB_HISTORY] = "icon_scenarios",
    [Assets.IC_TAB_DEATHS] = "INV_Misc_Bone_HumanSkull_01",
    [Assets.IC_TAB_GRUDGES] = "ability_hunter_snipershot",
    [Assets.IC_TAB_GUILD] = "inv_shirt_guildtabard_01",
    [Assets.IC_TAB_SETTINGS] = "inv_10_engineering_manufacturedparts_gear_firey",
    [Assets.IC_TAB_BLOODBOUND] = "Spell_Holy_SealOfSacrifice",
    [Assets.IC_BLOOD_OVERVIEW] = Assets.IC_TAB_BLOODBOUND,
    [Assets.BB_STAT_KINDRED] = Assets.IC_BLOOD_KINDRED,
    [Assets.BB_STAT_MEMBERS] = Assets.IC_PACT_MEMBERS,
    [Assets.BB_STAT_TARGETS] = Assets.IC_PACT_TARGETS,
    [Assets.BB_STAT_SLAIN] = Assets.IC_FACT_KILLS,
    [Assets.IC_BLOOD_KINDRED] = "Spell_Holy_PrayerOfHealing02",
    [Assets.IC_BLOOD_PACT] = "INV_Misc_Note_01",
    [Assets.IC_PACT_TARGETS] = Assets.IC_GUILD_HUNT,
    [Assets.IC_PACT_MEMBERS] = Assets.IC_GUILD_GUILDS,
    [Assets.KB_EMBLEM_PACT] = Assets.TB_EMBLEM_PACT,
    [Assets.TB_EMBLEM_PACT] = Assets.TB_EMBLEM_GUILD,
    [Assets.IC_HALL_OVERVIEW] = "spell_arcane_teleportironforge",
    [Assets.IC_HALL_DEBTS] = "spell_shadow_lifedrain",
    [Assets.IC_HALL_NEMESES] = "ability_hunter_aspectoftheviper",
    [Assets.IC_HALL_ACHIEVEMENTS] = "inv_letter_18",
    [Assets.IC_HALL_CHRONICLE] = "INV_Misc_Book_11",
    [Assets.IC_GUILD_OVERVIEW] = "inv_shirt_guildtabard_01",
    [Assets.IC_GUILD_HUNT] = "ability_hunter_snipershot",
    [Assets.IC_GUILD_LEADERBOARD] = "INV_Misc_Coin_01",
    [Assets.IC_GUILD_RALLY] = "INV_Misc_Horn_01",
    [Assets.IC_GUILD_REWARDS] = "INV_Misc_Bag_10",
    [Assets.IC_GUILD_GUILDS] = "INV_Misc_Map_01",
    [Assets.IC_GUILD_REPORTS] = "INV_Misc_Note_01",
    [Assets.IC_GUILD_SETTINGS] = "INV_Misc_Gear_01",
    [Assets.IC_FACT_KILLS] = "INV_Misc_Bone_HumanSkull_01",
    [Assets.IC_FACT_ZONE] = "INV_Misc_Map_01",
    [Assets.IC_FACT_OWN_KILLS] = "Ability_Warrior_Revenge",
    [Assets.IC_FACT_NOMINATIONS] = "INV_Misc_Note_01",
    [Assets.IC_FACT_MISSED] = "spell_shadow_lifedrain",
    [Assets.MAP_PIN_DEATH] = Assets.TB_EMBLEM_NEMESIS,
    [Assets.MAP_PIN_ENEMY] = Assets.TB_EMBLEM_RIVAL,
    [Assets.MAP_PIN_TARGET] = Assets.TB_EMBLEM_PACT,
    [Assets.MAP_RING] = Assets.VH_RANK_GLOW,
    [Assets.GL_PARDON] = Assets.TB_EMBLEM_PARDONED,
    [Assets.GL_PACT] = Assets.TB_EMBLEM_PACT,
    [Assets.GL_HUNT] = Assets.TB_EMBLEM_GUILD,
    [Assets.NT_ACCEPT] = "Interface\\RaidFrame\\ReadyCheck-Ready",
    [Assets.NT_DECLINE] = "Interface\\RaidFrame\\ReadyCheck-NotReady",
    [Assets.NT_HELP] = "Ability_DualWield",
    [Assets.NT_JOIN] = Assets.IC_BLOOD_KINDRED,
    [Assets.NT_INVITE] = Assets.IC_PACT_MEMBERS,
    [Assets.IC_PIN_DEATH] = "INV_Misc_Bone_HumanSkull_01",
    [Assets.IC_PIN_ENEMY] = "ability_hunter_snipershot",
}
for key, path in pairs(Assets) do
    if key:find("^VH_RANK_") then STAND_INS[path] = Assets.ADDON_ICON end
end

-- Grudge List: the group of buttons below a dossier
Icons.DOSSIER = { pardon = Assets.GL_PARDON, pact = Assets.GL_PACT, hunt = Assets.GL_HUNT }

-- PvP History: the buttons of the enemies and of the recaps
Icons.RECAPS = {
    grudge = Assets.TB_GRUDGE_MARK, log = Assets.IC_FACT_NOMINATIONS, people = Assets.IC_PACT_MEMBERS, recap = Assets.IC_TAB_DEATHS,
    map = Assets.IC_FACT_ZONE,
}

-- Bloodbound page buttons
Icons.BLOODBOUND_PAGES = { overview = Assets.IC_BLOOD_OVERVIEW, kindred = Assets.IC_BLOOD_KINDRED, pact = Assets.IC_BLOOD_PACT }

Icons.PACT_PAGES = { targets = Assets.IC_PACT_TARGETS, members = Assets.IC_PACT_MEMBERS, rally = Assets.IC_GUILD_RALLY }

-- Bloodbound overview: the four cards, latest events, and in front of each line of the box at the bottom
Icons.BLOODBOUND_CARDS = {
    kindred = Assets.BB_STAT_KINDRED, members = Assets.BB_STAT_MEMBERS, targets = Assets.BB_STAT_TARGETS, kills = Assets.BB_STAT_SLAIN,
}
Icons.EVENTS = { death = Assets.IC_PIN_DEATH, seen = Assets.IC_PIN_ENEMY, kill = Assets.IC_FACT_KILLS, rally = Assets.IC_GUILD_RALLY }
Icons.BLOODBOUND_FACTS = {
    Assets.IC_PACT_TARGETS, Assets.IC_BLOOD_PACT, Assets.IC_FACT_OWN_KILLS, Assets.IC_GUILD_RALLY, Assets.IC_FACT_NOMINATIONS, Assets.IC_BLOOD_KINDRED,
}

-- Guild Vendetta page buttons
Icons.GUILD_PAGES = {
    overview = Assets.IC_GUILD_OVERVIEW,
    board = Assets.IC_GUILD_HUNT,
    scores = Assets.IC_GUILD_LEADERBOARD,
    assist = Assets.IC_GUILD_RALLY,
    rewards = Assets.IC_GUILD_REWARDS,
    guilds = Assets.IC_GUILD_GUILDS,
    reports = Assets.IC_GUILD_REPORTS,
    settings = Assets.IC_GUILD_SETTINGS,
}

-- Guild Vendetta pages
Icons.GUILD_CREST = Assets.GV_CREST
Icons.GUILD_CARDS = {
    kills = Assets.GV_STAT_KILLS, wanted = Assets.GV_STAT_WANTED, calls = Assets.GV_STAT_CALLS, targets = Assets.GV_STAT_TARGETS,
}
Icons.GUILD_MEMBERS = Assets.GV_STAT_MEMBERS -- in front of the addon users at the bottom of the banner

-- Guild Vendetta overview: in front of each line of "This Month"
Icons.GUILD_FACTS = {
    guild = { Assets.IC_FACT_KILLS, Assets.IC_GUILD_HUNT, Assets.IC_FACT_ZONE, Assets.IC_GUILD_OVERVIEW, Assets.IC_GUILD_REWARDS },
    own = { Assets.IC_FACT_OWN_KILLS, Assets.IC_GUILD_LEADERBOARD, Assets.IC_FACT_NOMINATIONS, Assets.IC_GUILD_RALLY, Assets.IC_FACT_MISSED },
}

-- Circle in front of the hunting status
Icons.STATUS = { open = Assets.GV_HUNT_OPEN, closed = Assets.GV_HUNT_CLOSED }

-- Buttons of the alerts
Icons.ACTIONS = {
    accept = Assets.NT_ACCEPT, decline = Assets.NT_DECLINE, help = Assets.NT_HELP, join = Assets.NT_JOIN, invite = Assets.NT_INVITE,
    rallyGuild = Assets.IC_GUILD_RALLY, rallyPact = Assets.IC_BLOOD_PACT,
}

-- Outside the main window
Icons.MAP_PINS = { death = Assets.MAP_PIN_DEATH, enemy = Assets.MAP_PIN_ENEMY, target = Assets.MAP_PIN_TARGET, ring = Assets.MAP_RING }
Icons.GRUDGE_MARK = Assets.TB_GRUDGE_MARK

--- Emblem of a kind from Domain/TargetMarks.lua.
function Icons.TargetEmblem(kindId)
    return Assets["TB_EMBLEM_" .. kindId]
end

-- Kill banner emblems, one per kind in Domain/KillMoments.lua: own assets only
Icons.KILL_EMBLEMS = {
    GRUDGE = Assets.KB_EMBLEM_GRUDGE,
    REVENGE = Assets.KB_EMBLEM_REVENGE,
    STREAK = Assets.KB_EMBLEM_STREAK,
    COMEBACK = Assets.KB_EMBLEM_COMEBACK,
    GIANT = Assets.KB_EMBLEM_GIANT,
    HUNT = Assets.KB_EMBLEM_HUNT,
    PACT = Assets.KB_EMBLEM_PACT,
    NEMESIS = Assets.KB_EMBLEM_NEMESIS,
}

local function Resolve(icon)
    if type(icon) == "number" or icon:find("\\", 1, true) then
        return icon
    end
    return "Interface\\Icons\\" .. icon
end

-- False when the client rejects the icon or its file does not exist.
local function TrySet(texture, icon)
    local ok, loaded = pcall(texture.SetTexture, texture, Resolve(icon))
    return ok and loaded ~= false
end

--- Shows an icon on a texture, or its stand-in. The built-in border of WoW icons is cropped; images given by
--- path are shown whole.
function Icons.Apply(texture, icon)
    while not TrySet(texture, icon) and icon ~= Icons.FALLBACK do
        icon = STAND_INS[icon] or Icons.FALLBACK -- a stand-in may be missing as well
    end
    if type(icon) == "string" and icon:find("\\", 1, true) then
        texture:SetTexCoord(0, 1, 0, 1)
    else
        texture:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
end
