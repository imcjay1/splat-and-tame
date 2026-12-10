--!strict
-- Pure per-key rate limiter for sounds: at most `maxPerSecond` plays of one key in any rolling second, and an
-- optional minimum gap for keys that should be sparser (the pen income tick).

local SoundLimit = {}

export type Limiter = { max: number, history: { [string]: { number } }, last: { [string]: number } }

SoundLimit.MAX_PER_SECOND = 8

function SoundLimit.new(maxPerSecond: number?): Limiter
	return { max = maxPerSecond or SoundLimit.MAX_PER_SECOND, history = {}, last = {} }
end

-- Returns true (and records the play) when the key may sound now.
function SoundLimit.allow(l: Limiter, key: string, now: number, minGap: number?): boolean
	local last = l.last[key]
	if minGap and last and now - last < minGap then
		return false
	end
	local h = l.history[key]
	if not h then
		h = {}
		l.history[key] = h
	end
	-- drop plays older than one second
	local kept = 0
	for i = 1, #h do
		if now - h[i] < 1 then
			kept += 1
			h[kept] = h[i]
		end
	end
	for i = #h, kept + 1, -1 do
		h[i] = nil
	end
	if #h >= l.max then
		return false
	end
	table.insert(h, now)
	l.last[key] = now
	return true
end

return SoundLimit
