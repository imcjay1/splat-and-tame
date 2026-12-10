--!strict
local t = require("./lib/t")
local Placement = require("../src/Server/Creatures/Placement")

-- numbers from the PuffBun template: pivot at the feet, Root half a body above it
local REST_HEIGHT, REST_HOVER = 1.608, 0

t.test("scale and final height: RestHeight x rarity scale x creature default", function()
	t.near(Placement.modelScale(1.0, 1), 1, 1e-9)
	t.near(Placement.modelScale(1.5, 2), 3, 1e-9)
	t.near(Placement.finalHeight(REST_HEIGHT, 1.0, 1), 1.608, 1e-9)
	t.near(Placement.finalHeight(REST_HEIGHT, 1.2, 1.5), 1.608 * 1.8, 1e-9)
end)

t.test("pivot on the ground: a pack model's feet touch the ground, not its centre", function()
	local pivotY = Placement.pivotY(0, 0, Placement.hoverLift(REST_HOVER, 1))
	t.eq(pivotY, 0, "pivot (feet) at ground level")
	-- Root sits 0.8 studs above the feet at scale 1
	local _, ry = Placement.rootPosition(5, pivotY, 7, 0, 0, 0.804, 0)
	t.near(ry, 0.804, 1e-9, "root is above the ground by its pivot-space offset, so the body is not sunk")
end)

t.test("hovering pack models lift by RestHover x scale", function()
	t.near(Placement.pivotY(10, 0, Placement.hoverLift(2.5, 1.5)), 13.75, 1e-9)
end)

t.test("grey-box: pivot at the body centre rests on the ground via footOffset", function()
	t.near(Placement.pivotY(0, 1.5, 0), 1.5, 1e-9)
end)

t.test("root offset rotates with the heading", function()
	local x, y, z = Placement.rootPosition(0, 0, 0, math.pi / 2, 0, 1, -2)
	-- CFrame.Angles(0, pi/2, 0) maps local (0, _, -2) to world (-2, _, 0)
	t.near(x, -2, 1e-9)
	t.near(y, 1, 1e-9)
	t.near(z, 0, 1e-9)
	local x2, _, z2 = Placement.rootPosition(3, 0, 4, 0.7, 0, 0, 0)
	t.near(x2, 3, 1e-9)
	t.near(z2, 4, 1e-9)
end)

return t.finish()
