--!strict
local t = require("./lib/t")
local Zones = require("../src/Server/Creatures/Zones")
local ShotMath = require("../src/Server/Creatures/ShotMath")
local Steering = require("../src/Server/Creatures/Steering")
local FlockClock = require("../src/Server/Creatures/FlockClock")
local TameLogic = require("../src/Server/Creatures/TameLogic")
local SpawnLogic = require("../src/Server/Creatures/SpawnLogic")

-- deterministic rng
local function seeded(seed: number): () -> number
	local s = seed
	return function()
		s = (s * 1103515245 + 12345) % 2147483648
		return s / 2147483648
	end
end

---------------------------------------------------------------- zones
t.test("zones: sample stays inside, rotated too", function()
	local rng = seeded(1)
	for _, yaw in { 0, 0.7, math.pi / 2 } do
		local zs = { Zones.make(10, 5, -20, 30, 10, 12, yaw) }
		for _ = 1, 200 do
			local x, y, z = Zones.sample(zs, rng, 1)
			t.ok(Zones.contains(zs[1], x, z, 0.99), "inside shrunk zone")
			t.ok(y >= 0 and y <= 10, "y within height range")
		end
	end
end)

t.test("zones: sample weights zones by area", function()
	local rng = seeded(7)
	local big, small = Zones.make(0, 0, 0, 100, 1, 100, 0), Zones.make(500, 0, 0, 10, 1, 10, 0)
	local inSmall = 0
	for _ = 1, 1000 do
		local x = Zones.sample({ big, small }, rng, 0)
		if x > 400 then
			inSmall += 1
		end
	end
	t.ok(inSmall < 30, "small zone rarely picked, got " .. inSmall)
end)

t.test("zones: clamp and clampToAny", function()
	local z = Zones.make(0, 0, 0, 20, 4, 20, 0)
	local x, w = Zones.clamp(z, 50, 3, 1)
	t.near(x, 9, 1e-6)
	t.near(w, 3, 1e-6)
	local z2 = Zones.make(100, 0, 0, 20, 4, 20, 0)
	local cx = Zones.clampToAny({ z, z2 }, 80, 0, 0)
	t.near(cx, 90, 1e-6, "pulled to nearest zone (the second)")
	t.near(Zones.distance(z, 13, 0), 3, 1e-6)
	t.eq(Zones.nearest({ z, z2 }, 80, 0), 2)
end)

---------------------------------------------------------------- shots
t.test("cooldown: steady rate, jitter tolerance, spam blocked", function()
	local interval = ShotMath.intervalFor(4) -- 0.25
	local tat, ok = 0, false
	ok, tat = ShotMath.cooldownStep(tat, 10, interval, 0.1)
	t.ok(ok)
	ok, tat = ShotMath.cooldownStep(tat, 10.2, interval, 0.1)
	t.ok(ok, "0.05 s early is inside the tolerance")
	ok, tat = ShotMath.cooldownStep(tat, 10.25, interval, 0.1)
	t.ok(not ok, "second shot inside one interval blocked")
	-- 100 attempts over 5 s at 20/s can only land about 20 + burst
	local accepted, state = 0, 0
	for i = 0, 99 do
		local a
		a, state = ShotMath.cooldownStep(state, 20 + i * 0.05, interval, 0.1)
		if a then
			accepted += 1
		end
	end
	t.ok(accepted <= 21 and accepted >= 19, "accepted " .. accepted)
end)

local function shot(over: { [string]: number }?): ShotMath.ShotInput
	local s = {
		ox = 0, oy = 0, oz = 0, rx = 0, ry = 0, rz = 0,
		dx = 0, dy = 0, dz = -1, tx = 0, ty = 0, tz = -30,
		radius = 1.5, range = 40, coneDeg = 6, maxOriginOffset = 12, rangeSlack = 2,
	}
	for k, v in over or {} do
		(s :: any)[k] = v
	end
	return s
end

t.test("shot validate: valid, origin, range, cone, direction", function()
	t.eq(ShotMath.validate(shot()), nil)
	t.eq(ShotMath.validate(shot({ ox = 13 })), "OriginTooFar")
	t.eq(ShotMath.validate(shot({ tz = -60 })), "OutOfRange")
	t.eq(ShotMath.validate(shot({ tz = -41 })), nil, "within slack plus radius")
	t.eq(ShotMath.validate(shot({ dx = 1, dz = -1 })), "OffAim")
	t.eq(ShotMath.validate(shot({ dx = 0, dz = 0 })), "BadDirection")
end)

