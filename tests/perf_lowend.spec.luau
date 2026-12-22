--!strict
-- 22 Dec, low-end phones: packed clips, when a device counts as slow, and animal detail by device.
local t = require("./lib/t")
local Codec = require("../src/Shared/Clips/ClipCodec")
local Slow = require("../src/Client/World/SlowLogic")

t.test("a clip survives being packed", function()
	local s = math.sin(math.rad(35))
	local clip = {
		len = 1.25,
		tracks = {
			Head = {
				{ t = 0, x = 0, y = 0, z = 0, qx = 0, qy = 0, qz = 0, qw = 1, style = 1, dir = 1 },
				{ t = 0.5, x = -3.5, y = 164.2, z = 0.01, qx = s, qy = 0, qz = 0, qw = math.cos(math.rad(35)), style = 6, dir = 3 },
			},
			Tail1 = { { t = 1.25, x = 1, y = 2, z = 3, qx = 0, qy = -s, qz = 0, qw = -math.cos(math.rad(35)), style = 4, dir = 2 } },
		},
	}
	local text = Codec.encode(clip)
	local back = Codec.decode(text)
	assert(back)
	t.near(back.len, 1.25, 1e-4)
	t.eq(#back.tracks.Head, 2)
	local k = back.tracks.Head[2]
	t.near(k.t, 0.5, 1e-4)
	t.near(k.x, -3.5, 2e-3)
	t.near(k.y, 164.2, 2e-3)
	t.near(k.qx, s, 1e-4)
	t.near(k.qw, math.cos(math.rad(35)), 1e-3)
	t.eq(k.style, 6)
	t.eq(k.dir, 3)
	-- the same turn written with a negative w comes back as its positive twin
	local tail = back.tracks.Tail1[1]
	t.near(tail.qy, s, 1e-4)
	t.ok(tail.qw > 0)
end)

t.test("broken text is refused, not half read", function()
	t.eq(Codec.decode(""), nil)
	t.eq(Codec.decode("1|1|1|"), nil)
	local text = Codec.encode({ len = 1, tracks = { A = { { t = 0, x = 0, y = 0, z = 0, qx = 0, qy = 0, qz = 0, qw = 1, style = 1, dir = 1 } } } })
	t.eq(Codec.decode(string.sub(text, 1, #text - 6)), nil)
end)

local function run(fps: number, seconds: number, state: Slow.State?): (Slow.State, number?)
	local s = state or Slow.new()
	for i = 1, math.floor(fps * seconds) do
		if Slow.frame(s, 1 / fps) then
			return s, i / fps
		end
	end
	return s, nil
end

t.test("slow device: found in under half a minute, a healthy 30 fps phone is not", function()
	local s, at = run(20, 60)
	t.ok(s.slow and at ~= nil and (at :: number) < 30, "20 fps is slow")
	t.ok(not run(30, 300).slow, "30 fps is fine")
	t.ok(not run(60, 300).slow)
end)

t.test("slow device: loading stutter and one hitch do not count", function()
	local s = run(10, Slow.SETTLE - 1)
	t.ok(not run(60, 60, s).slow, "a rough start is forgiven")
	local h = run(60, 20)
	Slow.frame(h, 5)
	t.eq(h.bad, 0)
end)

t.test("animal detail never rises as the device gets weaker", function()
	local d, p, l = Slow.detail("desktop", false), Slow.detail("phone", false), Slow.detail("phone", true)
	t.ok(d.distance > p.distance and p.distance > l.distance)
	t.ok(d.near > p.near and p.near > l.near)
	t.ok(l.distance >= 128, "an animal you can shoot at still moves")
	t.ok(l.unseenStep <= 0.3, "an unseen animal keeps time: the kit is stepped at most 0.3 s at once")
end)

return t.finish()
