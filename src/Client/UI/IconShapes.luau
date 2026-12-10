--!strict
-- Shape fallbacks for icons whose art has not been uploaded: a few Frames per glyph so a missing id reads as the
-- right thing (a gift box, a cog, a crown) rather than a blank disc. Pure data; UiKit.icon draws it.
--
-- A shape is a list of parts in a unit square, centre-based: { kind, x, y, w, h, rot?, c? }.
--   kind: "r" rounded rect, "o" ellipse, "O" ring (outline only; its width is `h`-independent: thickness = 0.1 of the size)
--   c: "t" the tint (default), "w" white, "i" ink (no outline), or a 0xRRGGBB number for a fixed colour.
-- Every part except ink ones is drawn twice (an ink-coloured copy a little bigger underneath), so overlapping parts merge
-- into one outlined silhouette like the white-with-ink-outline atlas glyphs.

local IconShapes = {}

export type Part = { kind: string, x: number, y: number, w: number, h: number, rot: number?, c: (string | number)? }

local function r(x: number, y: number, w: number, h: number, rot: number?, c: (string | number)?): Part
	return { kind = "r", x = x, y = y, w = w, h = h, rot = rot, c = c }
end
local function o(x: number, y: number, w: number, h: number, c: (string | number)?): Part
	return { kind = "o", x = x, y = y, w = w, h = h, c = c }
end
local function ring(x: number, y: number, d: number, c: (string | number)?): Part
	return { kind = "O", x = x, y = y, w = d, h = d, c = c }
end

