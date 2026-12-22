--!strict
-- hub13 (Cameron 22 Dec: "each person's place needs to have an actual pen that holds the animals ... each person just has
-- their plot of land, which can increase"): the pen on every plot. A fenced lawn beside the street with one gate; the
-- weaker pets by the gate, the best pet a giant at the back. It grows a row deeper with the owner's pen capacity (Pen
-- Space, the Bigger Pen pass) or rebirths, and its fence climbs with the plot's tier. (Before that, isle5: a stadium of
-- steps; the names Stage and row are from then.) Pure: no requires, no Roblox globals (tests/isle5.spec.luau).
--
-- Pen frame (the pen part's, turned so local +z is the front, toward the street): x across, z from +DEPTH/2 at the gate
-- to -DEPTH/2 at the back of the biggest pen; y studs over the ground. Server/World/PlotStage builds it, Server/
-- Creatures/PenDisplay stands the pets in it, Client/World/PlotSigns writes the name over its gate.

local PetStage = {}

PetStage.WIDTH = 44 -- fence to fence
PetStage.INNER = 41 -- what the pets share
PetStage.ROW_DEPTH = 12
PetStage.MIN_ROWS = 2
PetStage.MAX_ROWS = 5
PetStage.DEPTH = PetStage.ROW_DEPTH * PetStage.MAX_ROWS
PetStage.FLOOR = 0.4 -- the lawn over the ground
PetStage.GATE = 12 -- the way in, in the middle of the front
PetStage.MAX_SHOWN = 24 -- best first; the rest still earn

-- Body radius a pet is shown at (half its any-yaw footprint), by rarity rank, when there is room. The old pen capped a
-- Common at 3 and a Secret at 6.5. (The radius is half the diagonal: a body is about 1.4 times this across.)
PetStage.TARGET_RADIUS = { 5.6, 5.9, 6.2, 6.5, 6.9, 7.3, 7.7 }
PetStage.HERO_SCALE = 1.65
PetStage.HERO_MAX_RADIUS = 12
PetStage.HERO_WIDTH = 18 -- of the back row
PetStage.MAX_HEIGHT = 12 -- everyone but the giant, so it shows over them
PetStage.HERO_MAX_HEIGHT = 26
PetStage.MIN_RADIUS = 1.6

-- Every row stands on the one lawn.
function PetStage.rowTop(_row: number): number
	return PetStage.FLOOR
end

-- How deep a pen of `rows` is, and the middle of its lawn, z in the pen frame.
function PetStage.depth(rows: number): number
	return PetStage.ROW_DEPTH * math.clamp(rows, PetStage.MIN_ROWS, PetStage.MAX_ROWS)
end
function PetStage.middleZ(rows: number): number
	return (PetStage.DEPTH - PetStage.depth(rows)) / 2
end

-- Row centre, z in the pen frame (row 1 = front).
function PetStage.rowZ(row: number): number
	return PetStage.DEPTH / 2 - PetStage.ROW_DEPTH * (row - 0.5)
end

local function whole(v: any, fallback: number): number
	return if type(v) == "number" and v == v and v > -1e9 and v < 1e9 then math.floor(v) else fallback
end

-- Steps for an owner: enough for the capacity at about six pets a step (the top one holds the giant and four more),
-- and never fewer than the rebirths have earned, so a rebirth cannot shrink a plot below what it unlocked.
function PetStage.rowsFor(capacity: number?, rebirths: number?): number
	local cap = math.max(0, whole(capacity, 0))
	local byCap = math.ceil((cap - 3) / 6) + 1
	local byReb = PetStage.MIN_ROWS + math.max(0, whole(rebirths, 0))
	return math.clamp(math.max(byCap, byReb), PetStage.MIN_ROWS, PetStage.MAX_ROWS)
end

-- The smallest capacity that gives one more step than `rows`, or nil at the top (the ghost step says what to reach).
function PetStage.nextCapacity(rows: number): number?
	return if rows >= PetStage.MAX_ROWS then nil else 6 * (rows - 1) + 4
end

export type Item = { id: string, radius: number, height: number, rank: number }
export type Cell = { id: string, lx: number, lz: number, y: number, sx: number, sz: number, radius: number, row: number, hero: boolean }

local function rankOf(r: number): number
	return math.clamp(math.floor(r), 1, #PetStage.TARGET_RADIUS)
end

-- items: best first. Every pet gets its own cell; cells never overlap. radius is the size to show it at (natural
-- radius x the scale the caller applies), never above what its cell, its height limit and its rarity allow.
function PetStage.layout(items: { Item }, rows: number): { Cell }
	local n = math.min(#items, PetStage.MAX_SHOWN)
	local R = math.clamp(math.floor(rows), PetStage.MIN_ROWS, PetStage.MAX_ROWS)
	local out: { Cell } = {}
	if n == 0 then
		return out
	end
	local function radiusFor(it: Item, target: number, room: number, maxH: number): number
		local r = math.min(target, room)
		if it.height > 0 and it.radius > 0 then
			r = math.min(r, it.radius * maxH / it.height)
		end
		return math.max(PetStage.MIN_RADIUS, r)
	end
	local hero = items[1]
	local topY, topZ = PetStage.rowTop(R), PetStage.rowZ(R)
	table.insert(out, {
		id = hero.id, lx = 0, lz = topZ, y = topY, sx = PetStage.HERO_WIDTH - 1, sz = PetStage.ROW_DEPTH - 1, row = R, hero = true,
		radius = radiusFor(hero, math.min(PetStage.HERO_MAX_RADIUS, PetStage.TARGET_RADIUS[rankOf(hero.rank)] * PetStage.HERO_SCALE), PetStage.HERO_MAX_RADIUS, PetStage.HERO_MAX_HEIGHT),
	})
	-- how many stand on each step: the lower ones share evenly, the top one takes pairs either side of the giant
	local left = n - 1
	local top = math.min(left, 2)
	if left - top > 6 * (R - 1) then
		top = math.min(left, 4)
	end
	local lower = left - top
	local counts: { number } = {}
	for r = R - 1, 1, -1 do
		local c = math.ceil(lower / r) -- the higher step takes the odd one
		counts[r] = c
		lower -= c
	end
	local i = 2
	local function put(row: number, x: number, w: number)
		local it = items[i]
		i += 1
		table.insert(out, {
			id = it.id, lx = x, lz = PetStage.rowZ(row), y = PetStage.rowTop(row), sx = w - 0.5, sz = PetStage.ROW_DEPTH - 0.5, row = row, hero = false,
			radius = radiusFor(it, PetStage.TARGET_RADIUS[rankOf(it.rank)], math.min(w * 0.6, PetStage.ROW_DEPTH * 0.78), PetStage.MAX_HEIGHT),
		})
	end
	local wing = (PetStage.INNER - PetStage.HERO_WIDTH) / 2
	local per = math.ceil(top / 2)
	for k = 1, top do
		local side = if k % 2 == 1 then -1 else 1
		local w = wing / per
		local slot = math.floor((k - 1) / 2)
		put(R, side * (PetStage.HERO_WIDTH / 2 + w * (slot + 0.5)), w)
	end
	for r = R - 1, 1, -1 do
		local c = counts[r]
		-- best of the step in the middle, then outward
		local w = if c > 0 then PetStage.INNER / c else 0
		for k = 1, c do
			local off = math.floor(k / 2) * (if k % 2 == 0 then 1 else -1)
			put(r, (off + (if c % 2 == 0 then -0.5 else 0)) * w, w)
		end
	end
	return out
end

-- The look per plot tier (Config.PlotDecor): the fence's posts and rails, and the two greens of the mown lawn. glow: the
-- post caps shine.
export type Theme = { name: string, post: number, rail: number, lawn: { number }, glow: boolean }
PetStage.THEMES = {
	{ name = "Timber", post = 0xB9783F, rail = 0xE9BE84, lawn = { 0x86DB62, 0x76CE54 }, glow = false },
	{ name = "Picket", post = 0xFFFFFF, rail = 0xEAF1FB, lawn = { 0x86DB62, 0x76CE54 }, glow = false },
	{ name = "Marble", post = 0x5C8FE8, rail = 0xFFFFFF, lawn = { 0x7FE07A, 0x6CD36B }, glow = false },
	{ name = "Gold", post = 0xE39A12, rail = 0xFFD75A, lawn = { 0x9BE35F, 0x88D84E }, glow = true },
	{ name = "Crystal", post = 0x6A3FE0, rail = 0x9BE9FF, lawn = { 0x7DE3B4, 0x69D6A4 }, glow = true },
} :: { Theme }

function PetStage.theme(tier: number?): Theme
	return PetStage.THEMES[math.clamp(whole(tier, 0) + 1, 1, #PetStage.THEMES)]
end

-- One colour a plot, so "the green one" finds a friend's plot from the far end of the street.
PetStage.PLOT_COLOURS = { 0x2F9BFF, 0xFF4FA3, 0x35C04A, 0xFF8A1F, 0x8B5CF6, 0xFFC21A, 0x19C7B5, 0xFF4D5E }
function PetStage.plotColour(index: number?): number
	return PetStage.PLOT_COLOURS[(whole(index, 1) - 1) % #PetStage.PLOT_COLOURS + 1]
end

return PetStage
