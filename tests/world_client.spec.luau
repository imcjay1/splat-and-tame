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
	t.eq(FarLodLogic.nextShown(true, 500), true)
	t.eq(FarLodLogic.nextShown(true, 400), true, "still shown inside the show band")
	t.eq(FarLodLogic.nextShown(true, 300), false)
	t.eq(FarLodLogic.nextShown(false, 400), false, "stays hidden until past the show distance")
	t.eq(FarLodLogic.nextShown(false, 430), true)
end)

return t.finish()
