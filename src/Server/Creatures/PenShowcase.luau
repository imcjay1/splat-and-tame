--!strict
-- Pen showcase layout and sizing. Pure: no requires, no Roblox globals.
-- Pen pets are shown near their wild size (rarer = a bit bigger) in rows: best income in the front row,
-- then back; resting overflow sits on a small bench strip at the back. Every pet owns a disjoint cell,
-- so nothing overlaps even while the client wanders a pet inside its own cell.
-- Pen-local frame: x across, z toward the visitors' side (FRONT_SIGN +1 = local +z). Cells are returned
-- in that frame; the caller rotates them by the pen yaw.

local PenShowcase = {}

PenShowcase.MAX_MAIN = 18 -- earning pets displayed (cap; the rest of the pen is still owned and earning)
PenShowcase.MAX_REST = 8 -- resting overflow pets displayed on the bench
PenShowcase.MAX_SHOWN = PenShowcase.MAX_MAIN + PenShowcase.MAX_REST
PenShowcase.FRONT_SIGN = 1 -- the front is local +z of the frame frontYaw returns (the gate), never of the raw pen floor

-- Pen scale = wild rarity scale x this. Wild scales are 1, 1, 1.1, 1.2, 1.5, 2.5, 4, so the result is
-- 1, 1, 1.1, 1.14, 1.2, 1.5, 1.8: close to wild for low rarities, rarer is a bit bigger, Secret not huge.
PenShowcase.RARITY_PEN_FACTOR = { 1.0, 1.0, 1.0, 0.95, 0.8, 0.6, 0.45 }
-- Largest footprint (any-yaw diagonal, studs) per rarity rank
PenShowcase.MAX_EXTENT_BY_RANK = { 6, 6, 7, 8, 9, 11, 13 }
PenShowcase.REST_SCALE = 0.7 -- resting pets are shown smaller on the bench
PenShowcase.REST_RADIUS = 1.8
PenShowcase.PEDESTAL_RANK = 4 -- Epic and above (or any luck tier) stand on a plinth and hold the pose
PenShowcase.GAP = 1.0
PenShowcase.WANDER_SLACK = 2.5 -- extra cell width a walking pet may use
PenShowcase.EDGE = 0.5
PenShowcase.MIN_SHRINK = 0.45
PenShowcase.FAR_LOD_STUDS = 120 -- beyond this the client skips animation (PenBudget.NEAR_RADIUS)

