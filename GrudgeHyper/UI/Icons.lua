-- GrudgeHyper UI/Icons.lua
-- Every icon the addon shows. Change icons here only. An icon is a WoW icon name ("inv_misc_note_01"),
-- a file ID (132333), or one of the addon's own images from UI/Assets.lua (Assets.ADDON_ICON).
local _, ns = ...

local Assets = ns.Assets

local Icons = {}
ns.Icons = Icons

Icons.FALLBACK = "INV_Misc_QuestionMark" -- used when the client rejects an icon

-- Main window tabs
Icons.TABS = {
    vengeance = "ability_rogue_deadlybrew",
    encounters = "icon_scenarios",
    deaths = "INV_Misc_Bone_HumanSkull_01",
    grudge = "ability_hunter_snipershot",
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

-- Vengeance Hall overview page
Icons.CREST = Assets.ADDON_ICON
Icons.CARDS = {
    points = "INV_Misc_Coin_01",
    kills = "Ability_Warrior_Revenge",
    debts = "INV_Misc_Note_01",
    nemeses = "INV_Sword_27",
}

-- Outside the main window
Icons.TARGET_BADGE = "Ability_Warrior_BattleShout"
Icons.KILL_BANNER = "INV_Misc_Bone_HumanSkull_01"

local function Resolve(icon)
    if type(icon) == "number" or icon:find("\\", 1, true) then
        return icon
    end
    return "Interface\\Icons\\" .. icon
end

--- Shows an icon on a texture. The built-in border of WoW icons is cropped; own assets are shown whole.
function Icons.Apply(texture, icon)
    if not pcall(texture.SetTexture, texture, Resolve(icon)) then
        texture:SetTexture(Resolve(Icons.FALLBACK))
    end
    if type(icon) == "string" and icon:find(ns.MEDIA_PATH, 1, true) == 1 then
        texture:SetTexCoord(0, 1, 0, 1)
    else
        texture:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
end
