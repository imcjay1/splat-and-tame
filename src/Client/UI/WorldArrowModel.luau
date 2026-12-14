--!strict
-- The 3D guide arrow (owner, 15 Dec: "Arrow does not look like an arrow, looks like a square and a rectangle"). Pure:
-- no requires, no Roblox globals. WorldArrow builds and moves it. One arrow for every world target the game points at:
-- the onboarding guide, the goal guide (gate, stands, nest), the goal stand and the chest hint.
--   * a chunky voxel arrowhead pointing DOWN (two crossed triangular prisms, so it reads as a point from any side
--     while it turns) on a short square shaft, brand gold with an ink outline and a soft glow;
--   * a gentle bob and a slow spin (none with reduce motion);
--   * it grows with distance so it still reads at 60 studs on a phone.

local WorldArrowModel = {}

-- Base measures in studs (scale 1). The tip is the model's pivot: the arrow points at what it stands over.
WorldArrowModel.HEAD_W = 3.0 -- arrowhead width
WorldArrowModel.HEAD_H = 2.6 -- arrowhead height, tip to top
WorldArrowModel.HEAD_D = 1.1 -- each prism's thickness
WorldArrowModel.SHAFT_W = 1.2
WorldArrowModel.SHAFT_H = 2.2
WorldArrowModel.GAP = 1.0 -- tip to the target's top, at rest

WorldArrowModel.BOB_STUDS = 0.8
WorldArrowModel.BOB_SECONDS = 1.6
WorldArrowModel.SPIN_DEG_PER_S = 60 -- a slow turn: one revolution every 6 s

-- Distance scaling: 1 up close, growing past REF studs, capped. At 60 studs the arrow is a little over twice its size.
WorldArrowModel.REF = 28
WorldArrowModel.MAX_SCALE = 2.8

function WorldArrowModel.height(): number
	return WorldArrowModel.HEAD_H + WorldArrowModel.SHAFT_H
end

function WorldArrowModel.scaleFor(dist: number): number
	return math.clamp(dist / WorldArrowModel.REF, 1, WorldArrowModel.MAX_SCALE)
end

-- The tip's lift over the target and the turn, at time t. reduced: no bob and no spin.
function WorldArrowModel.motion(t: number, reduced: boolean): (number, number)
	if reduced then
		return 0, 0
	end
	local bob = math.sin(t * 2 * math.pi / WorldArrowModel.BOB_SECONDS) * WorldArrowModel.BOB_STUDS * 0.5 + WorldArrowModel.BOB_STUDS * 0.5
	return bob, (t * WorldArrowModel.SPIN_DEG_PER_S) % 360
end

-- How tall the arrow draws on screen, in px, at `dist` studs for a camera with vertical field of view `fovDeg` on a
-- screen `screenH` px tall (the readability check: at least 40 px at 60 studs on a phone).
function WorldArrowModel.screenPx(dist: number, fovDeg: number, screenH: number): number
	local h = WorldArrowModel.height() * WorldArrowModel.scaleFor(dist)
	local angle = 2 * math.atan(h / 2 / math.max(dist, 0.01))
	return angle / math.rad(fovDeg) * screenH
end

-- Rescale only when the size changed by more than this share (Model:ScaleTo is not free).
WorldArrowModel.RESCALE_STEP = 0.05
function WorldArrowModel.needsRescale(current: number, want: number): boolean
	return math.abs(want - current) / math.max(current, 0.01) > WorldArrowModel.RESCALE_STEP
end

-- The arrowhead's four wedges, as offsets from the head's centre: { x, z, yawDeg, mirror }. A prism across X and one
-- across Z (turned 90 degrees), each split into a right and a left half.
function WorldArrowModel.headWedges(): { { yaw: number, side: number } }
	return { { yaw = 0, side = 1 }, { yaw = 0, side = -1 }, { yaw = 90, side = 1 }, { yaw = 90, side = -1 } }
end

return WorldArrowModel
