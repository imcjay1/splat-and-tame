--!strict
-- Pure colour rules for the tier word ("MYTHIC", "SECRET") so it reads on any surface (QA test 2 issue 7: SECRET was
-- dark text on a dark card). Three layers, per the spec's rarity text treatment: an ink stroke, a bright gradient fill
-- and a dark backing plate. The row passed in is a Theme.rarity entry; nothing here requires another module.

local TierStyle = {}

local INK = 0x1B1B2F
local PLATE_BOTTOM = 0x161233
local BANNER_RATIO = 5.2

local function split(hex: number): (number, number, number)
	return bit32.rshift(hex, 16) % 256, bit32.rshift(hex, 8) % 256, hex % 256
end

function TierStyle.lerp(a: number, b: number, k: number): number
	local ar, ag, ab = split(a)
	local br, bg, bb = split(b)
	local function m(x: number, y: number): number
		return math.floor(x + (y - x) * k + 0.5)
	end
	return m(ar, br) * 65536 + m(ag, bg) * 256 + m(ab, bb)
end

-- WCAG relative luminance and contrast ratio.
function TierStyle.luminance(hex: number): number
	local r, g, b = split(hex)
	local function c(v: number): number
		local s = v / 255
		return if s <= 0.03928 then s / 12.92 else ((s + 0.055) / 1.055) ^ 2.4
	end
	return 0.2126 * c(r) + 0.7152 * c(g) + 0.0722 * c(b)
end

function TierStyle.contrast(a: number, b: number): number
	local la, lb = TierStyle.luminance(a), TierStyle.luminance(b)
	local hi, lo = math.max(la, lb), math.min(la, lb)
	return (hi + 0.05) / (lo + 0.05)
end

export type Row = { base: number, top: number, bottom: number, glow: number, text: number, animated: string? }

-- Gradient stops { time, hex } for the glyph fill. Mythic and Secret keep their animated look (Motion spins or
-- sweeps the gradient) but with the dark stops lifted so every stop clears 4.5:1 on the plate.
function TierStyle.textStops(r: Row): { { number } }
	if r.animated == "mythic" then
		return { { 0, 0xFF9AD5 }, { 0.5, 0xFF7CC0 }, { 1, 0xD79BFF } }
	elseif r.animated == "aurora" then
		return { { 0, 0xD2C2FF }, { 0.33, 0xA8F5EE }, { 0.66, 0xFFB4DA }, { 1, 0xD2C2FF } }
	end
	return { { 0, r.text }, { 1, TierStyle.lerp(r.text, r.top, 0.5) } }
end

-- Backing plate: a near-ink dark pill with a hint of the tier colour at the top, and a light rim in the tier glow.
function TierStyle.plate(r: Row): { top: number, bottom: number, rim: number }
	return { top = TierStyle.lerp(INK, r.bottom, 0.22), bottom = PLATE_BOTTOM, rim = r.glow }
end

-- Ink outline thickness for the glyphs by size (spec 1.2): up to 18 thin, 19 to 32 normal, 33 and up thick.
function TierStyle.strokeFor(size: number): number
	if size <= 18 then
		return 2
	elseif size <= 32 then
		return 3
	end
	return 4
end

-- Banner and toast faces carry white text. Rarity banners use the deep tier tint (Theme "rarityDeep"); any other
-- accent colour is darkened toward black so white text clears 4.5:1 on the lighter (top) stop too. The text colour is
-- always white or the tier's own light text colour, never a tier `base` (Secret's is near black).
function TierStyle.infoFace(flat: number): (number, number)
	------------------------------------------------------------------------ Paintbox (pass 7, docs/ui_brand.md 2 and 6)
-- `row` here is a Theme7.rarity entry; `recipes` is Theme7.recipes. These are what the reveal and the tier chip use
-- since pass 7; the older functions above stay for the banners and toasts that still read Theme.

local INK7 = 0x1B1D42

-- The tier word's fill: the tier's own top-to-base gradient (light on top, as a toy catches the light), or the
-- animated recipe for Mythic and Secret. It always sits under the ink stroke, which carries it on any background.
function TierStyle.wordStops(row: any, recipes: any): { { number } }
	if row.animated == "mythic" then
		local out = {}
		for i, s in recipes.mythic.stops do
			out[i] = { s[1], s[2] }
		end
		return out
	elseif row.animated == "aurora" then
		-- Secret's word on the reveal is its light onDark tone into the aurora pink: its base is near black
		return { { 0, row.onDark }, { 0.5, 0xA8F5EE }, { 1, 0xFFB4DA } }
	end
	return { { 0, row.top }, { 1, row.base } }
end

-- The tier chip (the word on cards and the reveal card): a block in the tier gradient with the ink outline; its
-- label is ink or white with the ink stroke, as Theme7.rarity says. Secret's face is its deep violet, never its base.
function TierStyle.chip(row: any): { top: number, bottom: number, edge: number, label: number, stroked: boolean }
	local white = row.chipLabel ~= "ink"
	return { top = row.top, bottom = row.bottom, edge = row.edge, label = if white then 0xFFFFFF else INK7, stroked = white }
end

