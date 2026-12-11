--!strict
-- Pure: a per-key cooldown plus an external "busy until" hold (cinematics, glides). The clock is
-- always passed in so tests need no real time.

local Cooldown = {}

export type State = { seconds: number, last: { [any]: number }, busyUntil: { [any]: number } }

function Cooldown.new(seconds: number): State
	return { seconds = seconds, last = {}, busyUntil = {} }
end

-- Seconds until `key` may act again (0 = ready).
function Cooldown.remaining(s: State, key: any, now: number): number
	local r = 0
	local last = s.last[key]
	if last then
		r = math.max(r, last + s.seconds - now)
	end
	local hold = s.busyUntil[key]
	if hold then
		r = math.max(r, hold - now)
	end
	return math.max(r, 0)
end

-- true and stamps the key if it is ready; false and the seconds left if not.
function Cooldown.try(s: State, key: any, now: number): (boolean, number)
	local r = Cooldown.remaining(s, key, now)
	if r > 0 then
		return false, r
	end
	s.last[key] = now
	return true, 0
end

-- Block `key` until `untilTime` (never shortens an existing hold).
function Cooldown.hold(s: State, key: any, untilTime: number)
	local cur = s.busyUntil[key]
	if not cur or untilTime > cur then
		s.busyUntil[key] = untilTime
	end
end

function Cooldown.release(s: State, key: any)
	s.busyUntil[key] = nil
end

function Cooldown.forget(s: State, key: any)
	s.last[key] = nil
	s.busyUntil[key] = nil
end

return Cooldown
