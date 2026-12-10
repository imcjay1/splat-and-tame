--!strict
-- Pure maths for the reveal camera: how far from the creature the orbit sits, and how the camera backs off when
-- scenery is in the way. No Roblox types, so Lune tests it. Cinematics does the raycasts and feeds the hit distance in.
--
-- The rules (QA test 2 issue 6, spec 5.2):
--  * the orbit radius scales with the model's bounding size, so a 1-stud Puff Bun and a 13-stud Tempest Whale both fit;
--  * the camera is never inside the creature (a floor derived from its bounding radius) and never closer than 4 studs;
--  * a wall between the look point and the wanted camera spot pulls the camera in to 1.5 studs before the hit;
--  * if even that is closer than the floor, the caller keeps the opening yaw and lifts the camera by 4 studs.

local CameraRig = {}

CameraRig.MIN_CLEAR = 4 -- studs, never closer than this to the look point
CameraRig.PULL_BACK = 1.5 -- studs kept between the camera and a wall
CameraRig.RAISE = 4 -- studs added when the pulled-in spot is still blocked
CameraRig.BODY_MARGIN = 1.2 -- the camera stays this many bounding radii from the pivot

-- Half the box diagonal: the radius of a sphere that holds the whole model.
function CameraRig.boundingRadius(sx: number, sy: number, sz: number): number
	return 0.5 * math.sqrt(sx * sx + sy * sy + sz * sz)
end

-- Distance that frames the creature at dolly 1. style = CinematicStyle.camera (minDistance, distanceScale, maxDistance).
function CameraRig.frameDistance(extent: number, style: { minDistance: number, distanceScale: number, maxDistance: number }): number
	return math.clamp(math.max(style.minDistance, extent * style.distanceScale), style.minDistance, style.maxDistance)
end

-- The closest the camera may get to the look point for a model of this bounding radius.
function CameraRig.floorFor(boundRadius: number): number
	return math.max(CameraRig.MIN_CLEAR, boundRadius * CameraRig.BODY_MARGIN + 1.5)
end

-- Orbit radius for a model of size (sx, sy, sz) at a dolly multiplier. Never below the floor.
function CameraRig.distance(sx: number, sy: number, sz: number, dolly: number, style: { minDistance: number, distanceScale: number, maxDistance: number }): number
	local extent = math.max(sx, sy, sz, 0.5)
	local want = CameraRig.frameDistance(extent, style) * dolly
	return math.max(want, CameraRig.floorFor(CameraRig.boundingRadius(sx, sy, sz)))
end

-- Framing size: the revealed creature's own bounding box when we have it, else the last-seen snapshot (which may be
-- a different, smaller creature that the reveal replaced). Zero or missing sizes fall back to the snapshot.
function CameraRig.revealedSize(snapX: number, snapY: number, snapZ: number, revX: number?, revY: number?, revZ: number?): (number, number, number)
	if revX and revY and revZ and revX > 0 and revY > 0 and revZ > 0 then
		return revX, revY, revZ
	end
	return snapX, snapY, snapZ
end

-- wantedLen: length of the ray from the look point to the wanted camera spot. hitLen: distance to the first solid
-- hit along it, or nil. Returns the length to use and whether the pulled-in spot fell below `floor` (blocked).
function CameraRig.pullIn(wantedLen: number, hitLen: number?, floor: number?): (number, boolean)
	local minLen = math.max(floor or CameraRig.MIN_CLEAR, CameraRig.MIN_CLEAR)
	if hitLen == nil or hitLen >= wantedLen then
		return wantedLen, false
	end
	local len = hitLen - CameraRig.PULL_BACK
	if len < minLen then
		return minLen, true
	end
	return len, false
end

-- Pulling in is instant (never show a wall for a frame); backing out is eased so the camera does not pop.
function CameraRig.smooth(prev: number?, target: number, dt: number): number
	if prev == nil or target <= prev then
		return target
	end
	return prev + (target - prev) * math.clamp(dt * 5, 0, 1)
end

-- Horizontal offset of the camera from the pivot for a yaw and radius (Roblox: yaw 0 looks down -Z from +Z).
function CameraRig.orbitOffset(yaw: number, radius: number): (number, number)
	return math.sin(yaw) * radius, math.cos(yaw) * radius
end

return CameraRig
