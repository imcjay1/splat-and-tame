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

-- Radius margin: the camera is a sphere, not a point, so a single ray lets it clip a rock beside the ray (the Secret
-- reveal on Thunderhead jammed against the wall, QA 11 Dec retest 2 issue 7). Cinematics casts one ray per offset and
-- keeps the shortest hit. Offsets are in units of the margin along the ray's right and up axes.
CameraRig.RADIUS = 1.2
CameraRig.RAY_OFFSETS = { { 0, 0 }, { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

-- Alternative orbit angles tried when the wanted one is cramped, in radians from the wanted yaw. Nearest first.
CameraRig.YAW_DELTAS = { 0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, math.pi }

export type Candidate = { delta: number, len: number, wantLen: number, blocked: boolean, occluded: boolean?, lift: number? }

-- Pass 11 QA1 (the jackpot ended inside a bush, screen flat green): heights tried above the wanted one, in studs, when
-- every yaw at the wanted height is occluded. A candidate is occluded when the camera spot sits inside scenery or the
-- line from the camera back to the subject hits something first (a ray that STARTS inside a bush never sees it, so the
-- old look-to-camera cast alone missed bushes round the subject).
CameraRig.LIFTS = { 0, 4, 8, 14 }

-- True when the reverse cast (camera spot to look point) hit solid scenery before `share` of the way.
function CameraRig.occluded(reverseHit: number?, wantLen: number, inside: boolean?, share: number?): boolean
	if inside then
		return true
	end
	return reverseHit ~= nil and reverseHit < wantLen * (share or 0.9)
end

-- Higher is clearer: the share of the wanted distance that survives the pull-in, minus a small cost for turning away
-- from the wanted angle, with a heavy penalty for a spot that is still blocked at the floor.
function CameraRig.score(c: Candidate): number
	local s = c.len / math.max(c.wantLen, 0.001) - 0.04 * math.abs(c.delta)
	if c.blocked then
		s -= 1
	end
	if c.occluded then
		s -= 2
	end
	s -= 0.03 * (c.lift or 0)
	return s
end

-- Picks the clearest (yaw delta, lift) pair. The current pair is kept unless another beats it by more than `margin`.
function CameraRig.pickView(cands: { Candidate }, curDelta: number, curLift: number, margin: number?): (number, number)
	local bestD, bestL, bestScore = curDelta, curLift, -math.huge
	local curScore = -math.huge
	for _, c in cands do
		local sc = CameraRig.score(c)
		if c.delta == curDelta and (c.lift or 0) == curLift then
			curScore = sc
		end
		if sc > bestScore + 1e-9 then
			bestD, bestL, bestScore = c.delta, c.lift or 0, sc
		end
	end
	if curScore > -math.huge and bestScore - curScore <= (margin or 0.08) then
		return curDelta, curLift
	end
	return bestD, bestL
end

-- Picks the yaw delta with the clearest view. `current` is the delta in use now: it is kept unless another one beats
-- it by more than `margin`, so the camera does not flip between near-equal angles every few frames.
function CameraRig.pickYaw(cands: { Candidate }, current: number, margin: number?): number
	local best, bestScore = current, -math.huge
	local curScore = -math.huge
	for _, c in cands do
		local sc = CameraRig.score(c)
		if c.delta == current then
			curScore = sc
		end
		if sc > bestScore + 1e-9 then
			best, bestScore = c.delta, sc
		end
	end
	if curScore > -math.huge and bestScore - curScore <= (margin or 0.08) then
		return current
	end
	return best
end

-- Horizontal offset of the camera from the pivot for a yaw and radius (Roblox: yaw 0 looks down -Z from +Z).
function CameraRig.orbitOffset(yaw: number, radius: number): (number, number)
	return math.sin(yaw) * radius, math.cos(yaw) * radius
end

return CameraRig
