--!strict
-- creatures/big1: hit volume, server box check, damage-number merging, no Size writes on hit, boss bar model,
-- big-creature knockback, pose-compare tolerance and the creature height rule.
local t = require("./lib/t")
local HV = require("../src/Shared/Logic/HitVolume")
local CM = require("../src/Server/Creatures/CombatMath")
local NM = require("../src/Client/Blaster/NumberMerge")
local BB = require("../src/Client/Blaster/BossBarModel")
local HR = require("../src/Server/Creatures/HeightRule")
local JM = require("../src/Client/Blaster/JuiceMath")
local fs = require("@lune/fs")

t.test("big1: the hit volume encloses the visible bounds with a margin", function()
	for _, s in { { 2, 2, 2 }, { 9.6, 14, 22 }, { 30, 18, 40 }, { 0.6, 0.5, 0.8 } } do
		local hx, hy, hz = HV.halfExtents(s[1], s[2], s[3])
		t.ok(hx > s[1] / 2 and hy > s[2] / 2 and hz > s[3] / 2, "strictly bigger than the bounds")
		t.ok(hx >= HV.MIN_HALF and hy >= HV.MIN_HALF and hz >= HV.MIN_HALF, "never thinner than the minimum")
		-- every corner of the bounds, turned with the creature, is inside the turned volume
		for _, yaw in { 0, 0.7, 2.4, -1.1 } do
			for _, sx in { -1, 1 } do
				for _, sy in { -1, 1 } do
					for _, sz in { -1, 1 } do
						local wx, wz = HV.turn(sx * s[1] / 2, sz * s[3] / 2, yaw)
						t.ok(HV.contains(10 + wx, 5 + sy * s[2] / 2, -3 + wz, 10, 5, -3, yaw, hx, hy, hz), "corner inside")
					end
				end
			end
		end
	end
end)

t.test("big1: the server accepts a shot anywhere on the volume", function()
	-- an Alpha-sized box (20 x 14 x 30), 40 studs away and turned; aim at points spread over the whole box
	local hx, hy, hz = HV.halfExtents(20, 14, 30)
	local cx, cy, cz, yaw = 0, 10, 40, 0.6
	local ox, oy, oz = 0, 4, 0
	local cands = { { t = 0, x = cx, y = cy, z = cz } }
	for _, u in { -0.95, -0.5, 0, 0.5, 0.95 } do
		for _, v in { -0.95, 0, 0.95 } do
			for _, w in { -0.95, 0, 0.95 } do
				local wx, wz = HV.turn(u * hx, w * hz, yaw)
				local px, py, pz = cx + wx, cy + v * hy, cz + wz
				local dx, dy, dz = px - ox, py - oy, pz - oz
				t.ok(HV.rayEntry(ox, oy, oz, dx, dy, dz, cx, cy, cz, yaw, hx, hy, hz) ~= nil, "ray enters")
				t.eq(CM.boxMatch(ox, oy, oz, dx, dy, dz, cands, yaw, hx, hy, hz, 0, 120, HV.rayEntry), 1)
			end
		end
	end
	-- a shot clearly beside it, behind the shooter, or out of range is refused
	t.eq(CM.boxMatch(ox, oy, oz, 1, 0, 0, cands, yaw, hx, hy, hz, 0, 120, HV.rayEntry), nil)
	t.eq(CM.boxMatch(ox, oy, oz, 0, 0, -1, cands, yaw, hx, hy, hz, 0, 120, HV.rayEntry), nil)
	t.eq(CM.boxMatch(ox, oy, oz, 0, 0.15, 1, cands, yaw, hx, hy, hz, 0, 5, HV.rayEntry), nil)
	-- inside the volume (camera in a huge model) still counts
	t.eq(HV.rayEntry(cx, cy, cz, 0, 0, 1, cx, cy, cz, yaw, hx, hy, hz), 0)
end)

t.test("big1: big creatures are not shoved by hits and dodge less", function()
	t.eq(CM.bigness(2), 0)
	t.eq(CM.bigness(10), 1)
	t.near(CM.knockbackFor(0.9, 0), 0.9, 1e-9)
	t.eq(CM.knockbackFor(0.9, 1), 0)
	t.ok(CM.dodgeScaleFor(1) < CM.dodgeScaleFor(0), "fewer dodges")
	t.near(JM.hitReactScale(2), 1, 1e-9)
	t.ok(JM.hitReactScale(15) <= 0.25, "small hit reaction on an Alpha")
	t.ok(not JM.restartWobble(0.1), "no restart mid-swing")
	t.ok(JM.restartWobble(-1) and JM.restartWobble(0.5), "restart when idle or settled")
end)