IconShapes.shapes = {
	index = { r(0.29, 0.5, 0.42, 0.62, -5), r(0.71, 0.5, 0.42, 0.62, 5), r(0.5, 0.52, 0.06, 0.6, 0, "i") },
	daily = { r(0.5, 0.64, 0.7, 0.46), r(0.5, 0.4, 0.82, 0.2), r(0.5, 0.56, 0.14, 0.76, 0, "w"), o(0.38, 0.2, 0.22, 0.16, "w"), o(0.62, 0.2, 0.22, 0.16, "w") },
	shop = { ring(0.5, 0.3, 0.38), r(0.5, 0.62, 0.7, 0.56), o(0.38, 0.5, 0.08, 0.08, "i"), o(0.62, 0.5, 0.08, 0.08, "i") },
	settings = { r(0.5, 0.5, 0.9, 0.2), r(0.5, 0.5, 0.2, 0.9), r(0.5, 0.5, 0.82, 0.2, 45), r(0.5, 0.5, 0.82, 0.2, -45), o(0.5, 0.5, 0.66, 0.66), o(0.5, 0.5, 0.26, 0.26, "i") },
	rebirth = { ring(0.5, 0.5, 0.64), r(0.8, 0.28, 0.22, 0.22, 45), r(0.2, 0.72, 0.22, 0.22, 45) },
	pen = { r(0.2, 0.58, 0.16, 0.62), r(0.4, 0.58, 0.16, 0.62), r(0.6, 0.58, 0.16, 0.62), r(0.8, 0.58, 0.16, 0.62), r(0.5, 0.48, 0.92, 0.1, 0, "w"), r(0.5, 0.72, 0.92, 0.1, 0, "w") },
	flock = { r(0.3, 0.34, 0.4, 0.14, -35), r(0.7, 0.34, 0.4, 0.14, 35), o(0.5, 0.58, 0.5, 0.32), r(0.82, 0.58, 0.14, 0.08, 0, "w") },
	paint = { o(0.5, 0.64, 0.52, 0.52), r(0.5, 0.36, 0.3, 0.3, 45) },
	blaster = { r(0.45, 0.4, 0.62, 0.28), r(0.3, 0.68, 0.2, 0.36, -10), r(0.82, 0.4, 0.2, 0.14, 0, "w") },
	lock = { ring(0.5, 0.32, 0.36, "w"), r(0.5, 0.64, 0.66, 0.5), o(0.5, 0.62, 0.12, 0.12, "i") },
	check = { r(0.36, 0.62, 0.3, 0.16, 45), r(0.6, 0.5, 0.66, 0.16, -50) },
	close = { r(0.5, 0.5, 0.82, 0.18, 45), r(0.5, 0.5, 0.82, 0.18, -45) },
	star = { r(0.5, 0.5, 0.56, 0.56), r(0.5, 0.5, 0.56, 0.56, 45) },
	sparkle = { r(0.5, 0.5, 0.86, 0.14), r(0.5, 0.5, 0.14, 0.86), r(0.5, 0.5, 0.34, 0.34, 45) },
	arrow_up = { r(0.5, 0.64, 0.2, 0.5), r(0.5, 0.34, 0.36, 0.36, 45) },
	arrow_down = { r(0.5, 0.36, 0.2, 0.5), r(0.5, 0.66, 0.36, 0.36, 45) },
	arrow_right = { r(0.36, 0.5, 0.5, 0.2), r(0.66, 0.5, 0.36, 0.36, 45) },
	clock = { o(0.5, 0.5, 0.82, 0.82, "w"), r(0.5, 0.38, 0.08, 0.32, 0, "i"), r(0.6, 0.52, 0.22, 0.08, 0, "i") },
	luck = { o(0.36, 0.36, 0.36, 0.36), o(0.64, 0.36, 0.36, 0.36), o(0.36, 0.64, 0.36, 0.36), o(0.64, 0.64, 0.36, 0.36), r(0.66, 0.84, 0.08, 0.3, -30) },
	pod = { o(0.5, 0.54, 0.54, 0.74), r(0.5, 0.58, 0.4, 0.07, 0, "w") },
	island = { o(0.5, 0.52, 0.52, 0.34), r(0.5, 0.72, 0.84, 0.22) },
	crown = { r(0.5, 0.72, 0.72, 0.28), r(0.22, 0.44, 0.16, 0.4), r(0.5, 0.36, 0.16, 0.52), r(0.78, 0.44, 0.16, 0.4) },
	lightning = { r(0.46, 0.36, 0.3, 0.5, 20), r(0.56, 0.64, 0.3, 0.5, 20) },
	robux = { r(0.5, 0.5, 0.64, 0.64, 45), r(0.5, 0.5, 0.3, 0.3, 45, "w") },
	info = { o(0.5, 0.5, 0.84, 0.84), r(0.5, 0.62, 0.1, 0.34, 0, "w"), o(0.5, 0.3, 0.12, 0.12, "w") },
	warning = { r(0.5, 0.55, 0.62, 0.62, 45), r(0.5, 0.52, 0.08, 0.26, 0, "i"), o(0.5, 0.72, 0.09, 0.09, "i") },
	minus = { r(0.5, 0.5, 0.74, 0.18) },
	plus = { r(0.5, 0.5, 0.74, 0.18), r(0.5, 0.5, 0.18, 0.74) },
	coin_outline = { ring(0.5, 0.5, 0.7) },
	trophy = { r(0.5, 0.38, 0.5, 0.4), r(0.5, 0.7, 0.1, 0.22), r(0.5, 0.84, 0.36, 0.1) },
	heart = { o(0.36, 0.38, 0.36, 0.36), o(0.64, 0.38, 0.36, 0.36), r(0.5, 0.56, 0.42, 0.42, 45) },
	note = { o(0.36, 0.74, 0.28, 0.2), r(0.46, 0.44, 0.08, 0.6), r(0.64, 0.24, 0.32, 0.1, 12), o(0.7, 0.62, 0.28, 0.2) },
	coin = { o(0.5, 0.5, 0.84, 0.84), o(0.5, 0.5, 0.5, 0.5, 0xFFE79A) },
	coin_stack = { o(0.5, 0.7, 0.7, 0.3), o(0.5, 0.52, 0.7, 0.3), o(0.5, 0.34, 0.7, 0.3, 0xFFE79A) },
	chest_daily = { r(0.5, 0.66, 0.76, 0.4, 0, 0x8A5A3B), r(0.5, 0.42, 0.76, 0.28, 0, 0xA66E48), r(0.5, 0.56, 0.12, 0.7, 0, 0xFFC93C), o(0.5, 0.58, 0.1, 0.1, "i") },
	chest_daily_open = { r(0.5, 0.7, 0.76, 0.34, 0, 0x8A5A3B), r(0.5, 0.3, 0.76, 0.18, -8, 0xA66E48), o(0.5, 0.46, 0.5, 0.2, 0xFFC93C), r(0.5, 0.6, 0.12, 0.5, 0, 0xFFC93C) },
} :: { [string]: { Part } }

-- Names other builders use for the same art.
IconShapes.alias = {
	clover = "luck", chest = "chest_daily", chestOpen = "chest_daily_open", arrowRight = "arrow_right", arrowUp = "arrow_up",
	arrowDown = "arrow_down", coinOutline = "coin_outline", coinStack = "coin_stack", cross = "close",
} :: { [string]: string }

function IconShapes.get(key: string): { Part }?
	return IconShapes.shapes[key] or IconShapes.shapes[IconShapes.alias[key] or ""]
end

-- Outline thickness for an icon of `size` px: 2 px until it is large, then a little more.
function IconShapes.outline(size: number): number
	return if size >= 56 then 3 else 2
end

return IconShapes
