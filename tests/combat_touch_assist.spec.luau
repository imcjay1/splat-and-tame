--!strict
-- aim11: strong touch / gamepad aim assist. Selection scoring, stickiness and switching, camera help, auto-fire rules and a
-- simulated jittery touch aim (hit rate before and after).
local t = require("./lib/t")
local TA = require("../src/Client/Blaster/TouchAssist")
local AM = require("../src/Client/Blaster/AimMath")

local function cand(uid: string, sx: number, sy: number, dist: number, boss: boolean?, sr: number?): TA.Cand
	return { uid = uid, sx = sx, sy = sy, dist = dist, boss = boss == true, sr = sr or 0 }
end

t.test("touch radius: wide on touch and gamepad, none for mouse unless enabled", function()
	t.ok(TA.radius("Touch", 390) >= 100, "about a quarter of the short side")
	t.ok(TA.radius("Touch", 390) > TA.radius("Gamepad", 390))
	t.eq(TA.radius("Mouse", 720), 0)
	t.ok(TA.radius("Mouse", 720, true) > 0)
	t.eq(TA.pick({ cand("a", 400, 200, 10) }, 400, 200, TA.radius("Mouse", 720), nil), nil, "no effect for mouse")
end)

t.test("pick: nearest on screen wins, world distance breaks ties, outside the radius is nothing", function()
	local r = 105
	local p = TA.pick({ cand("far", 480, 200, 20), cand("near", 440, 200, 20) }, 400, 200, r, nil)
	t.eq(p and p.uid, "near")
	local q = TA.pick({ cand("close", 440, 200, 10), cand("distant", 440, 200, 90) }, 400, 200, r, nil)
	t.eq(q and q.uid, "close")
	t.eq(TA.pick({ cand("x", 700, 200, 10) }, 400, 200, r, nil), nil)
end)

t.test("pick: an Alpha and its big hit volume beat a nearer small pet", function()
	local r = 105
	-- the Alpha's centre is 90 px away but its body is 60 px wide: its edge is 30 px away
	local p = TA.pick({ cand("pet", 440, 200, 30), cand("alpha", 490, 200, 40, true, 60) }, 400, 200, r, nil)
	t.eq(p and p.uid, "alpha")
	-- a body whose centre is off the cone but whose edge is inside is still picked
	local e = TA.pick({ cand("alpha", 540, 200, 40, true, 60) }, 400, 200, r, nil)
	t.eq(e and e.uid, "alpha")
end)

t.test("stickiness: the lock holds against a slightly nearer rival and out to radius x STICK", function()
	local r = 105
	local cs = { cand("locked", 470, 200, 20), cand("rival", 450, 200, 20) }
	t.eq(TA.pick(cs, 400, 200, r, nil).uid, "rival", "no lock: the nearer one")
	t.eq(TA.pick(cs, 400, 200, r, "locked").uid, "locked", "locked: sticks")
	local far = { cand("locked", 400 + r * 1.4, 200, 20) }
	t.eq(TA.pick(far, 400, 200, r, "locked").uid, "locked", "kept past the normal radius")
	t.eq(TA.pick(far, 400, 200, r, nil), nil, "but not acquired there")
	t.eq(TA.pick({ cand("locked", 400 + r * 1.7, 200, 20) }, 400, 200, r, "locked"), nil, "released past STICK")
end)

t.test("swipe switching: a clear swipe toward another creature, not a vague one", function()
	local r = 105
	local cs = { cand("a", 440, 200, 20), cand("b", 340, 200, 20), cand("c", 400, 120, 20) }
	local s = TA.swipeSwitch(cs, 400, 200, r, "a", -30, 0)
	t.eq(s and s.uid, "b", "swipe left goes to the one on the left")
	t.eq(TA.swipeSwitch(cs, 400, 200, r, "a", 3, 1), nil, "a tiny drift never switches")
	t.eq(TA.swipeSwitch(cs, 400, 200, r, "a", 30, 0), nil, "swipe right with only the locked one there: nothing")
	local up = TA.swipeSwitch(cs, 400, 200, r, "a", 0, -40)
	t.eq(up and up.uid, "c")
	local diag = TA.swipeSwitch({ cand("a", 440, 200, 20), cand("d", 400, 320, 20) }, 400, 200, r, "a", 30, 0)
	t.eq(diag, nil, "a swipe at 90 degrees to the rival does not switch")
end)

