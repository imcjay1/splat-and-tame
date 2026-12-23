--!strict
-- Theme7: the "Paintbox" brand tokens (pass 7, docs/ui_brand.md). Pure data and maths, no requires, so Lune tests it.
-- Colours are 0xRRGGBB ints. This file replaces the navy and purple glass look of Theme.luau: builders read every
-- colour, size, radius, stroke, shadow and component measure from here and from nowhere else.
-- Theme.luau stays until the last screen has moved over (the old tests pin it); nothing new may read it.
--
-- The look in one line: bright paper panels with a thick ink outline, a coloured header slab, and a hard block edge
-- under every raised thing, like a voxel seen from the front. No glass, no blur-tinted purple, no soft glow as a
-- surface. Text is either ink on paper (no stroke) or white with an ink stroke on colour.

local Theme7 = {}

Theme7.VERSION = 7
Theme7.NAME = "Paintbox"

------------------------------------------------------------------------ core colours
Theme7.colours = {
	-- ink: every outline, and all text on light surfaces
	ink = 0x1B1D42,
	inkSoft = 0x4A4F7A, -- secondary text on paper
	inkFaint = 0x5F648C, -- tertiary text, captions, disabled labels on paper
	-- paper: panel bodies
	paper = 0xFFF8EA, -- panel body
	paperWell = 0xF3E7CE, -- sunk wells: scroll areas, bar tracks, empty slots, inactive tabs
	paperEdge = 0xD9C7A3, -- the block edge under paper surfaces
	card = 0xFFFFFF, -- raised cards on paper
	cardEdge = 0xE2D3B5, -- the block edge under cards
	white = 0xFFFFFF,
	-- world dim
	scrim = 0x10122B, -- modal backdrop, 0.45 transparent (0.30 with low effects off blur)
	shadow = 0x10122B, -- the only drop shadow colour, always offset straight down, never blurred on phones
	-- HUD plates sit on the 3D world, so they are ink (dark) with white text: the one dark surface in the system
	plate = 0x1B1D42,
	plateTop = 0x2A2D5E,
	plateEdge = 0x0D0E24,
}

-- Accent ramps. top and bottom are the face gradient (top to bottom), base the flat fallback, edge the block edge
-- under the face (and the pressed colour), onLight the same hue dark enough to be text on paper (4.5:1 or more).
export type Ramp = { top: number, base: number, bottom: number, edge: number, onLight: number, label: string }
Theme7.accent = {
	green = { top = 0x8BEF5A, base = 0x4FD136, bottom = 0x35B52A, edge = 0x1E7A22, onLight = 0x17701B, label = "white" },
	blue = { top = 0x62C0FF, base = 0x2F9BFF, bottom = 0x1E7BEA, edge = 0x1450A8, onLight = 0x1459C4, label = "white" },
	pink = { top = 0xFF8CC6, base = 0xFF4FA3, bottom = 0xEE2E8B, edge = 0xA81660, onLight = 0xC2186F, label = "white" },
	gold = { top = 0xFFE76A, base = 0xFFC928, bottom = 0xFFA800, edge = 0xB86E00, onLight = 0x8A5200, label = "ink" },
	orange = { top = 0xFFB45C, base = 0xFF8A1F, bottom = 0xF06A00, edge = 0xA84300, onLight = 0xA84300, label = "white" },
	red = { top = 0xFF8A8F, base = 0xFF4D5E, bottom = 0xE52B44, edge = 0x9C1730, onLight = 0xC21F3A, label = "white" },
	violet = { top = 0xB79BFF, base = 0x8B5CF6, bottom = 0x7C4FEE, edge = 0x4322A0, onLight = 0x5B2FCB, label = "white" },
	teal = { top = 0x5FE8D6, base = 0x19C7B5, bottom = 0x0FA596, edge = 0x0A6B63, onLight = 0x0B6B63, label = "white" },
	grey = { top = 0xC7CBDD, base = 0xA3A8C2, bottom = 0x8489A8, edge = 0x555A7A, onLight = 0x555A7A, label = "white" },
	paper = { top = 0xFFFFFF, base = 0xFFF8EA, bottom = 0xF6EBD3, edge = 0xD9C7A3, onLight = 0x1B1D42, label = "ink" },
	plate = { top = 0x2A2D5E, base = 0x1B1D42, bottom = 0x1B1D42, edge = 0x0D0E24, onLight = 0x1B1D42, label = "white" },
} :: { [string]: Ramp }

