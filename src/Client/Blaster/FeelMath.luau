--!strict
-- Hit-feel maths for the blaster (pass 4): camera kick, projectile arc, health ring segments, damage
-- number motion and hit-marker pulses. Pure (no requires, no Roblox types); tests/combat_feel.spec.luau.

local FeelMath = {}

-- Camera kick in degrees: add a kick (capped), then let it decay exponentially back to 0.
function FeelMath.kickAdd(current: number, add: number, maxDeg: number): number
	return math.min(maxDeg, current + math.max(0, add))
end

function FeelMath.kickDecay(current: number, dt: number, recover: number): number
	local v = current * math.exp(-math.max(0, recover) * math.max(0, dt))
	return if v < 0.01 then 0 else v
end

-- Lob height above the straight line at progress a (0..1) for a shot of length dist.
function FeelMath.arcOffset(a: number, dist: number, perStud: number, maxH: number): number
	local h = math.clamp(dist * perStud, 0, maxH)
	local c = math.clamp(a, 0, 1)
	return 4 * h * c * (1 - c)
end

function FeelMath.travelTime(dist: number, speed: number, maxSeconds: number): number
	return math.clamp(dist / math.max(1, speed), 0.04, maxSeconds)
end

-- Health ring: how full segment i (1..n) is for a bar at fill (0..1). Segments fill clockwise from
-- the top; the leading segment is partial, so the ring creeps rather than jumps.
function FeelMath.segmentFill(i: number, fill: number, n: number): number
	local f = math.clamp(fill, 0, 1) * n
	return math.clamp(f - (i - 1), 0, 1)
end

-- Segment i's angle in degrees (0 = top, clockwise) and its offset from the ring centre as fractions
-- of the radius (x right, y down, like GUI space).
function FeelMath.segmentPlace(i: number, n: number): (number, number, number)
	local deg = (i - 0.5) / n * 360
	local r = math.rad(deg)
	return deg, math.sin(r), -math.cos(r)
end

-- Damage number motion at age t of life seconds: rises with an ease-out, pops in scale, fades at the end.
-- Returns rise (0..1 of the rise height), scale and transparency.
function FeelMath.numberAt(t: number, life: number, crit: boolean): (number, number, number)
	local a = math.clamp(t / math.max(0.01, life), 0, 1)
	local rise = 1 - (1 - a) ^ 3
	local pop = if a < 0.15 then 0.6 + (a / 0.15) * (if crit then 0.8 else 0.55) else (if crit then 1.4 else 1.15) - math.min(1, (a - 0.15) / 0.2) * (if crit then 0.2 else 0.15)
	local fade = if a < 0.65 then 0 else (a - 0.65) / 0.35
	return rise, pop, math.clamp(fade, 0, 1)
end

-- Hit marker: scale and transparency at age t of life (a quick pop out, then fade).
function FeelMath.markerAt(t: number, life: number): (number, number)
	local a = math.clamp(t / math.max(0.01, life), 0, 1)
	local scale = 0.7 + 0.5 * (1 - (1 - math.min(1, a * 3)) ^ 2)
	return scale, a * a
end

-- Small sideways jitter so stacked numbers from fast fire do not sit on top of each other.
function FeelMath.numberJitter(r: number, spread: number): number
	return (r * 2 - 1) * spread
end

return FeelMath
