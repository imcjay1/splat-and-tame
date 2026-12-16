--!strict
-- High-target aim (cam-aim1): crosshair-ray aim, the 12 degree cone assist (Alphas first), camera above ground.
local t = require("./lib/t")
local M = require("../src/Client/Blaster/AimMath")

t.test("aim high: a target 60 degrees up is hittable with the camera above ground", function()
	-- player eye at y=5 on ground y=0; target 40 studs out at 60 degrees up
	local d = 40
	local tx, ty = d * math.cos(math.rad(60)), 5 + d * math.sin(math.rad(60))
	local pitch = M.pitchTo(0, 5, 0, tx, ty, 0)
	t.near(pitch, 60, 1e-6)
	t.ok(pitch <= M.MAX_PITCH_DEG, "within the pitch limit")
	-- camera 12 studs behind the focus: without lift it goes under the ground, the lift keeps it 1 stud above
	local lift = M.liftFor(0, 5, 12, pitch, 1)
	t.ok(M.cameraHeight(5, 12, pitch) < 0, "unlifted camera is under the ground")
	t.ok(M.cameraHeight(5 + lift, 12, pitch) >= 1 - 1e-9, "lifted camera is above ground")
	-- the crosshair ray from the camera straight at it reads 0 degrees and it is in reach of a 48 stud blaster
	t.near(M.angleTo(0, 5, 0, tx, ty - 5, 0, tx, ty, 0), 0, 1e-4)
	t.ok(M.inReach(0, 5, 0, tx, ty, 0, 2, 48), "in reach")
	t.ok(M.isAirborne(0, ty), "counts as airborne")
end)

t.test("aim high: the cone assist picks the Alpha inside the cone", function()
	local c = M.pickCone({
		{ uid = "flock", angle = 4, boss = false, dist = 20 },
		{ uid = "alpha", angle = 9, boss = true, dist = 35 },
	}, M.CONE_DEG)
	t.eq(c and c.uid, "alpha")
	local d = M.pickCone({ { uid = "a", angle = 7, boss = false, dist = 10 }, { uid = "b", angle = 3, boss = false, dist = 30 } }, M.CONE_DEG)
	t.eq(d and d.uid, "b")
end)

t.test("aim high: nothing outside the cone is picked", function()
	t.eq(M.pickCone({ { uid = "alpha", angle = 13, boss = true, dist = 10 }, { uid = "x", angle = 40, boss = false, dist = 5 } }, M.CONE_DEG), nil)
	t.eq(M.pickCone({ { uid = "x", angle = 5, boss = false, dist = 5 } }, M.MOUSE_CONE_DEG), nil)
	t.ok(M.angleTo(0, 0, 0, 0, 0, 1, 0, 10, 0) > M.CONE_DEG, "straight overhead is outside a forward cone")
end)
return t.finish()
