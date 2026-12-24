-- GrudgeHyper UI/Assets.lua
-- Paths of all artwork and sounds made for this addon. The files are in UI/Assets. WoW's own icons are listed in
-- UI/Icons.lua, the code that shows the art says where and how large.
--
-- The comment above each path is a complete description of that file, ready to be copied as it is into an image,
-- sound or voice generator. Every description stands on its own and ends with the size or length.
-- Sound and voice comments stay within 450 characters.
--
-- Images: 32-bit uncompressed .tga with transparency, sides are powers of two (64, 128, 256, ...), no file
-- extension in the path. Sounds: .ogg with the extension in the path. WoW only finds files that existed when it
-- started. Until a file exists, the addon shows a plain stand-in or stays silent.
local _, ns = ...

local Assets = {}
ns.Assets = Assets

-- Flat, abstract dark fantasy icon for a revenge addon: the letters G and H side by side, the G in jagged
-- crimson-red metal, the H in warm amber-bronze. A small skull with ghost-blue flame sits between them over
-- a muted, desaturated grayish-charcoal badge with subtle chain detail and no protruding spikes or swords.
-- Bold silhouettes, clean edges, high contrast, readable at 20 x 20 pixels. Centered on a transparent
-- background. No text besides the two letters.
-- Dimensions: 64 x 64
Assets.ADDON_ICON = ns.MEDIA_PATH .. "Icons\\GrudgeHyperIcon"

-- Plain shape of a side tab button: a solid white rectangle with rounded right corners and straight, square
-- left corners. It fills exactly the top left 96 x 88 pixels of the image and touches all four sides of that
-- area. The rest is transparent. Flat white with at most a very light leather grain, because the game adds the
-- color. No outline, no text.
-- Dimensions: 128 x 128
Assets.TAB_FILL = ns.MEDIA_PATH .. "Tabs\\TabFill"

-- Metal outline of a side tab button, open on the left: a thin line along the top, the right and the bottom,
-- with rounded right corners and small forged corner fittings. It fills exactly the top left 96 x 88 pixels of
-- the image and touches the top, right and bottom of that area; the lines run out at its left side. Light gray
-- metal, because the game adds the color. Inside and around it transparent. No text.
-- Dimensions: 128 x 128
Assets.TAB_BORDER = ns.MEDIA_PATH .. "Tabs\\TabBorder"

-- Game icons -----------------------------------------------------------------------------------------
-- The addon's own icons in place of WoW's, for its buttons, lists and map pins. They are painted like WoW's
-- own icons, so they sit next to them naturally. Class icons stay the game's own.

local ICON = ns.MEDIA_PATH .. "Icons\\"

-- Square game icon in the style of World of Warcraft spell and item icons: hand-painted, light from the top left,
-- rich saturated colors. Very simple: one single large object with a bold, clean silhouette that fills about 80
-- percent of the square, few details, no small parts, no scenery. The background is only a soft glow in one color
-- that gets darker toward the corners and fills the whole square to the edges. Strong contrast between object and
-- background, easy to recognize at 28 x 28 pixels. No border, no frame, no rounded corners, no transparency, no
-- text. The picture: one broad dagger standing upright, point down, exactly in the middle, with a bright steel
-- blade and a plain black grip, on a crimson red glow. Shape: a tall vertical line. Only color tone: crimson red.
-- Dimensions: 64 x 64
Assets.IC_TAB_VENGEANCE = ICON .. "Tabs\\Vengeance"

-- Square game icon in the style of World of Warcraft spell and item icons: hand-painted, light from the top left,
-- rich saturated colors. Very simple: one single large object with a bold, clean silhouette that fills about 80
-- percent of the square, few details, no small parts, no scenery. The background is only a soft glow in one color
-- that gets darker toward the corners and fills the whole square to the edges. Strong contrast between object and
-- background, easy to recognize at 28 x 28 pixels. No border, no frame, no rounded corners, no transparency, no
-- text. The picture: two plain broad swords crossed in the middle, bright steel blades pointing up, on a glowing
-- orange background. Shape: a large X. Only color tone: bright orange.
-- Dimensions: 64 x 64
Assets.IC_TAB_HISTORY = ICON .. "Tabs\\PvpHistory"

-- Square game icon in the style of World of Warcraft spell and item icons: hand-painted, light from the top left,
-- rich saturated colors. Very simple: one single large object with a bold, clean silhouette that fills about 80
-- percent of the square, few details, no small parts, no scenery. The background is only a soft glow in one color
-- that gets darker toward the corners and fills the whole square to the edges. Strong contrast between object and
-- background, easy to recognize at 28 x 28 pixels. No border, no frame, no rounded corners, no transparency, no
-- text. The picture: one human skull seen straight from the front, pale bone tinted ice blue, with two large,
-- dark, empty eye sockets, on an icy blue glow. Shape: a large round form. Only color tone: ice blue.
-- Dimensions: 64 x 64
Assets.IC_TAB_DEATHS = ICON .. "Tabs\\DeathRecaps"

-- Square game icon in the style of World of Warcraft spell and item icons: hand-painted, light from the top left,
-- rich saturated colors. Very simple: one single large object with a bold, clean silhouette that fills about 80
-- percent of the square, few details, no small parts, no scenery. The background is only a soft glow in one color
-- that gets darker toward the corners and fills the whole square to the edges. Strong contrast between object and
-- background, easy to recognize at 28 x 28 pixels. No border, no frame, no rounded corners, no transparency, no
-- text. The picture: one open parchment scroll seen from the front, rolled up at the top and the bottom, with a
-- single thick black X painted across it and no writing, on a venomous green glow. Shape: a wide sheet with a
-- thick roll at each end. Only color tone: venomous green behind pale parchment.
-- Dimensions: 64 x 64
Assets.IC_TAB_GRUDGES = ICON .. "Tabs\\GrudgeList"

-- Square game icon in the style of World of Warcraft spell and item icons: hand-painted, light from the top left,
-- rich saturated colors. Very simple: one single large object with a bold, clean silhouette that fills about 80
-- percent of the square, few details, no small parts, no scenery. The background is only a soft glow in one color
-- that gets darker toward the corners and fills the whole square to the edges. Strong contrast between object and
-- background, easy to recognize at 28 x 28 pixels. No border, no frame, no rounded corners, no transparency, no
-- text. The picture: one hanging guild banner seen from the front, plain bright white cloth with a thick
-- golden yellow edge, two pointed tails at the bottom and one simple, large golden yellow crown in the middle, on a
-- lemon yellow glow that gets dark golden brown toward the corners. Shape: a wide upright rectangle with two points
-- at the bottom. Only color tones: white and golden yellow, no orange and no purple.
-- Dimensions: 64 x 64
Assets.IC_TAB_GUILD = ICON .. "Tabs\\GuildVendetta"

-- Square game icon in the style of World of Warcraft spell and item icons: hand-painted, light from the top left,
-- rich saturated colors. Very simple: one single large object with a bold, clean silhouette that fills about 80
-- percent of the square, few details, no small parts, no scenery. The background is only a soft glow in one color
-- that gets darker toward the corners and fills the whole square to the edges. Strong contrast between object and
-- background, easy to recognize at 28 x 28 pixels. No border, no frame, no rounded corners, no transparency, no
-- text. The picture: one thick iron cogwheel seen straight from the front, with eight large square teeth and a
-- round hole in the middle, plain light gray metal on a dark slate gray background, no fire and no glow. Shape: a
-- ring with square teeth. Only color tone: neutral steel gray.
-- Dimensions: 64 x 64
Assets.IC_TAB_SETTINGS = ICON .. "Tabs\\Settings"

-- Square game icon in the style of World of Warcraft spell and item icons: hand-painted, light from the top left,
-- rich saturated colors. Very simple: one single large object with a bold, clean silhouette that fills about 80
-- percent of the square, few details, no small parts, no scenery. The background is only a soft glow in one color
-- that gets darker toward the corners and fills the whole square to the edges. Strong contrast between object and
-- background, easy to recognize at 28 x 28 pixels. No border, no frame, no rounded corners, no transparency, no
-- text. The picture: two strong forearms reaching in from the lower left and the upper right, each hand gripping
-- the other's wrist in a warrior's oath, plain pale lavender skin tones and dark leather bracers, on a bright
-- royal purple glow. Shape: one thick diagonal bar with a knot in the middle. Only color tone: royal purple, no teal
-- and no gold.
-- Dimensions: 64 x 64
Assets.IC_TAB_BLOODBOUND = ICON .. "Tabs\\Bloodbound"

-- Square game icon in the style of World of Warcraft spell and item icons: hand-painted, light from the top left,
-- rich saturated colors. Very simple: one single large object with a bold, clean silhouette that fills about 80
-- percent of the square, few details, no small parts, no scenery. The background is only a soft glow in one color
-- that gets darker toward the corners and fills the whole square to the edges. Strong contrast between object and
-- background, easy to recognize at 24 x 24 pixels. No border, no frame, no rounded corners, no transparency, no
-- text. The picture: one large drop of blood seen from the front, held inside a thick closed ring of dark iron, on
-- a deep violet glow. Shape: a ring with a drop in the middle. Main colors crimson and violet.
-- Dimensions: 64 x 64
Assets.IC_BLOOD_OVERVIEW = ICON .. "Bloodbound\\Overview"

-- Square game icon in the style of World of Warcraft spell and item icons: hand-painted, light from the top left,
-- rich saturated colors. Very simple: one single large object with a bold, clean silhouette that fills about 80
-- percent of the square, few details, no small parts, no scenery. The background is only a soft glow in one color
-- that gets darker toward the corners and fills the whole square to the edges. Strong contrast between object and
-- background, easy to recognize at 24 x 24 pixels. No border, no frame, no rounded corners, no transparency, no
-- text. The picture: three hooded figures standing close together, seen from the front as simple dark shapes with a
-- bright teal light behind them, the middle one a little taller. Main colors teal and dark blue-gray.
-- Dimensions: 64 x 64
Assets.IC_BLOOD_KINDRED = ICON .. "Bloodbound\\Kindred"

