--!strict
-- Flight paths for the Golden Flock. Pure: a sweep is a list of points a creature follows
-- end to end and back again until the flock leaves.

local PathLogic = {}

export type Point = { x: number, y: number, z: number }
export type Walker = { seg: number, along: number, dir: number }

-- A sweeping S-curve across the box: it crosses from one X side to the other while the Z position
-- weaves and the height rises and falls, so the flock reads as a flyover rather than a wander.
-- `reverse` starts from the far side so creatures cross each other.
function PathLogic.sweep(minX: number, maxX: number, minZ: number, maxZ: number, baseY: number, heightVar: number, count: number, phase: number, reverse: boolean): { Point }
	local pts: { Point } = {}
	local midZ, halfZ = (minZ + maxZ) * 0.5, (maxZ - minZ) * 0.5
	for i = 0, count - 1 do
		local f = i / (count - 1)
		if reverse then
			f = 1 - f
		end
		table.insert(pts, {
			x = minX + (maxX - minX) * f,
			y = baseY + heightVar * (0.5 + 0.5 * math.sin(f * math.pi * 3 + phase)),
			z = midZ + halfZ * math.sin(f * math.pi * 2 + phase),
		})
	end
	return pts
end

function PathLogic.newWalker(pts: { Point }, rng: () -> number): Walker
	local seg = math.max(1, math.min(#pts - 1, math.floor(rng() * (#pts - 1)) + 1))
	return { seg = seg, along = 0, dir = 1 }
end

local function segLen(a: Point, b: Point): number
	local dx, dy, dz = b.x - a.x, b.y - a.y, b.z - a.z
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

-- Moves `dist` studs along the path (ping-pong at the ends). Returns the new position and the
-- horizontal heading (dx, dz) of travel.
function PathLogic.advance(w: Walker, pts: { Point }, dist: number): (number, number, number, number, number)
	local remaining = dist
	for _ = 1, 64 do
		local a, b = pts[w.seg], pts[w.seg + 1]
		if w.dir < 0 then
			a, b = b, a
		end
		local len = segLen(a, b)
		local left = len - w.along
		if remaining < left or len < 1e-6 then
			w.along += remaining
			remaining = 0
			break
		end
		remaining -= left
		w.along = 0
		w.seg += w.dir
		if w.seg > #pts - 1 then
			w.seg, w.dir = #pts - 1, -1
		elseif w.seg < 1 then
			w.seg, w.dir = 1, 1
		end
	end
	local a, b = pts[w.seg], pts[w.seg + 1]
	if w.dir < 0 then
		a, b = b, a
	end
	local len = math.max(1e-6, segLen(a, b))
	local t = math.clamp(w.along / len, 0, 1)
	return a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, a.z + (b.z - a.z) * t, b.x - a.x, b.z - a.z
end

return PathLogic
