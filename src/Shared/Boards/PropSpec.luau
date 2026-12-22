--!strict
-- Where the pieces of the smaller signs sit (premium12): gate boards, medals, the group board's hands, plot frames,
-- waypoint posts, finger posts and the paw trail. Pure data in studs. The Studio tool places from it, the client moves
-- by it, tools/voxel/defs/signs/_run.py draws it.
-- Reader's frame, as in SignSpec: +x to the reader's right, +y up, +z towards the reader. p: the piece's bottom centre,
-- j: its joint (default p).

export type Prop = { p: { number }, j: { number }? }

local PropSpec = {}

-- On the arch of a stage gate: origin the middle of the passage floor, the reader stands on the approach side.
-- G_GateArch is 6 deep, so its face is at z = 3; the axle runs across the crown at 22.5.
PropSpec.gate = {
	Bracket = { p = { 0, 20.5, 5 } },
	Board = { p = { 0, 18, 6 }, j = { 0, 22.5, 6 } },
	Lock = { p = { 0, 10.4, 6.4 }, j = { 0, 19.6, 6.4 } },
	Shackle = { p = { 0, 14.8, 6.4 }, j = { 0, 19.6, 6.4 } },
	-- the pale panel on the board's front: size, centre from the joint, a hair in front of the art
	face = { size = { 11.6, 4.7 }, at = { 0, 0, 1.56 } },
	-- how big the board is once the gate is open
	openScale = 0.72,
}

-- Leaderboard frames: origin the frame's bottom centre (H_BoardMount), the reader in front. The medal hides the
-- header's middle; the back stands behind the score plate, whose own middle is 0.6 in front of the frame's.
PropSpec.board = {
	Back = { p = { 0, 1, -0.3 } },
	Medal = { p = { 0, 11.2, 2 }, j = { 0, 14.2, 2 } },
	medals = { TopIncome = "S_Top_MedalCoin", TotalTames = "S_Top_MedalPaint", Rebirths = "S_Top_MedalReb" },
}

-- The group board (H_GroupBoard_A): two hands over its header.
PropSpec.group = {
	HandL = { p = { -3.2, 13.2, 0 }, j = { -3.2, 13.2, 0 } },
	HandR = { p = { 3.2, 13.2, 0 }, j = { 3.2, 13.2, 0 } },
}

-- The pet stage's name plate (World/PlotStage: 34 x 3.6): origin the plate's centre, the reader in front.
PropSpec.plot = {
	Frame = { p = { 0, -2.75, 0.45 } },
	PawL = { p = { -20, -3, 1.6 }, j = { -20, 0, 1.6 } },
	PawR = { p = { 20, -3, 1.6 }, j = { 20, 0, 1.6 } },
}

-- A waypoint's signpost: origin on the ground beside the pad. The arrow turns on top of the stake.
PropSpec.stake = {
	Stake = { p = { 0, 0, 0 } },
	Vane = { p = { 0, 11.6, 0 }, j = { 0, 11.6, 0 } },
	-- both plates: size and centre (front; the back one is its mirror)
	face = { size = { 4.8, 3.8 }, at = { 0, 7, 2.06 } },
	offset = 6.5, -- studs from the pad's centre, on the side away from the next gate
}

-- A finger post: origin on the ground. An arm's tip is on the reader's left; its joint is where it meets the post.
PropSpec.post = {
	Post = { p = { 0, 0, 0 } },
	ArmCatch = { p = { -7, 13.6, 0 }, j = { 0, 15.6, 0 } },
	ArmPods = { p = { -6.3, 8.8, 0 }, j = { 0, 10.8, 0 } },
}

-- Plots by index: which side of the street (-1 west), the middle of its frontage (z). Posts stand just inside the kerb,
-- level with the north edge of the plot's mat, clear of the gift chest, the nest, the lanterns and the store podiums.
PropSpec.plots = {
	{ side = -1, z = -22 }, { side = 1, z = -22 }, { side = -1, z = 66 }, { side = 1, z = 66 },
	{ side = -1, z = -74 }, { side = 1, z = -74 }, { side = -1, z = 118 }, { side = 1, z = 118 },
}
PropSpec.postScale = 0.55 -- seen in the place at full size they hid the machines and the hub signs
PropSpec.postAt = { x = 28.5, z = -10 } -- from the street's middle; from the plot's middle

-- The paw trail: prints down the middle of the street and on to Puffmeadow's landing (ring12), every 9 studs, left and right in turn.
-- Points are { x, z }; the ring round the fountain (0, 22) and the store podiums near (30, 40) stay clear.
PropSpec.trail = {
	step = 9, wide = 2.2, y = 0.28,
	runs = {
		{ { 0, 126 }, { 0, 48 } },
		{ { 0, 2 }, { 0, -148 } },
	},
}

-- Every print of the trail: { x, z, yaw (radians, the way it walks), along (studs from the run's start) }.
function PropSpec.prints(): { { x: number, z: number, yaw: number, along: number } }
	local T = PropSpec.trail
	local out = {}
	local side = 1
	local travelled = 0
	for _, run in T.runs do
		local due = 0
		for i = 1, #run - 1 do
			local a, b = run[i], run[i + 1]
			local dx, dz = b[1] - a[1], b[2] - a[2]
			local len = math.sqrt(dx * dx + dz * dz)
			dx, dz = dx / len, dz / len
			while due <= len do
				-- CFrame.Angles(0, yaw, 0) looks along (-sin yaw, 0, -cos yaw)
				table.insert(out, {
					x = a[1] + dx * due - dz * T.wide * side, z = a[2] + dz * due + dx * T.wide * side,
					yaw = math.atan2(-dx, -dz), along = travelled + due,
				})
				side = -side
				due += T.step
			end
			due -= len
			travelled += len
		end
	end
	return out
end

return PropSpec