-- Square game icon in the style of World of Warcraft spell and item icons: hand-painted, light from the top left,
-- rich saturated colors. Very simple: one single large object with a bold, clean silhouette that fills about 80
-- percent of the square, few details, no small parts, no scenery. The background is only a soft glow in one color
-- that gets darker toward the corners and fills the whole square to the edges. Strong contrast between object and
-- background, easy to recognize at 24 x 24 pixels. No border, no frame, no rounded corners, no transparency, no
-- text. The picture: a rolled-out parchment with one large round wax seal in deep violet at its lower middle, no
-- readable writing on it, on a dark violet glow. Main colors parchment beige and violet.
-- Dimensions: 64 x 64
Assets.IC_BLOOD_PACT = ICON .. "Bloodbound\\Pact"

-- Square game icon in the style of World of Warcraft spell and item icons: hand-painted, light from the top left,
-- rich saturated colors. Very simple: one single large object with a bold, clean silhouette that fills about 80
-- percent of the square, few details, no small parts, no scenery. The background is only a soft glow in one color
-- that gets darker toward the corners and fills the whole square to the edges. Strong contrast between object and
-- background, easy to recognize at 20 x 20 pixels. No border, no frame, no rounded corners, no transparency, no
-- text. The picture: one skull seen from the front with a dagger driven down through its top, pale bone and dark
-- steel, on a deep violet glow. Main colors violet and bone white.
-- Dimensions: 64 x 64
Assets.IC_PACT_TARGETS = ICON .. "Bloodbound\\Targets"

-- Square game icon in the style of World of Warcraft spell and item icons: hand-painted, light from the top left,
-- rich saturated colors. Very simple: one single large object with a bold, clean silhouette that fills about 80
-- percent of the square, few details, no small parts, no scenery. The background is only a soft glow in one color
-- that gets darker toward the corners and fills the whole square to the edges. Strong contrast between object and
-- background, easy to recognize at 20 x 20 pixels. No border, no frame, no rounded corners, no transparency, no
-- text. The picture: three round shields side by side, overlapping, the middle one in front, plain dark iron with
-- a thick silver rim, on a deep violet glow. Main colors violet and silver.
-- Dimensions: 64 x 64
Assets.IC_PACT_MEMBERS = ICON .. "Bloodbound\\Members"

-- Square game icon in the exact style of World of Warcraft spell and item icons: hand-painted digital art with
-- visible brush strokes, strong light from the top left, deep shadows, rich saturated colors and a dark, moody
-- background that fills the whole square to the edges. The subject is large, centered and easy to recognize at
-- 24 x 24 pixels. No border, no frame, no rounded corners, no transparency, no text. The picture: the entrance of a
-- dark stone hall seen straight on: a tall pointed archway, a burning brazier on each side and red banners hanging
-- inside. Main colors dark stone and fire orange.
-- Dimensions: 64 x 64
Assets.IC_HALL_OVERVIEW = ICON .. "Hall\\Overview"

-- Square game icon in the exact style of World of Warcraft spell and item icons: hand-painted digital art with
-- visible brush strokes, strong light from the top left, deep shadows, rich saturated colors and a dark, moody
-- background that fills the whole square to the edges. The subject is large, centered and easy to recognize at
-- 24 x 24 pixels. No border, no frame, no rounded corners, no transparency, no text. The picture: a brass balance
-- scale, one pan holding a gold coin, the other a heavy glowing drop of blood that tips it down. Main colors brass
-- and blood red.
-- Dimensions: 64 x 64
Assets.IC_HALL_DEBTS = ICON .. "Hall\\BloodDebts"

-- Square game icon in the exact style of World of Warcraft spell and item icons: hand-painted digital art with
-- visible brush strokes, strong light from the top left, deep shadows, rich saturated colors and a dark, moody
-- background that fills the whole square to the edges. The subject is large, centered and easy to recognize at
-- 24 x 24 pixels. No border, no frame, no rounded corners, no transparency, no text. The picture: a horned black
-- iron helmet seen from the front, two burning red eyes glaring out of its visor slit, faint red smoke around it.
-- Main colors black iron and red.
-- Dimensions: 64 x 64
Assets.IC_HALL_NEMESES = ICON .. "Hall\\Nemeses"

-- Square game icon in the exact style of World of Warcraft spell and item icons: hand-painted digital art with
-- visible brush strokes, strong light from the top left, deep shadows, rich saturated colors and a dark, moody
-- background that fills the whole square to the edges. The subject is large, centered and easy to recognize at
-- 24 x 24 pixels. No border, no frame, no rounded corners, no transparency, no text. The picture: a gold medal on a
-- red ribbon, a laurel wreath around its edge and a small embossed sword in the middle, catching a bright highlight.
-- Main colors gold and red.
-- Dimensions: 64 x 64
Assets.IC_HALL_ACHIEVEMENTS = ICON .. "Hall\\Achievements"

-- Square game icon in the exact style of World of Warcraft spell and item icons: hand-painted digital art with
-- visible brush strokes, strong light from the top left, deep shadows, rich saturated colors and a dark, moody
-- background that fills the whole square to the edges. The subject is large, centered and easy to recognize at
-- 24 x 24 pixels. No border, no frame, no rounded corners, no transparency, no text. The picture: a thick closed
-- book bound in dark red leather with brass corners, a skull-shaped clasp and a black ribbon bookmark hanging out.
-- Main colors dark red and brass.
-- Dimensions: 64 x 64
Assets.IC_HALL_CHRONICLE = ICON .. "Hall\\Chronicle"

-- Square game icon in the exact style of World of Warcraft spell and item icons: hand-painted digital art with
-- visible brush strokes, strong light from the top left, deep shadows, rich saturated colors and a dark, moody
-- background that fills the whole square to the edges. The subject is large, centered and easy to recognize at
-- 20 x 20 pixels. No border, no frame, no rounded corners, no transparency, no text. The picture: a guild tabard
-- laid flat, dark red cloth with gold trim and a black crossed-axes emblem on the chest. Main colors dark red and
-- gold.
-- Dimensions: 64 x 64
Assets.IC_GUILD_OVERVIEW = ICON .. "Guild\\Overview"

-- Square game icon in the exact style of World of Warcraft spell and item icons: hand-painted digital art with
-- visible brush strokes, strong light from the top left, deep shadows, rich saturated colors and a dark, moody
-- background that fills the whole square to the edges. The subject is large, centered and easy to recognize at
-- 20 x 20 pixels. No border, no frame, no rounded corners, no transparency, no text. The picture: a heavy hunting
-- arrow with red fletching stuck deep in the center of a round wooden target, a black skull painted on the bullseye.
-- Main colors wood brown and red.
-- Dimensions: 64 x 64
Assets.IC_GUILD_HUNT = ICON .. "Guild\\TheHunt"

-- Square game icon in the exact style of World of Warcraft spell and item icons: hand-painted digital art with
-- visible brush strokes, strong light from the top left, deep shadows, rich saturated colors and a dark, moody
-- background that fills the whole square to the edges. The subject is large, centered and easy to recognize at
-- 20 x 20 pixels. No border, no frame, no rounded corners, no transparency, no text. The picture: three stone
-- pedestals of different heights side by side, a shining golden trophy cup on the tallest one in the middle. Main
-- colors gray stone and gold.
-- Dimensions: 64 x 64
Assets.IC_GUILD_LEADERBOARD = ICON .. "Guild\\Leaderboard"

-- Square game icon in the exact style of World of Warcraft spell and item icons: hand-painted digital art with
-- visible brush strokes, strong light from the top left, deep shadows, rich saturated colors and a dark, moody
-- background that fills the whole square to the edges. The subject is large, centered and easy to recognize at
-- 20 x 20 pixels. No border, no frame, no rounded corners, no transparency, no text. The picture: a curved war horn
-- bound with bronze rings being blown, a burst of orange light pouring out of its mouth like sound. Main colors
-- bronze and orange.
-- Dimensions: 64 x 64
Assets.IC_GUILD_RALLY = ICON .. "Guild\\Rally"

-- Square game icon in the exact style of World of Warcraft spell and item icons: hand-painted digital art with
-- visible brush strokes, strong light from the top left, deep shadows, rich saturated colors and a dark, moody
-- background that fills the whole square to the edges. The subject is large, centered and easy to recognize at
-- 20 x 20 pixels. No border, no frame, no rounded corners, no transparency, no text. The picture: a fat leather coin
-- purse tied with a red cord, gold coins spilling out of its open top. Main colors brown leather and gold.
-- Dimensions: 64 x 64
Assets.IC_GUILD_REWARDS = ICON .. "Guild\\Rewards"

-- Square game icon in the exact style of World of Warcraft spell and item icons: hand-painted digital art with
-- visible brush strokes, strong light from the top left, deep shadows, rich saturated colors and a dark, moody
-- background that fills the whole square to the edges. The subject is large, centered and easy to recognize at
-- 20 x 20 pixels. No border, no frame, no rounded corners, no transparency, no text. The picture: three small guild
-- banners in different colors, red, blue and green, planted side by side on a hilltop against a dusk sky. Main
-- colors red, blue and green on dusky purple.
-- Dimensions: 64 x 64
Assets.IC_GUILD_GUILDS = ICON .. "Guild\\Guilds"

-- Square game icon in the exact style of World of Warcraft spell and item icons: hand-painted digital art with
-- visible brush strokes, strong light from the top left, deep shadows, rich saturated colors and a dark, moody
-- background that fills the whole square to the edges. The subject is large, centered and easy to recognize at
-- 20 x 20 pixels. No border, no frame, no rounded corners, no transparency, no text. The picture: a sealed letter
-- with a large red wax seal stamped with an open eye, a black quill lying across it. Main colors parchment and red
-- wax.
-- Dimensions: 64 x 64
Assets.IC_GUILD_REPORTS = ICON .. "Guild\\Reports"

