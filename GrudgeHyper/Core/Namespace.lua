-- GrudgeHyper Core/Namespace.lua
-- The private addon namespace. Every file receives it as `local addonName, ns = ...`; nothing is
-- published to _G except the SavedVariables table, slash commands and named frames.
-- Files only DEFINE factories (ns.CreateXxx) and constants. Instances are built in App/Bootstrap.lua.
local addonName, ns = ...

ns.addonName = addonName
ns.DISPLAY_NAME = "GrudgeHyper"
ns.VERSION = "1.0.0-alpha"

ns.DB_NAME = "GrudgeHyperDB"
ns.LEGACY_DB_NAME = "CamelGrudgeDB" -- 1.x data, imported once (see Data/Database.lua)

-- Prefix for named frames and the base path for bundled media.
ns.FRAME_PREFIX = "GrudgeHyper"
ns.MEDIA_PATH = "Interface\\AddOns\\" .. tostring(addonName) .. "\\UI\\Assets\\"
