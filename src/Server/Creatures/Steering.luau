--!strict
-- Wander and flee steering on the XZ plane. Pure and allocation-free per step: the runtime
-- owns one State per creature and one reusable threats array.

local Steering = {}

export type State = {
	x: number,
	z: number,
	y: number, -- only used by Fly creatures (target height tracking is done by the runtime)
	ty: number,
	yaw: number,
	tx: number,
	tz: number,
	mode: string, -- "Idle" | "Wander" | "Flee"
	wait: number,
}

export type Params = {
	walkSpeed: number,
	fleeSpeed: number,
	fleeRadius: number,
	margin: number, -- keep this far inside the zone edge
	turnRate: number, -- radians per second
}

export type Threat = { x: number, z: number }

function Steering.newState(x: number, y: number, z: number, yaw: number): Steering.State
	return { x = x, z = z, y = y, ty = y, yaw = yaw, tx = x, tz = z, mode = "Idle", wait = 0 }
end

local TWO_PI = math.pi * 2

function Steering.angleLerp(a: number, b: number, maxStep: number): number
	local diff = ((b - a + math.pi) % TWO_PI) - math.pi
	return a + math.clamp(diff, -maxStep, maxStep)
end

-- Unit vector pointing away from the threats inside radius, weighted by closeness.
-- Returns 0, 0 when nothing is in range.
function Steering.fleeVector(x: number, z: number, threats: { Threat }, n: number, radius: number, rng: () -> number): (number, number)
	local vx, vz = 0, 0
	for i = 1, n do
		local t = threats[i]
		local dx, dz = x - t.x, z - t.z
		local d2 = dx * dx + dz * dz
		if d2 < radius * radius then
			if d2 < 1e-4 then
				local a = rng() * TWO_PI
				dx, dz, d2 = math.cos(a), math.sin(a), 1
			end
			local w = 1 / d2
			vx += dx * w
			vz += dz * w
		end
	end
	local l = math.sqrt(vx * vx + vz * vz)
	if l < 1e-9 then
		return 0, 0
	end
	return vx / l, vz / l
end

local function face(st: State, dx: number, dz: number, dt: number, turnRate: number)
	-- CFrame.Angles(0, yaw, 0) looks along (-sin yaw, -cos yaw)
	local target = math.atan2(-dx, -dz)
	st.yaw = Steering.angleLerp(st.yaw, target, turnRate * dt)
end

-- Advances one creature by dt. Returns true if it moved.
function Steering.step(st: State, dt: number, p: Params, threats: { Threat }, n: number, zones: { any }, rng: () -> number, zonesApi: any): boolean
	local Z = zonesApi
	local margin = p.margin
	local moved = false

	local fx, fz = 0, 0
	if n > 0 and p.fleeRadius > 0 and p.fleeSpeed > 0 then
		fx, fz = Steering.fleeVector(st.x, st.z, threats, n, p.fleeRadius, rng)
	end

	if fx ~= 0 or fz ~= 0 then
		st.mode = "Flee"
		local step = p.fleeSpeed * dt
		local nx, nz = st.x + fx * step, st.z + fz * step
		if not Z.insideAny(zones, nx, nz, margin) then
			-- hit the edge: try sliding along it (either perpendicular), keep the one that stays in
			local ax, az = st.x - fz * step, st.z + fx * step
			local bx, bz = st.x + fz * step, st.z - fx * step
			local aIn, bIn = Z.insideAny(zones, ax, az, margin), Z.insideAny(zones, bx, bz, margin)
			if aIn and (not bIn or rng() < 0.5) then
				nx, nz = ax, az
			elseif bIn then
				nx, nz = bx, bz
			else
				nx, nz = Z.clampToAny(zones, nx, nz, margin)
			end
		end
		local mdx, mdz = nx - st.x, nz - st.z
		if mdx ~= 0 or mdz ~= 0 then
			face(st, mdx, mdz, dt, p.turnRate * 2)
			moved = true
		end
		st.x, st.z = nx, nz
		st.wait = 0
		return moved
	end

	if st.mode == "Flee" then
		st.mode = "Idle"
		st.wait = 0.4 + rng() * 0.6
	end

	if st.mode == "Idle" then
		st.wait -= dt
		if st.wait <= 0 then
			local wx, wy, wz = Z.sample(zones, rng, margin)
			st.tx, st.ty, st.tz = wx, wy, wz
			st.mode = "Wander"
		end
		return false
	end

	-- Wander
	local dx, dz = st.tx - st.x, st.tz - st.z
	local d = math.sqrt(dx * dx + dz * dz)
	local step = p.walkSpeed * dt
	if d <= step + 1e-6 then
		st.x, st.z = st.tx, st.tz
		st.mode = "Idle"
		st.wait = 1 + rng() * 3
		return d > 1e-6
	end
	st.x += dx / d * step
	st.z += dz / d * step
	face(st, dx, dz, dt, p.turnRate)
	moved = true
	return moved
end

return Steering
