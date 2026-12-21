--!strict
-- Strong aim assist for touch and gamepad (aim11). Cameron: "the aim assist should be much stronger and more lock onto the
-- pets as you look around". Pure maths, no Roblox globals, Lune-tested in tests/combat_touch_assist.spec.luau.
--   pick:       score every creature in a wide screen cone (weighted by screen distance, world distance, Alpha bonus and
--               a sticky current target). A big body counts from its edge, not its centre (hit volume radius `sr`).
--   swipeSwitch: a clear swipe toward another creature drops the old lock.
--   soft lock:  a locked target takes the shot exactly (the caller aims at its hit point, inside the server's cone).
--   camera:     friction near a lock and a gentle pull while the player is moving the camera, blended by input size.
--   autoFire:   touch only, setting on, locked for a short dwell.
-- Mouse is untouched unless a caller passes mouseAssist = true.

local TouchAssist = {}

export type Cand = { uid: string, sx: number, sy: number, dist: number, boss: boolean, sr: number }

TouchAssist.CONE_FRAC = 0.27 -- touch pick radius: this fraction of the short screen side from the crosshair
TouchAssist.PAD_CONE_FRAC = 0.24
TouchAssist.STICK = 1.6 -- the locked target keeps the lock out to radius x STICK
TouchAssist.STICK_DISCOUNT = 0.55 -- and its score is multiplied by this
TouchAssist.BOSS_DISCOUNT = 0.7 -- an Alpha's score is multiplied by this
TouchAssist.WORLD_WEIGHT = 0.12 -- px of score per stud
TouchAssist.SWIPE_MIN_PX = 14 -- camera swipe (px in one frame window) that counts as a deliberate switch
TouchAssist.SWIPE_MIN_DOT = 0.72 -- how well the swipe must point at the other creature
TouchAssist.AUTOFIRE_DWELL = 0.18 -- seconds locked before auto-fire starts
TouchAssist.CAM_FRICTION_MIN = 0.45 -- camera rotation scale right on a lock
TouchAssist.CAM_PULL_DEG_PER_S = 70 -- pull toward the target per second per 1.0 blend at 1.0 error ratio
TouchAssist.CAM_PULL_MAX_ERR_DEG = 30 -- no pull beyond this (the player is looking elsewhere)

-- Pick radius in pixels. kind: "Touch" or "Gamepad". Mouse gets 0 (no assist) unless mouseAssist.
function TouchAssist.radius(kind: string, minSide: number, mouseAssist: boolean?): number
	if kind == "Touch" then
		return math.max(60, minSide * TouchAssist.CONE_FRAC)
	elseif kind == "Gamepad" then
		return math.max(56, minSide * TouchAssist.PAD_CONE_FRAC)
	end
	return if mouseAssist then math.max(26, minSide * 0.05) else 0
end

-- Score of one candidate (lower is better), or nil when outside the pick radius. Distance is to the body's edge.
function TouchAssist.score(c: Cand, ax: number, ay: number, radius: number, isCurrent: boolean): number?
	local dx, dy = c.sx - ax, c.sy - ay
	local sd = math.max(0, math.sqrt(dx * dx + dy * dy) - c.sr)
	local limit = if isCurrent then radius * TouchAssist.STICK else radius
	if sd > limit then
		return nil
	end
	local s = sd + c.dist * TouchAssist.WORLD_WEIGHT
	if c.boss then
		s *= TouchAssist.BOSS_DISCOUNT
	end
	if isCurrent then
		s *= TouchAssist.STICK_DISCOUNT
	end
	return s
end

function TouchAssist.pick(cands: { Cand }, ax: number, ay: number, radius: number, currentUid: string?): Cand?
	if radius <= 0 then
		return nil
	end
	local best: Cand? = nil
	local bestScore = math.huge
	for _, c in cands do
		local s = TouchAssist.score(c, ax, ay, radius, currentUid ~= nil and c.uid == currentUid)
		if s and s < bestScore then
			best, bestScore = c, s
		end
	end
	return best
end

-- The player swiped the camera by (swx, swy) px. If that clearly points at another creature (not the current one),
-- return it so the lock moves. Direction is measured from the crosshair.
function TouchAssist.swipeSwitch(cands: { Cand }, ax: number, ay: number, radius: number, currentUid: string?, swx: number, swy: number): Cand?
	local mag = math.sqrt(swx * swx + swy * swy)
	if mag < TouchAssist.SWIPE_MIN_PX then
		return nil
	end
	local ux, uy = swx / mag, swy / mag
	local best: Cand? = nil
	local bestScore = -math.huge
	for _, c in cands do
		if c.uid ~= currentUid then
			local dx, dy = c.sx - ax, c.sy - ay
			local d = math.sqrt(dx * dx + dy * dy)
			if d > 1e-3 and d - c.sr <= radius * TouchAssist.STICK then
				local dot = (dx * ux + dy * uy) / d
				if dot >= TouchAssist.SWIPE_MIN_DOT then
					local score = dot - d / (radius * 4)
					if score > bestScore then
						best, bestScore = c, score
					end
				end
			end
		end
	end
	return best
end

-- Camera help while a target is locked. errDeg: angle from the view centre to the target; inputDeg: how far the player
-- turned the camera this frame; towardTarget: did that turn reduce the error (dot of turn and error direction).
-- Returns frictionScale (multiply the frame's rotation by it) and pullDegPerS (rotate toward target at this rate).
function TouchAssist.camera(errDeg: number, inputDeg: number, towardTarget: number, coneDeg: number): (number, number)
	if errDeg >= coneDeg then
		return 1, 0
	end
	local near = 1 - errDeg / coneDeg -- 1 on the target, 0 at the cone edge
	local friction = 1 - (1 - TouchAssist.CAM_FRICTION_MIN) * near
	-- swiping away from the target releases the friction so the player is never trapped
	if towardTarget < -0.2 then
		friction = 1
	end
	local moving = math.clamp(inputDeg / 0.6, 0, 1) -- pull only while the camera is being moved
	local pull = 0
	if errDeg <= TouchAssist.CAM_PULL_MAX_ERR_DEG and towardTarget > -0.2 then
		pull = TouchAssist.CAM_PULL_DEG_PER_S * moving * near * math.clamp(0.4 + towardTarget, 0, 1)
	end
	return friction, pull
end

-- onb1 (21 Dec, a phone play-test): auto-fire helps an aiming thumb, it must not play the game. A new player who only
-- stood at spawn had 13 pets in 30 s without touching the screen, learned nothing, and got the Auto Tag pass for free.
-- So: the first HAND_TAMES tames are the player's own press of the paint button (it is taught there), and after that it
-- fires only while the player is playing: walking, or a touch in the last ACTIVE_SECONDS.
TouchAssist.HAND_TAMES = 2
TouchAssist.ACTIVE_SECONDS = 3
function TouchAssist.playing(tames: number, idleSeconds: number, walking: boolean): boolean
	return tames >= TouchAssist.HAND_TAMES and (walking or idleSeconds <= TouchAssist.ACTIVE_SECONDS)
end

-- Touch auto-fire: on touch only, the setting on, locked long enough, and the player is playing (above).
function TouchAssist.autoFire(kind: string, settingOn: boolean, locked: boolean, lockSeconds: number, playing: boolean): boolean
	return kind == "Touch" and settingOn and playing and locked and lockSeconds >= TouchAssist.AUTOFIRE_DWELL
end

return TouchAssist
