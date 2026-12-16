--!strict
-- Creature hit volume (creatures/big1, 16 Dec). One invisible box per creature, measured once from the
-- model's bounds in pivot space plus a small margin, and turned with the creature's yaw. The client's aim
-- (crosshair ray, aim assist centre) and the server's shot check both use this box, so a shot the client
-- aims anywhere on the body is a shot the server accepts. Before this the server checked a cone around one
-- centre point sized by the horizontal radius only, so shots at the head or back of a big Alpha were
-- rejected as OffAim, and the client only locked when the centre point was near the crosshair.
-- Pure: plain numbers, no requires, no Roblox globals (Lune-tested in tests/creatures_big1.spec.luau).

local HitVolume = {}

HitVolume.MARGIN_FRAC = 0.08 -- margin as a fraction of the largest side
HitVolume.MARGIN_MIN = 0.5 -- studs
HitVolume.MARGIN_MAX = 2.5 -- studs
HitVolume.MIN_HALF = 1.0 -- a tiny creature's box is never thinner than 2 studs

function HitVolume.margin(sx: number, sy: number, sz: number): number
	return math.clamp(math.max(sx, sy, sz) * HitVolume.MARGIN_FRAC, HitVolume.MARGIN_MIN, HitVolume.MARGIN_MAX)
end

-- Half extents of the volume for visible bounds of size (sx, sy, sz).
function HitVolume.halfExtents(sx: number, sy: number, sz: number): (number, number, number)
	local m = HitVolume.margin(sx, sy, sz)
	local lo = HitVolume.MIN_HALF
	return math.max(lo, sx * 0.5 + m), math.max(lo, sy * 0.5 + m), math.max(lo, sz * 0.5 + m)
end

-- Horizontal radius of the volume (the circle round its yaw-turned box), for range and reach checks.
function HitVolume.radius(hx: number, hz: number): number
	return math.sqrt(hx * hx + hz * hz)
end

-- World offset of a pivot-space point turned by yaw (CFrame.Angles(0, yaw, 0) convention).
function HitVolume.turn(lx: number, lz: number, yaw: number): (number, number)
	local c, s = math.cos(yaw), math.sin(yaw)
	return c * lx + s * lz, -s * lx + c * lz
end

-- World centre of the volume: pivot position plus the pivot-space centre offset turned by yaw.
function HitVolume.centre(px: number, py: number, pz: number, yaw: number, ox: number, oy: number, oz: number): (number, number, number)
	local wx, wz = HitVolume.turn(ox, oz, yaw)
	return px + wx, py + oy, pz + wz
end

local function toLocal(x: number, y: number, z: number, cx: number, cy: number, cz: number, yaw: number): (number, number, number)
	local wx, wz = x - cx, z - cz
	local c, s = math.cos(yaw), math.sin(yaw)
	return c * wx - s * wz, y - cy, s * wx + c * wz
end

function HitVolume.contains(x: number, y: number, z: number, cx: number, cy: number, cz: number, yaw: number, hx: number, hy: number, hz: number): boolean
	local lx, ly, lz = toLocal(x, y, z, cx, cy, cz, yaw)
	return math.abs(lx) <= hx + 1e-6 and math.abs(ly) <= hy + 1e-6 and math.abs(lz) <= hz + 1e-6
end

-- Distance in studs along the ray (origin o, direction d, any length) to where it enters the box; 0 when
-- the origin is inside; nil when the ray misses or the box is behind it.
function HitVolume.rayEntry(
	ox: number, oy: number, oz: number, dx: number, dy: number, dz: number,
	cx: number, cy: number, cz: number, yaw: number, hx: number, hy: number, hz: number
): number?
	local dl = math.sqrt(dx * dx + dy * dy + dz * dz)
	if dl < 1e-9 or dl ~= dl then
		return nil
	end
	local lox, loy, loz = toLocal(ox, oy, oz, cx, cy, cz, yaw)
	local c, s = math.cos(yaw), math.sin(yaw)
	local ldx, ldy, ldz = (c * dx - s * dz) / dl, dy / dl, (s * dx + c * dz) / dl
	local tmin, tmax = -math.huge, math.huge
	for _, axis in { { lox, ldx, hx }, { loy, ldy, hy }, { loz, ldz, hz } } do
		local o, d, h = axis[1], axis[2], axis[3]
		if math.abs(d) < 1e-9 then
			if o < -h or o > h then
				return nil
			end
		else
			local t1, t2 = (-h - o) / d, (h - o) / d
			if t1 > t2 then
				t1, t2 = t2, t1
			end
			tmin, tmax = math.max(tmin, t1), math.min(tmax, t2)
			if tmin > tmax then
				return nil
			end
		end
	end
	if tmax < 0 then
		return nil
	end
	return math.max(0, tmin)
end

return HitVolume
