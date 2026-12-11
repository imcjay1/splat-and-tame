--!strict
-- Pure: the path of the Summit glide, for the owning client to animate its own character. A smooth
-- quadratic curve from the pad to the landing that lifts at the start and settles at the end.
-- The server decides the real arrival; this is only how the trip looks.

local GlideMotion = {}

export type Vec = { x: number, y: number, z: number }

local function smooth(t: number): number
	return t * t * (3 - 2 * t)
end

-- Position and unit travel direction at progress t (0..1, clamped).
function GlideMotion.sample(from: Vec, to: Vec, t: number): (Vec, Vec)
	t = math.clamp(t, 0, 1)
	local dx, dz = to.x - from.x, to.z - from.z
	local flat = math.sqrt(dx * dx + dz * dz)
	-- Lift above the higher end by a share of the distance, so the glide arcs over the gap.
	local lift = math.clamp(flat * 0.12, 12, 60)
	local c: Vec = { x = (from.x + to.x) / 2, y = math.max(from.y, to.y) + lift, z = (from.z + to.z) / 2 }
	local e = smooth(t)
	local a, b, d = (1 - e) * (1 - e), 2 * (1 - e) * e, e * e
	local pos: Vec = {
		x = a * from.x + b * c.x + d * to.x,
		y = a * from.y + b * c.y + d * to.y,
		z = a * from.z + b * c.z + d * to.z,
	}
	-- derivative with respect to e, times the (positive) easing slope; direction only needs sign/scale
	local tx = 2 * (1 - e) * (c.x - from.x) + 2 * e * (to.x - c.x)
	local ty = 2 * (1 - e) * (c.y - from.y) + 2 * e * (to.y - c.y)
	local tz = 2 * (1 - e) * (c.z - from.z) + 2 * e * (to.z - c.z)
	local m = math.sqrt(tx * tx + ty * ty + tz * tz)
	local dir: Vec = if m > 1e-6 then { x = tx / m, y = ty / m, z = tz / m } else { x = 0, y = 0, z = -1 }
	return pos, dir
end

return GlideMotion
