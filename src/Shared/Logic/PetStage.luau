--!strict
-- isle5 (Cameron 21 Dec: "allow for expanding plots ... players like to show off, pets should be bigger ... people want
-- others to see their pets from across the map"): the pet stage at the back of every plot. Rising steps like a
-- stadium, weakest pets on the front step, better ones higher, the best pet a giant in the middle of the top step.
-- The stage grows a step at a time with the owner's pen capacity (Pen Space, the Bigger Pen pass) or rebirths, and its
-- material climbs with the plot's tier. Pure: no requires, no Roblox globals (tests/isle5.spec.luau).
--
-- Stage frame (the pen part's, turned so local +z is the front, toward the street): x across, z from +DEPTH/2 at the
-- front edge to -DEPTH/2 at the back; y studs over the lawn. Server/World/PlotStage builds it, Server/Creatures/
-- PenDisplay stands the pets on it, Client/World/PlotSigns writes the name on its front.

local PetStage = {}

PetStage.WIDTH = 48
PetStage.ROW_DEPTH = 10
PetStage.MIN_ROWS = 2
PetStage.MAX_ROWS = 5
PetStage.DEPTH = PetStage.ROW_DEPTH * PetStage.MAX_ROWS
PetStage.FRONT_H = 5 -- the front step: tall enough to carry the owner's name in letters read from across the street
PetStage.STEP_H = 3
PetStage.MAX_SHOWN = 24 -- best first; the rest still earn

-- Body radius a pet is shown at (half its any-yaw footprint), by rarity rank, when there is room. The old pen capped a
-- Common at 3 and a Secret at 6.5. (The radius is half the diagonal: a body is about 1.4 times this across.)
PetStage.TARGET_RADIUS = { 5.6, 5.9, 6.2, 6.5, 6.9, 7.3, 7.7 }
PetStage.HERO_SCALE = 1.65
PetStage.HERO_MAX_RADIUS = 12
PetStage.HERO_WIDTH = 20 -- of the top step
PetStage.MAX_HEIGHT = 13 -- a pet on an ordinary step (the one behind stands 3 higher)
PetStage.HERO_MAX_HEIGHT = 26
PetStage.MIN_RADIUS = 1.6

function PetStage.rowTop(row: number): number
	return PetStage.FRONT_H + PetStage.STEP_H * (row - 1)
end

-- Row centre, z in the stage frame (row 1 = front).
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
	local wing = (PetStage.WIDTH - PetStage.HERO_WIDTH) / 2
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
		local w = if c > 0 then PetStage.WIDTH / c else 0
		for k = 1, c do
			local off = math.floor(k / 2) * (if k % 2 == 0 then 1 else -1)
			put(r, (off + (if c % 2 == 0 then -0.5 else 0)) * w, w)
		end
	end
	return out
end

-- The look per plot tier (Config.PlotDecor): 0 timber, 1 stone, 2 marble, 3 gold, 4 crystal. top: the step, face: its
-- riser, trim: the lip that catches the eye, glow: the lip shines.
export type Theme = { name: string, top: number, face: number, trim: number, glow: boolean }
PetStage.THEMES = {
	{ name = "Timber", top = 0xE0B177, face = 0x9A6237, trim = 0xFFF1D0, glow = false },
	{ name = "Stone", top = 0xD9DEE8, face = 0x8790A3, trim = 0xFFFFFF, glow = false },
	{ name = "Marble", top = 0xFFFFFF, face = 0x5C8FE8, trim = 0xFFD75A, glow = false },
	{ name = "Gold", top = 0xFFE27A, face = 0xE39A12, trim = 0xFFF7C8, glow = true },
	{ name = "Crystal", top = 0xD9C8FF, face = 0x6A3FE0, trim = 0x7DF3FF, glow = true },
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
