--!strict
-- Look and feel constants. Pure data and maths; colours are 0xRRGGBB ints so Lune can test them.
-- Rarity base colours come from Config.Rarities (a Lune test pins Theme.rarity[id].base to it); gradient pairs and
-- glow colours here are presentation only. Island colours come from Config.Islands.

local Theme = {}

Theme.colours = {
	-- surfaces
	surfaceTop = 0x40368A, -- top stop of the panel and pill gradient
	panel = 0x2B2457, -- bottom stop of the panel gradient, flat fallback
	panelLight = 0x3A3173, -- raised cards (bottom stop)
	cardTop = 0x4A3F98, -- raised cards (top stop)
	sunk = 0x1F1A45, -- wells, bar tracks, inactive tabs, empty cells
	sunkDeep = 0x161233, -- undiscovered Index cells
	ink = 0x1B1B2F, -- every stroke
	shadow = 0x0F0D22, -- hard drop-shadow layer under every surface
	scrim = 0x0E0B24, -- modal backdrop and letterbox bars
	-- text
	white = 0xFFFFFF,
	text = 0xFFFFFF,
	muted = 0xB9B4DD,
	faint = 0x8A84B8,
	inkText = 0x1B1B2F, -- text on light fills; never stroked
	-- accents (flat = the mid value, used where a gradient is impossible)
	coin = 0xFFC93C,
	gold = 0xFFC93C,
	good = 0x5BD46B,
	bad = 0xFF5C6C,
	warn = 0xFFB31A,
	flock = 0xFFB31A,
	button = 0x6B5BFF,
	buttonAlt = 0x2FC4B2,
	pink = 0xFF8FC7,
	neutral = 0x7A7FA8,
	disabled = 0x4A4670,
}

-- Accent gradient pairs: top, bottom, shadow (the darker colour of the hard drop shadow).
Theme.grad = {
	button = { top = 0x8E81FF, bottom = 0x5242E6, shadow = 0x3A2DB0 },
	good = { top = 0x86EE92, bottom = 0x32B048, shadow = 0x217A32 },
	gold = { top = 0xFFE680, bottom = 0xFFAE1A, shadow = 0xC27A00 },
	coin = { top = 0xFFF0A8, bottom = 0xFFC93C, shadow = 0xC28A10 },
	bad = { top = 0xFF8592, bottom = 0xE0364A, shadow = 0x9E1F30 },
	warn = { top = 0xFFD060, bottom = 0xF09000, shadow = 0xA85F00 },
	buttonAlt = { top = 0x5BE3D2, bottom = 0x1DA393, shadow = 0x12706A },
	pink = { top = 0xFFB4DA, bottom = 0xF266AE, shadow = 0xB23F7E },
	neutral = { top = 0x989DC6, bottom = 0x5D628C, shadow = 0x3E4266 },
	disabled = { top = 0x57527F, bottom = 0x3D3960, shadow = 0x2A2747 },
	flock = { top = 0xFFE98A, bottom = 0xFFB31A, shadow = 0xB87A00 },
	white = { top = 0xFFFFFF, bottom = 0xFFFFFF, shadow = 0xC9CED6 },
	-- surfaces: their shadow is the neutral `shadow` colour, not a darker accent
	surface = { top = 0x40368A, bottom = 0x2B2457, shadow = 0x0F0D22 },
	card = { top = 0x4A3F98, bottom = 0x3A3173, shadow = 0x0F0D22 },
	sunk = { top = 0x1F1A45, bottom = 0x1F1A45, shadow = 0x0F0D22 },
	coinsPill = { top = 0x2A2360, bottom = 0x1C1745, shadow = 0x0F0D22 },
}

Theme.stroke = { thin = 2, normal = 3, thick = 4, heavy = 5 } -- design px; outlines stay chunky
Theme.radius = { xs = 6, small = 10, normal = 14, large = 20, xl = 26, pill = 999 }

-- Elevation levels (spec 1.2): shadow offset, press depth and whether a soft shadow image goes under the surface.
Theme.elevation = {
	[0] = { shadowY = 0, press = 0, soft = false },
	[1] = { shadowY = 3, press = 2, soft = false },
	[2] = { shadowY = 5, press = 3, soft = false },
	[3] = { shadowY = 8, press = 3, soft = true },
}
Theme.SOFT_SHADOW = { grow = 24, offsetY = 10, transparency = 0.55 }

-- Gloss: the inner highlight frame on every e1 to e3 face.
Theme.gloss = {
	inset = 3,
	heightScale = 0.46,
	transparency = { { 0, 0.72 }, { 0.6, 0.9 }, { 1, 1 } }, -- {time, transparency}
}

