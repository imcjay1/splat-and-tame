--!strict
local t = require("./lib/t")
local A = require("../src/Server/Creatures/AutoTagLogic")

-- robux12 changed this on purpose: the 1.5 s of standing still is gone, Auto Tag works while walking.
t.test("interval: half the blaster's own fire rate, never under a second", function()
	t.near(A.interval(0.2), 1.0, 1e-9)
	t.near(A.interval(0.5), 1.0, 1e-9)
	t.near(A.interval(0.8), 1.6, 1e-9)
	t.ok(A.intervalReady(nil, 0, 0.8), "the first shot waits for nothing")
	t.ok(not A.intervalReady(10, 11.5, 0.8))
	t.ok(A.intervalReady(10, 11.7, 0.8))
	for _, cooldown in { 0.1, 0.35, 0.6, 1.2, 2 } do
		t.ok(A.interval(cooldown) >= 2 * cooldown, "slower than a player's own hand")
	end
end)

t.test("target: nearest in range that can be seen, capped checks", function()
	local cands = { { uid = "c", dist = 30 }, { uid = "a", dist = 10 }, { uid = "b", dist = 20 }, { uid = "far", dist = 90 } }
	t.eq(A.pickTarget(cands, 40, function() return true end, 6), "a")
	t.eq(A.pickTarget(cands, 40, function(u) return u ~= "a" end, 6), "b", "wall in front of the nearest")
	t.eq(A.pickTarget(cands, 40, function() return false end, 6), nil, "never shoots through walls")
	t.eq(A.pickTarget(cands, 5, function() return true end, 6), nil, "out of range")
	local checked = 0
	A.pickTarget(cands, 100, function() checked += 1 return false end, 2)
	t.eq(checked, 2, "check cap")
	t.eq(A.pickTarget({}, 40, function() return true end, 6), nil)
end)

t.test("lure queue: spawn now, queue without a character, spawn once later", function()
	t.eq(A.lureAction(true, false, true), "spawn")
	t.eq(A.lureAction(false, false, true), "queue")
	t.eq(A.lureAction(false, true, false), "wait")
	t.eq(A.lureAction(true, true, false), "spawn")
	t.eq(A.lureAction(true, false, false), "wait", "nothing queued: never a second spawn")
end)

return t.finish()