local function clampRank(rank: number): number
	return math.clamp(math.floor(rank), 1, #PenShowcase.RARITY_PEN_FACTOR)
end

function PenShowcase.penScale(rank: number, wildScale: number): number
	return wildScale * PenShowcase.RARITY_PEN_FACTOR[clampRank(rank)]
end

function PenShowcase.maxExtent(rank: number): number
	return PenShowcase.MAX_EXTENT_BY_RANK[clampRank(rank)]
end

function PenShowcase.isPedestal(rank: number, tier: string?): boolean
	return rank >= PenShowcase.PEDESTAL_RANK or (tier ~= nil and tier ~= "Normal")
end

-- live11 (seen in Studio): the pen floors are all unrotated, but the gates are not: plots 1 to 3 and 5 to 7 have the
-- arch on -z, plot 4 on -x and plot 8 on +x, so one sign could never suit all 8 and every pet had its back to the gate.
-- The frame's yaw is turned, in quarter turns of the pen floor, until its local +z points at the gate. gateX, gateZ:
-- the way to the gate from the pen's middle (PenDisplay reads it off the arch). Returns the yaw and whether the
-- floor's width and depth swap in that frame.
function PenShowcase.frontYaw(penYaw: number, gateX: number, gateZ: number): (number, boolean)
	if gateX * gateX + gateZ * gateZ < 1e-6 then
		return penYaw, false
	end
	local want = math.atan2(gateX, gateZ) -- local +z of a frame turned by yaw is (sin yaw, cos yaw)
	local quarter = math.floor((want - penYaw) / (math.pi / 2) + 0.5) % 4
	return penYaw + quarter * math.pi / 2, quarter % 2 == 1
end

-- Yaw (radians, CFrame.Angles(0, yaw, 0) convention) that faces a pet outward toward the visitors,
-- for a pen floor turned by penYaw. Looks along (-sin yaw, -cos yaw).
function PenShowcase.faceYaw(penYaw: number): number
	return penYaw + (if PenShowcase.FRONT_SIGN > 0 then math.pi else 0)
end

export type Item = { id: string, radius: number, rank: number, still: boolean, rest: boolean }
export type Cell = {
	id: string,
	lx: number, lz: number, -- cell centre, pen-local
	sx: number, sz: number, -- cell size (the wander box)
	radius: number, -- body radius used (after any shrink)
	shrink: number,
	still: boolean,
	rest: boolean,
	row: number, -- 1 = front row
}

local function pack(items: { Item }, width: number, shrink: number, maxRows: number?): ({ { Item } }, { { number } }, number)
	-- shelves: returns rows of items, their widths, total depth
	local rows: { { Item } } = {}
	local widths: { { number } } = {}
	local depth = 0
	local cur: { Item } = {}
	local curW: { number } = {}
	local used = 0
	local rowDepth = 0
	local function flush()
		if #cur > 0 then
			table.insert(rows, cur)
			table.insert(widths, curW)
			depth += rowDepth
		end
		cur, curW, used, rowDepth = {}, {}, 0, 0
	end
	for _, it in items do
		local r = it.radius * shrink
		local slack = if it.still then 0 else PenShowcase.WANDER_SLACK
		local w = 2 * r + PenShowcase.GAP + slack
		local d = w
		if used + w > width and #cur > 0 then
			flush()
		end
		table.insert(cur, it)
		table.insert(curW, w)
		used += w
		rowDepth = math.max(rowDepth, d)
	end
	flush()
	return rows, widths, depth
end

-- items: best first. Main pets fill rows from the front; rest pets fill the back strip.
-- Returns cells (pen-local) and the shrink that was needed (1 = none). Shrinks radii together until it fits,
-- never below MIN_SHRINK; `fits` is false only if even that does not fit (extra pets are then dropped).
function PenShowcase.layout(items: { Item }, penW: number, penD: number): ({ Cell }, number, boolean)
	local main: { Item } = {}
	local rest: { Item } = {}
	for _, it in items do
		if it.rest then
			if #rest < PenShowcase.MAX_REST then
				table.insert(rest, { id = it.id, radius = math.min(it.radius, PenShowcase.REST_RADIUS), rank = it.rank, still = true, rest = true })
			end
		elseif #main < PenShowcase.MAX_MAIN then
			table.insert(main, it)
		end
	end
	local width = math.max(1, penW - 2 * PenShowcase.EDGE)
	local avail = penD - 2 * PenShowcase.EDGE
	local shrink = 1
	local fits = false
	local mRows, mWidths, mDepth, rRows, rWidths, rDepth
	for _ = 1, 24 do
		mRows, mWidths, mDepth = pack(main, width, shrink)
		rRows, rWidths, rDepth = pack(rest, width, math.min(1, shrink))
		if mDepth + rDepth <= avail then
			fits = true
			break
		end
		if shrink <= PenShowcase.MIN_SHRINK then
			break
		end
		shrink = math.max(PenShowcase.MIN_SHRINK, shrink * 0.93)
	end
	local cells: { Cell } = {}
	local sign = PenShowcase.FRONT_SIGN
	local front = sign * (penD * 0.5 - PenShowcase.EDGE) -- z of the front edge of the next row
	local rowNo = 0
	local function emit(rows: { { Item } }, widths: { { number } }, sh: number)
		for ri, row in rows do
			rowNo += 1
			local rowD = 0
			for _, w in widths[ri] do
				rowD = math.max(rowD, w)
			end
			local total = 0
			for _, w in widths[ri] do
				total += w
			end
			local x = -total * 0.5
			local zc = front - sign * rowD * 0.5
			for i, it in row do
				local w = widths[ri][i]
				table.insert(cells, {
					id = it.id,
					lx = x + w * 0.5,
					lz = zc,
					sx = w - PenShowcase.GAP,
					sz = rowD - PenShowcase.GAP,
					radius = it.radius * sh,
					shrink = sh,
					still = it.still,
					rest = it.rest,
					row = rowNo,
				})
				x += w
			end
			front -= sign * rowD
		end
	end
	if fits then
		emit(mRows, mWidths, shrink)
		emit(rRows, rWidths, math.min(1, shrink))
	else
		-- even at MIN_SHRINK: drop the weakest main pets until it fits
		while #main > 0 do
			table.remove(main)
			mRows, mWidths, mDepth = pack(main, width, shrink)
			if mDepth + rDepth <= avail then
				break
			end
		end
		emit(mRows, mWidths, shrink)
		emit(rRows, rWidths, math.min(1, shrink))
	end
	return cells, shrink, fits
end

-- True if any two cells (boxes in the pen-local frame) overlap. Cells are axis aligned there.
function PenShowcase.overlaps(cells: { Cell }): boolean
	for i = 1, #cells do
		for j = i + 1, #cells do
			local a, b = cells[i], cells[j]
			if math.abs(a.lx - b.lx) < (a.sx + b.sx) * 0.5 - 1e-6 and math.abs(a.lz - b.lz) < (a.sz + b.sz) * 0.5 - 1e-6 then
				return true
			end
		end
	end
	return false
end

-- Plinth colour: luck tier wins, then rarity colour. Returns an {r,g,b} 0..1 triple.
function PenShowcase.plinthColour(tier: string?, rarityRgb: number): { number }
	if tier == "Gold" then
		return { 1, 0.78, 0.2 }
	elseif tier == "Rainbow" then
		return { 1, 0.45, 0.85 }
	elseif tier == "Cosmic" then
		return { 0.55, 0.4, 1 }
	end
	return { bit32.rshift(rarityRgb, 16) / 255, bit32.band(bit32.rshift(rarityRgb, 8), 255) / 255, bit32.band(rarityRgb, 255) / 255 }
end

return PenShowcase