t.test("shot validate: cone is 6 degrees for a small target", function()
	-- target 30 studs away, offset sideways: tan(5 deg)*30 = 2.6 inside, tan(8 deg)*30 = 4.2 outside
	t.eq(ShotMath.validate(shot({ radius = 0.1, tx = math.tan(math.rad(5)) * 30 })), nil)
	t.eq(ShotMath.validate(shot({ radius = 0.1, tx = math.tan(math.rad(8)) * 30 })), "OffAim")
end)

t.test("paint: per hit, strength divides hits, flock halves, clamp and tame", function()
	t.near(ShotMath.paintPerHit(1, 4, 1), 0.25, 1e-9)
	t.near(ShotMath.paintPerHit(2, 4, 1), 0.5, 1e-9)
	t.near(ShotMath.paintPerHit(1, 4, 0.5), 0.5, 1e-9)
	local p, done = 0, false
	for _ = 1, 3 do
		p, done = ShotMath.applyPaint(p, 0.25)
	end
	t.ok(not done)
	p, done = ShotMath.applyPaint(p, 0.25)
	t.ok(done and p == 1)
	-- float drift: 3 hits of 1/3 must tame
	p, done = 0, false
	for _ = 1, 3 do
		p, done = ShotMath.applyPaint(p, 1 / 3)
	end
	t.ok(done, "1/3 x 3 tames")
	t.eq(select(1, ShotMath.applyPaint(0.9, 5)), 1)
end)

t.test("top painter", function()
	t.eq(ShotMath.topPainter({}), 0)
	t.eq(ShotMath.topPainter({ [5] = 0.2, [9] = 0.5 }), 9)
	t.eq(ShotMath.topPainter({ [5] = 0.5, [9] = 0.5 }), 5)
end)

---------------------------------------------------------------- steering
local params: Steering.Params = { walkSpeed = 5, fleeSpeed = 10, fleeRadius = 14, margin = 1, turnRate = 6 }

t.test("steering: wandering never leaves the zone", function()
	local rng = seeded(3)
	local zs = { Zones.make(0, 0, 0, 40, 4, 40, 0.4) }
	local st = Steering.newState(0, 0, 0, 0)
	for _ = 1, 4000 do
		Steering.step(st, 1 / 20, params, {}, 0, zs, rng, Zones)
		t.ok(Zones.contains(zs[1], st.x, st.z, 0.9), "stayed inside")
	end
end)

t.test("steering: wandering actually moves at walk speed", function()
	local rng = seeded(4)
	local zs = { Zones.make(0, 0, 0, 60, 4, 60, 0) }
	local st = Steering.newState(0, 0, 0, 0)
	local travelled, px, pz = 0, st.x, st.z
	for _ = 1, 400 do
		Steering.step(st, 1 / 20, params, {}, 0, zs, rng, Zones)
		travelled += math.sqrt((st.x - px) ^ 2 + (st.z - pz) ^ 2)
		t.ok(math.sqrt((st.x - px) ^ 2 + (st.z - pz) ^ 2) <= 5 / 20 + 1e-6, "never faster than walk speed")
		px, pz = st.x, st.z
	end
	t.ok(travelled > 10, "moved " .. travelled)
end)

t.test("steering: flees away from a painter at flee speed, stays inside", function()
	local rng = seeded(5)
	local zs = { Zones.make(0, 0, 0, 100, 4, 100, 0) }
	local st = Steering.newState(0, 0, 0, 0)
	local threats = { { x = -5, z = 0 } }
	local x0 = st.x
	Steering.step(st, 0.1, params, threats, 1, zs, rng, Zones)
	t.eq(st.mode, "Flee")
	t.near(st.x - x0, 1, 1e-6, "10 studs/s for 0.1 s, directly away")
	for _ = 1, 500 do
		threats[1].x, threats[1].z = st.x - 3, st.z
		Steering.step(st, 0.05, params, threats, 1, zs, rng, Zones)
		t.ok(Zones.contains(zs[1], st.x, st.z, 0.9), "cornered creature stays in zone")
	end
end)

