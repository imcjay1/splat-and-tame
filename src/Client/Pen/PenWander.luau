--!strict
-- Pen creature wandering, on the XZ plane. Pure: no requires, no Roblox globals.
-- A pen creature idles, sometimes turns on the spot, then walks to a nearby point inside the pen,
-- and turns to face a look target (the player, or a new arrival) when it is given one.
--
-- Yaw convention matches CFrame.Angles(0, yaw, 0): it looks along (-sin yaw, -cos yaw), the same as
-- the server's Steering. Pen rectangles use the Zones convention: local (lx, lz) -> world
-- (lx*cos + lz*sin, -lx*sin + lz*cos).

local PenWander = {}

local TWO_PI = math.pi * 2

export type Rect = { cx: number, cz: number, hx: number, hz: number, cos: number, sin: number }

export type Params = {
	margin: number, -- creature radius plus a little, so the body stays on the floor
	speed: number, -- studs per second while walking
	turnRate: number, -- radians per second
	minStep: number, -- shortest walk
	maxStep: number, -- longest walk
	idleMin: number,
	idleMax: number,
	arriveDist: number,
}

export type State = {
	x: number,
	z: number,
	yaw: number,
	mode: string, -- "Idle" | "Walk"
	wait: number, -- idle seconds left
	tx: number,
	tz: number,
	faceYaw: number, -- where an idle creature wants to face when it has no look target
}

PenWander.DEFAULT_PARAMS = {
	margin = 1.5,
	speed = 2.2,
	turnRate = 3.2,
	minStep = 2.5,
	maxStep = 8,
	idleMin = 1.5,
	idleMax = 5,
	arriveDist = 0.35,
} :: Params

function PenWander.params(margin: number, speed: number?): Params
	local d = PenWander.DEFAULT_PARAMS
	return {
		margin = margin,
		speed = speed or d.speed,
		turnRate = d.turnRate,
		minStep = d.minStep,
		maxStep = d.maxStep,
		idleMin = d.idleMin,
		idleMax = d.idleMax,
		arriveDist = d.arriveDist,
	}
end

------------------------------------------------------------------------ geometry
function PenWander.rect(cx: number, cz: number, sx: number, sz: number, yaw: number): Rect
	return { cx = cx, cz = cz, hx = sx * 0.5, hz = sz * 0.5, cos = math.cos(yaw), sin = math.sin(yaw) }
end

local function toLocal(r: Rect, x: number, z: number): (number, number)
	local dx, dz = x - r.cx, z - r.cz
	return dx * r.cos - dz * r.sin, dx * r.sin + dz * r.cos
end

local function toWorld(r: Rect, lx: number, lz: number): (number, number)
	return r.cx + lx * r.cos + lz * r.sin, r.cz - lx * r.sin + lz * r.cos
end

-- Nearest point inside the rectangle shrunk by margin (never past the centre line).
function PenWander.clamp(r: Rect, x: number, z: number, margin: number): (number, number)
	local lx, lz = toLocal(r, x, z)
	local mx, mz = math.max(0, r.hx - margin), math.max(0, r.hz - margin)
	return toWorld(r, math.clamp(lx, -mx, mx), math.clamp(lz, -mz, mz))
end

function PenWander.contains(r: Rect, x: number, z: number, margin: number): boolean
	local lx, lz = toLocal(r, x, z)
	return math.abs(lx) <= math.max(0, r.hx - margin) + 1e-6 and math.abs(lz) <= math.max(0, r.hz - margin) + 1e-6
end

function PenWander.randomPoint(r: Rect, margin: number, rand: () -> number): (number, number)
	local mx, mz = math.max(0, r.hx - margin), math.max(0, r.hz - margin)
	return toWorld(r, (rand() * 2 - 1) * mx, (rand() * 2 - 1) * mz)
end

-- A walk target between minStep and maxStep from (x, z) and inside the rectangle. Tries a few
-- headings (a wall clamp can shorten a step to nothing), then falls back to any point in the pen.
function PenWander.pickTarget(r: Rect, x: number, z: number, margin: number, minStep: number, maxStep: number, rand: () -> number): (number, number)
	for _ = 1, 5 do
		local heading = rand() * TWO_PI
		local d = minStep + rand() * math.max(0, maxStep - minStep)
		local px, pz = PenWander.clamp(r, x + math.cos(heading) * d, z + math.sin(heading) * d, margin)
		local ddx, ddz = px - x, pz - z
		if math.sqrt(ddx * ddx + ddz * ddz) >= minStep * 0.6 then
			return px, pz
		end
	end
	return PenWander.randomPoint(r, margin, rand)
