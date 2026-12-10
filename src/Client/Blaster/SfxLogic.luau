--!strict
-- Sound rate limiting and pitch. Pure.

local SfxLogic = {}

export type Limiter = { [string]: { number } } -- key -> recent play times

function SfxLogic.newLimiter(): Limiter
	return {}
end

-- At most `perSecond` plays per key in any one second window. Records the play when allowed.
function SfxLogic.allow(lim: Limiter, key: string, now: number, perSecond: number): boolean
	local list = lim[key]
	if not list then
		list = {}
		lim[key] = list
	end
	local kept: { number } = {}
	for _, tm in list do
		if now - tm < 1 then
			table.insert(kept, tm)
		end
	end
	if #kept >= perSecond then
		lim[key] = kept
		return false
	end
	table.insert(kept, now)
	lim[key] = kept
	return true
end

-- Per-creature cooldown (the flee cry plays at most once every `cooldown` seconds per creature).
function SfxLogic.cooldownOk(last: { [string]: number }, id: string, now: number, cooldown: number): boolean
	local prev = last[id]
	if prev and now - prev < cooldown then
		return false
	end
	last[id] = now
	return true
end

-- 1 plus or minus `variation` (0.05 = 5%) from a [0, 1) random number.
function SfxLogic.pitch(r: number, variation: number): number
	return 1 + (r * 2 - 1) * variation
end

-- Did a shot land on a creature? The server sends the creature's aim point as the hit position on a
-- hit and a point down the ray on a miss, so a hit is a creature aim point within `tolerance`.
function SfxLogic.isHit(hx: number, hy: number, hz: number, points: { { number } }, tolerance: number): boolean
	for _, p in points do
		local dx, dy, dz = p[1] - hx, p[2] - hy, p[3] - hz
		if dx * dx + dy * dy + dz * dz <= tolerance * tolerance then
			return true
		end
	end
	return false
end

return SfxLogic
