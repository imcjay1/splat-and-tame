--!strict
-- AutoTag pass logic. Pure: the runtime feeds positions and a line-of-sight function.

local AutoTagLogic = {}

export type Still = { ax: number, ay: number, az: number, since: number }

AutoTagLogic.HOLD_SECONDS = 1.5
AutoTagLogic.MOVE_TOLERANCE = 0.6 -- studs of drift that still counts as standing still

-- Never faster than a skilled manual player (QA measured about 3.5 s per tame), whatever the blaster's own
-- cooldown allows.
AutoTagLogic.MIN_INTERVAL = 3.5

-- Auto Tag is for the ordinary sky: the stage Alpha and Golden Flock creatures stay hand-tagged.
function AutoTagLogic.eligible(isAlpha: boolean, isFlock: boolean): boolean
	return not isAlpha and not isFlock
end

-- lastShotAt is nil before the player's first automatic shot.
function AutoTagLogic.intervalReady(lastShotAt: number?, now: number): boolean
	return lastShotAt == nil or now - lastShotAt >= AutoTagLogic.MIN_INTERVAL
end

function AutoTagLogic.newStill(now: number, x: number, y: number, z: number): Still
	return { ax = x, ay = y, az = z, since = now }
end

-- Resets the timer when the player moves off their anchor; returns whether they have now been still
-- for the hold time. `moving` is the humanoid's own input flag.
function AutoTagLogic.step(s: Still, now: number, x: number, y: number, z: number, moving: boolean): boolean
	local dx, dy, dz = x - s.ax, y - s.ay, z - s.az
	if moving or dx * dx + dy * dy + dz * dz > AutoTagLogic.MOVE_TOLERANCE ^ 2 then
		s.ax, s.ay, s.az, s.since = x, y, z, now
		return false
	end
	return now - s.since >= AutoTagLogic.HOLD_SECONDS
end

export type Candidate = { uid: string, dist: number }

-- Nearest candidate inside range that passes canSee. Tests at most maxChecks, nearest first, so a
-- crowded sky never costs more than a few raycasts.
function AutoTagLogic.pickTarget(cands: { Candidate }, range: number, canSee: (string) -> boolean, maxChecks: number): string?
	local list: { Candidate } = {}
	for _, c in cands do
		if c.dist <= range then
			table.insert(list, c)
		end
	end
	table.sort(list, function(a, b)
		if a.dist ~= b.dist then
			return a.dist < b.dist
		end
		return a.uid < b.uid
	end)
	for i = 1, math.min(maxChecks, #list) do
		if canSee(list[i].uid) then
			return list[i].uid
		end
	end
	return nil
end

-- Lure requests that arrive without a character wait for one. "spawn" clears the queue entry.
function AutoTagLogic.lureAction(hasRoot: boolean, queued: boolean, fresh: boolean): string
	if fresh then
		return if hasRoot then "spawn" else "queue"
	end
	return if queued and hasRoot then "spawn" else "wait"
end

return AutoTagLogic
