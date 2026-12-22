--!strict
-- AutoTag pass logic. Pure: the runtime feeds positions and a line-of-sight function.

local AutoTagLogic = {}

-- robux12: Auto Tag works while the player walks (it used to need 1.5 s of standing still, 3.5 s apart, which made a
-- 299 Robux pass slower than tapping). It still never beats a player's own hand: half the blaster's fire rate at most.
AutoTagLogic.MIN_INTERVAL = 1.0
AutoTagLogic.COOLDOWNS_PER_SHOT = 2

-- Seconds between automatic shots for a blaster that can fire every `cooldown` seconds.
function AutoTagLogic.interval(cooldown: number): number
	return math.max(AutoTagLogic.MIN_INTERVAL, cooldown * AutoTagLogic.COOLDOWNS_PER_SHOT)
end

-- Auto Tag is for the ordinary sky: the stage Alpha and Golden Flock creatures stay hand-tagged.
function AutoTagLogic.eligible(isAlpha: boolean, isFlock: boolean): boolean
	return not isAlpha and not isFlock
end

-- lastShotAt is nil before the player's first automatic shot.
function AutoTagLogic.intervalReady(lastShotAt: number?, now: number, cooldown: number): boolean
	return lastShotAt == nil or now - lastShotAt >= AutoTagLogic.interval(cooldown)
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
