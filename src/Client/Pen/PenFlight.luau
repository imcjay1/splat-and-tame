--!strict
-- Flight paths for pen pets with wings (or that float). Pure: no requires, no Roblox globals.
-- Everything is in the pen's own frame: x across, z along, h above the floor. The runtime turns it into world
-- space, so a turned pen needs no maths here.
--
-- A pet never follows its path directly: it chases a point on it (or its perch) at a limited speed, which is
-- what makes take-off, landing and swoops smooth without a curve for each.

local PenFlight = {}

local TWO_PI = math.pi * 2

export type Path = {
	cx: number,
	cz: number,
	ax: number, -- half width of the figure
	az: number, -- half depth
	eight: boolean, -- figure of eight, otherwise an oval
	dir: number, -- 1 or -1
	height: number,
	wave: number, -- how far it rises and falls along the way
	speed: number, -- studs per second
}

PenFlight.SWOOP_TIME = 2.6
PenFlight.LOW = 1.2 -- a swoop never goes below this

-- halfX, halfZ: the pen. margin: the pet's radius, so wings stay inside the fence. reach (0..1) is how much of
-- the pen it uses; around cx, cz (nil = anywhere the figure fits).
function PenFlight.plan(halfX: number, halfZ: number, margin: number, height: number, speed: number, reach: number, cx: number?, cz: number?, rand: () -> number): Path
	local roomX, roomZ = math.max(0, halfX - margin), math.max(0, halfZ - margin)
	local ax = roomX * reach * (0.7 + 0.3 * rand())
	local az = roomZ * reach * (0.7 + 0.3 * rand())
	local freeX, freeZ = roomX - ax, roomZ - az
	local x = if cx then math.clamp(cx, -freeX, freeX) else (rand() * 2 - 1) * freeX
	local z = if cz then math.clamp(cz, -freeZ, freeZ) else (rand() * 2 - 1) * freeZ
	return {
		cx = x,
		cz = z,
		ax = ax,
		az = az,
		eight = rand() < 0.5,
		dir = if rand() < 0.5 then -1 else 1,
		height = height,
		wave = 0.5 + rand() * 0.7,
		speed = speed,
	}
end

function PenFlight.point(p: Path, theta: number): (number, number, number)
	local t = theta * p.dir
	local x = p.cx + p.ax * math.sin(t)
	local z = p.cz + if p.eight then p.az * math.sin(t * 2) * 0.8 else p.az * math.cos(t)
	return x, z, p.height + p.wave * math.sin(theta * 3)
end

-- Moves theta on so that the path point travels about `dist` studs, whatever the size of the figure.
function PenFlight.advance(p: Path, theta: number, dist: number): number
	local x0, z0 = PenFlight.point(p, theta)
	local x1, z1 = PenFlight.point(p, theta + 0.01)
	local dx, dz = x1 - x0, z1 - z0
	local perRadian = math.sqrt(dx * dx + dz * dz) / 0.01
	-- the floor on the rate stops a tiny figure (a big pet in a small pen) from spinning
	return (theta + dist / math.max(3, perRadian)) % (TWO_PI * 2)
end

-- Height during a swoop, u in 0..1: down to near the floor and back up.
function PenFlight.swoop(height: number, u: number): number
	if u <= 0 or u >= 1 then
		return height
	end
	local s = math.sin(u * math.pi)
	return height - math.max(0, height - PenFlight.LOW) * s * s
end

-- One step from (x, h, z) towards the target. Level and vertical speed are limited separately, so a pet taking
-- off climbs at once while it is still turning (ahead, 0..1, slows the level part until it faces the way).
function PenFlight.chase(x: number, h: number, z: number, tx: number, th: number, tz: number, dt: number, speed: number, ahead: number): (number, number, number)
	local dx, dz = tx - x, tz - z
	local d = math.sqrt(dx * dx + dz * dz)
	local step = math.min(d, speed * dt * math.clamp(ahead, 0.15, 1))
	if d > 1e-6 then
		x += dx / d * step
		z += dz / d * step
	end
	local climb = speed * 0.8 * dt
	h += math.clamp(th - h, -climb, climb)
	return x, h, z
end

-- Lean into a turn (positive yaw rate is a left turn, positive roll drops the left wing).
function PenFlight.bank(yawRate: number): number
	return math.clamp(yawRate * 0.22, -0.5, 0.5)
end

-- Nose up when climbing, down when diving.
function PenFlight.pitch(climbRate: number): number
	return math.clamp(climbRate * 0.07, -0.35, 0.35)
end

return PenFlight