-- Square game icon in the exact style of World of Warcraft spell and item icons: hand-painted digital art with
-- visible brush strokes, strong light from the top left, deep shadows, rich saturated colors and a dark, moody
-- background that fills the whole square to the edges. The subject is large, centered and easy to recognize at
-- 20 x 20 pixels. No border, no frame, no rounded corners, no transparency, no text. The picture: a heavy gold
-- signet ring pressing a crest into a pool of red wax on parchment. Main colors gold and red wax.
-- Dimensions: 64 x 64
Assets.IC_GUILD_SETTINGS = ICON .. "Guild\\GuildSettings"

-- Square game icon in the exact style of World of Warcraft spell and item icons: hand-painted digital art with
-- visible brush strokes, strong light from the top left, deep shadows, rich saturated colors and a dark, moody
-- background that fills the whole square to the edges. The subject is large, centered and easy to recognize at
-- 18 x 18 pixels. No border, no frame, no rounded corners, no transparency, no text. The picture: a small pile of
-- three bone-white skulls on dark ground, lit by a red glow from below. Main colors bone white and red.
-- Dimensions: 64 x 64
Assets.IC_FACT_KILLS = ICON .. "Guild\\FactKills"

-- Square game icon in the exact style of World of Warcraft spell and item icons: hand-painted digital art with
-- visible brush strokes, strong light from the top left, deep shadows, rich saturated colors and a dark, moody
-- background that fills the whole square to the edges. The subject is large, centered and easy to recognize at
-- 18 x 18 pixels. No border, no frame, no rounded corners, no transparency, no text. The picture: an old parchment
-- map with a red ink circle drawn on it and a dagger stuck into the circled spot. Main colors parchment and red.
-- Dimensions: 64 x 64
Assets.IC_FACT_ZONE = ICON .. "Guild\\FactZone"

-- Square game icon in the exact style of World of Warcraft spell and item icons: hand-painted digital art with
-- visible brush strokes, strong light from the top left, deep shadows, rich saturated colors and a dark, moody
-- background that fills the whole square to the edges. The subject is large, centered and easy to recognize at
-- 18 x 18 pixels. No border, no frame, no rounded corners, no transparency, no text. The picture: a single longsword
-- raised point up, blood running down the blade, a red burst of light behind it. Main colors steel and red.
-- Dimensions: 64 x 64
Assets.IC_FACT_OWN_KILLS = ICON .. "Guild\\FactOwnKills"

-- Square game icon in the exact style of World of Warcraft spell and item icons: hand-painted digital art with
-- visible brush strokes, strong light from the top left, deep shadows, rich saturated colors and a dark, moody
-- background that fills the whole square to the edges. The subject is large, centered and easy to recognize at
-- 18 x 18 pixels. No border, no frame, no rounded corners, no transparency, no text. The picture: a black quill
-- writing a name on parchment, the fresh ink glowing red. Main colors parchment, black and red.
-- Dimensions: 64 x 64
Assets.IC_FACT_NOMINATIONS = ICON .. "Guild\\FactNominations"

-- Square game icon in the exact style of World of Warcraft spell and item icons: hand-painted digital art with
-- visible brush strokes, strong light from the top left, deep shadows, rich saturated colors and a dark, moody
-- background that fills the whole square to the edges. The subject is large, centered and easy to recognize at
-- 18 x 18 pixels. No border, no frame, no rounded corners, no transparency, no text. The picture: a cracked war horn
-- lying on the ground, dark smoke drifting out of it instead of sound, cold blue-gray light. Main colors bronze and
-- cold gray.
-- Dimensions: 64 x 64
Assets.IC_FACT_MISSED = ICON .. "Guild\\FactMissedRallies"

-- Square game icon in the exact style of World of Warcraft spell and item icons: hand-painted digital art with
-- visible brush strokes, strong light from the top left, deep shadows, rich saturated colors and a dark, moody
-- background that fills the whole square to the edges. The subject is large, centered and easy to recognize at
-- 24 x 24 pixels. No border, no frame, no rounded corners, no transparency, no text. The picture: a bone-white skull
-- glowing with a ghost-blue light, on a dark background. Main colors bone white and blue. Stands for a death in the
-- list of latest events.
-- Dimensions: 64 x 64
Assets.IC_PIN_DEATH = ICON .. "Map\\PinDeath"

-- Square game icon in the exact style of World of Warcraft spell and item icons: hand-painted digital art with
-- visible brush strokes, strong light from the top left, deep shadows, rich saturated colors and a dark, moody
-- background that fills the whole square to the edges. The subject is large, centered and easy to recognize at
-- 24 x 24 pixels. No border, no frame, no rounded corners, no transparency, no text. The picture: a glowing red eye
-- with a slit pupil staring out of darkness. Main color red. Stands for a sighting in the list of latest
-- events.
-- Dimensions: 64 x 64
Assets.IC_PIN_ENEMY = ICON .. "Map\\PinEnemy"

-- Dossiers: the large buttons ----------------------------------------------------------------------------

local GRUDGE = ns.MEDIA_PATH .. "GrudgeList\\"

-- Large, thick button for a fantasy game: a heavy raised slab of dark oxblood red enamel, set in a broad beveled frame of
-- aged gold that is about 10 pixels wide. It looks massive, with a light upper edge and a dark lower edge.
-- Its four corners are cut off diagonally. All ornaments are in the left and right quarter of the image: one
-- small gold rivet in the middle of each short side. The middle half is plain and even, because it is stretched and light
-- text lies on it. Hand-painted dark fantasy game art in the style of World of Warcraft, light from the top left. The slab
-- fills the full width and height of the image and is seen straight from the front. Transparent background outside of the
-- cut corners, no shadow. No text, no symbols, no gems.
-- Dimensions: 256 x 128
Assets.BT_ACTION = GRUDGE .. "Button"

-- The same large button while the mouse is over it: exactly the same shape, frame and rivets, but the enamel is a brighter,
-- warm red that glows from inside, and the gold frame shines.
-- Its four corners are cut off diagonally. All ornaments are in the left and right quarter of the image: one
-- small gold rivet in the middle of each short side. The middle half is plain and even, because it is stretched and light
-- text lies on it. Hand-painted dark fantasy game art in the style of World of Warcraft, light from the top left. The slab
-- fills the full width and height of the image and is seen straight from the front. Transparent background outside of the
-- cut corners, no shadow. No text, no symbols, no gems.
-- Dimensions: 256 x 128
Assets.BT_ACTION_HOVER = GRUDGE .. "ButtonHover"

-- Emblem for a fantasy game that stands for mercy: a white dove with both wings spread wide and raised, its head turned to
-- the left. Main colors white and pale gold.
-- One of a set of three emblems with the same style: a flat, bold heraldic symbol like on a banner, seen straight from the
-- front, with a thick black outline and only two or three large areas of color. Hand-painted dark fantasy
-- game art in the style of World of Warcraft. Its outline alone tells what it is, even at 36 x 36 pixels on dark red. No
-- small details, no scenery. It fills 95 percent of the image and is centered. Transparent background, nothing
-- behind the symbol, no glow, no text.
-- Dimensions: 64 x 64
Assets.GL_PARDON = GRUDGE .. "Pardon"

-- Emblem for a fantasy game that stands for an enemy marked by a blood oath: a thick violet crosshair, one ring with four
-- short, pointed bars at the top, bottom, left and right, and one large bright red drop of blood in its middle. Main colors
-- violet and red.
-- One of a set of three emblems with the same style: a flat, bold heraldic symbol like on a banner, seen straight from the
-- front, with a thick black outline and only two or three large areas of color. Hand-painted dark fantasy
-- game art in the style of World of Warcraft. Its outline alone tells what it is, even at 36 x 36 pixels on dark red. No
-- small details, no scenery. It fills 95 percent of the image and is centered. Transparent background, nothing
-- behind the symbol, no glow, no text.
-- Dimensions: 64 x 64
Assets.GL_PACT = GRUDGE .. "PactTarget"

-- Emblem for a fantasy game that stands for a guild hunting an enemy: an arrow seen from a dramatic rear POV, flying at high speed directly toward a fleeing, running person silhouette in front of it, with glowing red eyes. Main colors gold and dark charcoal.
-- One of a set of three emblems with the same style: a flat, bold heraldic symbol like on a banner, seen straight from the front, with a thick black outline and only two or three large areas of color. Hand-painted dark fantasy game art in the style of World of Warcraft. Its outline alone tells what it is, even at 36 x 36 pixels on dark red. No small details, no scenery. It fills 95 percent of the image and is centered. Transparent background, nothing behind the symbol, no glow, no text.
-- Dimensions: 64 x 64
Assets.GL_HUNT = GRUDGE .. "GuildHunt"

-- World map markers --------------------------------------------------------------------------------------

local MAP = ns.MEDIA_PATH .. "Map\\"

-- Map marker for a fantasy game that shows where a player was killed: a map pin in the shape of an upside-down drop,
-- wide and round at the top and tapering to one sharp point at the bottom. The pin is blood red. One large bone-white
-- skull with black eye sockets, seen from the front, fills the round part. The point is exactly in the middle of the
-- bottom edge and touches it. The pin fills the full height of the image. Main colors blood red and bone white.
-- Hand-painted dark fantasy game art in the style of World of Warcraft, light from the top left. It is shown at only
-- 22 x 22 pixels on a busy, light brown and green map, so the shapes are large and flat with very few details, strong
-- contrast, a thick black outline and a thin bright line just inside of it. Transparent background, no glow, no
-- shadow, no square behind it. No text.
-- Dimensions: 128 x 128
Assets.MAP_PIN_DEATH = MAP .. "PinDeath"

-- Map marker for a fantasy game that shows where an enemy was seen: a round, bright orange eye with a black vertical
-- slit pupil, inside a thick black iron ring with four short, sharp spikes that point up, down, left and right, like the
-- sight of a crossbow. The outline is a circle with four points, perfectly centered, and the spikes almost touch the
-- edges of the image. Main colors bright orange and black.
-- Hand-painted dark fantasy game art in the style of World of Warcraft, light from the top left. It is shown at only
-- 22 x 22 pixels on a busy, light brown and green map, so the shapes are large and flat with very few details, strong
-- contrast, a thick black outline and a thin bright line just inside of it. Transparent background, no glow, no
-- shadow, no square behind it. No text.
-- Dimensions: 128 x 128
Assets.MAP_PIN_ENEMY = MAP .. "PinEnemy"

