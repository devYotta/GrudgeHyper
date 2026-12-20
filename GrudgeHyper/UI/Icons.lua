-- GrudgeHyper UI/Icons.lua
-- Every icon the addon shows. Change icons here only. An icon is a WoW icon name ("inv_misc_note_01"),
-- a file ID (132333), or one of the addon's own images from UI/Assets.lua (Assets.ADDON_ICON).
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
    vengeance = "ability_rogue_deadlybrew",
    encounters = "icon_scenarios",
    deaths = "INV_Misc_Bone_HumanSkull_01",
    grudge = "ability_hunter_snipershot",
    guild = "inv_shirt_guildtabard_01",
    config = "inv_10_engineering_manufacturedparts_gear_firey",
}

-- Vengeance Hall section buttons
Icons.SECTIONS = {
    overview = "spell_arcane_teleportironforge",
    debts = "spell_shadow_lifedrain",
    nemeses = "ability_hunter_aspectoftheviper",
    achievements = "inv_letter_18",
    chronicle = "INV_Misc_Book_11",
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
    [Assets.GV_HUNT_OPEN] = "Interface\\FriendsFrame\\StatusIcon-Online",
    [Assets.GV_HUNT_CLOSED] = "Interface\\FriendsFrame\\StatusIcon-DnD",
}
for key, path in pairs(Assets) do
    if key:find("^VH_RANK_") then STAND_INS[path] = Assets.ADDON_ICON end
end

-- Guild Vendetta page buttons
Icons.GUILD_PAGES = {
    overview = "inv_shirt_guildtabard_01",
    board = "ability_hunter_snipershot",
    scores = "INV_Misc_Coin_01",
    assist = "INV_Misc_Horn_01",
    rewards = "INV_Misc_Bag_10",
    guilds = "INV_Misc_Map_01",
    reports = "INV_Misc_Note_01",
    settings = "INV_Misc_Gear_01",
}

-- Guild Vendetta pages: own assets, with WoW icons until the files exist
Icons.GUILD_CREST = Assets.GV_CREST
Icons.GUILD_CARDS = {
    kills = Assets.GV_STAT_KILLS, wanted = Assets.GV_STAT_WANTED, calls = Assets.GV_STAT_CALLS, members = Assets.GV_STAT_MEMBERS,
}

-- Guild Vendetta overview: in front of each line of "This Month"
Icons.GUILD_FACTS = {
    guild = { "INV_Misc_Bone_HumanSkull_01", "ability_hunter_snipershot", "INV_Misc_Map_01", "inv_shirt_guildtabard_01", "INV_Misc_Bag_10" },
    own = { "Ability_Warrior_Revenge", "INV_Misc_Coin_01", "INV_Misc_Note_01", "INV_Misc_Horn_01", "spell_shadow_lifedrain" },
}

-- Circle in front of the hunting status
Icons.STATUS = { open = Assets.GV_HUNT_OPEN, closed = Assets.GV_HUNT_CLOSED }

-- Outside the main window
Icons.MAP_PINS = { death = "INV_Misc_Bone_HumanSkull_01", enemy = "ability_hunter_snipershot" }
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
    if not TrySet(texture, icon) then
        icon = STAND_INS[icon] or Icons.FALLBACK
        TrySet(texture, icon)
    end
    if type(icon) == "string" and icon:find("\\", 1, true) then
        texture:SetTexCoord(0, 1, 0, 1)
    else
        texture:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
end
