--!strict
local t = require("./lib/t")
local MotionLogic = require("../src/Server/Creatures/MotionLogic")
local PathLogic = require("../src/Server/Creatures/PathLogic")

t.test("motion thresholds: idle, walk, run", function()
	t.eq(MotionLogic.motionFor(0, 5), "idle")
	t.eq(MotionLogic.motionFor(0.2, 5), "idle")
	t.eq(MotionLogic.motionFor(5, 5), "walk")
	t.eq(MotionLogic.motionFor(7, 5), "run", "fleeing at 7 vs walk 5")
	t.eq(MotionLogic.motionFor(1.5, 1), "walk", "a very slow walker is not running")
	t.eq(MotionLogic.motionFor(14, 6), "run")
end)

t.test("motion updates only on a visible change", function()
	t.ok(MotionLogic.needsUpdate(nil, 0, "idle", 0))
	t.ok(not MotionLogic.needsUpdate("idle", 0, "idle", 0))
	t.ok(MotionLogic.needsUpdate("idle", 0, "walk", 4))
	t.ok(not MotionLogic.needsUpdate("walk", 4, "walk", 4.3))
	t.ok(MotionLogic.needsUpdate("walk", 4, "walk", 5.2))
end)

t.test("clip prefix guard", function()
	t.eq(MotionLogic.cleanClip("Armature|Idle"), "Idle")
	t.eq(MotionLogic.cleanClip("Idle"), "Idle")
	t.eq(MotionLogic.cleanClip("Rig|Armature|Celebrate"), "Celebrate")
end)

t.test("ring points sit on the circle", function()
	local pts = MotionLogic.ringPoints(12, 4)
	t.eq(#pts, 12)
	for _, p in pts do
		t.near(math.sqrt(p.x * p.x + p.z * p.z), 4, 1e-9)
	end
end)

t.test("sweep path spans the box and stays inside it", function()
	local pts = PathLogic.sweep(-100, 100, -40, 40, 15, 8, 9, 0.5, false)
	t.eq(#pts, 9)
	t.near(pts[1].x, -100, 1e-9)
	t.near(pts[9].x, 100, 1e-9)
	for _, p in pts do
		t.ok(p.z >= -40 - 1e-9 and p.z <= 40 + 1e-9)
		t.ok(p.y >= 15 - 1e-9 and p.y <= 23 + 1e-9)
	end
	local rev = PathLogic.sweep(-100, 100, -40, 40, 15, 8, 9, 0.5, true)
	t.near(rev[1].x, 100, 1e-9)
end)

t.test("walker advances at the asked distance and ping-pongs", function()
	local pts = PathLogic.sweep(0, 100, 0, 0, 10, 0, 5, 0, false)
	local w = { seg = 1, along = 0, dir = 1 }
	local x, _, _, dx = PathLogic.advance(w, pts, 30)
	t.near(x, 30, 1e-6)
	t.ok(dx > 0)
	x = PathLogic.advance(w, pts, 70)
	t.near(x, 100, 1e-6, "reached the end")
	local x2, _, _, dx2 = PathLogic.advance(w, pts, 20)
	t.near(x2, 80, 1e-6, "bounced back")
	t.ok(dx2 < 0, "heading reversed")
	-- many small steps never overshoot or leave the path
	for _ = 1, 2000 do
		local px = PathLogic.advance(w, pts, 3.7)
		t.ok(px >= -1e-6 and px <= 100 + 1e-6)
	end
	local rng = function() return 0.99 end
	local w2 = PathLogic.newWalker(pts, rng)
	t.ok(w2.seg >= 1 and w2.seg <= #pts - 1)
end)

t.test("reveal window stays inside 5 to 10 s", function()
	t.eq(MotionLogic.revealWindow(7), 7)
	t.eq(MotionLogic.revealWindow(9), 9)
	t.eq(MotionLogic.revealWindow(2), 5)
	t.eq(MotionLogic.revealWindow(30), 10)
end)

return t.finish()