-- Gradient recipes that are not colour pairs. Stops are {time, hex}.
Theme.recipes = {
	mythic = { stops = { { 0, 0xFF9AD5 }, { 0.5, 0xFF4FA3 }, { 1, 0xA23CFF } }, spinSeconds = 4 },
	aurora = { stops = { { 0, 0x7A3CFF }, { 0.33, 0x3FE0D0 }, { 0.66, 0xFF4FA3 }, { 1, 0x7A3CFF } }, sweepSeconds = 3 },
	shine = {
		rotation = 20,
		transparency = { { 0, 1 }, { 0.40, 1 }, { 0.48, 0.45 }, { 0.50, 0.25 }, { 0.52, 0.45 }, { 0.60, 1 }, { 1, 1 } },
		from = -1.2, to = 1.2, seconds = 0.7, period = 3.3,
	},
	text = { coinTop = 0xFFF0A8, coinBottom = 0xFFC93C },
	barStripes = { tile = 24, transparency = 0.75, scrollSeconds = 0.6 },
}

-- Rarity presentation. `base` must equal Config.Rarities[id].colour (tested). `text` is the colour of the tier word on
-- a dark surface; Secret's base is near black, so Secret never uses `base` for text, borders or particles.
Theme.rarity = {
	Common = { base = 0xC9CED6, top = 0xEEF1F5, bottom = 0x9AA2AF, glow = 0xFFFFFF, text = 0xE6E9EE, shinePeriod = nil, glowOn = false },
	Uncommon = { base = 0x5BD46B, top = 0x93F29F, bottom = 0x2C9E40, glow = 0x7EF08C, text = 0x86EE92, shinePeriod = nil, glowOn = false },
	Rare = { base = 0x3DA5FF, top = 0x86CCFF, bottom = 0x1C6BDB, glow = 0x6CC0FF, text = 0x7CC6FF, shinePeriod = nil, shineOnReveal = true, glowOn = false },
	Epic = { base = 0xB45CFF, top = 0xD9A3FF, bottom = 0x7629DB, glow = 0xC98BFF, text = 0xD49BFF, shinePeriod = 4, glowOn = false },
	Legendary = { base = 0xFFB31A, top = 0xFFE36B, bottom = 0xFF8400, glow = 0xFFD25C, text = 0xFFD84D, shinePeriod = 3, glowOn = true },
	Mythic = { base = 0xFF4FA3, top = 0xFF9AD5, bottom = 0xDB1F78, glow = 0xFF7CC0, text = 0xFF8FD0, shinePeriod = nil, glowOn = true, animated = "mythic" },
	Secret = { base = 0x1B1B2F, top = 0x2A1F5C, bottom = 0x0F0D22, glow = 0xC9B6FF, text = 0xE6DCFF, shinePeriod = nil, glowOn = true, animated = "aurora" },
}
Theme.rarityOrder = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic", "Secret" }

-- Fonts (spec 1.4). Tokens map to a Roblox font family file, a weight name and an Enum.Font fallback name.
Theme.fonts = { "FredokaOne", "GothamBlack" } -- legacy Enum.Font name list, kept so old callers keep working
Theme.fontFaces = {
	display = { family = "rbxasset://fonts/families/FredokaOne.json", weight = "Regular", fallback = "GothamBlack" },
	bodyBold = { family = "rbxasset://fonts/families/BuilderSans.json", weight = "Bold", fallback = "GothamBold" },
	body = { family = "rbxasset://fonts/families/BuilderSans.json", weight = "SemiBold", fallback = "GothamMedium" },
	heavy = { family = "rbxasset://fonts/families/BuilderSans.json", weight = "ExtraBold", fallback = "GothamBlack" },
}

-- Type scale (design px): phone, tablet, desktop, and the font token each size uses.
Theme.typeScale = {
	hero = { 64, 72, 76, "display" },
	display = { 40, 44, 46, "display" },
	title = { 28, 30, 32, "display" },
	heading = { 22, 24, 24, "display" },
	bodyL = { 18, 19, 20, "bodyBold" },
	body = { 16, 16, 17, "body" },
	label = { 14, 14, 15, "heavy" },
	micro = { 12, 12, 13, "heavy" },
}
Theme.READABLE_FLOOR_PX = 11 -- nothing smaller than this on screen

