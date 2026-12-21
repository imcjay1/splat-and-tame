--!strict
-- Pen creature wandering, on the XZ plane. Pure: no requires, no Roblox globals.
-- A pen creature idles, sometimes turns on the spot, then walks to a nearby point inside the pen,
-- and turns to face a look target (the player, or a new arrival) when it is given one. Walking is
-- always along the way it faces (no sliding, no moonwalking) and steers round other bodies.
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
	side: number, -- which way it last went round an obstacle (1 or -1), so it does not dither
}

-- Something a walker must not walk into: another pet, or a plinth. A plinth carries its owner's id negated.
export type Body = { id: number, x: number, z: number, r: number }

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

function PenWander.toLocal(r: Rect, x: number, z: number): (number, number)
	local dx, dz = x - r.cx, z - r.cz
	return dx * r.cos - dz * r.sin, dx * r.sin + dz * r.cos
end

function PenWander.toWorld(r: Rect, lx: number, lz: number): (number, number)
	return r.cx + lx * r.cos + lz * r.sin, r.cz - lx * r.sin + lz * r.cos
end

-- Nearest point inside the rectangle shrunk by margin (never past the centre line).
function PenWander.clamp(r: Rect, x: number, z: number, margin: number): (number, number)
	local lx, lz = PenWander.toLocal(r, x, z)
	local mx, mz = math.max(0, r.hx - margin), math.max(0, r.hz - margin)
	return PenWander.toWorld(r, math.clamp(lx, -mx, mx), math.clamp(lz, -mz, mz))
end

function PenWander.contains(r: Rect, x: number, z: number, margin: number): boolean
	local lx, lz = PenWander.toLocal(r, x, z)
	return math.abs(lx) <= math.max(0, r.hx - margin) + 1e-6 and math.abs(lz) <= math.max(0, r.hz - margin) + 1e-6
end

function PenWander.randomPoint(r: Rect, margin: number, rand: () -> number): (number, number)
	local mx, mz = math.max(0, r.hx - margin), math.max(0, r.hz - margin)
	return PenWander.toWorld(r, (rand() * 2 - 1) * mx, (rand() * 2 - 1) * mz)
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

------------------------------------------------------------------------ walking
-- True when moving from (x0, z0) to (x1, z1) stays clear of every other body. A pet already too close (a new
-- layout can do that) may still move as long as it does not close in further, so nothing gets wedged.
function PenWander.clear(bodies: { Body }, selfId: number, radius: number, x0: number, z0: number, x1: number, z1: number): boolean
	for _, b in bodies do
		if b.id ~= selfId and b.id ~= -selfId then
			local need = radius + b.r
			local ax, az = x1 - b.x, z1 - b.z
			local d1 = ax * ax + az * az
			local bx, bz = x0 - b.x, z0 - b.z
			if d1 < need * need and d1 < bx * bx + bz * bz - 1e-9 then
				return false
			end
		end
	end
	return true
end

local DETOURS = { 0, 0.7, -0.7, 1.4, -1.4, 2.1, -2.1 }

-- One step towards (tx, tz): turn first, then move along the heading only. Returns the distance moved, whether it
-- has arrived, and whether something (wall or body) is in the way.
function PenWander.walk(s: State, dt: number, tx: number, tz: number, speed: number, turnRate: number, r: Rect, margin: number, arrive: number, bodies: { Body }?, selfId: number?, radius: number?): (number, boolean, boolean)
	local dx, dz = tx - s.x, tz - s.z
	local dist = math.sqrt(dx * dx + dz * dz)
	if dist <= arrive then
		return 0, true, false
	end
	local want = PenWander.yawTo(dx, dz)
	local id, body = selfId or 0, radius or 0
	-- a pet that starts outside (bigger after a relayout) must be allowed to walk back in
	local inside = PenWander.contains(r, s.x, s.z, margin)
	local probe = math.min(dist, math.max(1.5, speed * 0.6))
	local near = math.min(probe, speed * dt)
	local chosen: number? = nil
	for _, off in DETOURS do
		local h = want + off * s.side
		local fx, fz = -math.sin(h), -math.cos(h)
		local px, pz = s.x + fx * probe, s.z + fz * probe
		-- the very next step must be clear too: a long probe can pass a tangent that a short step would cut into
		if (not inside or PenWander.contains(r, px, pz, margin))
			and (bodies == nil or (PenWander.clear(bodies, id, body, s.x, s.z, px, pz)
				and PenWander.clear(bodies, id, body, s.x, s.z, s.x + fx * near, s.z + fz * near))) then
			chosen = h
			if off < 0 then
				s.side = -s.side
			end
			break
		end
	end
	if chosen == nil then
		s.yaw = PenWander.turnToward(s.yaw, want, turnRate * dt)
		return 0, false, true
	end
	s.yaw = PenWander.turnToward(s.yaw, chosen, turnRate * dt)
	-- tighter alignment close to the target, so it cannot circle it for ever
	local limit = if dist < 1.5 then 0.25 else 0.6
	if math.abs(PenWander.angleDiff(s.yaw, chosen)) > limit then
		return 0, false, false
	end
	local step = math.min(dist, speed * dt)
	local nx, nz = s.x - math.sin(s.yaw) * step, s.z - math.cos(s.yaw) * step
	if inside and not PenWander.contains(r, nx, nz, margin) then
		return 0, false, true
	end
	if bodies and not PenWander.clear(bodies, id, body, s.x, s.z, nx, nz) then
		return 0, false, true
	end
	s.x, s.z = nx, nz
	return step, false, false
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
		side = 1,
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

	local moved, arrived, blocked = PenWander.walk(s, dt, s.tx, s.tz, p.speed, p.turnRate, r, p.margin, p.arriveDist)
	if arrived or blocked then
		startIdle(s, p, rand)
	end
	return moved
end

return PenWander
