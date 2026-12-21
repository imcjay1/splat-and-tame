--!strict
-- World systems, client side pure parts: barrier state and the glide path.
local t = require("./lib/t")
local BarrierLogic = require("../src/Client/World/BarrierLogic")
local GlideMotion = require("../src/Client/World/GlideMotion")

t.test("Meadow_01 is always open, others need stages[id]", function()
	t.eq(BarrierLogic.isOpen(nil, "Meadow_01"), true)
	t.eq(BarrierLogic.isOpen({}, "Meadow_02"), false)
	t.eq(BarrierLogic.isOpen(nil, "Meadow_02"), false)
	t.eq(BarrierLogic.isOpen({ Meadow_02 = true }, "Meadow_02"), true)
	t.eq(BarrierLogic.isOpen({ Meadow_02 = false }, "Meadow_02"), false)
end)

t.test("a gate that opens is reported once, a gate open from the start never", function()
	local was: { [string]: boolean } = { Meadow_02 = false, Meadow_03 = false }
	local ids = { "Meadow_02", "Meadow_03" }
	t.eq(#BarrierLogic.newlyOpen(was, { Meadow_02 = true }, ids), 1)
	t.eq(#BarrierLogic.newlyOpen(was, { Meadow_02 = true }, ids), 0, "no repeat")
	local opened = BarrierLogic.newlyOpen(was, { Meadow_02 = true, Meadow_03 = true }, ids)
	t.eq(opened[1], "Meadow_03")
	local fresh: { [string]: boolean } = {}
	t.eq(#BarrierLogic.newlyOpen(fresh, { Meadow_02 = true }, { "Meadow_02" }), 0, "first sight is not an opening")
end)

t.test("barrier size: thin anchor kept, otherwise 16 x 20 x 1", function()
	local d = BarrierLogic.size(nil)
	t.eq(d.x, 16)
	t.eq(d.y, 20)
	t.eq(d.z, 1)
	local thin = BarrierLogic.size({ x = 16, y = 20, z = 0.5 })
	t.eq(thin.z, 0.5)
	local fat = BarrierLogic.size({ x = 16, y = 20, z = 16 })
	t.eq(fat.z, 1)
	t.eq(BarrierLogic.size({ x = 0, y = 0, z = 0 }).x, 16)
end)

t.test("glide starts at the pad and ends on the landing", function()
	local from = { x = 0, y = 600, z = 0 }
	local to = { x = 800, y = 40, z = -480 }
	local p0 = GlideMotion.sample(from, to, 0)
	local p1 = GlideMotion.sample(from, to, 1)
	t.near(p0.x, 0, 1e-9)
	t.near(p0.y, 600, 1e-9)
	t.near(p1.x, 800, 1e-9)
	t.near(p1.y, 40, 1e-9)
	t.near(p1.z, -480, 1e-9)
	local lo = GlideMotion.sample(from, to, -5)
	local hi = GlideMotion.sample(from, to, 9)
	t.near(lo.x, 0, 1e-9, "clamped low")
	t.near(hi.x, 800, 1e-9, "clamped high")
end)

t.test("glide progresses steadily toward the landing and the heading is a unit vector", function()
	local from = { x = 0, y = 100, z = 0 }
	local to = { x = 300, y = 100, z = 0 }
	local lastX = -1
	for i = 0, 20 do
		local p, d = GlideMotion.sample(from, to, i / 20)
		t.ok(p.x >= lastX, "x never goes backwards")
		lastX = p.x
		t.near(math.sqrt(d.x * d.x + d.y * d.y + d.z * d.z), 1, 1e-6)
	end
	local mid = GlideMotion.sample(from, to, 0.5)
	t.ok(mid.y > 100, "arcs above the straight line")
end)

t.test("a zero-length glide still gives a valid heading", function()
	local p, d = GlideMotion.sample({ x = 5, y = 5, z = 5 }, { x = 5, y = 5, z = 5 }, 0.5)
	t.ok(p.y >= 5)
	t.near(math.sqrt(d.x * d.x + d.y * d.y + d.z * d.z), 1, 1e-6)
end)

local FarLodLogic = require("../src/Client/World/FarLodLogic")

t.test("far LOD: distance to bounds is 0 inside and Euclidean outside", function()
	local b = { min = { x = 0, y = 0, z = 0 }, max = { x = 10, y = 10, z = 10 } }
	t.eq(FarLodLogic.distanceToBounds({ x = 5, y = 5, z = 5 }, b), 0)
	t.eq(FarLodLogic.distanceToBounds({ x = 13, y = 5, z = 14 }, b), 5)
end)

t.test("far LOD: hysteresis between hide and show distances", function()
	t.eq(FarLodLogic.nextShown(true, 500, 380, 420), true)
	t.eq(FarLodLogic.nextShown(true, 400, 380, 420), true, "still shown inside the show band")
	t.eq(FarLodLogic.nextShown(true, 300, 380, 420), false)
	t.eq(FarLodLogic.nextShown(false, 400, 380, 420), false, "stays hidden until past the show distance")
	t.eq(FarLodLogic.nextShown(false, 430, 380, 420), true)
end)

t.test("far LOD: swap distances follow the streaming radius", function()
	local h, s = FarLodLogic.thresholds(448)
	t.eq(h, 408)
	t.eq(s, 458)
	h, s = FarLodLogic.thresholds(640)
	t.eq(h, 600, "640: hide at 600")
	t.eq(s, 650, "640: show at 650")
	h, s = FarLodLogic.thresholds(nil)
	t.eq(h, FarLodLogic.HIDE_INSIDE, "no radius: the defaults")
	t.eq(s, FarLodLogic.SHOW_OUTSIDE)
	for _, r in { 256, 448, 512, 640, 1024 } do
		local hh, ss = FarLodLogic.thresholds(r)
		t.ok(hh < r and r < ss, "the streaming radius sits inside the hysteresis band at " .. r)
		t.ok(ss - hh >= 40, "a band wide enough not to flicker at " .. r)
	end
	t.eq(FarLodLogic.nextShown(true, 620, 600, 650), true, "640: still the far mesh at 620 once shown")
	t.eq(FarLodLogic.nextShown(true, 590, 600, 650), false)
	t.eq(FarLodLogic.nextShown(false, 640, 600, 650), false, "640: stays detail until 650")
	t.eq(FarLodLogic.nextShown(false, 651, 600, 650), true)
end)

t.test("far LOD: the contract radius gives the defaults", function()
	local World = require("../src/Shared/Contracts/World")
	local h, s = FarLodLogic.thresholds(World.Streaming.targetRadius)
	t.ok(h < World.Streaming.targetRadius and World.Streaming.targetRadius < s)
	t.eq(FarLodLogic.DEFAULT_RADIUS, World.Streaming.targetRadius, "default radius matches World.Streaming")
end)

t.test("far LOD: the far mesh stands in for Stages, massif cells and Landmark, never the Rim, Underside or LandmarkFar", function()
	t.eq(FarLodLogic.hidesDetail({ "Stages", "Meadow_01", "Art", "NW", "T_Ground_Flat_A", "T_Ground_Flat_A" }), true)
	t.eq(FarLodLogic.hidesDetail({ "Stages", "Meadow_01", "Collision", "Ground" }), true)
	t.eq(FarLodLogic.hidesDetail({ "Shell", "Massif_1_2", "T_Massif_A" }), true)
	t.eq(FarLodLogic.hidesDetail({ "Shell", "Chunk_0_0", "Art", "NE", "X" }), true)
	t.eq(FarLodLogic.hidesDetail({ "Landmark", "L_Tree_Part1" }), true)
	t.eq(FarLodLogic.hidesDetail({ "Shell", "Underside", "T_Underside_A", "T_Underside_A" }), false, "underside is not in the far mesh")
	t.eq(FarLodLogic.hidesDetail({ "Shell", "Rim", "T_Rock_Cliff_64_H48_A", "T_Rock_Cliff_64_H48_A" }), false, "the rim stays drawn from afar")
	t.eq(FarLodLogic.hidesDetail({ "Shell", "Rim", "T_Rock_Lip_32_B" }), false)
	t.eq(FarLodLogic.hidesDetail({ "Shell", "Collision", "Massif" }), false)
	t.eq(FarLodLogic.hidesDetail({ "Shell" }), false, "the Shell model itself has no parts")
	t.eq(FarLodLogic.hidesDetail({ "LandmarkFar", "L_Tree_Far" }), false)
	t.eq(FarLodLogic.hidesDetail({ "FarLod", "FarLod_Meadow" }), false, "an old in-Workspace far mesh is not detail")
	t.eq(FarLodLogic.hidesDetail({}), false, "not under the island")
end)

t.test("far LOD: far mesh and detail never draw together", function()
	for _, far in { true, false } do
		for _, lm in { true, false } do
			local v = FarLodLogic.visibility(far, lm)
			t.eq(v.farMesh, far)
			t.ok(v.farMesh ~= v.detail, "exactly one of far mesh and detail")
		end
	end
	t.eq(FarLodLogic.visibility(true, true).landmarkFar, true, "from afar the landmark's far mesh stands in")
	t.eq(FarLodLogic.visibility(false, true).landmarkFar, false, "near, with the Landmark streamed in, LandmarkFar hides")
	t.eq(FarLodLogic.visibility(false, false).landmarkFar, true, "near but not streamed yet: keep LandmarkFar")
end)

t.test("far LOD: walking out and back swaps once each way", function()
	local shown = true
	local swaps = 0
	local path = { 600, 450, 410, 390, 379, 300, 0, 300, 400, 419, 421, 600 }
	for _, d in path do
		local now = FarLodLogic.nextShown(shown, d, 380, 420)
		if now ~= shown then
			swaps += 1
		end
		shown = now
	end
	t.eq(swaps, 2)
	t.eq(shown, true)
end)

t.test("gate11: the wall fills the arch opening, keeps its base, and stays inside every arch", function()
	local s, lift = BarrierLogic.fill(BarrierLogic.DEFAULT_SIZE)
	t.eq(s.y, 24)
	t.near(lift - s.y / 2, -BarrierLogic.DEFAULT_SIZE.y / 2, 1e-9, "same base")
	t.ok(s.y < 26 and s.x < 32 and s.z < 6, "inside the smallest arch, 32 x 26 x 6")
end)

return t.finish()
