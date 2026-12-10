--!strict
-- Pose curves for pen creatures: idle bob, walking hops, happy bounce and spin, the arrival drop
-- and landing squash, the floating coin, and the rare shimmer window. Pure: no requires, no Roblox
-- globals. Every curve returns offsets from the creature's home pose; the runtime applies them.
-- sy is a vertical stretch factor (1 = rest, below 1 = squashed).

local PenPose = {}

local PI = math.pi

local function easeOut(u: number): number
	return 1 - (1 - u) * (1 - u)
end

local function quintOut(u: number): number
	local v = 1 - u
	return 1 - v * v * v * v * v
end

local function easeInOut(u: number): number
	if u < 0.5 then
		return 4 * u * u * u
	end
	local v = -2 * u + 2
	return 1 - v * v * v / 2
end

PenPose.ARRIVAL_TOTAL = 1.15
PenPose.BOUNCE_TOTAL = 0.9
PenPose.SPIN_TOTAL = 0.8
PenPose.COIN_TOTAL = 0.9

-- Gentle breathing: a lift of up to amp studs and a very slight stretch.
function PenPose.breathe(t: number, phase: number, amp: number): (number, number)
	local w = 0.5 + 0.5 * math.sin(t * 2.1 + phase)
	return amp * w, 1 + 0.02 * (w - 0.5)
end

-- Hover bob for fliers and hoverers, around the home height.
function PenPose.hover(t: number, phase: number, amp: number): number
	return math.sin(t * 1.5 + phase) * amp
end

-- One hop per stride of walking, driven by distance travelled so a stationary creature never hops.
-- Returns lift (studs) and roll (radians, a waddle).
function PenPose.stepHop(travelled: number, stride: number, height: number): (number, number)
	local p = (travelled / math.max(0.1, stride)) % 1
	local lift = height * math.sin(p * PI)
	local roll = 0.07 * math.sin(p * PI * 2)
	return lift, roll
end

-- Happy bounce, u in 0..1: two shrinking hops, stretch in the air, squash on each landing.
function PenPose.bounce(u: number, height: number): (number, number)
	if u <= 0 or u >= 1 then
		return 0, 1
	end
	local p = (u * 2) % 1
	local decay = 1 - 0.4 * u
	local dy = height * 4 * p * (1 - p) * decay
	local sy = 1 + 0.14 * math.sin(p * PI) - 0.24 * math.exp(-9 * p) * decay
	return dy, sy
end

-- Happy spin, u in 0..1: one full turn with a little hop. Returns yaw added (radians) and lift.
function PenPose.spin(u: number, height: number): (number, number)
	if u <= 0 or u >= 1 then
		return 0, 0
	end
	return math.pi * 2 * easeInOut(u), height * math.sin(u * PI)
end

local FALL = 0.4
local SQUASH_END = 0.5 -- seconds from the start of the landing the rebound hop starts
local DROP = 9

-- Arrival, t seconds since the creature appeared. Falls from DROP studs (a little stretched),
-- lands with a squash, rebounds with one small hop, settles. Returns lift, sy and whether it is done.
function PenPose.arrival(t: number): (number, number, boolean)
	if t >= PenPose.ARRIVAL_TOTAL then
		return 0, 1, true
	end
	if t < 0 then
		return DROP, 1.1, false
	end
	if t < FALL then
		local u = t / FALL
		return DROP * (1 - u * u), 1.1, false
	end
	local lt = t - FALL
	if lt < 0.1 then
		-- contact: squash down fast
		return 0, 1.1 + (0.62 - 1.1) * easeOut(lt / 0.1), false
	end
	local rt = lt - 0.1
	local hopLen = SQUASH_END - 0.1
	if rt < hopLen then
		-- rebound: spring up, stretch, come back down
		local u = rt / hopLen
		local sy = 0.62 + (1.12 - 0.62) * math.min(1, u * 3)
		if u > 0.7 then
			sy = 1.12 + (0.9 - 1.12) * ((u - 0.7) / 0.3)
		end
		return 1.5 * math.sin(u * PI), sy, false
	end
	-- settle: damped wobble back to rest
	local st = rt - hopLen
	local total = PenPose.ARRIVAL_TOTAL - FALL - 0.1 - hopLen
	local u = math.min(1, st / math.max(0.01, total))
	return 0, 1 - 0.1 * math.exp(-5 * u) * math.cos(u * 14), false
end

-- Floating coin, t seconds since it popped. Same shape as Motion.floatText (quint rise, hold, fade
-- out) in 3D. Returns rise (studs), alpha (0 visible .. 1 gone) and size multiplier.
function PenPose.coin(t: number): (number, number, number)
	local p = math.clamp(t / PenPose.COIN_TOTAL, 0, 1)
	local rise = 3.4 * quintOut(p)
	local alpha = 0
	if p > 0.5 then
		local f = (p - 0.5) / 0.5
		alpha = f * f
	end
	-- pop in with a small overshoot
	local pop = math.clamp(t / 0.15, 0, 1)
	local scale = 0.6 + 0.55 * easeOut(pop)
	if pop >= 1 then
		scale = 1.15 - 0.15 * math.clamp((t - 0.15) / 0.2, 0, 1)
	end
	return rise, alpha, scale
end

-- Shimmer window: a short bump once per period. Returns 0 outside it, 0..1 inside. Phase staggers
-- creatures so a pen of Legendaries does not flash in unison.
function PenPose.shimmer(now: number, phase: number, period: number, window: number): number
	local p = math.max(0.5, period)
	local x = (now + phase) % p
	if x >= window then
		return 0
	end
	local s = math.sin(x / window * PI)
	return s * s
end

return PenPose