-- Map marker for a fantasy game that shows where a hunted target was seen: a diamond, a square standing on one corner,
-- with a thick black iron edge and a bright violet face. One large silver-white dagger, blade down, fills the diamond
-- from top to bottom. Perfectly centered, the four corners almost touch the edges of the image. Main colors bright
-- violet and silver white.
-- Hand-painted dark fantasy game art in the style of World of Warcraft, light from the top left. It is shown at only
-- 22 x 22 pixels on a busy, light brown and green map, so the shapes are large and flat with very few details, strong
-- contrast, a thick black outline and a thin bright line just inside of it. Transparent background, no glow, no
-- shadow, no square behind it. No text.
-- Dimensions: 128 x 128
Assets.MAP_PIN_TARGET = MAP .. "PinTarget"

-- Effect for a map marker: one thin, perfectly round ring of light, exactly centered, like a ripple on water. The line
-- is about 9 pixels wide with a sharp outer edge and fades softly toward the middle. The outer edge is 3 pixels away
-- from the edges of the image. The middle is completely empty. Pure white only, because the game adds the color and lets
-- the ring grow. Transparent background, no sparks, no objects, no text.
-- Dimensions: 128 x 128
Assets.MAP_RING = MAP .. "Ring"

-- Vengeance Hall: rank emblems -----------------------------------------------------------------------

local HALL = ns.MEDIA_PATH .. "VengeanceHall\\"

-- Rank emblem for a fantasy game, front view: a cracked, rusted iron disc with a faint ash-gray skull scratched
-- into it. The poorest of seven ranks, dull and cold, without any glow. Hand-painted dark fantasy game art in
-- the style of World of Warcraft, light from the top left. Round overall shape with about 16 pixels free on
-- every side. Centered on a transparent background. No text.
-- Dimensions: 256 x 256
Assets.VH_RANK_OUTCAST = HALL .. "Ranks\\Outcast"

-- Rank emblem for a fantasy game, front view: a cracked, rusted iron disc with an ash-gray skull, and a fresh
-- crimson handprint smeared across the skull. The second of seven ranks, still poor and worn. Hand-painted dark
-- fantasy game art in the style of World of Warcraft, light from the top left. Round overall shape with about
-- 16 pixels free on every side. Centered on a transparent background. No text.
-- Dimensions: 256 x 256
Assets.VH_RANK_BLOODIED = HALL .. "Ranks\\Bloodied"

-- Rank emblem for a fantasy game, front view: a forged black iron shield with short spikes, a carved skull in
-- its center and a blood-red gem in the skull's forehead. The third of seven ranks, solid but plain.
-- Hand-painted dark fantasy game art in the style of World of Warcraft, light from the top left. Round overall
-- shape with about 16 pixels free on every side. Centered on a transparent background. No text.
-- Dimensions: 256 x 256
Assets.VH_RANK_AVENGER = HALL .. "Ranks\\Avenger"

-- Rank emblem for a fantasy game, front view: a bronze-plated, spiked round shield with a skull, two crossed
-- axes behind it and an ember glow in the eyes of the skull. The fourth of seven ranks, wild and dangerous.
-- Hand-painted dark fantasy game art in the style of World of Warcraft, light from the top left. Round overall
-- shape with about 16 pixels free on every side. Centered on a transparent background. No text.
-- Dimensions: 256 x 256
Assets.VH_RANK_RAVAGER = HALL .. "Ranks\\Ravager"

-- Rank emblem for a fantasy game, front view: a crest of polished silver and black iron with a horned skull,
-- crossed swords behind it and torn red banner ends hanging below. The fifth of seven ranks, commanding.
-- Hand-painted dark fantasy game art in the style of World of Warcraft, light from the top left. Round overall
-- shape with about 16 pixels free on every side. Centered on a transparent background. No text.
-- Dimensions: 256 x 256
Assets.VH_RANK_WARLORD = HALL .. "Ranks\\Warlord"

-- Rank emblem for a fantasy game, front view: a gilded crest with a hooded skull, one large executioner's axe
-- behind it and red runes burning in the gold. The sixth of seven ranks, rich and menacing. Hand-painted dark
-- fantasy game art in the style of World of Warcraft, light from the top left. Round overall shape with about
-- 16 pixels free on every side. Centered on a transparent background. No text.
-- Dimensions: 256 x 256
Assets.VH_RANK_EXECUTIONER = HALL .. "Ranks\\Executioner"

-- Rank emblem for a fantasy game, front view: a radiant gold crest with a crowned skull, ghost-blue fire in its
-- eyes, spikes like sun rays and red gems. The highest of seven ranks and the most ornate. Hand-painted dark
-- fantasy game art in the style of World of Warcraft, light from the top left. Round overall shape with about
-- 16 pixels free on every side. Centered on a transparent background. No text.
-- Dimensions: 256 x 256
Assets.VH_RANK_LIVING_LEGEND = HALL .. "Ranks\\LivingLegend"

-- Vengeance Hall: icons ------------------------------------------------------------------------------

-- Game icon: a heavy blood-gold coin with a skull struck into it and a thin red glow along the rim. Main color
-- gold. Hand-painted dark fantasy game art in the style of World of Warcraft, light from the top left. One bold
-- object with a dark outline and no frame, easy to recognize at 56 x 56 pixels. Centered on a transparent
-- background. No text.
-- Dimensions: 128 x 128
Assets.VH_STAT_POINTS = HALL .. "Icons\\VengeancePoints"

-- Game icon: two crossed, notched swords over a small laurel of iron leaves. Main color steel with a green
-- glint. Hand-painted dark fantasy game art in the style of World of Warcraft, light from the top left. One
-- bold object with a dark outline and no frame, easy to recognize at 56 x 56 pixels. Centered on a transparent
-- background. No text.
-- Dimensions: 128 x 128
Assets.VH_STAT_VICTORIES = HALL .. "Icons\\Victories"

-- Game icon: a torn parchment contract pinned by a bloody dagger, with a red wax seal and one falling drop of
-- blood. Main color blood red. Hand-painted dark fantasy game art in the style of World of Warcraft, light from
-- the top left. One bold object with a dark outline and no frame, easy to recognize at 56 x 56 pixels. Centered
-- on a transparent background. No text.
-- Dimensions: 128 x 128
Assets.VH_STAT_DEBTS = HALL .. "Icons\\BloodDebts"

-- Game icon: a horned enemy helmet with ghost-blue burning eyes, cracked down one side. Main color pale blue.
-- Hand-painted dark fantasy game art in the style of World of Warcraft, light from the top left. One bold
-- object with a dark outline and no frame, easy to recognize at 56 x 56 pixels. Centered on a transparent
-- background. No text.
-- Dimensions: 128 x 128
Assets.VH_STAT_NEMESES = HALL .. "Icons\\Nemeses"

-- Empty checkbox for a fantasy game, front view: a dark iron ring with a thin bronze rim and an empty,
-- transparent middle. Hand-painted dark fantasy game art in the style of World of Warcraft, light from the top
-- left. Very simple, readable at 18 x 18 pixels. Centered on a transparent background. No text.
-- Dimensions: 64 x 64
Assets.VH_CHALLENGE_OPEN = HALL .. "Icons\\ChallengeOpen"

-- Checked checkbox for a fantasy game, front view: a dark iron ring with a thin bronze rim, filled with a red
-- wax seal that carries a bright gold check mark. Hand-painted dark fantasy game art in the style of World of
-- Warcraft, light from the top left. Very simple, readable at 18 x 18 pixels. Centered on a transparent
-- background. No text.
-- Dimensions: 64 x 64
Assets.VH_CHALLENGE_DONE = HALL .. "Icons\\ChallengeDone"

-- Game icon: an earned medal, a round gold medal with a skull, hanging on a short blood-red ribbon, with a warm
-- shine. Hand-painted dark fantasy game art in the style of World of Warcraft, light from the top left. One
-- bold object with a dark outline and no frame, easy to recognize at 56 x 56 pixels. Centered on a transparent
-- background. No text.
-- Dimensions: 128 x 128
Assets.VH_MEDAL_UNLOCKED = HALL .. "Icons\\MedalUnlocked"

-- Game icon: a medal that is not earned yet, a round medal with a skull in dull, dark iron, wrapped in a chain,
-- hanging on a short gray ribbon, without any shine. Hand-painted dark fantasy game art in the style of World
-- of Warcraft, light from the top left. One bold object with a dark outline and no frame, easy to recognize at
-- 56 x 56 pixels. Centered on a transparent background. No text.
-- Dimensions: 128 x 128
Assets.VH_MEDAL_LOCKED = HALL .. "Icons\\MedalLocked"

-- Game icon: an open, worn leather book with a black raven quill resting on it, the writing in blood-red ink,
-- no readable letters. Hand-painted dark fantasy game art in the style of World of Warcraft, light from the top
-- left. One bold object with a dark outline and no frame, easy to recognize at 56 x 56 pixels. Centered on a
-- transparent background. No text.
-- Dimensions: 128 x 128
Assets.VH_CHRONICLE = HALL .. "Icons\\Chronicle"

-- Vengeance Hall: surfaces ---------------------------------------------------------------------------

-- Wide header background for a fantasy game window: a ruined war hall at night with torn red banners, bronze
-- braziers, drifting embers and weapons on black iron walls. Hand-painted dark fantasy game art in the style of
-- World of Warcraft, light from the top left. The left quarter is calm and dark, the middle is low in contrast
-- because text lies on it, and the details are on the right. Nothing important in the top and bottom 6 pixels.
-- Fills the whole image. No people, no text.
-- Dimensions: 1024 x 256
Assets.VH_BANNER = HALL .. "Surfaces\\Banner"