------------------------------------------------------------------------ maths
function Theme.toRgb(hex: number): (number, number, number)
	return (hex // 65536) % 256, (hex // 256) % 256, hex % 256
end

function Theme.lerpHex(a: number, b: number, t: number): number
	local ar, ag, ab = Theme.toRgb(a)
	local br, bg, bb = Theme.toRgb(b)
	local function mix(x: number, y: number): number
		return math.floor(x + (y - x) * math.clamp(t, 0, 1) + 0.5)
	end
	return mix(ar, br) * 65536 + mix(ag, bg) * 256 + mix(ab, bb)
end

-- Darker version of a colour: k = 0 keeps it, k = 1 is black.
function Theme.darken(hex: number, k: number): number
	return Theme.lerpHex(hex, 0x000000, k)
end

-- Readable text colour on a given fill (rough luminance test).
function Theme.textOn(fill: number): number
	local r, g, b = Theme.toRgb(fill)
	local lum = 0.299 * r + 0.587 * g + 0.114 * b
	return if lum > 150 then Theme.colours.inkText else Theme.colours.white
end

local function formIndex(form: string?): number
	if form == "tablet" then
		return 2
	elseif form == "desktop" then
		return 3
	end
	return 1
end

-- Text size for a type token on a device form ("phone" | "tablet" | "desktop"). `scale` is the Layout UIScale: the
-- result never drops below the readable floor in screen px (max(size, ceil(11 / scale))).
function Theme.type(token: string, form: string?, scale: number?): number
	local row = (Theme.typeScale :: any)[token]
	if not row then
		row = Theme.typeScale.body
	end
	local size: number = row[formIndex(form)]
	if scale and scale > 0 then
		size = math.max(size, math.ceil(Theme.READABLE_FLOOR_PX / scale))
	end
	return size
end

function Theme.typeFont(token: string): string
	local row = (Theme.typeScale :: any)[token]
	return if row then row[4] else "body"
end

function Theme.readableFloor(scale: number?): number
	return math.ceil(Theme.READABLE_FLOOR_PX / math.max(scale or 1, 0.01))
end

-- Text outline thickness by text size: up to 18 thin, 19 to 32 normal, 33 and up thick. Dark text gets none (0).
function Theme.textStroke(size: number, hex: number?): number
	if hex == Theme.colours.inkText then
		return 0
	end
	if size <= 18 then
		return Theme.stroke.thin
	elseif size <= 32 then
		return Theme.stroke.normal
	end
	return Theme.stroke.thick
end

-- Average glyph width as a share of the font size, per font token (measured generously: a line that is a little
-- small is fine, a line that wraps is not). Used by Ui.fitLine so chips and button labels stay on one line.
Theme.glyphWidth = { display = 0.58, bodyBold = 0.58, body = 0.55, heavy = 0.62 } :: { [string]: number }

-- Largest size in [minSize, maxSize] at which `text` fits `width` px on one line. Pure; never below minSize.
function Theme.fitSize(text: string, width: number, minSize: number, maxSize: number, fontToken: string?): number
	local len = math.max(utf8.len(text) or #text, 1)
	local factor = (Theme.glyphWidth :: any)[fontToken or "display"] or 0.58
	local size = math.floor((math.max(width, 0) - 4) / (len * factor))
	return math.clamp(size, math.min(minSize, maxSize), maxSize)
end

function Theme.rarityText(id: string?): number
	local r = if id then (Theme.rarity :: any)[id] else nil
	return if r then r.text else Theme.colours.text
end

-- Resolve a gradient key to { top, bottom, shadow }:
--   "good" etc. (Theme.grad), "rarity:Epic", "rarityDeep:Epic" (a dark tint of the rarity for chips with white text).
-- Unknown keys give nil so callers can fall back to a flat colour.
function Theme.gradFor(key: string): { top: number, bottom: number, shadow: number }?
	local g = (Theme.grad :: any)[key]
	if g then
		return g
	end
	local kind, id = string.match(key, "^(%a+):(%a+)$")
	if kind and id then
		local r = (Theme.rarity :: any)[id]
		if r then
			if kind == "rarity" then
				return { top = r.top, bottom = r.bottom, shadow = Theme.darken(r.bottom, 0.45) }
			elseif kind == "rarityDeep" then
				local top, bottom = Theme.darken(r.top, 0.55), Theme.darken(r.bottom, 0.6)
				return { top = top, bottom = bottom, shadow = Theme.colours.shadow }
			end
		end
	end
	return nil
end

-- Which flat colour a key stands for (the text-contrast test and flat fallbacks use it).
function Theme.flatFor(key: string): number
	local flat = (Theme.colours :: any)[key]
	if type(flat) == "number" then
		return flat
	end
	local g = Theme.gradFor(key)
	if g then
		return Theme.lerpHex(g.top, g.bottom, 0.5)
	end
	return Theme.colours.panel
end

return Theme
