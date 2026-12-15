--!strict
-- Server combat maths (pass 4): health, stats, crits, lag-compensated validation, decay, pet caps.
local t = require("./lib/t")
local CombatMath = require("../src/Server/Creatures/CombatMath")
local Combat = require("../src/Shared/Config/Combat")

local HP = Combat.hp

t.test("hp: rarity and species multipliers, stage toughness, Alpha and flock", function()
	t.near(CombatMath.maxHp(1, "Common", "PuffBun", 1, 1, 1, HP), 4, 1e-9, "a Common takes 4 hits at level 1 (design pass, 13 Dec)")
	t.near(CombatMath.maxHp(6, "Legendary", nil, 1, 1, 1, HP), 45, 1e-9)
	t.near(CombatMath.maxHp(1, "Common", nil, 2, 3, 1, HP), 24, 1e-9, "toughness x Alpha")
	t.near(CombatMath.maxHp(1, "Common", nil, 0.5, 1, 0.5, HP), 2, 1e-9, "toughness never below 1, flock halves")
	local withSpecies = { hpMultiplier = HP.hpMultiplier, speciesMultiplier = { Tank = 2 } }
	t.near(CombatMath.maxHp(1, "Common", "Tank", 1, 1, 1, withSpecies), 8, 1e-9)
	t.near(CombatMath.maxHp(1, "Unknown", nil, 1, 1, 1, HP), 1, 1e-9, "an unknown rarity falls back to x1")
end)

local base = { damage = 1, fireRate = 2.5, range = 40, critChance = 0.08, critMultiplier = 2 }

t.test("stats: flat then percent, clamped to caps", function()
	local s = CombatMath.combineStats(base, { { damage = { flat = 1 } }, { damage = { percent = 0.5 }, fireRate = { percent = 1 } } }, Combat.blaster.caps)
	t.near(s.damage, 3, 1e-9, "(1 + 1) x 1.5")
	t.near(s.fireRate, 5, 1e-9)
	local capped = CombatMath.combineStats(base, { { fireRate = { flat = 100 }, critChance = { flat = 5 } } }, Combat.blaster.caps)
	t.eq(capped.fireRate, Combat.blaster.caps.fireRate)
	t.eq(capped.critChance, Combat.blaster.caps.critChance)
end)

t.test("stats: broken providers count as nothing, and the blaster never breaks", function()
	local s = CombatMath.combineStats(base, { "junk" :: any, { damage = { flat = 0 / 0, percent = math.huge } }, { range = 5 } :: any }, Combat.blaster.caps)
	t.near(s.damage, 1, 1e-9)
	t.near(s.range, 40, 1e-9)
	local floor = CombatMath.combineStats(base, { { fireRate = { percent = -5 }, damage = { percent = -5 }, critMultiplier = { flat = -10 } } }, nil)
	t.ok(floor.fireRate >= 0.1 and floor.damage > 0 and floor.critMultiplier >= 1, "floors hold")
end)

t.test("damage: crit roll", function()
	local d, c = CombatMath.rollDamage(base, 0.05)
	t.eq(d, 2)
	t.eq(c, true)
	d, c = CombatMath.rollDamage(base, 0.5)
	t.eq(d, 1)
	t.eq(c, false)
end)

t.test("damage: applies to the bar and reports the tame", function()
	local p, add, done = CombatMath.applyDamage(0, 1, 3)
	t.near(p, 1 / 3, 1e-9)
	t.near(add, 1 / 3, 1e-9)
	t.eq(done, false)
	p, add, done = CombatMath.applyDamage(0.9, 5, 3)
	t.eq(p, 1)
	t.near(add, 0.1, 1e-9, "only the paint that fitted is credited")
	t.eq(done, true)
	t.eq(select(1, CombatMath.applyDamage(0.2, -3, 3)), 0.2, "negative damage does nothing")
end)

