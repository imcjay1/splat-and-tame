--!strict
-- Pure luck-boost time maths. Luck Boost stacks TIME, never the multiplier: buying two gives 60
-- minutes at x2, not x4. Times are os.time() seconds. DataService.addBoost does the real write; this
-- is what Commerce expects it to produce, so a mismatch is caught and logged.

local LuckTime = {}

-- New expiry after adding `seconds`: extends from the current expiry if still running, else from now.
function LuckTime.stack(untilTime: number, now: number, seconds: number): number
	return math.max(untilTime, now) + seconds
end

function LuckTime.remaining(untilTime: number, now: number): number
	return math.max(0, untilTime - now)
end

-- true when `actual` matches the expected stacked expiry within `tolerance` seconds (clock ticks
-- between the read and the write).
function LuckTime.matches(before: number, now: number, seconds: number, actual: number, tolerance: number): boolean
	return math.abs(LuckTime.stack(before, now, seconds) - actual) <= tolerance
end

return LuckTime