t.test("steering: no flee when fleeSpeed is 0 or threat out of radius", function()
	local rng = seeded(6)
	local zs = { Zones.make(0, 0, 0, 100, 4, 100, 0) }
	local st = Steering.newState(0, 0, 0, 0)
	Steering.step(st, 0.1, { walkSpeed = 4, fleeSpeed = 0, fleeRadius = 0, margin = 1, turnRate = 6 }, { { x = -1, z = 0 } }, 1, zs, rng, Zones)
	t.ok(st.mode ~= "Flee")
	st = Steering.newState(0, 0, 0, 0)
	Steering.step(st, 0.1, params, { { x = -30, z = 0 } }, 1, zs, rng, Zones)
	t.ok(st.mode ~= "Flee")
	local fx, fz = Steering.fleeVector(0, 0, { { x = 0, z = 0 } }, 1, 10, rng)
	t.near(math.sqrt(fx * fx + fz * fz), 1, 1e-6, "on top of the threat still gives a unit direction")
end)

---------------------------------------------------------------- flock
t.test("flock clock: full cycle timing and events", function()
	local cfg = { intervalSeconds = 600, warningSeconds = 10, durationSeconds = 30 }
	local st = FlockClock.new(1000, cfg)
	t.eq(st.nextFlockAt, 1600)
	t.eq(#FlockClock.advance(st, 1500, cfg), 0)
	t.eq(st.phase, "Idle")
	local ev = FlockClock.advance(st, 1590, cfg)
	t.eq(ev[1], "Warning")
	t.eq(st.phase, "Warning")
	t.eq(st.phaseEndsAt, 1600)
	ev = FlockClock.advance(st, 1600, cfg)
	t.eq(ev[1], "Started")
	t.eq(st.phaseEndsAt, 1630)
	t.eq(#FlockClock.advance(st, 1629, cfg), 0)
	ev = FlockClock.advance(st, 1630, cfg)
	t.eq(ev[1], "Ended")
	t.eq(st.phase, "Idle")
	t.eq(st.nextFlockAt, 2200, "every 600 s from the previous arrival")
	t.eq(st.phaseEndsAt, 2190)
end)

t.test("flock clock: a long stall crosses every phase in order", function()
	local cfg = { intervalSeconds = 600, warningSeconds = 10, durationSeconds = 30 }
	local st = FlockClock.new(0, cfg)
	local ev = FlockClock.advance(st, 700, cfg)
	t.eq(table.concat(ev, ","), "Warning,Started,Ended")
	t.eq(st.phase, "Idle")
	t.ok(st.nextFlockAt > 700)
end)

---------------------------------------------------------------- tame
local function deps(upgrade: string?): TameLogic.Deps
	return {
		rarities = {}, creatures = {}, finishes = {},
		rollTameUpgrade = function(_r, _l, _g) return upgrade end,
		pickRareSpecies = function(_c, rarity, _g) return "Rare_" .. rarity end,
		rollFinish = function(_f, luck, _g) return if luck >= 10 then "Prism" else "None" end,
		oddsOneIn = function(_r, rarity, _a, luck) return if rarity == "Mythic" then 5000 / luck else 4 end,
	}
end

t.test("tame logic: no upgrade keeps the species", function()
	local p = TameLogic.resolve(deps(nil), { speciesId = "Mudlet", speciesRarity = "Uncommon", available = {}, luck = 1, finishLuckMultiplier = 1, rng = seeded(1) })
	t.eq(p.creatureId, "Mudlet")
	t.eq(p.rarity, "Uncommon")
	t.eq(p.upgraded, false)
	t.eq(p.finish, "None")
end)

t.test("tame logic: Mythic transform, odds after luck, flock finish luck", function()
	local p = TameLogic.resolve(deps("Mythic"), { speciesId = "Mudlet", speciesRarity = "Uncommon", available = {}, luck = 2, finishLuckMultiplier = 5, rng = seeded(1) })
	t.eq(p.creatureId, "Rare_Mythic")
	t.eq(p.rarity, "Mythic")
	t.ok(p.upgraded)
	t.eq(p.oddsOneIn, 2500)
	t.eq(p.finish, "Prism", "flock multiplies finish luck only")
end)

---------------------------------------------------------------- spawn
t.test("spawn logic: weighted pick, filter, shouldSpawn, flock count", function()
	local rng = seeded(11)
	local counts = { Rare = 0, Epic = 0, Legendary = 0 }
	for _ = 1, 2000 do
		local k = SpawnLogic.weightedPick({ Rare = 70, Epic = 25, Legendary = 5 }, rng) :: string
		counts[k] += 1
	end
	t.ok(counts.Rare > 1200 and counts.Rare < 1600, "rare ~70%: " .. counts.Rare)
	t.ok(counts.Legendary > 50 and counts.Legendary < 160, "legendary ~5%: " .. counts.Legendary)
	t.eq(SpawnLogic.weightedPick({}, rng), nil)
	t.eq(SpawnLogic.weightedPick({ A = 0 }, rng), nil)
	local f = SpawnLogic.filterWeights({ Rare = 70, Legendary = 5 }, { Rare = true })
	t.eq(f.Legendary, nil)
	t.eq(f.Rare, 70)
	t.ok(SpawnLogic.shouldSpawn(10, 9, 3, 16))
	t.ok(not SpawnLogic.shouldSpawn(10, 11, 3, 16))
	t.ok(not SpawnLogic.shouldSpawn(10, 9, 16, 16))
	t.eq(SpawnLogic.flockCount(1, 2, 4, 12), 4)
	t.eq(SpawnLogic.flockCount(8, 2, 4, 12), 12)
	t.eq(SpawnLogic.flockCount(5, 2, 4, 12), 10)
end)

t.test("reveal model: rolled template when present, shot model as the fallback", function()
	t.eq(TameLogic.chooseRevealModel(true, "TempestWhale", "Mudlet", true), "Rolled")
	t.eq(TameLogic.chooseRevealModel(true, "AuroraRay", "Mudlet", false), "Shot", "template not built yet")
	t.eq(TameLogic.chooseRevealModel(false, "Mudlet", "Mudlet", true), "Shot", "no upgrade rolled")
	t.eq(TameLogic.chooseRevealModel(true, "Mudlet", "Mudlet", true), "Shot", "same species")
end)

t.test("forced rare: only Mythic or Secret ids replace the plan", function()
	local creatures = { { id = "Mudlet", rarity = "Uncommon" }, { id = "HaloRam", rarity = "Mythic" }, { id = "TempestWhale", rarity = "Secret" } }
	local plan: TameLogic.Plan = { creatureId = "Mudlet", rarity = "Uncommon", finish = "Prism", oddsOneIn = 4, upgraded = false }
	local odds = function(r: string): number return if r == "Secret" then 250000.4 else 5000 end
	local p = TameLogic.applyForced(plan, "TempestWhale", creatures, odds)
	t.eq(p.creatureId, "TempestWhale"); t.eq(p.rarity, "Secret"); t.ok(p.upgraded)
	t.eq(p.finish, "Prism", "finish roll kept"); t.eq(p.oddsOneIn, 250000)
	t.eq(TameLogic.applyForced(plan, "Mudlet", creatures, odds), plan, "lower rarity ignored")
	t.eq(TameLogic.applyForced(plan, "Nope", creatures, odds), plan, "unknown id ignored")
	t.eq(TameLogic.applyForced(plan, nil, creatures, odds), plan)
end)

t.test("first tame spot: near edge, 10 to 12 studs out, off the spawn line, inside the zone", function()
	-- zone 6x6 centred 15 studs ahead of the player, rotated 30 degrees
	local z = Zones.make(0, 3, -15, 6, 6, 6, math.rad(30))
	for _, side in { -3, -2, 2, 3 } do
		local x, w = Zones.firstTamePoint(z, 0, 0, 10, side)
		t.ok(Zones.contains(z, x, w, 0.4), "inside the zone")
		local d = math.sqrt(x * x + w * w)
		t.ok(d >= 9.5 and d <= 13, "distance " .. d)
		t.ok(math.abs(x) > 0.4, "off the straight line to the zone centre: x " .. x)
	end
	local cx, cw = Zones.firstTamePoint(z, 0, -15, 11, 3)
	t.near(cx, 0, 1e-9)
	t.near(cw, -15, 1e-9, "player on the zone centre: stays at the centre")
end)

t.test("flock clock: forceIn warns now and starts after the delay", function()
	local cfg = { intervalSeconds = 600, warningSeconds = 10, durationSeconds = 30 }
	local st = FlockClock.new(0, cfg)
	FlockClock.forceIn(st, 100, 20)
	t.eq(st.nextFlockAt, 120)
	local ev = FlockClock.advance(st, 100, cfg)
	t.eq(table.concat(ev, ","), "Warning", "warning fires right away")
	t.eq(st.phaseEndsAt, 120)
	t.eq(#FlockClock.advance(st, 119, cfg), 0)
	t.eq(FlockClock.advance(st, 120, cfg)[1], "Started")
	t.eq(st.phaseEndsAt, 150)
	-- from an Active flock, and a tiny delay
	FlockClock.forceIn(st, 130, 0)
	t.eq(st.phase, "Idle")
	t.eq(st.nextFlockAt, 131, "at least one second")
	t.eq(table.concat(FlockClock.advance(st, 131, cfg), ","), "Warning,Started")
end)

return t.finish()
