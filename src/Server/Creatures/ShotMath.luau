--!strict
-- Shot validation maths. Pure: plain numbers in, no Vector3, so Lune can test it.

local ShotMath = {}

-- Generic cell rate algorithm: steady rate is 1/interval, with `tolerance` seconds of burst
-- allowance so network jitter never rejects an honest player. Returns ok and the new state.
function ShotMath.cooldownStep(tat: number, now: number, interval: number, tolerance: number): (boolean, number)
	if now < tat - tolerance then
		return false, tat
	end
	return true, math.max(tat, now) + interval
end

-- Blaster range with the Reach pet buff (+0.25 = +25%, DataService.getPetBuffs). The buff is clamped to
-- [0, cap] here as well, so a bad value from outside can never stretch the server's range check.
function ShotMath.effectiveRange(baseRange: number, reach: number, cap: number): number
	local r = if reach ~= reach then 0 else math.clamp(reach, 0, math.max(0, cap))
	return baseRange * (1 + r)
end

function ShotMath.intervalFor(fireRate: number): number
	return 1 / math.max(0.1, fireRate)
end

local function len(x: number, y: number, z: number): number
	return math.sqrt(x * x + y * y + z * z)
end
ShotMath.len = len

-- Angle in degrees between direction d and the vector from o to t. 0 if t is at o.
function ShotMath.angleDeg(dx: number, dy: number, dz: number, ox: number, oy: number, oz: number, tx: number, ty: number, tz: number): number
	local vx, vy, vz = tx - ox, ty - oy, tz - oz
	local lv, ld = len(vx, vy, vz), len(dx, dy, dz)
	if lv < 1e-4 or ld < 1e-4 then
		return 0
	end
	local c = (vx * dx + vy * dy + vz * dz) / (lv * ld)
	return math.deg(math.acos(math.clamp(c, -1, 1)))
end

export type ShotInput = {
	ox: number, oy: number, oz: number, -- claimed muzzle position
	rx: number, ry: number, rz: number, -- character root position
	dx: number, dy: number, dz: number, -- aim direction
	tx: number, ty: number, tz: number, -- target aim point
	radius: number, -- target body radius plus movement slack
	range: number, -- BlasterRange value
	coneDeg: number, -- 6
	maxOriginOffset: number, -- 12
	rangeSlack: number, -- small tolerance for latency
}

-- Returns nil when valid, otherwise a reason string. Line of sight is checked by the caller
-- (it needs a raycast); everything geometric lives here.
function ShotMath.validate(s: ShotInput): string?
	if len(s.dx, s.dy, s.dz) < 1e-3 then
		return "BadDirection"
	end
	if len(s.ox - s.rx, s.oy - s.ry, s.oz - s.rz) > s.maxOriginOffset then
		return "OriginTooFar"
	end
	local dist = len(s.tx - s.ox, s.ty - s.oy, s.tz - s.oz)
	if dist - s.radius > s.range + s.rangeSlack then
		return "OutOfRange"
	end
	-- the cone widens for big or close targets: it is never tighter than the target's own body
	local cone = s.coneDeg
	if dist > 1e-3 then
		cone = math.max(cone, math.deg(math.atan(s.radius / dist)))
	end
	if ShotMath.angleDeg(s.dx, s.dy, s.dz, s.ox, s.oy, s.oz, s.tx, s.ty, s.tz) > cone then
		return "OffAim"
	end
	return nil
end

-- Paint fraction added per hit. hitsToTame is at PaintStrength 1; a higher value divides it.
function ShotMath.paintPerHit(paintStrength: number, hitsToTame: number, hitsMultiplier: number): number
	return math.max(0.0001, paintStrength) / math.max(0.0001, hitsToTame * hitsMultiplier)
end

-- Returns the new paint (0..1) and whether the creature is now fully painted.
function ShotMath.applyPaint(paint: number, perHit: number): (number, boolean)
	local p = math.min(1, paint + perHit)
	return p, p >= 1 - 1e-6
end

-- Player with the most paint on the creature; ties go to the lower userId. 0 if none.
function ShotMath.topPainter(painters: { [number]: number }): number
	local best, bestAmount = 0, 0
	for userId, amount in painters do
		if amount > bestAmount or (amount == bestAmount and best ~= 0 and userId < best) then
			best, bestAmount = userId, amount
		end
	end
	return best
end

return ShotMath