-- Round magical light: soft rays and haze spreading evenly from the center and fading out completely before the
-- edges. Pure white and light gray only, with soft transparency, because the game adds the color. Transparent
-- background, no objects, no text.
-- Dimensions: 256 x 256
Assets.VH_RANK_GLOW = HALL .. "Surfaces\\RankGlow"

-- Long, narrow frame for a progress bar in a fantasy game: black iron with thin bronze edges, small clamps
-- along it and a short spike at each end. Hand-painted dark fantasy game art in the style of World of Warcraft,
-- light from the top left. The frame runs almost the full width of the image. Its long opening, 866 x 22 pixels
-- in the exact center, is empty and transparent. Transparent around it. No text.
-- Dimensions: 1024 x 64
Assets.VH_BAR_FRAME = HALL .. "Surfaces\\BarFrame"

-- Texture for the filling of a progress bar: thick, flowing liquid with gentle horizontal streaks and a
-- brighter line along the top edge. Light gray only, because the game adds the color. Covers the whole image
-- from edge to edge, without a border, a margin or transparency. No text.
-- Dimensions: 512 x 32
Assets.VH_BAR_FILL = HALL .. "Surfaces\\BarFill"

-- Background of a small information card in a fantasy game: dark brown leather, darker toward the edges, with
-- small bronze fittings in the corners. Hand-painted dark fantasy game art in the style of World of Warcraft,
-- light from the top left. Calm and low in contrast, because text lies on it. Fills the whole image; the corner
-- fittings sit 16 pixels in from the left and right sides. No text.
-- Dimensions: 256 x 128
Assets.VH_CARD = HALL .. "Surfaces\\Card"

-- Seamless, repeating texture of very dark brown leather with fine grain and a few faint scratches.
-- Hand-painted dark fantasy game art in the style of World of Warcraft. Evenly lit, without bright or dark
-- spots, so that no edge shows when it repeats in both directions. Very low contrast, because text lies on it.
-- Fills the whole image. No text.
-- Dimensions: 256 x 256
Assets.VH_PANEL = HALL .. "Surfaces\\Panel"

-- Thin ornamental line for below a heading: a fine bronze line that starts at a small iron skull on the left
-- and fades to nothing on the right. Hand-painted dark fantasy game art in the style of World of Warcraft,
-- light from the top left. The skull is about 30 pixels wide, between pixels 16 and 48 from the left. The line
-- runs through the vertical middle. Transparent background. No text.
-- Dimensions: 512 x 32
Assets.VH_DIVIDER = HALL .. "Surfaces\\Divider"

-- Wide menu button for a fantasy game, not selected: a plate of dark, worn iron with faint scratches and a
-- narrow beveled edge. Hand-painted dark fantasy game art in the style of World of Warcraft, light from the top
-- left. Calm and dark, because text lies on it. Fills the whole image. No text, no symbols.
-- Dimensions: 256 x 64
Assets.VH_NAV_IDLE = HALL .. "Surfaces\\NavIdle"

-- Wide menu button for a fantasy game, selected: a plate of dark, worn iron with a narrow beveled edge, heated
-- to a deep red in the center, with an ember glow along the bottom edge. Hand-painted dark fantasy game art in
-- the style of World of Warcraft, light from the top left. Dark enough for light text on it. Fills the whole
-- image. No text, no symbols.
-- Dimensions: 256 x 64
Assets.VH_NAV_ACTIVE = HALL .. "Surfaces\\NavActive"

-- Small menu button for a fantasy game, not selected: a flat, horizontal strap of dark brown, worn leather. Both short
-- ends are cut to a point in the middle, like a stretched hexagon; each point is 28 pixels long. A single thin line of
-- dull stitching runs along the edge. Calm, dark and low in contrast, because light text lies on it.
-- Hand-painted dark fantasy game art in the style of World of Warcraft, light from the top left. The
-- strap fills the full width and height of the image, its points touch the left and right edges, and the middle part
-- between the points is straight. Transparent background outside of the strap, no glow, no shadow. No text, no symbols.
-- Dimensions: 256 x 64
Assets.NAV_SUB_IDLE = ns.MEDIA_PATH .. "Tabs\\SubIdle"

-- Small menu button for a fantasy game, selected: a flat, horizontal strap of warm, reddish brown leather. Both short
-- ends are cut to a point in the middle, like a stretched hexagon; each point is 28 pixels long. A thin, bright gold
-- metal edge runs all around it, and one small round gold rivet sits near each point. The leather is a little lighter in
-- the middle but still dark enough for light text. Same shape and size as the strap that is not selected.
-- Hand-painted dark fantasy game art in the style of World of Warcraft, light from the top left. The
-- strap fills the full width and height of the image, its points touch the left and right edges, and the middle part
-- between the points is straight. Transparent background outside of the strap, no glow, no shadow. No text, no symbols.
-- Dimensions: 256 x 64
Assets.NAV_SUB_ACTIVE = ns.MEDIA_PATH .. "Tabs\\SubActive"

-- Guild Vendetta --------------------------------------------------------------------------------------

local GUILD = ns.MEDIA_PATH .. "GuildVendetta\\"

-- Wide header background for a fantasy game window: a guild war room at night, a long table with a worn map, war
-- daggers stuck in it and candles, guild banners with a skull hanging on dark stone walls, a few wanted posters
-- pinned to a beam. Hand-painted dark fantasy game art in the style of World of Warcraft, light from the top
-- left. The left quarter is calm and dark, the middle is low in contrast because text lies on it, and the
-- details are on the right. Nothing important in the top and bottom 6 pixels. Fills the whole image. No people,
-- no text.
-- Dimensions: 1024 x 256
Assets.GV_BANNER = GUILD .. "Surfaces\\Banner"

-- Wide header background for a fantasy game window: a place of oaths at night, an old stone altar with two daggers
-- crossed on it and a small bowl, candles burning low, torn banners in deep violet between dark pillars, thin mist on
-- the floor, a faint violet glow. Hand-painted dark fantasy game art in the style of World of Warcraft, light from the
-- top left. The left quarter is calm and dark, the middle is low in contrast because text lies on it, and the
-- details are on the right. Nothing important in the top and bottom 6 pixels. Fills the whole image. No people,
-- no text.
-- Dimensions: 1024 x 256
Assets.BB_BANNER = ns.MEDIA_PATH .. "Bloodbound\\Surfaces\\Banner"

-- Game icon: three hooded figures standing shoulder to shoulder, the middle one in front, dark blue-gray
-- cloaks with bright teal light along their edges. Main color teal. Hand-painted dark fantasy game art in the style of World of Warcraft, light from the
-- top left. One bold object with a dark outline and no frame, easy to recognize at 56 x 56 pixels. Centered on a
-- transparent background, with no glow and no square behind it. No text.
-- Dimensions: 128 x 128
Assets.BB_STAT_KINDRED = ns.MEDIA_PATH .. "Bloodbound\\Icons\\Kindred"

-- Game icon: two strong hands gripping each other's wrists in a warrior's oath, dark leather bracers with
-- silver studs and a violet cloth band around them. Main colors warm skin and violet. Hand-painted dark fantasy game art in the style of World of Warcraft, light from the
-- top left. One bold object with a dark outline and no frame, easy to recognize at 56 x 56 pixels. Centered on a
-- transparent background, with no glow and no square behind it. No text.
-- Dimensions: 128 x 128
Assets.BB_STAT_MEMBERS = ns.MEDIA_PATH .. "Bloodbound\\Icons\\Members"

-- Game icon: one pale human skull seen from the front with a steel dagger driven down through its top, a
-- violet ribbon tied around the handle. Main colors bone white and violet. Hand-painted dark fantasy game art in the style of World of Warcraft, light from the
-- top left. One bold object with a dark outline and no frame, easy to recognize at 56 x 56 pixels. Centered on a
-- transparent background, with no glow and no square behind it. No text.
-- Dimensions: 128 x 128
Assets.BB_STAT_TARGETS = ns.MEDIA_PATH .. "Bloodbound\\Icons\\Targets"

-- Game icon: two crossed steel daggers with blood on their blades, points up, bound together in the middle
-- by a violet cord. Main colors steel and crimson. Hand-painted dark fantasy game art in the style of World of Warcraft, light from the
-- top left. One bold object with a dark outline and no frame, easy to recognize at 56 x 56 pixels. Centered on a
-- transparent background, with no glow and no square behind it. No text.
-- Dimensions: 128 x 128
Assets.BB_STAT_SLAIN = ns.MEDIA_PATH .. "Bloodbound\\Icons\\Slain"

-- Guild crest for a fantasy game, front view: a round black iron medallion with a torn war banner in its center,
-- a skull painted on the banner, two crossed spears behind it and small bronze rivets on the rim. It stands for
-- a guild that hunts its enemies together. Main colors dark crimson and bronze. Hand-painted dark fantasy game
-- art in the style of World of Warcraft, light from the top left. Round overall shape with about 16 pixels free
-- on every side. Centered on a transparent background. No text.
-- Dimensions: 256 x 256
Assets.GV_CREST = GUILD .. "Crest"

-- Game icon: a tattered war banner on a short pole, with five tally marks in blood across the cloth. Main color
-- crimson. Hand-painted dark fantasy game art in the style of World of Warcraft, light from the top left. One
-- bold object with a dark outline and no frame, easy to recognize at 56 x 56 pixels. Centered on a transparent
-- background. No text.
-- Dimensions: 128 x 128
Assets.GV_STAT_KILLS = GUILD .. "Icons\\GuildKills"

-- Game icon: a torn wanted poster nailed to a plank, a skull drawn on it and an arrow stuck through its middle.
-- Main color old yellow parchment with a red arrow. Hand-painted dark fantasy game art in the style of World of
-- Warcraft, light from the top left. One bold object with a dark outline and no frame, easy to recognize at 56 x
-- 56 pixels. Centered on a transparent background. No text.
-- Dimensions: 128 x 128
Assets.GV_STAT_WANTED = GUILD .. "Icons\\MostWanted"