t.test("big1: damage numbers merge per 0.2 s", function()
	local st = NM.new()
	local a, fa = NM.offer(st, "alpha", 0, 3, false)
	local b, fb = NM.offer(st, "alpha", 0.1, 4, true)
	local c, fc = NM.offer(st, "alpha", 0.19, 2, false)
	t.ok(fa and not fb and not fc, "one number for three hits")
	t.eq(a.id, b.id)
	t.eq(c.total, 9)
	t.ok(c.crit, "a crit turns the merged number gold")
	local d, fd = NM.offer(st, "alpha", 0.25, 1, false)
	t.ok(fd and d.id ~= a.id and d.total == 1, "a new number after the window")
	local e, fe = NM.offer(st, "other", 0.26, 5, false)
	t.ok(fe and e.total == 5, "creatures never share a number")
	NM.prune(st, 10)
	t.eq(next(st.slots), nil)
end)

t.test("big1: no server code sets a creature's Size or scale on hit", function()
	local src = fs.readFile("src/Server/Creatures/CreatureService.luau")
	-- the hit path: from the damage function through the shot handler to the movement loop
	local from = string.find(src, "local paint, added, done = CombatMath.applyDamage", 1, true)
	local to = string.find(src, "-------------------------------------------------------------------------------- movement loop", 1, true)
	t.ok(from ~= nil and to ~= nil and from < to, "found the hit path")
	local hit = string.sub(src, (from :: number) - 3000, to :: number)
	t.eq(string.find(hit, "%.Size%s*="), nil, "no .Size write on the hit path")
	t.eq(string.find(hit, "ScaleTo"), nil, "no ScaleTo on the hit path")
	t.eq(string.find(hit, ":PivotTo"), nil, "no PivotTo on the hit path")
	for _, f in { "CombatService.luau", "CombatNet.luau" } do
		local s = fs.readFile("src/Server/Creatures/" .. f)
		t.eq(string.find(s, "%.Size%s*="), nil, f .. " writes no Size")
		t.eq(string.find(s, "ScaleTo"), nil, f .. " never rescales")
	end
end)

t.test("big1: boss bar model", function()
	local base = { key = "a", alpha = true, radius = 4, paint = 0.37, lastHitAge = 1, aimed = false, dist = 30 }
	t.ok(BB.qualifies(base), "an Alpha you just hit")
	t.ok(not BB.qualifies({ key = "b", alpha = false, radius = 2, paint = 0.3, lastHitAge = 0.5, aimed = true, dist = 5 }), "small creatures never")
	t.ok(BB.qualifies({ key = "c", alpha = false, radius = 8, paint = 0, lastHitAge = nil, aimed = true, dist = 5 }), "a big one you aim at")
	t.ok(not BB.qualifies({ key = "d", alpha = true, radius = 8, paint = 0.2, lastHitAge = 20, aimed = false, dist = 5 }), "not after the fight")
	t.ok(not BB.qualifies({ key = "e", alpha = true, radius = 8, paint = 1, lastHitAge = 0, aimed = true, dist = 5 }), "not once tamed")
	local pick = BB.pick({
		{ key = "big", alpha = false, radius = 9, paint = 0.5, lastHitAge = 0.2, aimed = true, dist = 10 },
		base,
	})
	t.eq(pick and pick.key, "a")
	t.eq(BB.percent(0.37), 37)
	t.eq(BB.percent(0.999), 99)
	t.eq(BB.percent(0 / 0), 0)
	-- placement: under the coin plate (top centre) and a stage banner, ignoring side blocks and low blocks
	local sw, sh = 844, 390
	local w = BB.width(sw)
	t.ok(w >= 220 and w <= 420, "width clamp")
	local y = BB.top({
		{ x = 319, y = 14, w = 206, h = 42 }, -- coin plate
		{ x = 272, y = 60, w = 300, h = 38 }, -- banner under it
		{ x = 8, y = 14, w = 180, h = 200 }, -- left rail: no overlap
		{ x = 300, y = 340, w = 240, h = 20 }, -- XP bar at the bottom: ignored
	}, sw, w, sh)
	t.eq(y, 60 + 38 + BB.GAP)
	t.eq(BB.top({}, sw, w, sh), BB.MIN_TOP)
end)

t.test("big1: creature height rule keeps fliers low and flags stuck ones", function()
	t.eq(HR.flyY(10, 80), 10 + HR.FLY_MAX)
	t.eq(HR.flyY(10, 0), 10 + HR.FLY_MIN)
	t.eq(HR.flyY(10, 21), 21)
	for _, r in { 0, 0.3, 1 } do
		local y = HR.flyTarget(-5, r)
		t.ok(y >= -5 + HR.FLY_MIN and y <= -5 + HR.FLY_MAX, "target in the band")
	end
	t.ok(not HR.outOfBounds(10 + 3, 10, 3), "a hover creature is fine")
	t.ok(not HR.outOfBounds(10 + HR.FLY_MAX, 10, HR.FLY_MAX), "a flier at the top of its band is fine")
	t.ok(HR.outOfBounds(10 + 45, 10, 3), "45 studs up is out")
	t.ok(HR.outOfBounds(0 / 0, 10, 0), "NaN is out")
	local n, go = HR.strike(0, true)
	n, go = HR.strike(n, true)
	t.ok(not go, "two strikes do not respawn")
	n, go = HR.strike(n, true)
	t.ok(go, "three do")
	t.eq((HR.strike(n, false)), 0)
end)
return t.finish()