-- Ink stroke for white or gradient glyphs by size: the brand's Theme7.strokeFor steps (2 / 3 / 4 / 5).
function TierStyle.strokeFor7(size: number): number
	if size <= 18 then
		return 2
	elseif size <= 28 then
		return 3
	elseif size <= 44 then
		return 4
	end
	return 5
end

return TierStyle.ensureContrast(TierStyle.lerp(flat, 0x000000, 0.4), 0xFFFFFF, 4.5), TierStyle.ensureContrast(TierStyle.lerp(flat, 0x000000, 0.6), 0xFFFFFF, 4.5)
end

-- Darkens `fill` toward black in small steps until `text` reads on it at `minRatio` (white on a bright toast tone).
-- A text colour that reads on every one of `backgrounds`: `colour` itself when it already has `minRatio` against all
-- of them, otherwise lightened towards white until it does. For text on dark surfaces; ensureContrast below goes the
-- other way and darkens a fill under white text.
function TierStyle.readableOn(colour: number, backgrounds: { number }, minRatio: number): number
	local function worst(c: number): number
		local w = math.huge
		for _, bg in backgrounds do
			w = math.min(w, TierStyle.contrast(c, bg))
		end
		return w
	end
	local out = colour
	for i = 1, 20 do
		if worst(out) >= minRatio then
			return out
		end
		out = TierStyle.lerp(colour, 0xFFFFFF, i * 0.05)
	end
	return out
end

function TierStyle.ensureContrast(fill: number, text: number, minRatio: number): number
	local out = fill
	for i = 1, 20 do
		if TierStyle.contrast(text, out) >= minRatio then
			return out
		end
		out = TierStyle.lerp(fill, 0x000000, i * 0.04)
	end
	if TierStyle.contrast(text, out) >= minRatio then
		return out
	end
	-- QA ui7 round 4: it only ever darkened. Against a DARK partner (a tone on the ink plate) darkening can never
	-- reach the ratio and made things worse: refusal toasts came out dark red on ink. So it works both ways: when
	-- darkening fails, lighten towards white instead, and return whichever gets there (white always does on ink).
	local light = fill
	for i = 1, 25 do
		if TierStyle.contrast(text, light) >= minRatio then
			return light
		end
		light = TierStyle.lerp(fill, 0xFFFFFF, i * 0.04)
	end
	return if TierStyle.contrast(text, light) >= TierStyle.contrast(text, out) then light else out
end

-- Rich face for a rarity banner (top, bottom). The gradient now sits on a background Frame under the text, so it no
-- longer multiplies the glyphs and the faces can be the tier's own colour; each stop is only darkened as far as white
-- text needs to clear 4.5:1 on it. Secret's own colours are near black, so it gets a deep violet instead.
function TierStyle.bannerFace(r: Row): (number, number)
	local top, bottom
	if r.animated == "aurora" then
		top, bottom = 0x6A48E0, 0x3A2790
	else
		top, bottom = TierStyle.lerp(r.bottom, r.top, 0.35), r.bottom
	end
	-- 5.2 rather than 4.5: the retest measured Legendary at 4.3 from pixels (anti-aliased glyph edges and the tier rim
	-- cost a few tenths), so the design target carries that margin.
	------------------------------------------------------------------------ Paintbox (pass 7, docs/ui_brand.md 2 and 6)
-- `row` here is a Theme7.rarity entry; `recipes` is Theme7.recipes. These are what the reveal and the tier chip use
-- since pass 7; the older functions above stay for the banners and toasts that still read Theme.

local INK7 = 0x1B1D42

-- The tier word's fill: the tier's own top-to-base gradient (light on top, as a toy catches the light), or the
-- animated recipe for Mythic and Secret. It always sits under the ink stroke, which carries it on any background.
function TierStyle.wordStops(row: any, recipes: any): { { number } }
	if row.animated == "mythic" then
		local out = {}
		for i, s in recipes.mythic.stops do
			out[i] = { s[1], s[2] }
		end
		return out
	elseif row.animated == "aurora" then
		-- Secret's word on the reveal is its light onDark tone into the aurora pink: its base is near black
		return { { 0, row.onDark }, { 0.5, 0xA8F5EE }, { 1, 0xFFB4DA } }
	end
	return { { 0, row.top }, { 1, row.base } }
end

-- The tier chip (the word on cards and the reveal card): a block in the tier gradient with the ink outline; its
-- label is ink or white with the ink stroke, as Theme7.rarity says. Secret's face is its deep violet, never its base.
function TierStyle.chip(row: any): { top: number, bottom: number, edge: number, label: number, stroked: boolean }
	local white = row.chipLabel ~= "ink"
	return { top = row.top, bottom = row.bottom, edge = row.edge, label = if white then 0xFFFFFF else INK7, stroked = white }
end

-- Ink stroke for white or gradient glyphs by size: the brand's Theme7.strokeFor steps (2 / 3 / 4 / 5).
function TierStyle.strokeFor7(size: number): number
	if size <= 18 then
		return 2
	elseif size <= 28 then
		return 3
	elseif size <= 44 then
		return 4
	end
	return 5
end