t.test("decay: waits, then fades, never below 0", function()
	t.eq(CombatMath.decay(0.5, 2, 0.25, 4, 0.1), 0.5)
	t.near(CombatMath.decay(0.5, 4.1, 0.25, 4, 0.1), 0.49, 1e-9, "only the time past the delay counts")
	t.near(CombatMath.decay(0.5, 10, 0.25, 4, 0.1), 0.475, 1e-9)
	t.eq(CombatMath.decay(0.01, 100, 1, 4, 0.1), 0)
end)

t.test("drops and travel", function()
	t.eq(CombatMath.drops(1, 10), 10)
	t.eq(CombatMath.drops(1.35, 10), 14)
	t.eq(CombatMath.drops(0.001, 10), 1, "a landed hit always shows something")
	t.near(CombatMath.travelTime(95, 190, 0.6), 0.5, 1e-9)
	t.eq(CombatMath.travelTime(1000, 190, 0.6), 0.6)
	t.near(CombatMath.arcAt(0.5, 2), 2, 1e-9)
	t.eq(CombatMath.arcAt(0, 2), 0)
	t.eq(CombatMath.arcAt(1, 2), 0)
end)

local function check(over: { [string]: number }?): CombatMath.ShotCheck
	local s: any = {
		ox = 0, oy = 0, oz = 0, rx = 0, ry = 0, rz = 0, dx = 0, dy = 0, dz = -1,
		radius = 1, range = 40, coneDeg = 6, maxOriginOffset = 12, rangeSlack = 4,
	}
	for k, v in over or {} do
		s[k] = v
	end
	return s
end

local function sample(tm: number, x: number, z: number): CombatMath.Sample
	return { t = tm, x = x, y = 0, z = z }
end

t.test("validation: a creature that has moved since the client fired is still a hit (rewind)", function()
	-- client aimed straight down -z at (0, 0, -30); by the time the shot arrives the creature is 8 studs aside
	local now = 10
	local hist = { sample(9.8, 0, -30), sample(9.9, 4, -30) }
	local cur = sample(now, 8, -30)
	t.eq(CombatMath.validateRewound(check(), { cur }), "OffAim", "without rewind it is off aim")
	local cands = CombatMath.rewindCandidates(hist, now, 9.8, 0.35, cur)
	local reason, idx = CombatMath.validateRewound(check(), cands)
	t.eq(reason, nil)
	t.eq(cands[idx :: number].x, 0, "matched the rewound sample")
end)

