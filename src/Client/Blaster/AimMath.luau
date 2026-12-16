--!strict
-- Pure aim maths for high targets (pass 10, cam-aim1). Cameron on tablet and phone had to swing the camera under the
-- ground to shoot Alphas and creatures flying overhead. Aim comes from the crosshair ray (camera centre), a cone
-- assist on touch and gamepad snaps to the nearest airborne target within ~12 degrees (Alphas first), and the
-- camera's look target rises while something is overhead so the camera stays above ground. Lune-tested in
-- tests/combat_aim_high.spec.luau. No requires, no Roblox globals.

local AimMath = {}

AimMath.CONE_DEG = 12 -- touch and gamepad assist cone around the crosshair ray
AimMath.MOUSE_CONE_DEG = 3 -- PC: a very light assist only
AimMath.BOSS_BIAS_DEG = 6 -- an Alpha counts this many degrees closer than it is
AimMath.MAX_PITCH_DEG = 80 -- the camera may look this far up
AimMath.LIFT_STUDS = 3 -- look-target lift while an airborne target is near
AimMath.AIRBORNE_STUDS = 6 -- a target this far above the player counts as airborne

local function len(x: number, y: number, z: number): number
	return math.sqrt(x * x + y * y + z * z)
end

-- Angle in degrees between the ray direction (dx,dy,dz) and the line from the ray origin to the target.
function AimMath.angleTo(ox: number, oy: number, oz: number, dx: number, dy: number, dz: number, tx: number, ty: number, tz: number): number
	local vx, vy, vz = tx - ox, ty - oy, tz - oz
	local a, b = len(vx, vy, vz), len(dx, dy, dz)
	if a < 1e-6 or b < 1e-6 then
		return 180
	end
	local c = math.clamp((vx * dx + vy * dy + vz * dz) / (a * b), -1, 1)
	return math.deg(math.acos(c))
end

export type ConeCand = { uid: string, angle: number, boss: boolean, dist: number }

-- Nearest candidate inside the cone; Alphas are preferred by BOSS_BIAS_DEG. Nothing outside the cone is picked.
function AimMath.pickCone(cands: { ConeCand }, coneDeg: number, bossBias: number?): ConeCand?
	local bias = bossBias or AimMath.BOSS_BIAS_DEG
	local best: ConeCand? = nil
	local bestScore = math.huge
	for _, c in cands do
		if c.angle <= coneDeg then
			local score = c.angle - (if c.boss then bias else 0) + c.dist * 1e-4
			if score < bestScore then
				best, bestScore = c, score
			end
		end
	end
	return best
end

-- Camera pitch (degrees up) needed to look from the eye at a target.
function AimMath.pitchTo(ex: number, ey: number, ez: number, tx: number, ty: number, tz: number): number
	local h = math.sqrt((tx - ex) ^ 2 + (tz - ez) ^ 2)
	return math.deg(math.atan2(ty - ey, h))
end

-- Camera position orbiting a focus at `dist` studs, pitched `pitchDeg` up (looking up puts the camera below
-- the focus). Returns the camera's height.
function AimMath.cameraHeight(focusY: number, dist: number, pitchDeg: number): number
	local p = math.clamp(pitchDeg, -AimMath.MAX_PITCH_DEG, AimMath.MAX_PITCH_DEG)
	return focusY - dist * math.sin(math.rad(p))
end

-- Lowest look-target lift that keeps the camera at least `clearance` above the ground at this pitch.
function AimMath.liftFor(groundY: number, focusY: number, dist: number, pitchDeg: number, clearance: number): number
	local camY = AimMath.cameraHeight(focusY, dist, pitchDeg)
	return math.max(0, groundY + clearance - camY)
end

-- Is a target within shot reach: 3D distance minus its body radius against range (as the server checks).
function AimMath.inReach(ox: number, oy: number, oz: number, tx: number, ty: number, tz: number, radius: number, range: number): boolean
	return len(tx - ox, ty - oy, tz - oz) - radius <= range
end

function AimMath.isAirborne(playerY: number, targetY: number): boolean
	return targetY - playerY >= AimMath.AIRBORNE_STUDS
end

return AimMath
