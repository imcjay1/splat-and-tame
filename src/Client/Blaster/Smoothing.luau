--!strict
-- Maths for client-side pose smoothing. Pure.

local Smoothing = {}

-- Frame-rate independent exponential approach: the fraction of the remaining gap to close this
-- frame. rate ~ 18 closes about 95% of the gap in 1/6 s, which hides 20 Hz server updates.
function Smoothing.alpha(dt: number, rate: number): number
	return 1 - math.exp(-math.max(0, dt) * rate)
end

-- True when the gap is a teleport (spawn, respawn) rather than movement worth smoothing.
function Smoothing.shouldSnap(distance: number, snapDistance: number): boolean
	return distance > snapDistance
end

-- Gentle 0..1 wave mapped onto [lo, hi]; used for the reserved ring's glow.
function Smoothing.pulse(t: number, lo: number, hi: number, rate: number): number
	return lo + (hi - lo) * (0.5 + 0.5 * math.sin(t * rate))
end

return Smoothing