t.test("camera help: friction near a lock, pull only while moving, never fights a swipe away", function()
	local cone = 25
	local f0, p0 = TA.camera(0, 0.5, 1, cone)
	t.near(f0, TA.CAM_FRICTION_MIN, 1e-9)
	t.ok(p0 > 0, "pull while moving toward it")
	local _, still = TA.camera(5, 0, 1, cone)
	t.eq(still, 0, "no pull when the camera is still")
	local fo, po = TA.camera(cone + 1, 1, 1, cone)
	t.eq(fo, 1); t.eq(po, 0)
	local fa, pa = TA.camera(5, 1, -1, cone)
	t.eq(fa, 1, "swiping away: no friction"); t.eq(pa, 0, "swiping away: no pull")
	local _, far = TA.camera(24, 1, 1, cone)
	local _, near = TA.camera(4, 1, 1, cone)
	t.ok(near > far, "stronger pull closer to the target")
	local _, big = TA.camera(10, 5, 1, cone)
	local _, small = TA.camera(10, 0.2, 1, cone)
	t.ok(big > small, "blended by input size")
end)

t.test("auto-fire: touch only, setting on, locked past the dwell", function()
	t.ok(TA.autoFire("Touch", true, true, 0.5, true))
	t.ok(not TA.autoFire("Touch", false, true, 0.5, true), "respects the Settings toggle")
	t.ok(not TA.autoFire("Mouse", true, true, 0.5, true), "never on mouse")
	t.ok(not TA.autoFire("Gamepad", true, true, 0.5, true))
	t.ok(not TA.autoFire("Touch", true, false, 0.5, true), "needs a lock")
	t.ok(not TA.autoFire("Touch", true, true, 0.05, true), "a drive-by look does not fire")
end)

------------------------------------------------------------------------ jittery touch simulation
local seed = 12345
local function rnd(): number
	seed = (seed * 1103515245 + 12345) % 2147483648
	return seed / 2147483648
end
local function gauss(): number
	return (rnd() + rnd() + rnd() + rnd() - 2) * 1.7
end