-- Game icon: a curved war horn bound with bronze rings and a leather strap, a faint orange glow coming out of
-- its mouth. Main color warm bronze. Hand-painted dark fantasy game art in the style of World of Warcraft, light
-- from the top left. One bold object with a dark outline and no frame, easy to recognize at 56 x 56 pixels.
-- Centered on a transparent background. No text.
-- Dimensions: 128 x 128
Assets.GV_STAT_CALLS = GUILD .. "Icons\\CallsForHelp"

-- Game icon: three battered round shields overlapping side by side, the middle one in front and slightly larger.
-- Main color steel with a green glint. Hand-painted dark fantasy game art in the style of World of Warcraft,
-- light from the top left. One bold group with a dark outline and no frame, easy to recognize at 56 x 56 pixels.
-- Centered on a transparent background. No text.
-- Dimensions: 128 x 128
Assets.GV_STAT_MEMBERS = GUILD .. "Icons\\Members"

-- Game icon: an extended bronze spyglass lying at an angle, pointing up to the right, a bright red glint in its
-- front lens as if it just spotted someone. Main color warm bronze with a red glint. Hand-painted dark fantasy game
-- art in the style of World of Warcraft, light from the top left. One bold object with a dark outline and no
-- frame, easy to recognize at 56 x 56 pixels. Centered on a transparent background. No text.
-- Dimensions: 128 x 128
Assets.GV_STAT_TARGETS = GUILD .. "Icons\\AvailableTargets"

-- Small round medal for the first place in a ranking: polished gold with a thin laurel wreath around the edge
-- and a plain, slightly darker gold middle, because the game writes the number on it. Hand-painted dark fantasy
-- game art in the style of World of Warcraft, light from the top left. Readable at 26 x 26 pixels. Round with
-- about 4 pixels free on every side. Centered on a transparent background. No text, no numbers.
-- Dimensions: 64 x 64
Assets.GV_PLACE_1 = GUILD .. "Icons\\PlaceGold"

-- Small round medal for the second place in a ranking: polished silver with a thin laurel wreath around the edge
-- and a plain, slightly darker silver middle, because the game writes the number on it. Hand-painted dark
-- fantasy game art in the style of World of Warcraft, light from the top left. Readable at 26 x 26 pixels. Round
-- with about 4 pixels free on every side. Centered on a transparent background. No text, no numbers.
-- Dimensions: 64 x 64
Assets.GV_PLACE_2 = GUILD .. "Icons\\PlaceSilver"

-- Small round medal for the third place in a ranking: polished bronze with a thin laurel wreath around the edge
-- and a plain, slightly darker bronze middle, because the game writes the number on it. Hand-painted dark
-- fantasy game art in the style of World of Warcraft, light from the top left. Readable at 26 x 26 pixels. Round
-- with about 4 pixels free on every side. Centered on a transparent background. No text, no numbers.
-- Dimensions: 64 x 64
Assets.GV_PLACE_3 = GUILD .. "Icons\\PlaceBronze"

-- Status light for a fantasy game, front view: a round, glowing emerald gem set in a small ring of black iron,
-- bright and alive, with a soft green shine around it. It means "open". Hand-painted dark fantasy game art in the
-- style of World of Warcraft, light from the top left. Readable at 20 x 20 pixels. Centered on a transparent
-- background. No text.
-- Dimensions: 64 x 64
Assets.GV_HUNT_OPEN = GUILD .. "Icons\\HuntOpen"

-- Status light for a fantasy game, front view: a round, dark ruby gem set in a small ring of black iron, dim and
-- cracked, without a glow. It means "closed". Hand-painted dark fantasy game art in the style of World of
-- Warcraft, light from the top left. Readable at 20 x 20 pixels. Centered on a transparent background. No text.
-- Dimensions: 64 x 64
Assets.GV_HUNT_CLOSED = GUILD .. "Icons\\HuntClosed"

-- Small counter badge for a menu button in a fantasy game: a round blood-red wax seal with a slightly uneven rim
-- and a flat, plain middle, because the game writes a number on it. Hand-painted dark fantasy game art in the
-- style of World of Warcraft, light from the top left. Readable at 20 x 20 pixels. Round with about 4 pixels free
-- on every side. Centered on a transparent background. No text, no numbers.
-- Dimensions: 64 x 64
Assets.GV_COUNT = GUILD .. "Icons\\Count"

-- Kill banner: emblems -------------------------------------------------------------------------------

local BANNER = ns.MEDIA_PATH .. "KillBanner\\"

-- Round medallion for a kill notification in a fantasy game, front view: a weathered skull on black iron with a
-- gold nail driven through its forehead. It stands for a settled grudge. Main color gold. Hand-painted dark
-- fantasy game art in the style of World of Warcraft, light from the top left. Heavy black iron rim with bronze
-- rivets, 234 pixels across. One clear shape in the middle, recognized at a glance. Centered on a transparent
-- background. No text.
-- Dimensions: 256 x 256
Assets.KB_EMBLEM_GRUDGE = BANNER .. "Emblems\\Grudge"

-- Round medallion for a kill notification in a fantasy game, front view: a torn parchment contract pierced by a
-- dagger, with a broken red wax seal. It stands for revenge. Main color blood red. Hand-painted dark fantasy
-- game art in the style of World of Warcraft, light from the top left. Heavy black iron rim with bronze rivets,
-- 234 pixels across. One clear shape in the middle, recognized at a glance. Centered on a transparent
-- background. No text.
-- Dimensions: 256 x 256
Assets.KB_EMBLEM_REVENGE = BANNER .. "Emblems\\Revenge"

-- Round medallion for a kill notification in a fantasy game, front view: three daggers fanned out like a crown
-- above a burning skull, the rim glowing hot. It stands for a streak of revenge kills. Main color fire
-- orange-red. Hand-painted dark fantasy game art in the style of World of Warcraft, light from the top left.
-- Heavy black iron rim with bronze rivets, 234 pixels across. One clear shape in the middle, recognized at a
-- glance. Centered on a transparent background. No text.
-- Dimensions: 256 x 256
Assets.KB_EMBLEM_STREAK = BANNER .. "Emblems\\Streak"

-- Round medallion for a kill notification in a fantasy game, front view: balanced iron scales with a small
-- skull in each bowl and an upright sword as the center post. It stands for an even score. Main color steel
-- with a green glint. Hand-painted dark fantasy game art in the style of World of Warcraft, light from the top
-- left. Heavy black iron rim with bronze rivets, 234 pixels across. One clear shape in the middle, recognized
-- at a glance. Centered on a transparent background. No text.
-- Dimensions: 256 x 256
Assets.KB_EMBLEM_COMEBACK = BANNER .. "Emblems\\Comeback"

-- Round medallion for a kill notification in a fantasy game, front view: a huge horned helmet split in two by
-- an axe, embers glowing in the crack. It stands for killing a much stronger enemy. Main color burning bronze.
-- Hand-painted dark fantasy game art in the style of World of Warcraft, light from the top left. Heavy black
-- iron rim with bronze rivets, 234 pixels across. One clear shape in the middle, recognized at a glance.
-- Centered on a transparent background. No text.
-- Dimensions: 256 x 256
Assets.KB_EMBLEM_GIANT = BANNER .. "Emblems\\Giant"

-- Round medallion for a kill notification in a fantasy game, front view: a crowned, cracked skull with
-- ghost-blue fire streaming from its eyes and two crossed swords behind it. It stands for the fall of an
-- arch-enemy, and is the most ornate of its set. Main color ghost blue. Hand-painted dark fantasy game art in
-- the style of World of Warcraft, light from the top left. Heavy black iron rim with bronze rivets, 234 pixels
-- across. One clear shape in the middle, recognized at a glance. Centered on a transparent background. No text.
-- Dimensions: 256 x 256
Assets.KB_EMBLEM_NEMESIS = BANNER .. "Emblems\\Nemesis"

-- Round medallion for a kill notification in a fantasy game, front view: a skull pierced by one thick hunting
-- arrow, in front of a hanging guild banner. It stands for an enemy the whole guild hunted down. Main color
-- emerald green with gold trim. Hand-painted dark fantasy game art in the style of World of Warcraft, light from
-- the top left. Heavy black iron rim with bronze rivets, 234 pixels across. One clear shape in the middle,
-- recognized at a glance. Centered on a transparent background. No text.
-- Dimensions: 256 x 256
Assets.KB_EMBLEM_HUNT = BANNER .. "Emblems\\Hunt"

-- Round medallion for a kill notification in a fantasy game, front view: two strong hands clasped at the wrist in a
-- warrior's oath, with a broken arrow below them. It stands for an enemy that a sworn group hunted down. Main color
-- deep violet with silver trim. Hand-painted dark fantasy game art in the style of World of Warcraft, light from
-- the top left. Heavy black iron rim with silver rivets, 234 pixels across. One clear shape in the middle,
-- recognized at a glance. Centered on a transparent background. No text.
-- Dimensions: 256 x 256
Assets.KB_EMBLEM_PACT = BANNER .. "Emblems\\Pact"

-- Kill banner: plate and effects ---------------------------------------------------------------------

-- Round ornament that sits behind a medallion in a fantasy game: a wreath of iron spikes and laurel leaves with
-- a small wing on each side. Hand-painted dark fantasy game art in the style of World of Warcraft, light from
-- the top left. All details are in the outer ring and reach close to the edges of the image. The middle, about
-- 130 pixels across, is empty; the medallion covers the inner edge of the wreath. Centered on a transparent
-- background. No text.
-- Dimensions: 256 x 256
Assets.KB_CREST = BANNER .. "Crest"

-- Wide, empty name plate for a kill notification in a fantasy game: a black iron frame around worn, very dark
-- leather, with bronze fittings on the right end. Hand-painted dark fantasy game art in the style of World of
-- Warcraft, light from the top left. The leather is calm and low in contrast, because text lies on it. At the
-- left end, a square iron mount with an empty round socket holds a medallion; the middle of the socket is 117
-- pixels from the left and at half height. Fills the full width, with 24 pixels free at the top and bottom.
-- Transparent around it. No text.
-- Dimensions: 1024 x 256
Assets.KB_PLATE = BANNER .. "Plate"

