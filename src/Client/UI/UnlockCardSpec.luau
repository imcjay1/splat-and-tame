--!strict
-- The collectible card at the end of a big reveal: how long it takes and where it is at any moment. Pure, no requires.
--   in    it spins up out of the spot the animal leapt from, showing back, face, back, face, and lands
--   hold  it hangs there, swaying a little, long enough to read
--   out   it shrinks into the Index button
-- Nothing here moves in a jump: every piece starts where the last one ended.

local UnlockCardSpec = {}

export type Plan = { enter: number, hold: number, exit: number, spins: number, total: number }
export type Pose = {
	x: number, y: number, -- 0 the start spot, 1 the middle of the screen, then 1..2 on to the button
	scale: number, turn: number, -- radians round its upright axis: cos < 0 shows the back
	tilt: number, -- degrees
	dim: number, -- 0..1 the shade behind it
	landed: boolean, leaving: boolean, done: boolean,
}

local PLANS: { [number]: { enter: number, hold: number, spins: number } } = {
	[5] = { enter = 0.62, hold = 1.05, spins = 1 },
	[6] = { enter = 0.78, hold = 1.25, spins = 2 },
	[7] = { enter = 0.95, hold = 1.6, spins = 3 },
}

function UnlockCardSpec.plan(rank: number, reduced: boolean): Plan
	local p = PLANS[math.clamp(rank, 5, 7)]
	local enter, exit = if reduced then 0.2 else p.enter, if reduced then 0.2 else 0.42
	return { enter = enter, hold = p.hold, exit = exit, spins = if reduced then 0 else p.spins, total = enter + p.hold + exit }
end

local function outCubic(k: number): number
	return 1 - (1 - k) ^ 3
end
-- past the mark and back: 0 at 0, 1 at 1, about 1.1 on the way
local function outBack(k: number): number
	local c = 1.70158
	return 1 + (c + 1) * (k - 1) ^ 3 + c * (k - 1) ^ 2
end

function UnlockCardSpec.sample(p: Plan, tIn: number, reduced: boolean): Pose
	local t = math.clamp(tIn, 0, p.total)
	local pose: Pose = { x = 1, y = 1, scale = 1, turn = 0, tilt = 0, dim = 1, landed = t >= p.enter, leaving = t >= p.enter + p.hold, done = tIn >= p.total }
	if t < p.enter then
		local k = t / p.enter
		pose.dim = outCubic(k)
		if reduced then
			pose.scale = 0.9 + 0.1 * k
			return pose
		end
		local m = outCubic(k)
		pose.x, pose.y = m, m
		pose.scale = 0.12 + 0.88 * outBack(k)
		-- counts down to face front, quick at first
		pose.turn = (1 - m) * math.pi * 2 * p.spins
		pose.tilt = (1 - m) * -14
	elseif t < p.enter + p.hold then
		local h = t - p.enter
		if not reduced then
			local k = math.min(1, h / 0.4) * math.min(1, (p.hold - h) / 0.2)
			pose.tilt = 1.8 * math.sin(h * 2.6) * k
			pose.scale = 1 + 0.012 * math.sin(h * 3.4) * k
		end
	else
		local k = (t - p.enter - p.hold) / p.exit
		pose.dim = 1 - k
		if reduced then
			pose.scale = 1 - 0.1 * k
			return pose
		end
		local m = k * k * (2.2 * k - 1.2) -- draws back a touch, then goes
		pose.x, pose.y = 1 + m, 1 + k * k
		pose.scale = 1 - 0.88 * k * k
		pose.tilt = 10 * k * k
	end
	return pose
end

-- Card size in design px for a screen: a 3 by 4 card that leaves room above for its light and below for its plates.
function UnlockCardSpec.size(vw: number, vh: number): (number, number)
	local h = math.clamp(math.min(vh * 0.56, vw * 0.62 * 4 / 3), 170, 340)
	return math.floor(h * 0.75), math.floor(h)
end

return UnlockCardSpec
