--!strict
local t = require("./lib/t")
local S = require("../src/Client/Blaster/SfxLogic")

t.test("limiter: 8 per second per key, window slides, keys independent", function()
	local lim = S.newLimiter()
	for i = 1, 8 do
		t.ok(S.allow(lim, "blasterFire", i * 0.1, 8), "play " .. i)
	end
	t.ok(not S.allow(lim, "blasterFire", 0.95, 8), "9th inside a second blocked")
	t.ok(S.allow(lim, "paintHit", 0.95, 8), "other key unaffected")
	t.ok(S.allow(lim, "blasterFire", 1.15, 8), "oldest play aged out")
	t.ok(not S.allow(lim, "blasterFire", 1.16, 8))
end)

t.test("flee cooldown is per creature", function()
	local last = {}
	t.ok(S.cooldownOk(last, "c_1", 10, 3))
	t.ok(not S.cooldownOk(last, "c_1", 12.9, 3))
	t.ok(S.cooldownOk(last, "c_2", 12.9, 3))
	t.ok(S.cooldownOk(last, "c_1", 13.1, 3))
end)

t.test("pitch stays within the variation", function()
	t.near(S.pitch(0, 0.05), 0.95, 1e-9)
	t.near(S.pitch(0.5, 0.05), 1, 1e-9)
	t.near(S.pitch(1, 0.05), 1.05, 1e-9)
end)

t.test("hit detection from the shot position", function()
	local pts = { { 0, 5, 0 }, { 30, 5, 0 } }
	t.ok(S.isHit(0.5, 5, 0, pts, 1.5))
	t.ok(not S.isHit(10, 5, 0, pts, 1.5), "a miss in open air")
	t.ok(not S.isHit(0, 5, 0, {}, 1.5))
end)

return t.finish()