t.test("validation: the rewind window is bounded (no claiming old positions)", function()
	local now = 10
	local hist = { sample(9.0, 0, -30), sample(9.5, 0, -30) }
	local cur = sample(now, 8, -30)
	local cands = CombatMath.rewindCandidates(hist, now, 0, 0.35, cur)
	t.eq(#cands, 1, "samples older than now - maxRewind are ignored even if the client claims an old time")
	t.eq(CombatMath.validateRewound(check(), cands), "OffAim")
	local nan = CombatMath.rewindCandidates({ sample(9.9, 0, -30) }, now, 0 / 0, 0.35, cur)
	t.eq(#nan, 2, "a NaN client time is treated as now")
end)

t.test("validation: origin, range, direction", function()
	local cur = { sample(0, 0, -30) }
	t.eq(CombatMath.validateRewound(check({ ox = 13 }), cur), "OriginTooFar")
	t.eq(CombatMath.validateRewound(check({ dx = 0, dz = 0 }), cur), "BadDirection")
	t.eq(CombatMath.validateRewound(check({ dz = 0 / 0 }), cur), "BadDirection")
	t.eq(CombatMath.validateRewound(check(), { sample(0, 0, -60) }), "OutOfRange")
	t.eq(CombatMath.validateRewound(check(), { sample(0, 0, -44.5) }), nil, "range + slack + radius")
	t.eq(CombatMath.validateRewound(check({ radius = 0.1 }), { sample(0, math.tan(math.rad(8)) * 30, -30) }), "OffAim")
	t.eq(CombatMath.validateRewound(check({ radius = 0.1 }), { sample(0, math.tan(math.rad(5)) * 30, -30) }), nil)
end)

t.test("validation: line of sight tolerance and history ring", function()
	t.eq(CombatMath.losClear({ true, false, true }), true, "one clear probe is enough")
	t.eq(CombatMath.losClear({ true, true }), false)
	t.eq(CombatMath.losClear({}), true)
	local h = {}
	for i = 1, 20 do
		CombatMath.pushSample(h, 9, i, i, 0, 0)
	end
	t.eq(#h, 9)
	t.eq(h[1].t, 12)
	t.eq(h[9].t, 20)
end)

t.test("pets: hits are capped and rate gated", function()
	t.near(CombatMath.petDamage(10, 20, 0.25), 5, 1e-9)
	t.near(CombatMath.petDamage(1, 20, 0.25), 1, 1e-9)
	t.eq(CombatMath.petDamage(-1, 20, 0.25), 0)
	t.eq(CombatMath.petDamage(0 / 0, 20, 0.25), 0)
	local ok, nextAt = CombatMath.gate(nil, 5, 0.35)
	t.eq(ok, true)
	t.near(nextAt, 5.35, 1e-9)
	ok = CombatMath.gate(nextAt, 5.2, 0.35)
	t.eq(ok, false)
end)

t.test("per-target stats (4b): summed from providers, clamped, junk ignored", function()
	local caps = Combat.blaster.targetCaps
	local ts = CombatMath.combineTargetStats({
		{ tamePower = { percent = 0.25 }, splash = { flat = 0.1 } },
		{ tamePower = { percent = 0.4 }, dodgeDown = { percent = 5 }, paintHold = { percent = 0 / 0 } },
		"junk" :: any,
		{ damage = { percent = 1 } },
	}, caps)
	t.near(ts.tamePower, 0.65, 1e-9)
	t.near(ts.splash, 0.1, 1e-9)
	t.eq(ts.dodgeDown, caps.dodgeDown, "capped")
	t.eq(ts.paintHold, 0, "NaN is nothing")
	t.eq(ts.alphaDamage, 0)
	local none = CombatMath.combineTargetStats({}, caps)
	for _, k in CombatMath.TARGET_KEYS do
		t.eq((none :: any)[k], 0, k)
	end
end)

t.test("per-target stats (4b): Tame Power on Rare and up, Alpha Damage on Alphas, they add", function()
	local ts = CombatMath.noTargetStats()
	ts.tamePower, ts.alphaDamage = 0.5, 0.25
	t.eq(CombatMath.targetDamage(2, ts, 1, false, 3), 2, "Common: no bonus")
	t.near(CombatMath.targetDamage(2, ts, 3, false, 3), 3, 1e-9, "Rare: +50%")
	t.near(CombatMath.targetDamage(2, ts, 1, true, 3), 2.5, 1e-9, "Common Alpha: +25%")
	t.near(CombatMath.targetDamage(2, ts, 5, true, 3), 3.5, 1e-9, "Legendary Alpha: +75%")
	t.eq(CombatMath.targetDamage(2, nil, 5, true, 3), 2)
end)

t.test("per-target stats (4b): hold, slow, dodge factors and splash targets", function()
	t.near(CombatMath.holdRate(0.1, 0.5), 0.05, 1e-9)
	t.near(CombatMath.slowFactor(0.2), 0.8, 1e-9)
	t.near(CombatMath.slowFactor(5), 0.05, 1e-9, "never frozen")
	t.near(CombatMath.dodgeFactor(0.2), 0.8, 1e-9)
	local pick = CombatMath.splashTargets(0, 0, 0, { { x = 9, y = 0, z = 0 }, { x = 3, y = 0, z = 0 }, { x = 0, y = 1, z = 1 }, { x = 7, y = 0, z = 0 } }, 8, 2)
	t.eq(#pick, 2)
	t.eq(pick[1], 3)
	t.eq(pick[2], 2)
end)

t.test("early tame assist: paint counts double for the first three tames, never after", function()
	local cfg = { tames = 3, damageMul = 2 }
	t.eq(CombatMath.earlyDamage(1, 0, cfg), 2)
	t.eq(CombatMath.earlyDamage(1.5, 2, cfg), 3)
	t.eq(CombatMath.earlyDamage(1, 3, cfg), 1)
	t.eq(CombatMath.earlyDamage(1, 50, cfg), 1)
end)

return t.finish()
