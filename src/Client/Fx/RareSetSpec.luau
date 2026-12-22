--!strict
-- The signature unlock of every animal, as pure data and rules. No requires, no Roblox types.
--   pets      the first six rares, tuned by hand
--   build     a full spec for any creature: its hand-made row, else its colours (RareSetLooks), else its island's
--   layer     how much of it plays at each rank: a Common gets a few cubes and one pop, a Secret gets everything
-- Adding a pet later = one row in a RevealData module (see RareSetData). Fields of a row:
--   burst    seconds into the pet's own Reveal clip where it bursts open; lined up with the cinematic's flash
--   clipEnd  where the clip stops when the cinematic is shorter than the clip (Legendary runs 4 s)
--   main / light / deep  effect colours; paints = the colours of its paint geysers
--   emblem   9x9 voxel picture that assembles behind the pet. '.' empty, 1 = main, 2 = light, 3 = deep, 4 = accent
--   finale   the pet's own extra beat: moondust | geysers | comets | sunrise | trio | eclipse | petals | leaves | sparkle
--   beats    clip seconds at which a gust ring goes out (wing beats, roars, stamps)

local RareSetSpec = {}

export type Row = { -- one pet in a RevealData module; colours are 0xRRGGBB or "#RRGGBB"
	burst: number?, clipEnd: number?, main: any, light: any, deep: any, accent: any, fifth: any?,
	paints: { any }, emblem: { string }, finale: string, beats: { number }?,
}
export type Spec = {
	burst: number?, clipEnd: number?, main: number, light: number, deep: number, accent: number, fifth: number?,
	paints: { number }, emblem: { string }, finale: string, beats: { number },
}
RareSetSpec.FINALES = { "moondust", "geysers", "comets", "sunrise", "trio", "eclipse", "petals", "leaves", "sparkle" }

RareSetSpec.pets = {
	Palettail = {
		burst = 1.9, clipEnd = 5.6, main = 0x2BB8F0, light = 0xFFF3DC, deep = 0x2456D6, accent = 0xFFC42E,
		paints = { 0xFF4F9A, 0xFF7A45, 0xFFC42E, 0x2FD6A0, 0x2BB8F0, 0x8A5CF5, 0xFF7AD0 },
		emblem = { "..1.2.3..", ".1112333.", "111222333", "4.12223.4", "444222444", ".4442444.", "..44144..", "...414...", "....1...." },
		finale = "geysers", beats = { 2.0, 3.4 },
	},
	Moonmoth = {
		burst = 2.0, clipEnd = 7.0, main = 0xFFE07A, light = 0xFFF8DC, deep = 0x38BFB4, accent = 0x7E46A6,
		paints = { 0xFFE07A, 0x8FF0CC, 0x7E46A6 },
		emblem = { "...1111..", ".1122....", ".122.....", "112....4.", "112......", "112.....4", ".122.....", ".1122...1", "...1111.." },
		finale = "moondust", beats = { 2.05, 3.1, 4.2 },
	},
	Cosmolotl = {
		burst = 1.8, clipEnd = 7.0, main = 0x7DF6FF, light = 0xFFFFFF, deep = 0x6B3FD0, accent = 0xFF5FB4,
		paints = { 0x7DF6FF, 0xFF5FB4, 0xFFC94F },
		emblem = { "....1....", "....1....", "...121...", "..12221..", "112222211", "..12221..", "...121...", "....1....", "....1...." },
		finale = "comets", beats = { 1.9, 4.5 },
	},
	DawnPhoenix = {
		burst = 3.2, clipEnd = 9.0, main = 0xFF8A2E, light = 0xFFF09A, deep = 0xE8344E, accent = 0xFFC23D,
		paints = { 0xE8344E, 0xFF7433, 0xFFE469 },
		emblem = { "4...4...4", ".4.111.4.", "..12221..", ".1222221.", "412222214", ".1222221.", "..12221..", ".4.111.4.", "4...4...4" },
		finale = "sunrise", beats = { 3.3, 4.4, 5.3, 6.1 },
	},
	Huedra = {
		burst = 2.8, clipEnd = 9.0, main = 0xFFC21F, light = 0xFFFFFF, deep = 0x8A5CF5, accent = 0xFF3F8E,
		paints = { 0xFF3F8E, 0xFFC21F, 0x1FB4F5 },
		emblem = { "....1....", "...111...", "...111...", "....1....", ".4..3..5.", "444.3.555", "44433.555", ".4..3..5.", "...333..." },
		fifth = 0x1FB4F5,
		finale = "trio", beats = { 0.95, 1.75, 2.8, 5.8, 6.5 },
	},
	EclipseDrake = {
		burst = 3.5, clipEnd = 9.0, main = 0xFF9430, light = 0xFFD27A, deep = 0x14161F, accent = 0xFF5A3C,
		paints = { 0xFF5A3C, 0xFFC14A, 0x39404F },
		emblem = { "4..111..4", "..12221..", ".1233321.", "123333321", "123333321", "123333321", ".1233321.", "..12221..", "4..111..4" },
		finale = "eclipse", beats = { 3.6, 5.0, 5.7, 6.4 },
	},
} :: { [string]: any }