local PX_PER_DEG = 6
local function sim(mode: string): number
	seed = 4242
	local hits, shots = 0, 0
	for run = 1, 400 do
		-- the intended target (pet 2.2 deg, Alpha 5 deg) and two distractors 8 to 20 degrees away
		local boss = run % 5 == 0
		local hitDeg = if boss then 5 else 2.2
		local tx, ty = 0, 0
		local others = {}
		for _ = 1, 2 do
			local a, d = rnd() * 6.283, 8 + rnd() * 12
			table.insert(others, { x = math.cos(a) * d, y = math.sin(a) * d })
		end
		-- the player is pointing roughly at it: 0 to 22 degrees off, then a hand that drifts and jitters
		local a0, d0 = rnd() * 6.283, rnd() * 22
		local ax, ay = math.cos(a0) * d0, math.sin(a0) * d0
		local lock: string? = nil
		for _ = 1, 8 do
			ax += gauss() * 1.2 -- drift
			ay += gauss() * 1.2
			local jx, jy = ax + gauss() * 2.5, ay + gauss() * 2.5 -- the aim this shot
			local sx, sy = jx, jy
			if mode == "old" then
				local cs = {}
				table.insert(cs, { uid = "t", angle = math.sqrt((jx - tx) ^ 2 + (jy - ty) ^ 2), boss = boss, dist = 30 })
				for i, o in others do
					table.insert(cs, { uid = "o" .. i, angle = math.sqrt((jx - o.x) ^ 2 + (jy - o.y) ^ 2), boss = false, dist = 30 })
				end
				local c = AM.pickCone(cs, AM.CONE_DEG)
				if c then
					local p = if c.uid == "t" then { x = tx, y = ty } else others[tonumber(string.sub(c.uid, 2)) :: number]
					sx, sy = p.x, p.y
				end
			elseif mode == "new" then
				-- the crosshair sits at the aim point; creatures are at fixed angles, so screen offsets are relative
				local cs: { TA.Cand } = {
					cand("t", (tx - jx) * PX_PER_DEG, (ty - jy) * PX_PER_DEG, 30, boss, if boss then 24 else 0),
				}
				for i, o in others do
					table.insert(cs, cand("o" .. i, (o.x - jx) * PX_PER_DEG, (o.y - jy) * PX_PER_DEG, 30))
				end
				local c = TA.pick(cs, 0, 0, TA.radius("Touch", 390), lock)
				lock = if c then c.uid else nil
				if c then
					local p = if c.uid == "t" then { x = tx, y = ty } else others[tonumber(string.sub(c.uid, 2)) :: number]
					sx, sy = p.x, p.y
					-- the camera pull while the player keeps nudging the view (a shot every 0.25 s)
					local errDeg = math.sqrt((p.x - ax) ^ 2 + (p.y - ay) ^ 2)
					local _, pull = TA.camera(errDeg, 0.6, 1, TA.radius("Touch", 390) / PX_PER_DEG)
					local step = math.min(errDeg, pull * 0.25)
					if errDeg > 1e-6 then
						ax += (p.x - ax) / errDeg * step
						ay += (p.y - ay) / errDeg * step
					end
				end
			end
			shots += 1
			if math.sqrt((sx - tx) ^ 2 + (sy - ty) ^ 2) <= hitDeg then
				hits += 1
			end
		end
	end
	return hits / shots
end

t.test("simulated jittery touch aim: the new assist hits far more than none or the old cone", function()
	local none, old, new = sim("none"), sim("old"), sim("new")
	print(string.format("HIT RATE  no assist %.1f%%   old 12deg cone %.1f%%   new assist %.1f%%", none * 100, old * 100, new * 100))
	t.ok(new > old + 0.15, "new beats old by at least 15 points")
	t.ok(old > none, "old beats none")
	t.ok(new >= 0.6, "new lands at least 60% of shots")
end)

t.test("onb1: auto-fire never plays the game: the first pets are pressed for, and an idle player catches nothing", function()
	t.ok(not TA.playing(0, 0, true), "a brand-new player presses the button")
	t.ok(not TA.playing(1, 0, true))
	t.ok(TA.playing(2, 0.5, false), "then it helps")
	t.ok(not TA.playing(50, 10, false), "standing idle")
	t.ok(TA.playing(50, 10, true), "a thumb resting on the stick is walking")
	t.ok(not TA.autoFire("Touch", true, true, 0.5, false))
end)

t.test("autoFire setting: old saves gain it ON, the server accepts it, the Settings row defaults ON", function()
	local PlayerData = require("../src/Shared/Contracts/PlayerData") :: any
	local PanelModels = require("../src/Client/UI/PanelModels") :: any
	local old = PlayerData.default(1000) :: any
	old.settings.autoFire = nil
	local m = PlayerData.migrate(old, 1000) :: any
	t.eq(m.settings.autoFire, true)
	local rows = PanelModels.settingsRows({})
	local found = false
	for _, r in rows do
		if r.key == "autoFire" then
			found = true
			t.eq(r.on, true)
		end
	end
	t.ok(found, "Settings has an auto fire row")
	local off = PanelModels.settingsRows({ autoFire = false })
	for _, r in off do
		if r.key == "autoFire" then
			t.eq(r.on, false)
		end
	end
end)

return t.finish()
