-- GrudgeHyper UI/Assets.lua
-- Paths of all artwork and sounds made for this addon. The files are in UI/Assets, one subfolder per kind (Icons,
-- Sounds, ...). WoW's own icons are listed in UI/Icons.lua.
-- Above each path: what the asset is, where it is used, and its size in pixels or length in seconds.
-- WoW only finds files that existed when it started, so restart the game after adding one.
-- Images must be .tga or .blp with sides that are powers of two (64, 128, 256, ...); leave the file
-- extension out of the path. Sounds must be .ogg or .mp3, with the extension in the path.
local _, ns = ...

local Assets = {}
ns.Assets = Assets

-- Addon icon. Shown on the minimap button, in the main window's title bar and as the stand-in for rank
-- emblems. The AddOns list uses it too, through "IconTexture" in GrudgeHyper.toc.
-- Dimensions: 64 x 64
Assets.ADDON_ICON = ns.MEDIA_PATH .. "Icons\\GrudgeHyperIcon"

-- Shape of the main window's side tabs: right corners rounded, flat on the left. White, colored in game
-- as the tab's background, selection and hover light. Uses the top left 96 x 88 pixels of the file.
-- Dimensions: 128 x 128
Assets.TAB_FILL = ns.MEDIA_PATH .. "Tabs\\TabFill"

-- Outline of the side tabs, open on the left so they join the window. Gray, colored in game. Uses the
-- top left 96 x 88 pixels of the file.
-- Dimensions: 128 x 128
Assets.TAB_BORDER = ns.MEDIA_PATH .. "Tabs\\TabBorder"

-- The Vengeance Hall set. Shared style, taken from the addon icon: hand-painted dark fantasy, black iron,
-- burnished bronze, blood red, with ghost blue as a rare accent; light from the top left. Save as 32-bit
-- uncompressed .tga with transparency. Until a file exists, the addon shows a plain stand-in, so the files
-- can be added one at a time.
local HALL = ns.MEDIA_PATH .. "VengeanceHall\\"

-- Vengeance Hall: rank emblems -----------------------------------------------------------------------

-- The large emblem in the Overview banner, shown at 128 x 128. One per rank, each richer than the last, all
-- with the same silhouette size, centered, transparent around it, about 16 pixels free on every side.

-- Outcast (0 VP). A cracked, rusted iron disc with a faint ash-gray skull scratched into it. Dull and cold,
-- no glow.
-- Dimensions: 256 x 256
Assets.VH_RANK_OUTCAST = HALL .. "Ranks\\Outcast"

-- Bloodied (50 VP). The same iron disc, chipped, with a fresh crimson handprint smeared across the skull.
-- Dimensions: 256 x 256
Assets.VH_RANK_BLOODIED = HALL .. "Ranks\\Bloodied"

-- Avenger (150 VP). A forged black iron shield with short spikes, a carved skull and a blood-red gem in its
-- forehead.
-- Dimensions: 256 x 256
Assets.VH_RANK_AVENGER = HALL .. "Ranks\\Avenger"

-- Ravager (350 VP). A bronze-plated spiked shield, two crossed axes behind the skull, ember glow in its eyes.
-- Dimensions: 256 x 256
Assets.VH_RANK_RAVAGER = HALL .. "Ranks\\Ravager"

-- Warlord (700 VP). A polished silver and black iron crest, horned skull, crossed swords, torn red banner
-- ends hanging below.
-- Dimensions: 256 x 256
Assets.VH_RANK_WARLORD = HALL .. "Ranks\\Warlord"

-- Executioner (1200 VP). A gilded crest with a hooded skull, one large executioner's axe behind it, red
-- runes burning in the gold.
-- Dimensions: 256 x 256
Assets.VH_RANK_EXECUTIONER = HALL .. "Ranks\\Executioner"

-- Living Legend (2000 VP). A radiant gold crest, crowned skull with ghost-blue fire in its eyes, spikes
-- like sun rays, red gems. The most ornate of the set.
-- Dimensions: 256 x 256
Assets.VH_RANK_LIVING_LEGEND = HALL .. "Ranks\\LivingLegend"

-- Vengeance Hall: icons ------------------------------------------------------------------------------

-- Painted objects without a frame, centered, transparent around them, with a dark outline so they read well
-- on the dark cards.

-- Vengeance Points card, shown at 56 x 56. A heavy blood-gold coin with a skull struck into it, thin red
-- glow along the rim. Main color: gold.
-- Dimensions: 128 x 128
Assets.VH_STAT_POINTS = HALL .. "Icons\\VengeancePoints"

-- Confirmed Victories card, shown at 56 x 56. Two crossed, notched swords over a small laurel of iron
-- leaves. Main color: steel with a green glint.
-- Dimensions: 128 x 128
Assets.VH_STAT_VICTORIES = HALL .. "Icons\\Victories"

-- Active Blood Debts card, shown at 56 x 56. A torn parchment contract pinned by a bloody dagger, red wax
-- seal, one drop falling. Main color: blood red.
-- Dimensions: 128 x 128
Assets.VH_STAT_DEBTS = HALL .. "Icons\\BloodDebts"

