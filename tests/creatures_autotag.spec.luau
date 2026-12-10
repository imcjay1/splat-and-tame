--!strict
local t = require("./lib/t")
local A = require("../src/Server/Creatures/AutoTagLogic")

t.test("still timer: fires after 1.5 s, resets on movement", function()
	local s = A.newStill(0, 0, 0, 0)
	t.ok(not A.step(s, 1.0, 0, 0, 0, false))
	t.ok(A.step(s, 1.5, 0.1, 0, 0, false), "small drift still counts as still")
	t.ok(not A.step(s, 1.6, 5, 0, 0, false), "moved: resets")
	t.ok(not A.step(s, 2.5, 5, 0, 0, false), "only 0.9 s since the reset")
	t.ok(A.step(s, 3.2, 5, 0, 0, false))
	t.ok(not A.step(s, 3.3, 5, 0, 0, true), "move input stops it at once")
	t.ok(not A.step(s, 4.0, 5, 0, 0, false), "and the hold starts over")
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