-- Glow layer for a wide iron name plate: thin glowing cracks and small runes that follow only the outer frame,
-- a long rectangle over the full width with 24 pixels free at the top and bottom. The whole middle is empty.
-- Must match the finished plate image exactly, so it is made from that image. Pure white and light gray only,
-- with soft transparency, because the game adds the color. Transparent background, no objects, no text.
-- Dimensions: 1024 x 256
Assets.KB_PLATE_GLOW = BANNER .. "PlateGlow"

-- Round burst of light: many fine rays and a soft haze spreading evenly from the center in all directions,
-- fading out completely before the edges. Pure white and light gray only, with soft transparency, because the
-- game adds the color. Transparent background, no objects, no text.
-- Dimensions: 256 x 256
Assets.KB_BURST = BANNER .. "Burst"

-- Shock wave seen from the front: one thin, perfect circle with a sharp outer edge and a soft inner edge, close
-- to the edges of the image. The middle is completely empty. Pure white and light gray only, with soft
-- transparency, because the game adds the color. Transparent background, no objects, no text.
-- Dimensions: 256 x 256
Assets.KB_RING = BANNER .. "Ring"

-- Vertical streak of light, like a reflection moving over metal: brightest along the middle, fading out
-- completely to the left and right edges and slightly toward the top and bottom. Pure white and light gray
-- only, with soft transparency, because the game adds the color. Transparent background, no objects, no text.
-- Dimensions: 128 x 128
Assets.KB_SHINE = BANNER .. "Shine"

-- Tiny glowing ember: a small, bright round dot in the center with a soft glow that fades out completely before
-- the edges. Pure white and light gray only, with soft transparency, because the game adds the color.
-- Transparent background, no objects, no text.
-- Dimensions: 32 x 32
Assets.KB_EMBER = BANNER .. "Ember"

-- Target badge ---------------------------------------------------------------------------------------

local TARGET = ns.MEDIA_PATH .. "TargetBadge\\"

-- Small round medallion that marks an enemy player in a fantasy game, front view: a guild banner with a skull
-- on it, hanging from two crossed spears. It stands for an enemy the whole guild is hunting. Main color emerald
-- green with gold trim. Hand-painted dark fantasy game art in the style of World of Warcraft, light from the top
-- left. Slim black iron rim, 110 to 116 pixels across. One bold, simple shape in the middle with high contrast,
-- because it is shown at only 41 x 41 pixels. Centered on a transparent background. No text.
-- Dimensions: 128 x 128
Assets.TB_EMBLEM_GUILD = TARGET .. "Emblems\\GuildBounty"

-- Small round medallion that marks an enemy player in a fantasy game, front view: two strong hands clasped at the
-- wrist in a warrior's oath. It stands for an enemy that a sworn group of friends is hunting. Main color deep violet
-- with silver trim. Hand-painted dark fantasy game art in the style of World of Warcraft, light from the top left.
-- Slim black iron rim, 110 to 116 pixels across. One bold, simple shape in the middle with high contrast, because it
-- is shown at only 41 x 41 pixels. Centered on a transparent background. No text.
-- Dimensions: 128 x 128
Assets.TB_EMBLEM_PACT = TARGET .. "Emblems\\Pact"

-- Small round medallion that marks an enemy player in a fantasy game, front view: a crowned skull with
-- ghost-blue fire in its eyes. It stands for an arch-enemy, and is the most ornate of its set. Main color ghost
-- blue. Hand-painted dark fantasy game art in the style of World of Warcraft, light from the top left. Slim
-- black iron rim, 110 to 116 pixels across. One bold, simple shape in the middle with high contrast, because it
-- is shown at only 41 x 41 pixels. Centered on a transparent background. No text.
-- Dimensions: 128 x 128
Assets.TB_EMBLEM_NEMESIS = TARGET .. "Emblems\\Nemesis"

-- Small round medallion that marks an enemy player in a fantasy game, front view: a skull on a torn wanted
-- poster, struck through by two red claw marks. It stands for a killer with a price on their head. Main color
-- blood red. Hand-painted dark fantasy game art in the style of World of Warcraft, light from the top left.
-- Slim black iron rim, 110 to 116 pixels across. One bold, simple shape in the middle with high contrast,
-- because it is shown at only 41 x 41 pixels. Centered on a transparent background. No text.
-- Dimensions: 128 x 128
Assets.TB_EMBLEM_WANTED = TARGET .. "Emblems\\Wanted"

-- Small round medallion that marks an enemy player in a fantasy game, front view: two crossed swords with a
-- drop of blood where they meet. It stands for a rival of equal strength. Main color burning orange.
-- Hand-painted dark fantasy game art in the style of World of Warcraft, light from the top left. Slim black
-- iron rim, 110 to 116 pixels across. One bold, simple shape in the middle with high contrast, because it is
-- shown at only 41 x 41 pixels. Centered on a transparent background. No text.
-- Dimensions: 128 x 128
Assets.TB_EMBLEM_RIVAL = TARGET .. "Emblems\\Rival"

-- Small round medallion that marks an enemy player in a fantasy game, front view: a clenched iron gauntlet
-- holding a long gold nail. It stands for a personal grudge. Main color gold. Hand-painted dark fantasy game
-- art in the style of World of Warcraft, light from the top left. Slim black iron rim, 110 to 116 pixels
-- across. One bold, simple shape in the middle with high contrast, because it is shown at only 41 x 41 pixels.
-- Centered on a transparent background. No text.
-- Dimensions: 128 x 128
Assets.TB_EMBLEM_GRUDGE = TARGET .. "Emblems\\Grudge"

-- Small round medallion that marks an enemy player in a fantasy game, front view: a broken dagger wrapped in a
-- laurel wreath. It stands for a debt that has been paid. Main color leaf green. Hand-painted dark fantasy game
-- art in the style of World of Warcraft, light from the top left. Slim black iron rim, 110 to 116 pixels
-- across. One bold, simple shape in the middle with high contrast, because it is shown at only 41 x 41 pixels.
-- Centered on a transparent background. No text.
-- Dimensions: 128 x 128
Assets.TB_EMBLEM_AVENGED = TARGET .. "Emblems\\Avenged"

-- Small round medallion that marks an enemy player in a fantasy game, front view: an open iron shackle with a
-- white feather lying across it. It stands for mercy. Main color pale silver. Hand-painted dark fantasy game
-- art in the style of World of Warcraft, light from the top left. Slim black iron rim, 110 to 116 pixels
-- across. One bold, simple shape in the middle with high contrast, because it is shown at only 41 x 41 pixels.
-- Centered on a transparent background. No text.
-- Dimensions: 128 x 128
Assets.TB_EMBLEM_PARDONED = TARGET .. "Emblems\\Pardoned"

-- Small, empty name plate that sits beside a character portrait in a fantasy game: a slim black iron frame
-- around very dark, worn leather, the right end tapering to a short point with a bronze tip. Hand-painted dark
-- fantasy game art in the style of World of Warcraft, light from the top left. The leather is calm and low in
-- contrast, because text lies on it. At the left end, an empty round iron socket holds a medallion; the middle
-- of the socket is 65 pixels from the left and at half height, and it is 74 pixels across inside and 106 pixels
-- across with its ring. The rest of the plate is 80 pixels high and centered. Neutral colors, because it is
-- combined with many accent colors. Leaves about 12 pixels free on the left and right. Transparent around it.
-- No text.
-- Dimensions: 512 x 128
Assets.TB_PLATE = TARGET .. "Plate"

-- Glow layer for a small iron name plate with a round socket at its left end: a thin line of light that follows
-- only the outer edge of the plate and the socket, with a few faint sparks. The whole middle is empty. Must
-- match the finished plate image exactly, so it is made from that image. Pure white and light gray only, with
-- soft transparency, because the game adds the color. Transparent background, no objects, no text.
-- Dimensions: 512 x 128
Assets.TB_PLATE_GLOW = TARGET .. "PlateGlow"

-- Tiny round seal that is pinned to the corner of a larger medallion in a fantasy game: a red wax seal with a
-- gold nail head in the middle. It means that this enemy is on the player's personal grudge list. Hand-painted
-- dark fantasy game art in the style of World of Warcraft, light from the top left. Very simple shape, thick
-- dark outline, strong contrast, because it is shown at only 20 x 20 pixels. Fills the image almost to the
-- edges. Transparent background. No text.
-- Dimensions: 64 x 64
Assets.TB_GRUDGE_MARK = TARGET .. "GrudgeMark"

-- Alerts outside the main window: buttons -------------------------------------------------------------
-- Put the files into UI/Assets/Notices/Icons.

local NOTICE = ns.MEDIA_PATH .. "Notices\\"

-- A bold check mark of glowing green metal, slightly worn at the edges. It means "yes". Hand-painted dark
-- fantasy game icon in the style of World of Warcraft, light from the top left. One simple, thick shape with a
-- dark outline and strong contrast, because it is shown at only 22 x 22 pixels. Fills the image almost to the
-- edges. Transparent background. No text, no frame.
-- Dimensions: 64 x 64
Assets.NT_ACCEPT = NOTICE .. "Icons\\Accept"

-- A bold cross, like the letter X, made of two short bars of dark red iron with a faint red glow. It means "no"
-- or "stop". Hand-painted dark fantasy game icon in the style of World of Warcraft, light from the top left.
-- One simple, thick shape with a dark outline and strong contrast, because it is shown at only 22 x 22 pixels.
-- Fills the image almost to the edges. Transparent background. No text, no frame.
-- Dimensions: 64 x 64
Assets.NT_DECLINE = NOTICE .. "Icons\\Decline"

-- Two crossed steel swords with golden hilts, points up, a small warm glow where they cross. It means "I am
-- coming to fight at your side". Hand-painted dark fantasy game icon in the style of World of Warcraft, light
-- from the top left. One simple, thick shape with a dark outline and strong contrast, because it is shown at
-- only 22 x 22 pixels. Fills the image almost to the edges. Transparent background. No text, no frame.
-- Dimensions: 64 x 64
Assets.NT_HELP = NOTICE .. "Icons\\Help"

