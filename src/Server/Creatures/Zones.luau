--!strict
-- Spawn-zone geometry on the XZ plane. Pure: no requires, no Roblox globals.
-- A zone is a box with a yaw rotation (the SpawnZone parts, the pen floor, StartSpawnZone).
-- Rotation convention matches CFrame.Angles(0, yaw, 0): local (lx, lz) -> world
-- (lx*cos + lz*sin, -lx*sin + lz*cos).

local Zones = {}

export type Zone = {
	cx: number,
	cy: number,
	cz: number,
	hx: number, -- half extents
	hy: number,
	hz: number,
	cos: number,
	sin: number,
}

function Zones.make(cx: number, cy: number, cz: number, sx: number, sy: number, sz: number, yaw: number): Zone
	return {
		cx = cx, cy = cy, cz = cz,
		hx = sx * 0.5, hy = sy * 0.5, hz = sz * 0.5,
		cos = math.cos(yaw), sin = math.sin(yaw),
	}
end

local function toLocal(z: Zone, x: number, w: number): (number, number)
	local dx, dz = x - z.cx, w - z.cz
	return dx * z.cos - dz * z.sin, dx * z.sin + dz * z.cos
end

local function toWorld(z: Zone, lx: number, lz: number): (number, number)
	return z.cx + lx * z.cos + lz * z.sin, z.cz - lx * z.sin + lz * z.cos
end

-- margin shrinks the zone so a creature's body stays inside. Never shrinks past the centre line.
function Zones.contains(z: Zone, x: number, w: number, margin: number): boolean
	local lx, lz = toLocal(z, x, w)
	return math.abs(lx) <= math.max(0, z.hx - margin) + 1e-6 and math.abs(lz) <= math.max(0, z.hz - margin) + 1e-6
end

-- Nearest point inside the (shrunk) zone.
function Zones.clamp(z: Zone, x: number, w: number, margin: number): (number, number)
	local lx, lz = toLocal(z, x, w)
	local mx, mz = math.max(0, z.hx - margin), math.max(0, z.hz - margin)
	return toWorld(z, math.clamp(lx, -mx, mx), math.clamp(lz, -mz, mz))
end

-- Distance from a point to the zone box (0 inside).
function Zones.distance(z: Zone, x: number, w: number): number
	local lx, lz = toLocal(z, x, w)
	local ox, oz = math.max(0, math.abs(lx) - z.hx), math.max(0, math.abs(lz) - z.hz)
	return math.sqrt(ox * ox + oz * oz)
end

function Zones.nearest(zones: { Zone }, x: number, w: number): (number, number)
	local best, bestD = 0, math.huge
	for i, z in zones do
		local d = Zones.distance(z, x, w)
		if d < bestD then
			best, bestD = i, d
		end
	end
	return best, bestD
end

function Zones.insideAny(zones: { Zone }, x: number, w: number, margin: number): boolean
	for _, z in zones do
		if Zones.contains(z, x, w, margin) then
			return true
		end
	end
	return false
end

-- Pull a point into the nearest zone (no-op if already inside one).
function Zones.clampToAny(zones: { Zone }, x: number, w: number, margin: number): (number, number)
	if Zones.insideAny(zones, x, w, margin) then
		return x, w
	end
	local i = Zones.nearest(zones, x, w)
	if i == 0 then
		return x, w
	end
	return Zones.clamp(zones[i], x, w, margin)
end

-- Uniform random point, zones weighted by floor area. Returns world x, y (within the zone's
-- height range), z. rng returns [0, 1).
function Zones.sample(zones: { Zone }, rng: () -> number, margin: number): (number, number, number)
	local total = 0
	for _, z in zones do
		total += z.hx * z.hz
	end
	local pick = rng() * total
	local chosen = zones[#zones]
	for _, z in zones do
		pick -= z.hx * z.hz
		if pick <= 0 then
			chosen = z
			break
		end
	end
	local mx, mz = math.max(0, chosen.hx - margin), math.max(0, chosen.hz - margin)
	local lx, lz = (rng() * 2 - 1) * mx, (rng() * 2 - 1) * mz
	local x, w = toWorld(chosen, lx, lz)
	local y = chosen.cy + (rng() * 2 - 1) * chosen.hy
	return x, y, w
end

-- First-tame spot: about `dist` studs from the player along the line to the zone, shifted `side`
-- studs sideways (so it is not dead ahead of the spawn), then pulled inside the zone's near part.
-- With a 6 stud zone 15 studs away this lands on the near edge, 10 to 12 studs from the player.
function Zones.firstTamePoint(z: Zone, px: number, pz: number, dist: number, side: number, loose: boolean?): (number, number)
	local dx, dz = z.cx - px, z.cz - pz
	local len = math.sqrt(dx * dx + dz * dz)
	if len < 1e-6 then
		return z.cx, z.cz
	end
	local ux, uz = dx / len, dz / len
	local x, w = px + ux * dist - uz * side, pz + uz * dist + ux * side
	if loose then
		return x, w -- the very first animal: in plain sight beside the player's body, then it walks into the zone
	end
	return Zones.clamp(z, x, w, 0.5)
end

-- Which sign of firstTamePoint's `side` moves further away from the straight line the player looks along (lx, lz).
function Zones.outward(z: Zone, px: number, pz: number, lx: number, lz: number): number
	local dx, dz = z.cx - px, z.cz - pz
	return if lx * dz - lz * dx >= 0 then 1 else -1
end

function Zones.floorY(z: Zone): number
	return z.cy - z.hy
end

function Zones.topY(z: Zone): number
	return z.cy + z.hy
end

return Zones
