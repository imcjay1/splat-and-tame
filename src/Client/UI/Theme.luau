--!strict
-- Look and feel constants. Pure data; colours are 0xRRGGBB ints so Lune can test them.
-- Rarity colours come from Config.Rarities, island colours from Config.Islands; never hard-code those here.

local Theme = {}

Theme.colours = {
	ink = 0x1B1B2F, -- outlines and shadows
	panel = 0x2B2457,
	panelLight = 0x3A3173,
	white = 0xFFFFFF,
	text = 0xFFFFFF,
	muted = 0xB9B4DD,
	coin = 0xFFC93C,
	good = 0x5BD46B,
	bad = 0xFF5C6C,
	warn = 0xFFB31A,
	flock = 0xFFB31A,
	button = 0x6B5BFF,
	buttonAlt = 0x2FC4B2,
}

-- Enum.Font names, tried in order. FredokaOne is bold and rounded; GothamBlack is the fallback.
Theme.fonts = { "FredokaOne", "GothamBlack" }

Theme.stroke = { thin = 2, normal = 3, thick = 4 } -- design px; outlines stay chunky
Theme.radius = { small = 8, normal = 14, pill = 999 }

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

-- Readable text colour on a given fill (rough luminance test).
function Theme.textOn(fill: number): number
	local r, g, b = Theme.toRgb(fill)
	local lum = 0.299 * r + 0.587 * g + 0.114 * b
	return if lum > 150 then Theme.colours.ink else Theme.colours.white
end

return Theme