-- Recorded Nemeses card, shown at 56 x 56. A horned enemy helmet with ghost-blue burning eyes, cracked down
-- one side. Main color: pale blue.
-- Dimensions: 128 x 128
Assets.VH_STAT_NEMESES = HALL .. "Icons\\Nemeses"

-- Unfinished challenge, shown at 18 x 18. An empty, dark iron ring with a thin bronze rim. Very simple.
-- Dimensions: 64 x 64
Assets.VH_CHALLENGE_OPEN = HALL .. "Icons\\ChallengeOpen"

-- Finished challenge, shown at 18 x 18. The same ring, filled with a red wax seal and a bright gold check
-- mark. Very simple.
-- Dimensions: 64 x 64
Assets.VH_CHALLENGE_DONE = HALL .. "Icons\\ChallengeDone"

-- Earned achievement, shown at 64 x 64 on the Overview and 44 x 44 in the Achievements list. A round gold
-- medal with a skull, on a short blood-red ribbon, warm shine.
-- Dimensions: 128 x 128
Assets.VH_MEDAL_UNLOCKED = HALL .. "Icons\\MedalUnlocked"

-- Achievement not earned yet, same sizes and silhouette. The medal in dull, dark iron, wrapped in a chain,
-- gray ribbon, no shine.
-- Dimensions: 128 x 128
Assets.VH_MEDAL_LOCKED = HALL .. "Icons\\MedalLocked"

-- Latest Chronicle entry, shown at 64 x 64. An open, worn leather book with a black raven quill, the ink is
-- blood red.
-- Dimensions: 128 x 128
Assets.VH_CHRONICLE = HALL .. "Icons\\Chronicle"

-- Vengeance Hall: surfaces ---------------------------------------------------------------------------

-- Overview banner, shown at 800 x 190. A ruined war hall at night: torn red banners, bronze braziers and
-- embers, weapons on black iron walls. Keep the left quarter calm and dark behind the emblem and the middle
-- low in contrast behind text; put the details on the right. No text. The top and bottom 6 pixels are cut.
-- Dimensions: 1024 x 256
Assets.VH_BANNER = HALL .. "Surfaces\\Banner"

-- Soft light behind the rank emblem, shown at 230 x 230 and slowly pulsing. White rays and haze on black or
-- transparent, fading out before the edges. Colored in game with the rank's color.
-- Dimensions: 256 x 256
Assets.VH_RANK_GLOW = HALL .. "Surfaces\\RankGlow"

-- Frame around the rank progress bar, shown at 609 x 46. Black iron with bronze edges, a small spike at each
-- end. The bar shows through a transparent opening of 866 x 22 pixels in the center.
-- Dimensions: 1024 x 64
Assets.VH_BAR_FRAME = HALL .. "Surfaces\\BarFrame"

-- Filling of the progress bars. Light gray, flowing liquid with a brighter line along the top, no
-- transparency. Colored in game.
-- Dimensions: 512 x 32
Assets.VH_BAR_FILL = HALL .. "Surfaces\\BarFill"

-- Background of the four number cards, shown at 188 x 108. Dark brown leather, darker at the edges, small
-- bronze corner fittings. Only the middle 224 pixels of the width are shown.
-- Dimensions: 256 x 128
Assets.VH_CARD = HALL .. "Surfaces\\Card"

-- Background of every panel and list, repeated in both directions, so it must be seamless. Very dark brown
-- leather with fine grain and few scratches. Low contrast, text is shown on it.
-- Dimensions: 256 x 256
Assets.VH_PANEL = HALL .. "Surfaces\\Panel"

-- Line below section titles, shown 16 pixels high and as wide as the section. A thin bronze line with a small
-- iron skull at the left end, fading to transparent at the right. The skull sits between pixels 16 and 48 of the
-- width; that part keeps its shape, the rest is stretched.
-- Dimensions: 512 x 32
Assets.VH_DIVIDER = HALL .. "Surfaces\\Divider"

-- Background of a section button, shown at 150 x 32. Dark, worn iron plate with faint scratches.
-- Dimensions: 256 x 64
Assets.VH_NAV_IDLE = HALL .. "Surfaces\\NavIdle"

-- Background of the selected section button, same size. The same plate, heated: deep red center, ember glow
-- along the bottom edge.
-- Dimensions: 256 x 64
Assets.VH_NAV_ACTIVE = HALL .. "Surfaces\\NavActive"

-- Sounds ---------------------------------------------------------------------------------------------

-- Blade strike and war drum. Played with the kill banner when a player on the Grudge List is killed,
-- and on rank-up.
-- Length: 2.0 seconds
Assets.SOUND_DEBT_PAID = ns.MEDIA_PATH .. "Sounds\\DebtPaid.ogg"

-- Drawn dagger and two drum hits. Played when a player on the Grudge List is targeted.
-- Length: 2.0 seconds
Assets.SOUND_MARKED = ns.MEDIA_PATH .. "Sounds\\Marked.ogg"

-- Soul torn out and absorbed. Played when a player on the Grudge List took part in killing the user.
-- Length: 3.0 seconds
Assets.SOUND_BLOOD_DEBT = ns.MEDIA_PATH .. "Sounds\\BloodDebt.ogg"
