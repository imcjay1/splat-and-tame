--!strict
-- Pure timing for the four island centrepieces: what each show is doing at a moment. No requires, no Roblox globals.
-- `t` is the shared server clock, so everyone in the server sees the same bloom and the same hammer blow.
--
--   Meadow   the Great Bloom: the crown flower folds shut, trembles, then bursts open and the canopy jumps
--   Candy    the Grand Carousel: the ride and the lollipop wind up to a gallop, then sweets launch off the cake
--   Crystal  the Aurora Heart: the rings line up, the gem flies apart round its core, then snaps back together
--   Storm    the Storm Forge: the hammer climbs into the eye of the storm and comes down on the anvil

local Spec = {}

Spec.PERIOD = { Meadow = 22, Candy = 20, Crystal = 24, Storm = 12 }
-- the moment of each show's big beat, seconds into its period
Spec.BEAT = { Meadow = 18.5, Candy = 16.4, Crystal = 15, Storm = 9 }

-- how often a centrepiece is posed: every frame up close, less and less far away
Spec.NEAR, Spec.MID = 480, 1000

local function clamp01(v: number): number
	return math.clamp(v, 0, 1)
end
local function smooth(v: number): number
	local k = clamp01(v)
	return k * k * (3 - 2 * k)
end
Spec.smooth = smooth

function Spec.phase(id: string, t: number): (number, number) -- seconds into the show, which show it is
	local p = Spec.PERIOD[id]
	return t % p, math.floor(t / p)
end

-- Seconds since the last big beat.
function Spec.sinceBeat(id: string, t: number): number
	return (t - Spec.BEAT[id]) % Spec.PERIOD[id]
end

-- 1 open, 0 shut, a little over 1 as it bursts.
function Spec.bloom(s: number): number
	if s < 14 then
		return 1
	elseif s < 17 then
		return 1 - smooth((s - 14) / 3)
	elseif s < 18.5 then
		return 0.03 * math.sin(s * 40) * (s - 17) / 1.5
	end
	local k = s - 18.5
	return 1 - math.exp(-k * 5) * math.cos(k * 9)
end

-- A jolt that follows the beat and dies away.
function Spec.jolt(since: number): number
	return if since < 0 or since > 3 then 0 else math.exp(-since * 3) * math.sin(since * 14)
end

-- Extra whole turns the ride makes during its gallop, 0..turns (whole, so the loop never jumps).
function Spec.gallop(s: number, turns: number): number
	return 2 * math.pi * turns * smooth((s - 12) / 7)
end
function Spec.excite(s: number): number
	return smooth((s - 12) / 1.5) * (1 - smooth((s - 17.5) / 1.5))
end

-- Rocket i of n: 0..1 through its flight, or nil when it is not flying.
function Spec.rocket(s: number, i: number): number?
	local u = (s - 16.4 - i * 0.12) / 1.9
	return if u > 0 and u < 1 then u else nil
end

-- How far apart the gem is: a small squeeze first, then out, then home.
function Spec.shatter(s: number): number
	if s < 14 or s > 19.4 then
		return 0
	elseif s < 15 then
		return -0.08 * smooth(s - 14)
	elseif s < 18.4 then
		local k = s - 15
		return 1 - math.exp(-k * 6) * (1.08 - 0.25 * math.sin(k * 9))
	end
	return 1 - smooth(s - 18.4)
end
function Spec.align(s: number): number
	return smooth((s - 11.5) / 2.5) * (1 - smooth((s - 19) / 2.5))
end

-- The hammer's height, 0 on the anvil to 1 at the top of its climb.
function Spec.hammer(s: number): number
	if s < 5.6 then
		return smooth((s + 1.4) / 7)
	elseif s < 8.35 then
		return 1 + 0.02 * math.sin(s * 5)
	elseif s < 9 then
		local k = (s - 8.35) / 0.65
		return 1 - k * k * k
	elseif s < 9.5 then
		return 0.035 * math.sin(math.pi * (s - 9) / 0.5)
	elseif s < 10.6 then
		return 0
	end
	return smooth((s - 10.6) / 7) -- joins the climb above: 12 s on this line is 0 s on that one
end

-- Is bolt i lit? Two strike the anvil with the hammer, two hit out over the island during the climb.
function Spec.bolt(s: number, i: number): boolean
	local at = if i <= 2 then 9 + (i - 1) * 0.12 else (if i == 3 then 3.2 else 6.3)
	local k = s - at
	return (k >= 0 and k < 0.14) or (k > 0.22 and k < 0.42)
end

return Spec