local function hex(v: any, or_: number): number
	if type(v) == "number" then
		return v
	elseif type(v) == "string" then
		return tonumber((string.gsub(v, "^#", "")), 16) or or_
	end
	return or_
end

-- A row from a RevealData module made whole and safe: whatever is missing or misspelt falls back to `base`.
function RareSetSpec.normalise(row: any, base: Spec): Spec
	local paints: { number } = {}
	for _, c in (if type(row.paints) == "table" then row.paints else {}) do
		table.insert(paints, hex(c, base.main))
	end
	local emblem = row.emblem
	local good = type(emblem) == "table" and #emblem == 9
	if good then
		for _, line in emblem do
			good = good and type(line) == "string" and #line == 9
		end
	end
	return {
		burst = if type(row.burst) == "number" then row.burst else nil,
		clipEnd = if type(row.clipEnd) == "number" then row.clipEnd else nil,
		main = hex(row.main, base.main), light = hex(row.light, base.light), deep = hex(row.deep, base.deep), accent = hex(row.accent, base.accent),
		fifth = if row.fifth ~= nil then hex(row.fifth, base.accent) else nil,
		paints = if #paints >= 2 then paints else base.paints,
		emblem = if good then emblem else base.emblem,
		finale = if table.find(RareSetSpec.FINALES, row.finale) then row.finale else base.finale,
		beats = if type(row.beats) == "table" then row.beats else {},
	}
end

-- A spec from data alone. def: the Config.Creatures row (nil for an unknown id). looks: RareSetLooks. islandColours:
-- that island's palette.
function RareSetSpec.derive(def: any, looks: any, islandColours: { number }?): Spec
	local id = if def then def.id else ""
	local island = if def and def.island then def.island else (if def and def.rareIslands then def.rareIslands[1] else "Storm")
	local row = looks.pets[id]
	local finale = looks.islandFinale[island] or "sparkle"
	-- the pet's trait shows through when nobody has chosen for it: Paint pets throw paint, Luck pets glitter
	if def and not row then
		if def.petTrait == "Paint" then
			finale = "geysers"
		elseif def.petTrait == "Luck" and island ~= "Meadow" then
			finale = "sparkle"
		end
	end
	local main, light, deep, accent = 0x7BC96F, 0xFFF6E0, 0x4A6B4B, 0xFFD166
	local emblem = looks.emblems[looks.islandEmblem[island] or "star"]
	if row then
		main, light, deep, accent = row[1], row[2], row[3], row[4]
		emblem = looks.emblems[row[5]] or emblem
		finale = row[6] or finale
	elseif islandColours and #islandColours >= 3 then
		main, light, deep, accent = islandColours[1], 0xFFFFFF, islandColours[3], islandColours[2]
	end
	return {
		burst = nil, clipEnd = nil, main = main, light = light, deep = deep, accent = accent, fifth = nil,
		paints = { main, accent, light, deep }, emblem = emblem, finale = finale, beats = {},
	}
end

-- The whole answer for one creature: its hand-made row (here or in RevealData) over the derived one.
function RareSetSpec.build(def: any, looks: any, extra: any, islandColours: { number }?): Spec
	local base = RareSetSpec.derive(def, looks, islandColours)
	local row = if def then (extra[def.id] or RareSetSpec.pets[def.id]) else nil
	return if row then RareSetSpec.normalise(row, base) else base
