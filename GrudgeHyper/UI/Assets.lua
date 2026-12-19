-- GrudgeHyper UI/Assets.lua
-- Paths of all artwork made for this addon. The files are in UI/Assets, one subfolder per kind (Icons,
-- Banners, ...). WoW's own icons are listed in UI/Icons.lua.
-- Above each path: what the asset is, where it is shown, and the size of the file in pixels.
-- Files must be .tga or .blp with sides that are powers of two (64, 128, 256, ...). Leave the file
-- extension out of the path.
local _, ns = ...

local Assets = {}
ns.Assets = Assets

-- Addon icon. Shown on the minimap button, in the main window's title bar and as the Vengeance Hall
-- crest. The AddOns list uses it too, through "IconTexture" in GrudgeHyper.toc.
-- Dimensions: 64 x 64
Assets.ADDON_ICON = ns.MEDIA_PATH .. "Icons\\GrudgeHyperIcon"

-- Optional background of the Vengeance Hall banner, stretched over an area of 828 x 88. Not made yet:
-- add the file, then remove the dashes in front of the path to show it.
-- Dimensions: 1024 x 128 (recommended)
-- Assets.HERO_BANNER = ns.MEDIA_PATH .. "Banners\\HeroBanner"