return TierStyle.ensureContrast(top, 0xFFFFFF, BANNER_RATIO), TierStyle.ensureContrast(bottom, 0xFFFFFF, BANNER_RATIO)
end

-- Ink outline on banner text: none on the dark tier faces (an outline centred on small glyphs eats the white fill and
-- the text reads as ink on ink, QA 10 Dec issue 2), a hairline on the accent faces.
function TierStyle.bannerStroke(style: string): number
	if style == "rarity" or style == "secret" then
		return 0
	end
	return 1
end

-- Colour of the plate's lightest point once a full-screen wash (the Secret aurora flash, a tier flash) of `alpha`
-- lies over it. The big title is drawn above the flash so this should never happen; the number is what the tests
-- hold the design to if a wash ever does reach it.
function TierStyle.washedPlate(r: Row, wash: number, alpha: number): number
	------------------------------------------------------------------------ Paintbox (pass 7, docs/ui_brand.md 2 and 6)
-- `row` here is a Theme7.rarity entry; `recipes` is Theme7.recipes. These are what the reveal and the tier chip use
-- since pass 7; the older functions above stay for the banners and toasts that still read Theme.

local INK7 = 0x1B1D42

-- The tier word's fill: the tier's own top-to-base gradient (light on top, as a toy catches the light), or the
-- animated recipe for Mythic and Secret. It always sits under the ink stroke, which carries it on any background.
function TierStyle.wordStops(row: any, recipes: any): { { number } }
	if row.animated == "mythic" then
		local out = {}
		for i, s in recipes.mythic.stops do
			out[i] = { s[1], s[2] }
		end
		return out
	elseif row.animated == "aurora" then
		-- Secret's word on the reveal is its light onDark tone into the aurora pink: its base is near black
		return { { 0, row.onDark }, { 0.5, 0xA8F5EE }, { 1, 0xFFB4DA } }
	end
	return { { 0, row.top }, { 1, row.base } }
end

-- The tier chip (the word on cards and the reveal card): a block in the tier gradient with the ink outline; its
-- label is ink or white with the ink stroke, as Theme7.rarity says. Secret's face is its deep violet, never its base.
function TierStyle.chip(row: any): { top: number, bottom: number, edge: number, label: number, stroked: boolean }
	local white = row.chipLabel ~= "ink"
	return { top = row.top, bottom = row.bottom, edge = row.edge, label = if white then 0xFFFFFF else INK7, stroked = white }
end

-- Ink stroke for white or gradient glyphs by size: the brand's Theme7.strokeFor steps (2 / 3 / 4 / 5).
function TierStyle.strokeFor7(size: number): number
	if size <= 18 then
		return 2
	elseif size <= 28 then
		return 3
	elseif size <= 44 then
		return 4
	end
	return 5
end

return TierStyle.lerp(TierStyle.plate(r).top, wash, alpha)
end

-- Worst case contrast of the glyph fill against the plate's lightest colour.
function TierStyle.worstContrast(r: Row): number
	local plate = TierStyle.plate(r)
	local worst = math.huge
	for _, s in TierStyle.textStops(r) do
		worst = math.min(worst, TierStyle.contrast(s[2], plate.top))
	end
	return worst
end

------------------------------------------------------------------------ Paintbox (pass 7, docs/ui_brand.md 2 and 6)
-- `row` here is a Theme7.rarity entry; `recipes` is Theme7.recipes. These are what the reveal and the tier chip use
-- since pass 7; the older functions above stay for the banners and toasts that still read Theme.

local INK7 = 0x1B1D42

-- The tier word's fill: the tier's own top-to-base gradient (light on top, as a toy catches the light), or the
-- animated recipe for Mythic and Secret. It always sits under the ink stroke, which carries it on any background.
function TierStyle.wordStops(row: any, recipes: any): { { number } }
	if row.animated == "mythic" then
		local out = {}
		for i, s in recipes.mythic.stops do
			out[i] = { s[1], s[2] }
		end
		return out
	elseif row.animated == "aurora" then
		-- Secret's word on the reveal is its light onDark tone into the aurora pink: its base is near black
		return { { 0, row.onDark }, { 0.5, 0xA8F5EE }, { 1, 0xFFB4DA } }
	end
	return { { 0, row.top }, { 1, row.base } }
end

-- The tier chip (the word on cards and the reveal card): a block in the tier gradient with the ink outline; its
-- label is ink or white with the ink stroke, as Theme7.rarity says. Secret's face is its deep violet, never its base.
function TierStyle.chip(row: any): { top: number, bottom: number, edge: number, label: number, stroked: boolean }
	local white = row.chipLabel ~= "ink"
	return { top = row.top, bottom = row.bottom, edge = row.edge, label = if white then 0xFFFFFF else INK7, stroked = white }
end

-- Ink stroke for white or gradient glyphs by size: the brand's Theme7.strokeFor steps (2 / 3 / 4 / 5).
function TierStyle.strokeFor7(size: number): number
	if size <= 18 then
		return 2
	elseif size <= 28 then
		return 3
	elseif size <= 44 then
		return 4
	end
	return 5
end

return TierStyle