end

------------------------------------------------------------------------ how much of it plays
export type Layer = {
	cubes: number, -- paint cubes that burst and bounce (0 when the emblem uses them)
	emblem: boolean,
	rings: number, -- shock rings on the burst
	heart: boolean, -- rings and drawn-in sparkles before it
	drops: number, sparks: number, -- particles on the burst
	finale: number, -- seconds of the pet's own finale (0 none; 99 until the end)
	rays: number, core: boolean, -- light behind it, and rising from under it
	light: number, -- brightness of the one-frame light
	shafts: number, -- shafts of light round its feet that climb with every heartbeat
	streaks: number, -- streaks of paint light flung out by the burst
	orbs: number, -- lights that circle it afterwards, drawing ribbons
	floor: boolean, -- a splat of its paint on the ground
}
local LAYERS: { Layer } = {
	{ cubes = 6, emblem = false, rings = 1, heart = false, drops = 8, sparks = 5, finale = 0, rays = 0, core = false, light = 0, shafts = 0, streaks = 0, orbs = 0, floor = false },
	{ cubes = 9, emblem = false, rings = 2, heart = false, drops = 12, sparks = 8, finale = 0, rays = 0, core = false, light = 0, shafts = 0, streaks = 0, orbs = 0, floor = false },
	{ cubes = 16, emblem = false, rings = 2, heart = true, drops = 18, sparks = 14, finale = 0.5, rays = 0, core = false, light = 1, shafts = 0, streaks = 0, orbs = 0, floor = false },
	{ cubes = 22, emblem = false, rings = 3, heart = true, drops = 24, sparks = 20, finale = 1.0, rays = 0, core = false, light = 1.5, shafts = 0, streaks = 6, orbs = 0, floor = true },
	{ cubes = 0, emblem = true, rings = 3, heart = true, drops = 30, sparks = 26, finale = 99, rays = 0, core = true, light = 2, shafts = 6, streaks = 10, orbs = 0, floor = true },
	{ cubes = 0, emblem = true, rings = 3, heart = true, drops = 36, sparks = 32, finale = 99, rays = 6, core = true, light = 2.5, shafts = 8, streaks = 14, orbs = 2, floor = true },
	{ cubes = 0, emblem = true, rings = 4, heart = true, drops = 42, sparks = 38, finale = 99, rays = 8, core = true, light = 3, shafts = 10, streaks = 18, orbs = 3, floor = true },
}

-- rank 1..7. stage: Legendary and up on the full stage; otherwise at most an Epic's worth. phone: fewer cubes.
function RareSetSpec.layer(rank: number, stage: boolean, phone: boolean, low: boolean, reduced: boolean): Layer
	local r = math.clamp(math.floor(rank), 1, 7)
	if not stage then
		r = math.min(r, 4)
	end
	local l = table.clone(LAYERS[r])
	if phone then
		l.cubes = math.ceil(l.cubes * 0.7)
		l.shafts, l.streaks = math.ceil(l.shafts * 0.6), math.ceil(l.streaks * 0.6)
	end
	if low then
		l.cubes, l.emblem, l.rays, l.light = 0, false, 0, 0
		l.shafts, l.streaks, l.orbs, l.floor = 0, 0, 0, false
		l.rings = 1
	end
	if reduced then
		l.cubes, l.heart, l.light = 0, false, 0
		l.shafts, l.streaks, l.orbs = 0, 0, 0
		l.rays = math.min(l.rays, 5)
	end
	return l
end

-- Emblem cells: { col -4..4, row up 8..0, colour }.
function RareSetSpec.cells(spec: any): { { number } }
	local pal = { ["1"] = spec.main, ["2"] = spec.light, ["3"] = spec.deep, ["4"] = spec.accent, ["5"] = spec.fifth or spec.accent }
	local out = {}
	for r, line in spec.emblem do
		for c = 1, #line do
			local col = pal[string.sub(line, c, c)]
			if col then
				table.insert(out, { c - 5, 9 - r, col })
			end
		end
	end
	return out
end

function RareSetSpec.ease(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

return RareSetSpec