-- A thick golden arrow pointing right into an open stone gate. It means "ask to join their group". Hand-painted
-- dark fantasy game icon in the style of World of Warcraft, light from the top left. One simple, thick shape
-- with a dark outline and strong contrast, because it is shown at only 22 x 22 pixels. Fills the image almost
-- to the edges. Transparent background. No text, no frame.
-- Dimensions: 64 x 64
Assets.NT_JOIN = NOTICE .. "Icons\\Join"

-- The head and shoulders of a hooded warrior in blue-grey steel, with a thick golden plus sign at the lower
-- right. It means "invite this player to your group". Hand-painted dark fantasy game icon in the style of World
-- of Warcraft, light from the top left. One simple, thick shape with a dark outline and strong contrast,
-- because it is shown at only 22 x 22 pixels. Fills the image almost to the edges. Transparent background. No
-- text, no frame.
-- Dimensions: 64 x 64
Assets.NT_INVITE = NOTICE .. "Icons\\Invite"

-- Sounds ---------------------------------------------------------------------------------------------

-- Short victory sound for a fantasy game: a heavy blade strike at the very start, followed by one deep war drum
-- hit that fades out in a large stone hall. Dark, satisfying and final. No voice, no melody.
-- Length: 2.0 seconds
Assets.SOUND_DEBT_PAID = ns.MEDIA_PATH .. "Sounds\\DebtPaid.ogg"

-- Short warning sound for a fantasy game: a dagger drawn quickly from its sheath, followed by two low, tense
-- drum hits. It says that an enemy is near. No voice, no melody. The user picks one of 7 versions.
-- Length: 2.0 seconds
for i = 1, 7 do Assets["SOUND_MARKED_" .. i] = ns.MEDIA_PATH .. "Sounds\\Marked " .. i .. ".ogg" end

-- Dark death sound for a fantasy game: a soul is torn out of a body and absorbed. A ghostly, breathy wail is
-- pulled inward, gets deeper and is swallowed by a low, hollow thud. Eerie but not shrill. No words, no melody.
-- Length: 3.0 seconds
Assets.SOUND_BLOOD_DEBT = ns.MEDIA_PATH .. "Sounds\\BloodDebt.ogg"

-- One for each alert outside the main window. Put the files into UI/Assets/Sounds/Alerts. WoW's own sounds are played
-- while they do not exist.

-- Short warning sound for a fantasy game: one quick, low growl-like string hit, followed by a single sharp
-- metallic ping, like a blade touched in the dark. An enemy is close. Tense but not loud, clear within the
-- first half second, so it can be heard in a fight without covering it. No voice, no melody.
-- Length: 2.0 seconds
Assets.SOUND_NEARBY = ns.MEDIA_PATH .. "Sounds\\Alerts\\EnemyNearby.ogg"

-- Short ghostly warning sound for a fantasy game, heard by a spirit running back to its body: a cold, airy
-- whoosh, then two soft, hollow heartbeats that sound far away and under water. Uneasy, quiet and clear, not
-- shrill. No voice, no words, no melody.
-- Length: 2.0 seconds
Assets.SOUND_CORPSE = ns.MEDIA_PATH .. "Sounds\\Alerts\\CorpseWarning.ogg"

-- Short sad alarm for a fantasy game: a friend nearby has just been killed. One muffled, cracked bell stroke
-- with a dark tone, and a low drum hit right after it that fades quickly. Serious and urgent, but short. No
-- voice, no melody.
-- Length: 2.0 seconds
Assets.SOUND_KINDRED = ns.MEDIA_PATH .. "Sounds\\Alerts\\KindredFallen.ogg"

-- Short battle horn for a fantasy game: a friend calls for help. One strong, rough war horn blast with two
-- notes, low then high, as if blown on a hill not far away, with a short natural echo. Heroic and urgent,
-- starts at once. No voice, no drums, no music.
-- Length: 2.0 seconds
Assets.SOUND_RALLY = ns.MEDIA_PATH .. "Sounds\\Alerts\\RallyHorn.ogg"

-- Short sound for a fantasy game: a hunted enemy has been spotted. A hawk-like whistle of an arrow flying past
-- from left to right, ending in a dry, solid hit into wood. Precise, sharp and quick. No voice, no melody.
-- Length: 2.0 seconds
Assets.SOUND_SIGHTING = ns.MEDIA_PATH .. "Sounds\\Alerts\\TargetSpotted.ogg"

-- Short friendly sound for a fantasy game: a letter with a blood-red wax seal arrives. Soft rustle of thick
-- parchment, then a gentle, warm press of a stamp and one low, mystical chime that fades out. Calm and a little
-- solemn. No voice, no melody.
-- Length: 2.0 seconds
Assets.SOUND_INVITATION = ns.MEDIA_PATH .. "Sounds\\Alerts\\PactInvitation.ogg"

-- Short happy sound for a fantasy game: a reward is waiting. A small leather pouch full of gold coins drops
-- onto a wooden table, a few coins ring and settle. Warm, rich and close. No voice, no melody.
-- Length: 2.0 seconds
Assets.SOUND_REWARD = ns.MEDIA_PATH .. "Sounds\\Alerts\\GuildReward.ogg"

-- Short sound of success for a fantasy game: a new rank or an achievement. A deep, warm hit on a big drum
-- together with a bright, golden metal shimmer that rises and fades out. Proud and satisfying, but modest,
-- because it is heard often. No voice, no melody.
-- Length: 2.0 seconds
Assets.SOUND_TRIUMPH = ns.MEDIA_PATH .. "Sounds\\Alerts\\Triumph.ogg"

-- Voice lines ----------------------------------------------------------------------------------------

-- A deep male voice says one word: "Payback." An old, battle-worn warlord, very deep bass, rough and gravelly,
-- clear English. Calm, cold satisfaction, almost said to himself. Short and dry, the pitch falling at the end.
-- Close to the microphone, short dark stone-hall echo. Voice only, no music, no drums. Starts after 0.2 seconds
-- of silence, loud and clear.
-- Length: up to 2.0 seconds
Assets.VOICE_GRUDGE = ns.MEDIA_PATH .. "Sounds\\Voice\\Payback.ogg"

-- A deep male voice says one word: "Revenge!" An old, battle-worn warlord, very deep bass, rough and gravelly,
-- clear English. Dark, bitter anger finally let out through clenched teeth. Growled R, hard push on "venge",
-- cut off sharply. Close to the microphone, short dark stone-hall echo. Voice only, no music, no drums. Starts
-- after 0.2 seconds of silence, loud and clear.
-- Length: up to 2.0 seconds
Assets.VOICE_REVENGE = ns.MEDIA_PATH .. "Sounds\\Voice\\Revenge.ogg"

-- A deep male voice says one word: "Relentless!" An old, battle-worn warlord, very deep bass, rough and
-- gravelly, clear English. Hungry, excited by the hunt. Starts low, rises to "lent", ends on a long, hissed S.
-- Close to the microphone, short dark stone-hall echo. Voice only, no music, no drums. Starts after 0.2 seconds
-- of silence, loud and clear.
-- Length: up to 2.0 seconds
Assets.VOICE_STREAK = ns.MEDIA_PATH .. "Sounds\\Voice\\Relentless.ogg"

-- A deep male voice says one word: "Redemption." An old, battle-worn warlord, very deep bass, rough and
-- gravelly, clear English. Proud, solemn and warm, relieved after a long fight. Slow and noble, ending calm and
-- deep. Close to the microphone, short dark stone-hall echo. Voice only, no music, no drums. Starts after 0.2
-- seconds of silence, loud and clear.
-- Length: up to 2.0 seconds
Assets.VOICE_COMEBACK = ns.MEDIA_PATH .. "Sounds\\Voice\\Redemption.ogg"

-- A deep male voice says one word: "Giantslayer!" An old, battle-worn warlord, very deep bass, rough and
-- gravelly, clear English. Triumphant, like naming a champion before an army. Loud, a long "giant", then
-- "slayer" struck like a hammer. Close to the microphone, short dark stone-hall echo. Voice only, no music, no
-- drums. Starts after 0.2 seconds of silence, loud and clear.
-- Length: up to 2.0 seconds
Assets.VOICE_GIANT = ns.MEDIA_PATH .. "Sounds\\Voice\\Giantslayer.ogg"

-- A deep male voice says one word: "Hunted!" An old, battle-worn warlord, very deep bass, rough and gravelly,
-- clear English. Cold and satisfied, like a pack leader over his prey. A low, growling start, then a hard, short
-- end. Close to the microphone, short dark stone-hall echo. Voice only, no music, no drums. Starts after 0.2
-- seconds of silence, loud and clear.
-- Length: up to 2.0 seconds
Assets.VOICE_HUNT = ns.MEDIA_PATH .. "Sounds\\Voice\\Hunted.ogg"

-- A deep male voice says one word: "Bloodbound!" An old, battle-worn warlord, very deep bass, rough and gravelly,
-- clear English. Solemn and proud, like sealing an oath over a fallen enemy. A heavy "blood", then a long, low
-- "bound". Close to the microphone, short dark stone-hall echo. Voice only, no music, no drums. Starts after 0.2
-- seconds of silence, loud and clear.
-- Length: up to 2.0 seconds
Assets.VOICE_PACT = ns.MEDIA_PATH .. "Sounds\\Voice\\Bloodbound.ogg"

-- A deep male voice says one word: "Vengeance!" An old, battle-worn warlord, very deep bass, rough and
-- gravelly, clear English. Pure wrath, a powerful, controlled roar with a drawn-out end. A quiet ghostly
-- whisper repeats the word. Close to the microphone, short dark stone-hall echo. Voice only, no music, no
-- drums. Starts after 0.2 seconds of silence, loud and clear.
-- Length: up to 2.0 seconds
Assets.VOICE_NEMESIS = ns.MEDIA_PATH .. "Sounds\\Voice\\Vengeance.ogg"
