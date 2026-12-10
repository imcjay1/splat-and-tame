--!strict
local t = require("./lib/t")
local Rig = require("../src/Client/UI/CameraRig")
local Style = require("../src/Client/UI/CinematicStyle")

local cam = Style.camera

t.test("orbit radius scales with the model and stays inside the band", function()
	local small = Rig.distance(1.5, 1.5, 1.5, 1, cam)
	local mid = Rig.distance(4, 4, 4, 1, cam)
	local secret = Rig.distance(13, 9, 10, 1, cam)
	t.ok(small <= mid and mid < secret, "bigger creature, further camera")
	t.ok(secret <= cam.maxDistance + 1e-9, "capped")
	t.ok(small >= cam.minDistance - 1e-9, "small creature still gets the minimum framing")
end)

t.test("the camera is never inside the creature at any dolly", function()
	for _, size in { { 0.8, 0.8, 0.8 }, { 2, 2, 2 }, { 5, 3, 4 }, { 13, 8, 9 }, { 20, 10, 14 } } do
		local br = Rig.boundingRadius(size[1], size[2], size[3])
		for _, dolly in { 0.4, 0.55, 0.7, 1.0 } do
			local d = Rig.distance(size[1], size[2], size[3], dolly, cam)
			t.ok(d >= Rig.MIN_CLEAR, "never closer than 4 studs")
			t.ok(d > br * 1.1, "outside the bounding sphere for size " .. size[1] .. " dolly " .. dolly)
		end
	end
end)

t.test("a wall pulls the camera in to 1.5 studs before it", function()
	local len, blocked = Rig.pullIn(20, 12, nil)
	t.near(len, 10.5, 1e-9)
	t.eq(blocked, false)
	local clear, b2 = Rig.pullIn(20, nil, nil)
	t.eq(clear, 20)
	t.eq(b2, false)
	local past, b3 = Rig.pullIn(20, 25, nil)
	t.eq(past, 20, "a hit beyond the wanted spot changes nothing")
	t.eq(b3, false)
end)

t.test("a wall right behind the creature is blocked and clamps to the floor", function()
	local len, blocked = Rig.pullIn(20, 5, nil)
	t.eq(blocked, true)
	t.eq(len, Rig.MIN_CLEAR)
	-- a big creature raises the floor
	local floor = Rig.floorFor(Rig.boundingRadius(13, 8, 9))
	local len2, blocked2 = Rig.pullIn(30, 9, floor)
	t.eq(blocked2, true)
	t.eq(len2, floor)
	t.ok(floor > Rig.MIN_CLEAR)
end)

t.test("pulling in is instant, backing out is eased", function()
	t.eq(Rig.smooth(10, 6, 0.016), 6)
	local out = Rig.smooth(6, 14, 0.016)
	t.ok(out > 6 and out < 14)
	t.eq(Rig.smooth(nil, 9, 0.016), 9)
end)

t.test("orbit offset is on a circle of the given radius", function()
	for _, yaw in { 0, 0.7, 2.1, math.pi } do
		local x, z = Rig.orbitOffset(yaw, 12)
		t.near(math.sqrt(x * x + z * z), 12, 1e-9)
	end
end)

return t.finish()