end

------------------------------------------------------------------------ angles
-- Signed shortest turn from a to b, in [-pi, pi].
function PenWander.angleDiff(a: number, b: number): number
	local d = (b - a) % TWO_PI
	if d > math.pi then
		d -= TWO_PI
	end
	return d
end

-- Yaw (CFrame.Angles(0, yaw, 0) convention) that faces the direction (dx, dz).
function PenWander.yawTo(dx: number, dz: number): number
	return math.atan2(-dx, -dz)
end

-- Turns yaw towards target by at most maxStep radians.
function PenWander.turnToward(yaw: number, target: number, maxStep: number): number
	local d = PenWander.angleDiff(yaw, target)
	if math.abs(d) <= maxStep then
		return target
	end
	return yaw + (if d > 0 then maxStep else -maxStep)
end

-- Look-at with hysteresis: start looking inside `enter`, keep looking until `leave`, so a player
-- standing on the edge does not make the creature flicker between facing and wandering.
function PenWander.wantsLook(dist: number, wasLooking: boolean, enter: number, leave: number): boolean
	if wasLooking then
		return dist <= leave
	end
	return dist <= enter
end

------------------------------------------------------------------------ state machine
function PenWander.new(x: number, z: number, yaw: number, rand: () -> number, p: Params): State
	return {
		x = x,
		z = z,
		yaw = yaw,
		mode = "Idle",
		wait = p.idleMin + rand() * (p.idleMax - p.idleMin) * 0.5,
		tx = x,
		tz = z,
		faceYaw = yaw,
	}
end

local function startIdle(s: State, p: Params, rand: () -> number)
	s.mode = "Idle"
	s.wait = p.idleMin + rand() * (p.idleMax - p.idleMin)
	-- half the idles end in a small turn on the spot
	s.faceYaw = if rand() < 0.5 then s.yaw + (rand() - 0.5) * 2.2 else s.yaw
end

-- Advances one creature. lookX/lookZ, when given, is a point to face; a creature that is looking
-- stays put (it never walks away from the player it is watching). Returns the distance moved.
function PenWander.step(s: State, dt: number, p: Params, r: Rect, rand: () -> number, lookX: number?, lookZ: number?): number
	local turn = p.turnRate * dt
	if lookX ~= nil and lookZ ~= nil then
		local dx, dz = lookX - s.x, lookZ - s.z
		if dx * dx + dz * dz > 0.01 then
			s.yaw = PenWander.turnToward(s.yaw, PenWander.yawTo(dx, dz), turn * 1.6)
		end
		if s.mode == "Walk" then
			startIdle(s, p, rand)
		end
		s.wait = math.max(s.wait, 0.5)
		return 0
	end

	if s.mode == "Idle" then
		s.yaw = PenWander.turnToward(s.yaw, s.faceYaw, turn * 0.6)
		s.wait -= dt
		if s.wait <= 0 then
			s.tx, s.tz = PenWander.pickTarget(r, s.x, s.z, p.margin, p.minStep, p.maxStep, rand)
			s.mode = "Walk"
		end
		return 0
	end

	-- Walk: turn first, then go; a big heading error means a pivot on the spot
	local dx, dz = s.tx - s.x, s.tz - s.z
	local dist = math.sqrt(dx * dx + dz * dz)
	if dist <= p.arriveDist then
		startIdle(s, p, rand)
		return 0
	end
	local want = PenWander.yawTo(dx, dz)
	s.yaw = PenWander.turnToward(s.yaw, want, turn)
	if math.abs(PenWander.angleDiff(s.yaw, want)) > 0.7 then
		return 0
	end
	local step = math.min(dist, p.speed * dt)
	local nx, nz = PenWander.clamp(r, s.x + dx / dist * step, s.z + dz / dist * step, p.margin)
	local mx, mz = nx - s.x, nz - s.z
	s.x, s.z = nx, nz
	return math.sqrt(mx * mx + mz * mz)
end

return PenWander