-- What each accent means. One job per colour; a screen never invents its own.
Theme7.role = {
	primary = "green", -- the one main action on a screen: Claim, Equip, Got it, Buy with coins
	secondary = "blue", -- every other positive action, links, selected tabs, info
	premium = "gold", -- Robux prices, VIP, rewards, the coin itself
	danger = "red", -- Release, Reset, close buttons
	special = "pink", -- paint, taming, Shop accent, Mythic moments
	skill = "violet", -- skill points, XP, the Skills panel
	calm = "teal", -- Index, Goals, offline earnings
	warn = "orange", -- timers, flock, "almost" states
	locked = "grey", -- locked and disabled, never used for anything a player can do
}

-- Panel header colour per feature (the header slab and the panel's HUD button share it).
Theme7.feature = {
	quests = "orange", goals = "teal", pets = "pink", skills = "violet", index = "blue", map = "green",
	-- settings is blue (QA ui7 round 2, N14): grey is reserved for locked and disabled, so it cannot be a header
	daily = "red", shop = "gold", settings = "blue", rebirth = "teal", eggs = "pink", offline = "teal",
	stage = "green", unlock = "blue",
} :: { [string]: string }

------------------------------------------------------------------------ island accents
-- primary: header slabs, stage chips and map tiles on that island. secondary: the pair colour for stripes and
-- progress fills. deep: the block edge. onLight: the island name as text on paper. label: text colour on primary.
export type Island = { primary: number, top: number, secondary: number, deep: number, onLight: number, label: string }
Theme7.island = {
	Home = { primary = 0x2F9BFF, top = 0x62C0FF, secondary = 0xFF8FC7, deep = 0x1450A8, onLight = 0x1459C4, label = "white" },
	Meadow = { primary = 0x5CC24A, top = 0x8EE06C, secondary = 0xFFF1C4, deep = 0x2F8F35, onLight = 0x1C6C24, label = "white" },
	Candy = { primary = 0xFF7EB8, top = 0xFFA9D2, secondary = 0xD9975A, deep = 0xC2407F, onLight = 0xB82A72, label = "white" },
	Crystal = { primary = 0x6FD6FF, top = 0xA5E8FF, secondary = 0x9B8CFF, deep = 0x3C8FE0, onLight = 0x1F64B8, label = "ink" },
	Storm = { primary = 0x6C79A8, top = 0x8E9AC6, secondary = 0xFFE23A, deep = 0x2B3252, onLight = 0x333B5E, label = "white" },
} :: { [string]: Island }

------------------------------------------------------------------------ rarity
-- base must equal Config.Rarities[id].colour (tests/ui_theme7.spec.luau pins it). top and bottom are the chip and
-- card-frame gradient, edge the block edge, onLight the tier word on paper, onDark the tier word on an ink plate,
-- chipLabel the text colour on the chip face ("ink" unstroked or "white" with the ink stroke).
export type Rarity = {
	base: number, top: number, bottom: number, edge: number, glow: number, onLight: number, onDark: number,
	chipLabel: string, frame: number, animated: string?,
}
Theme7.rarity = {
	Common = { base = 0xC9CED6, top = 0xEEF1F5, bottom = 0xA9B1BE, edge = 0x6E7686, glow = 0xFFFFFF, onLight = 0x556070, onDark = 0xE6E9EE, chipLabel = "ink", frame = 3 },
	Uncommon = { base = 0x5BD46B, top = 0x93F29F, bottom = 0x35B548, edge = 0x1E7A2C, glow = 0x7EF08C, onLight = 0x196D27, onDark = 0x86EE92, chipLabel = "ink", frame = 3 },
	Rare = { base = 0x3DA5FF, top = 0x86CCFF, bottom = 0x1C7BEA, edge = 0x124FA6, glow = 0x6CC0FF, onLight = 0x1362C6, onDark = 0x7CC6FF, chipLabel = "white", frame = 4 },
	Epic = { base = 0xB45CFF, top = 0xD9A3FF, bottom = 0x8B32E6, edge = 0x541AA0, glow = 0xC98BFF, onLight = 0x7A2BD6, onDark = 0xD49BFF, chipLabel = "white", frame = 4 },
	Legendary = { base = 0xFFB31A, top = 0xFFE36B, bottom = 0xFF9200, edge = 0xB36000, glow = 0xFFD25C, onLight = 0x8F5000, onDark = 0xFFD84D, chipLabel = "ink", frame = 5 },
	Mythic = { base = 0xFF4FA3, top = 0xFF9AD5, bottom = 0xE52A85, edge = 0x9C1458, glow = 0xFF7CC0, onLight = 0xC2186F, onDark = 0xFF8FD0, chipLabel = "white", frame = 5, animated = "mythic" },
	Secret = { base = 0x1B1B2F, top = 0x3B2A8C, bottom = 0x1B1B2F, edge = 0x0B0A1C, glow = 0xC9B6FF, onLight = 0x3B2A8C, onDark = 0xE6DCFF, chipLabel = "white", frame = 5, animated = "aurora" },
} :: { [string]: Rarity }
Theme7.rarityOrder = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic", "Secret" }

-- Animated frame gradients (stops are {time, hex}); the only moving gradients in the system.
Theme7.recipes = {
	mythic = { stops = { { 0, 0xFF9AD5 }, { 0.5, 0xFF4FA3 }, { 1, 0xA23CFF } }, spinSeconds = 4 },
	aurora = { stops = { { 0, 0x7A3CFF }, { 0.33, 0x3FE0D0 }, { 0.66, 0xFF4FA3 }, { 1, 0x7A3CFF } }, sweepSeconds = 3 },
	-- header slab: a 2-stop face plus a row of square "voxel teeth" along its lower edge (assets/ui7 header_teeth)
	headerTeeth = { tile = 24, height = 8 },
	-- progress fill: diagonal stripes 25% lighter than the fill, scrolling
	barStripes = { tile = 24, lighten = 0.25, scrollSeconds = 0.8 },
	-- skill tree board: paper-well ground, a 32 px dot grid in paperEdge, branch colour wash at 12%
	treeBoard = { grid = 32, dot = 3, wash = 0.12 },
}

------------------------------------------------------------------------ skill tree branches
Theme7.branch = {
	Blaster = { accent = "orange", iconKey = "branch_blaster" },
	Taming = { accent = "pink", iconKey = "branch_taming" },
	Fortune = { accent = "gold", iconKey = "branch_fortune" },
	Companion = { accent = "teal", iconKey = "branch_companion" },
	Luck = { accent = "green", iconKey = "stat_luck" }, -- pass 11: springs off Fortune
} :: { [string]: { accent: string, iconKey: string } } -- iconKey is a key of assets/ui7/icons/manifest.json

------------------------------------------------------------------------ type
-- Three faces, each with one job. All ship with Roblox (Font.new family ids), so nothing is uploaded.
Theme7.fontFaces = {
	hero = { family = "rbxasset://fonts/families/LuckiestGuy.json", weight = "Regular", fallback = "LuckiestGuy" },
	display = { family = "rbxasset://fonts/families/FredokaOne.json", weight = "Regular", fallback = "FredokaOne" },
	bodyBold = { family = "rbxasset://fonts/families/BuilderSans.json", weight = "ExtraBold", fallback = "GothamBlack" },
	body = { family = "rbxasset://fonts/families/BuilderSans.json", weight = "Bold", fallback = "GothamBold" },
} :: { [string]: { family: string, weight: string, fallback: string } }

-- Type scale in design px: phone, tablet, desktop, then the face and the letter case.
-- hero and mega are for moments (stage unlocked, big numbers); everything a player reads twice is display or body.
Theme7.typeScale = {
	mega = { 56, 72, 84, "hero", "upper" }, -- STAGE UNLOCKED, rarity reveals
	hero = { 40, 48, 56, "hero", "upper" }, -- popup titles, the coin count
	title = { 28, 32, 36, "display", "title" }, -- panel titles
	-- Pass 9: the A2 scale (docs/ui_polish8.md), applied as one change. heading is 2 px smaller so card titles sit
	-- below panel titles; bodyL is 2 px smaller; micro is for badges and corner tags only (12 / 12 / 13).
	heading = { 20, 22, 24, "display", "title" }, -- card titles, section heads
	button = { 20, 22, 24, "display", "title" }, -- button labels
	value = { 20, 22, 24, "hero", "upper" }, -- polish 8 A2: numbers in chips, rewards, costs and timers
	bodyL = { 16, 17, 18, "bodyBold", "sentence" }, -- card support lines, popup body
	body = { 16, 17, 18, "body", "sentence" }, -- descriptions
	label = { 14, 15, 16, "bodyBold", "sentence" }, -- chips, stats, tab labels (small)
	micro = { 12, 12, 13, "bodyBold", "upper" }, -- badges and corner tags only: never a sentence
} :: { [string]: { any } }
Theme7.READABLE_FLOOR_PX = 12 -- nothing smaller than this on screen, ever

-- Text outline (UIStroke on the label) for white text on colour, by text size. Ink text never has one.
Theme7.textStroke = { small = 2, medium = 3, large = 4, hero = 5 }

------------------------------------------------------------------------ shape
Theme7.grid = 4 -- every size, gap and inset is a multiple of 4 design px
Theme7.space = { xs = 4, s = 8, m = 12, l = 16, xl = 24, xxl = 32 }
-- HUD spacing (owner, 15 Dec: "UI elements should not be touching"): an 8 pt grid. A gap is measured between what is
-- DRAWN, not between layout rects: a HUD plate or tile draws its ink outline and its block edge outside its rect
-- (hudBleed), which is how rects 8 px apart came to touch on screen. Layout mirrors these (it requires nothing).
Theme7.spacing = {
	grid = 8,
	hudGap = { phone = 8, tablet = 12, desktop = 12 }, -- pt between two elements of one group (stage plate and gate chip)
	-- pt between groups (objective, quest tracker, rail, stage strip, utility row, coin plate): ui8 A1. Phones use 12
	-- where the row has room and never less than hudGap
	groupGap = { phone = 12, tablet = 16, desktop = 16 },
	edge = { phone = 8, tablet = 12, desktop = 12 }, -- pt from the safe area's edges (ui8 A1)
	tileGap = 8, -- pt between the tiles of the rail and of the utility row or fan
	panelGap = 12, -- pt between the coin plate and an open panel window
	hudBleed = { top = 3, side = 3, bottom = 9 }, -- design px drawn outside a HUD rect: outline 3, block edge 6
	panelBleed = 5, -- design px the panel window's outline draws outside the window
	-- Inside panels (owner, QA round 8: "no two UI elements touch" failed in every panel). Gaps are between DRAWN
	-- edges (the outline and the block edge count), never between layout boxes: Kit7.bleed gives what a component
	-- draws outside its box and Kit7.pad turns a token into the layout padding that produces it.
	panel = {
		sibling = 8, -- between any two siblings (tabs, chips, tiles in a grid, a button and a card)
		card = 12, -- between two cards
		edge = 12, -- between a card and the panel's edge
		header = 12, -- between header buttons (Home and Close)
	},
}
Theme7.radius = { chip = 8, button = 14, card = 16, panel = 24, pill = 999 }
Theme7.outline = { thin = 2, normal = 3, thick = 4, panel = 5 } -- UIStroke thickness in ink
Theme7.edge = { chip = 3, button = 6, card = 5, panel = 8, hud = 5 } -- block edge height (the "voxel side")
Theme7.pressDepth = { chip = 2, button = 4, card = 3, hud = 3 } -- how far a face travels down when pressed
Theme7.bevel = { inset = 3, height = 0.42, transparency = 0.55 } -- the inner top highlight (white, inside the outline)
Theme7.shadow = { offsetY = 6, transparency = 0.72 } -- flat ink shadow under panels and popups only

------------------------------------------------------------------------ sizes and coverage
Theme7.touch = { min = 48, comfortable = 56, hud = 64 } -- screen px; nothing tappable is smaller than min

-- Panel window as a share of the whole screen, per device form. Tests hold these inside the brief's targets
-- (phones 80 to 90 percent, PC 65 to 75 percent). On phones the window starts right under Roblox's top bar row
-- (Theme7.keepOut.topBar) and runs to the bottom margin; on tablet and desktop it is centred.
-- Large screens (pass 9: 1440p, 4K, ultrawide). A panel is a share of the screen only up to these design px, then
-- it stops growing and sits centred; a line of running text is never wider than maxLine (about 70 characters of
-- body text), whatever the panel's width.
Theme7.panelMax = { w = 1120, h = 700 }
Theme7.maxLine = 640

Theme7.coverage = {
	phone = { w = 0.90, h = 0.82 },
	tablet = { w = 0.80, h = 0.80 },
	desktop = { w = 0.70, h = 0.72 },
} :: { [string]: { w: number, h: number } }
-- A large panel (module.large = true; the one-page Pets panel, owner 15 Dec: "UI should take up more of the
-- screen"): about 80 x 80 percent on PC, still centred, still under the coin plate (Kit7.shell clears it).
Theme7.largeCoverage = {
	phone = { w = 0.90, h = 0.82 },
	tablet = { w = 0.86, h = 0.84 },
	desktop = { w = 0.80, h = 0.80 },
} :: { [string]: { w: number, h: number } }
Theme7.popupCoverage = {
	phone = { w = 0.62, h = 0.78 },
	tablet = { w = 0.50, h = 0.55 },
	desktop = { w = 0.44, h = 0.50 }, -- 23 Dec: 0.36 left the egg card too narrow to lie side by side, and its buttons were cut off
} :: { [string]: { w: number, h: number } }

-- Space the HUD keeps clear of Roblox's own UI (screen px, on top of the engine's safe insets).
-- Roblox's PlayerList is off since ui/flow7 (our own list opens on Tab under the stage strip), so the top-right
-- corner is ours on every device. The top bar row is cleared by Layout.TOP_CLEAR; nothing of ours ever sits in it.
Theme7.keepOut = {
	topBar = 58, -- the Roblox top bar row (menu, chat, mic), every device
	touchJump = { w = 180, h = 180 }, -- bottom-right on touch
	touchStick = { w = 220, h = 200 }, -- bottom-left on touch
	ownList = { w = 300, h = 220 }, -- where Leaderboard opens (under the stage strip); nothing else may sit there
}

------------------------------------------------------------------------ components
-- Measures in design px unless a field says otherwise. { phone, tablet, desktop } where a value changes by form.
Theme7.component = {
	panel = {
		radius = 24, outline = 5, edge = 8, bevel = true, fill = "paper",
		header = { height = { 46, 60, 68 }, titleToken = "title", iconSize = { 40, 48, 56 }, teeth = true },
		close = { size = { 48, 52, 56 }, variant = "red", inset = 8 }, -- inside the header, right, never hanging off
		padding = { 12, 16, 20 }, gap = { 8, 12, 12 },
		tabs = { height = { 44, 48, 52 }, gap = 8, activeVariant = "feature", idleFill = "paperWell" },
	},
	card = { radius = 16, outline = 3, edge = 5, fill = "card", padding = { 10, 12, 14 } },
	well = { radius = 16, outline = 3, edge = 0, fill = "paperWell" },
	button = {
		radius = 14, outline = 3, edge = 6, press = 4,
		height = { large = { 52, 56, 60 }, medium = { 44, 48, 52 }, small = { 36, 40, 40 } },
		labelToken = "button",
		variants = {
			primary = { accent = "green", label = "white" },
			secondary = { accent = "blue", label = "white" },
			premium = { accent = "gold", label = "ink" },
			danger = { accent = "red", label = "white" },
			quiet = { accent = "paper", label = "ink" },
			locked = { accent = "grey", label = "white", icon = "lock", press = 0 },
		},
	},
	chip = { height = { 28, 30, 32 }, radius = 8, outline = 2, edge = 3, labelToken = "label", padX = 10 },
	badge = { size = { 22, 24, 26 }, outline = 3, fill = "red", labelToken = "micro" }, -- count dot on a button corner
	tag = { height = 24, outline = 3, labelToken = "micro", rotate = -4 }, -- corner ribbon: BEST VALUE, NEW
	progress = { height = { 20, 22, 24 }, radius = 999, outline = 3, track = "paperWell", stripes = true },
	toast = {
		height = { 44, 48, 52 }, radius = 14, outline = 3, edge = 4, fill = "plate",
		iconSize = { 32, 36, 40 }, labelToken = "label", maxWidth = { 0.62, 0.50, 0.34 }, -- share of the viewport
	},
	hudButton = { size = { 60, 68, 76 }, radius = 16, outline = 3, edge = 5, iconScale = 0.72, captionToken = "micro" },
	hudPlate = { radius = 16, outline = 3, edge = 5, fill = "plate" },
	slot = { radius = 14, outline = 3, fill = "paperWell", dashed = true }, -- an empty pet or fuse slot
	treeNode = {
		size = { 48, 68, 76 }, capstone = { 60, 84, 96 }, radius = 16, outline = 4, edge = 5,
		connector = { width = 8, outline = 3 }, pips = { size = 8, gap = 3 },
	},
	shopCard = { radius = 16, outline = 4, edge = 6, artScale = 0.52, priceHeight = { 44, 48, 52 } },
}

------------------------------------------------------------------------ flow (docs/ui_brand.md section 8)
-- One thing at a time. This is the design side of Present / PresentQueue (ui/flow7): `present` names the
-- PresentQueue.priority each kind of centre moment uses ("hold" = Present.hold, a reveal with its own timeline), and
-- minRead and gap are pinned to PresentQueue.config by the test so the two never drift.
Theme7.flow = {
	present = {
		reveal = "hold", -- tame cinematics (Rare and up, first time)
		gate = "urgent", -- the gate moment: stage card plus the unlocks it raises, as ONE item
		levelUp = "high",
		reward = "high", -- offline earnings, daily reward, quest claim results
		unlock = "normal", -- a feature unlock that did not come from a gate
		onboarding = "normal",
		offer = "low", -- shop offers; never in the first session's first 10 minutes
	} :: { [string]: string },
	minRead = 2.5,
	gap = 0.35,
	toastRows = 1, -- exactly one toast row; repeats merge ("x3"), the rest wait
	toastSeconds = 2.4,
	sideRows = 0, -- the right-edge side notices are retired: they become toasts
	tipSlots = 1, -- one tip pill above the XP bar; a tip never takes the centre
	-- The gate moment (one Present item, id "gate:<stageId>"): beats share one card frame and swap inside it.
	gateMoment = {
		beats = { "stage", "unlock", "summary" }, -- stage card, then up to maxUnlockBeats unlock beats, then the rest as one list
		maxUnlockBeats = 2,
		stageSeconds = 2.6, -- the stage beat moves on by itself (or on tap after tapGuard)
		unlockAutoSeconds = 6, -- an unlock beat waits for a tap, then moves on by itself
		tapGuard = 0.6, -- taps before this are ignored, so a firing thumb cannot skip a beat unread
		rewardFlySeconds = 0.9, -- coins leave the stage beat for the coin plate as the beat exits
	},
}

------------------------------------------------------------------------ maths
function Theme7.toRgb(hex: number): (number, number, number)
	return (hex // 65536) % 256, (hex // 256) % 256, hex % 256
end

local function channel(c: number): number
	local v = c / 255
	return if v <= 0.03928 then v / 12.92 else ((v + 0.055) / 1.055) ^ 2.4
end

-- WCAG 2 relative luminance and contrast ratio (1 to 21).
function Theme7.luminance(hex: number): number
	local r, g, b = Theme7.toRgb(hex)
	return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
end

function Theme7.contrast(a: number, b: number): number
	local la, lb = Theme7.luminance(a), Theme7.luminance(b)
	if la < lb then
		la, lb = lb, la
	end
	return (la + 0.05) / (lb + 0.05)
end

function Theme7.lerpHex(a: number, b: number, t: number): number
	local ar, ag, ab = Theme7.toRgb(a)
	local br, bg, bb = Theme7.toRgb(b)
	local k = math.clamp(t, 0, 1)
	local function mix(x: number, y: number): number
		return math.floor(x + (y - x) * k + 0.5)
	end
	return mix(ar, br) * 65536 + mix(ag, bg) * 256 + mix(ab, bb)
end

local function formIndex(form: string?): number
	return if form == "tablet" then 2 elseif form == "desktop" then 3 else 1
end

-- Pick the value for a device form from a { phone, tablet, desktop } triple (a plain number passes through).
function Theme7.pick(value: any, form: string?): number
	if type(value) == "table" then
		return value[formIndex(form)]
	end
	return value
end

-- Text size for a type token on a form; `scale` is the Layout UIScale, so the result never drops under the floor.
function Theme7.type(token: string, form: string?, scale: number?): number
	local row = Theme7.typeScale[token] or Theme7.typeScale.body
	local size: number = row[formIndex(form)]
	if scale and scale > 0 then
		size = math.max(size, math.ceil(Theme7.READABLE_FLOOR_PX / scale))
	end
	return size
end

function Theme7.typeFont(token: string): string
	local row = Theme7.typeScale[token]
	return if row then row[4] else "body"
end

function Theme7.typeCase(token: string): string
	local row = Theme7.typeScale[token]
	return if row then row[5] else "sentence"
end

-- Outline thickness for white text of a given size. Ink text gets 0.
function Theme7.strokeFor(size: number, label: string?): number
	if label == "ink" then
		return 0
	end
	if size <= 18 then
		return Theme7.textStroke.small
	elseif size <= 28 then
		return Theme7.textStroke.medium
	elseif size <= 44 then
		return Theme7.textStroke.large
	end
	return Theme7.textStroke.hero
end

function Theme7.ramp(key: string): Ramp
	return Theme7.accent[key] or Theme7.accent.blue
end

-- The ramp for a feature's header and HUD button ("shop" gives gold).
function Theme7.featureRamp(feature: string): Ramp
	return Theme7.ramp(Theme7.feature[feature] or "blue")
end

-- Label colour (hex) for a ramp: ink, or white (which callers stroke with ink).
function Theme7.labelOn(key: string): number
	return if Theme7.ramp(key).label == "ink" then Theme7.colours.ink else Theme7.colours.white
end

-- Panel window size in design px for a screen of w by h design px.
function Theme7.panelSize(form: string?, w: number, h: number, large: boolean?): (number, number)
	local cov = if large then Theme7.largeCoverage else Theme7.coverage
	local c = cov[form or "phone"] or cov.phone
	local g = Theme7.grid
	return math.floor(w * c.w / g) * g, math.floor(h * c.h / g) * g
end

-- A touch target in design px for a UIScale: at least `kind` screen px ("min", "comfortable" or "hud").
function Theme7.touchSize(scale: number?, kind: string?): number
	local px = (Theme7.touch :: any)[kind or "min"] or Theme7.touch.min
	return math.ceil(px / math.max(scale or 1, 0.01))
end

-- Does `text` on `fill` pass? Body text needs 4.5:1; large text (24 px and up, or 19 px bold) needs 3:1.
function Theme7.passes(text: number, fill: number, large: boolean?): boolean
	return Theme7.contrast(text, fill) >= (if large then 3 else 4.5)
end

return Theme7
