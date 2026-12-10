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

-- Concurrent-instance cap per key: acquire before creating a Sound, release when it ends or is destroyed. Entries
-- older than LEAK_SECONDS are forgotten, so a sound that never fires Ended (failed to load) cannot lock a key.
SoundLimit.LEAK_SECONDS = 10

export type Active = { [string]: { number } } -- key -> start times of live instances

function SoundLimit.newActive(): Active
	return {}
end

function SoundLimit.acquire(a: Active, key: string, now: number, maxActive: number): boolean
	local list = a[key]
	if not list then
		list = {}
		a[key] = list
	end
	local kept = 0
	for i = 1, #list do
		if now - list[i] < SoundLimit.LEAK_SECONDS then
			kept += 1
			list[kept] = list[i]
		end
	end
	for i = #list, kept + 1, -1 do
		list[i] = nil
	end
	if #list >= maxActive then
		return false
	end
	table.insert(list, now)
	return true
end

-- Frees the oldest live slot of the key.
function SoundLimit.release(a: Active, key: string)
	local list = a[key]
	if list and #list > 0 then
		table.remove(list, 1)
	end
end

function SoundLimit.activeCount(a: Active, key: string): number
	local list = a[key]
	return if list then #list else 0
end

return SoundLimit
