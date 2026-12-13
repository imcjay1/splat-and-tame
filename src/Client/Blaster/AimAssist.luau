--!strict
-- Client aim assist and fire timing. Pure: screen positions arrive as plain numbers.

local AimAssist = {}

export type Candidate = { uid: string, sx: number, sy: number, dist: number }

-- Soft lock: the candidate whose screen position is nearest the aim point, inside `radius` pixels.
-- Closer creatures win near-ties, and the current target is sticky (it keeps the lock out to
-- radius * stickiness and gets a score discount), so the lock does not flicker between two creatures.
-- Range with the Reach pet buff; the same formula as the server's ShotMath.effectiveRange (a test pins
-- them together) so the client never aims at something the server will refuse.
function AimAssist.reachRange(baseRange: number, reach: number, cap: number): number
	local r = if reach ~= reach then 0 else math.clamp(reach, 0, math.max(0, cap))
	return baseRange * (1 + r)
end

function AimAssist.pick(cands: { Candidate }, ax: number, ay: number, radius: number, currentUid: string?, stickiness: number): Candidate?
	local best: Candidate? = nil
	local bestScore = math.huge
	for _, c in cands do
		local dx, dy = c.sx - ax, c.sy - ay
		local sd = math.sqrt(dx * dx + dy * dy)
		local isCurrent = currentUid ~= nil and c.uid == currentUid
		local limit = if isCurrent then radius * stickiness else radius
		if sd <= limit then
			local score = sd + c.dist * 0.15
			if isCurrent then
				score *= 0.5
			end
			if score < bestScore then
				best, bestScore = c, score
			end
		end
	end
	return best
end

-- Pixel radius for a given input device. Touch is the most forgiving.
function AimAssist.radiusFor(kind: string, viewportMinSide: number): number
	local f = 0.07
	if kind == "Touch" then
		f = 0.14
	elseif kind == "Gamepad" then
		f = 0.16
	end
	return math.max(36, viewportMinSide * f)
end

-- Same formula as Config.Upgrades: value(level) = base + perLevel * (level - 1)
function AimAssist.upgradeValue(base: number, perLevel: number, level: number): number
	return base + perLevel * (math.max(1, level) - 1)
end

-- Slightly slower than the server's cooldown so an honest client is never rejected.
function AimAssist.fireInterval(fireRate: number): number
	return 1 / math.max(0.1, fireRate) * 1.04
end

function AimAssist.particleCount(base: number, lowEffects: boolean): number
	return if lowEffects then math.max(1, math.ceil(base / 2)) else base
end

-- Paint tint (the painter-coloured Highlight) only belongs on creatures still being painted. A revealed
-- Mythic or Secret, or any model flagged Revealed, must show its real colours.
function AimAssist.shouldTint(paint: number?, fxTier: string?, revealed: boolean?): boolean
	if revealed == true or fxTier == "Mythic" or fxTier == "Secret" then
		return false
	end
	return paint ~= nil and paint > 0
end

-------------------------------------------------------------------------------- pass 4 (Config.Combat.aim)
-- Snap radius from a Combat.aim device table: radiusFrac x the viewport's short side, at least minRadiusPx.
function AimAssist.radiusFromCfg(cfg: { radiusFrac: number, minRadiusPx: number }, viewportMinSide: number): number
	return math.max(cfg.minRadiusPx, viewportMinSide * cfg.radiusFrac)
end

-- Reticle magnetism: the drawn reticle slides `strength` of the way towards the locked creature.
function AimAssist.magnet(ax: number, ay: number, tx: number, ty: number, strength: number): (number, number)
	local k = math.clamp(strength, 0, 1)
	return ax + (tx - ax) * k, ay + (ty - ay) * k
end

-- Where to aim so a glob at `speed` meets a target at p moving at v, from o. Two refinement passes of
-- the travel time are plenty at these speeds; flight time is capped at maxT.
function AimAssist.lead(px: number, py: number, pz: number, vx: number, vy: number, vz: number, ox: number, oy: number, oz: number, speed: number, maxT: number): (number, number, number)
	local tx, ty, tz = px, py, pz
	for _ = 1, 2 do
		local dx, dy, dz = tx - ox, ty - oy, tz - oz
		local t = math.min(maxT, math.sqrt(dx * dx + dy * dy + dz * dz) / math.max(1, speed))
		tx, ty, tz = px + vx * t, py + vy * t, pz + vz * t
	end
	return tx, ty, tz
end

-- Held-fire bloom (degrees): each shot adds perShot up to max; it recovers at recover per second.
function AimAssist.bloomAfterShot(bloom: number, perShot: number, max: number): number
	return math.min(max, bloom + perShot)
end

function AimAssist.bloomRecover(bloom: number, dt: number, recover: number): number
	return math.max(0, bloom - recover * dt)
end

-- Random cone offset for a free shot: two angles in radians (yaw, pitch) inside a cone of coneDeg,
-- from two uniform numbers in [0, 1). Uniform over the disc, so the centre is not over-weighted.
function AimAssist.spreadAngles(coneDeg: number, r1: number, r2: number): (number, number)
	local rad = math.rad(math.max(0, coneDeg)) * math.sqrt(math.clamp(r1, 0, 1))
	local a = r2 * math.pi * 2
	return rad * math.cos(a), rad * math.sin(a)
end

-- What a finished touch was. A press that started on a creature is "Fire" (it fired while held); a
-- short, still press on nothing is a "Tap" (one shot); anything else is a camera "Drag" (never fires).
function AimAssist.classifyTouch(startedOnCreature: boolean, heldSeconds: number, movedPx: number, tapMaxSeconds: number, tapMaxMovePx: number): string
	if startedOnCreature then
		return "Fire"
	end
	if heldSeconds <= tapMaxSeconds and movedPx <= tapMaxMovePx then
		return "Tap"
	end
	return "Drag"
end

-- Smoothed velocity estimate from two samples (k = blend towards the new reading, 0..1).
function AimAssist.velocity(prev: number, a: number, b: number, dt: number, k: number): number
	if dt <= 1e-4 then
		return prev
	end
	local raw = (b - a) / dt
	if raw ~= raw or math.abs(raw) > 200 then
		return prev -- a teleport or respawn, not movement
	end
	return prev + (raw - prev) * math.clamp(k, 0, 1)
end

return AimAssist
