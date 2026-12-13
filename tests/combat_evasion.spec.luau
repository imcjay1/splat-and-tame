--!strict
-- Creature evasion state machine (pass 4): tiers, dodges, bursts, strafing, knockback, flock alerts.
local t = require("./lib/t")
local EvasionLogic = require("../src/Server/Creatures/EvasionLogic")
local CombatMath = require("../src/Server/Creatures/CombatMath")
local Combat = require("../src/Shared/Config/Combat")
local Rarities = require("../src/Shared/Config/Rarities")

local EV = Combat.evasion

local function seq(values: { number }): () -> number
	local i = 0
	return function()
		i += 1
		return values[((i - 1) % #values) + 1]
	end
end

t.test("tier: rarity + island + Alpha, capped; flock and first tame fixed", function()
	t.eq(EvasionLogic.resolveTier(EV, "Common", "Meadow", nil, false, false, false), 1)
	t.eq(EvasionLogic.resolveTier(EV, "Rare", "Storm", nil, false, false, false), 3)
	t.eq(EvasionLogic.resolveTier(EV, "Legendary", "Storm", nil, true, false, false), 4, "capped at maxTier")
	t.eq(EvasionLogic.resolveTier(EV, "Legendary", "Storm", nil, false, false, true), 0, "first tame is Calm")
	t.eq(EvasionLogic.resolveTier(EV, "Legendary", "Storm", nil, false, true, false), EV.flockTier)
	local withSpecies = table.clone(EV) :: any
	withSpecies.speciesTier = { Slippy = 3 }
	t.eq(EvasionLogic.resolveTier(withSpecies, "Common", "Meadow", "Slippy", false, false, false), 3)
end)

t.test("dodge: a successful roll dashes sideways and the shot misses", function()
	local cfg = EV.tiers[3]
	local st = EvasionLogic.newState(3)
	local dodged = EvasionLogic.onShotIncoming(st, cfg, 10, 10.3, 0, 0, 0, -1, seq({ 0 }))
	t.eq(dodged, true)
	t.near(st.dashStart, 10 + cfg.reaction, 1e-9)
	t.near(math.abs(st.dashVX), cfg.dashSpeed, 1e-9, "sideways to a shot along -z")
	t.near(st.dashVZ, 0, 1e-9)
	t.ok(EvasionLogic.isWary(st, 10.1), "a dodger turns wary")
	-- a second shot fired during the dash is covered by it too
	t.eq(EvasionLogic.onShotIncoming(st, cfg, 10.1, 10.4, 0, 0, 0, -1, seq({ 0.99 })), true)
	-- after the dash and inside the cooldown: no new dash
	t.eq(EvasionLogic.onShotIncoming(st, cfg, 11, 11.3, 0, 0, 0, -1, seq({ 0 })), false)
	-- after the cooldown it can dodge again
	t.eq(EvasionLogic.onShotIncoming(st, cfg, 10 + cfg.dodgeCooldown + 0.01, 13, 0, 0, 0, -1, seq({ 0 })), true)
end)

t.test("dodge: failed roll, point-blank, Calm and Skittish never dodge", function()
	local cfg = EV.tiers[4]
	t.eq(EvasionLogic.onShotIncoming(EvasionLogic.newState(4), cfg, 0, 0.3, 0, 0, 1, 0, seq({ 0.99 })), false)
	t.eq(EvasionLogic.onShotIncoming(EvasionLogic.newState(4), cfg, 0, cfg.reaction * 0.5, 0, 0, 1, 0, seq({ 0 })), false, "too close to react")
	t.eq(EvasionLogic.onShotIncoming(EvasionLogic.newState(0), EV.tiers[0], 0, 0.3, 0, 0, 1, 0, seq({ 0 })), false)
	t.eq(EvasionLogic.onShotIncoming(EvasionLogic.newState(1), EV.tiers[1], 0, 0.3, 0, 0, 1, 0, seq({ 0 })), false)
end)

t.test("dodge (4b): Dodge Down scales the chance", function()
	local cfg = EV.tiers[4]
	-- a roll of 0.3 dodges at 38% but not at 38% x 0.5
	t.eq(EvasionLogic.onShotIncoming(EvasionLogic.newState(4), cfg, 0, 0.3, 0, 0, 1, 0, seq({ 0.3, 0 })), true)
	t.eq(EvasionLogic.onShotIncoming(EvasionLogic.newState(4), cfg, 0, 0.3, 0, 0, 1, 0, seq({ 0.3, 0 }), 0.5), false)
end)

t.test("burst: once, when the bar crosses the threshold", function()
	local cfg = EV.tiers[2]
	local st = EvasionLogic.newState(2)
	t.eq(EvasionLogic.onDamaged(st, cfg, 0, cfg.burstAtPaint - 0.1, 1, 0, 10), false)
	t.eq(EvasionLogic.onDamaged(st, cfg, 1, cfg.burstAtPaint, 1, 0, 10), true)
	t.near(st.burstVX, 10 * cfg.burstSpeedMul, 1e-9, "away from the attacker")
	t.eq(EvasionLogic.onDamaged(st, cfg, 2, 0.95, 1, 0, 10), false, "only once")
	t.eq(EvasionLogic.onDamaged(EvasionLogic.newState(1), EV.tiers[1], 0, 0.9, 1, 0, 10), false, "tier 1 has no burst")
	t.eq(EvasionLogic.onDamaged(EvasionLogic.newState(2), cfg, 0, 1, 1, 0, 10), false, "not on the tame itself")
end)

t.test("step: dash beats burst beats strafe; knockback adds on top", function()
	local cfg = EV.tiers[3]
	local st = EvasionLogic.newState(3)
	local rng = seq({ 0.2 })
	EvasionLogic.alert(st, cfg, 0, -10, 0, rng)
	local vx, vz, mode = EvasionLogic.step(st, cfg, 0.1, 0, 0, 5, rng)
	t.eq(mode, "Strafe")
	t.near(vx, 0, 1e-9, "strafe is perpendicular to the threat line (threat on -x)")
	t.near(math.abs(vz), 5 * cfg.strafeSpeedMul, 1e-9)
	EvasionLogic.onDamaged(st, cfg, 0.2, 0.8, 1, 0, 10)
	vx, vz, mode = EvasionLogic.step(st, cfg, 0.3, 0, 0, 5, rng)
	t.eq(mode, "Burst")
	EvasionLogic.onShotIncoming(st, cfg, 0.3, 0.6, 0, 0, 1, 0, seq({ 0 }))
	vx, vz, mode = EvasionLogic.step(st, cfg, 0.3 + cfg.reaction + 0.01, 0, 0, 5, rng)
	t.eq(mode, "Dash")
	local st2 = EvasionLogic.newState(0)
	EvasionLogic.knock(st2, 0, 1, 0, 1, 0.2)
	vx, vz, mode = EvasionLogic.step(st2, EV.tiers[0], 0.1, 0, 0, 5, rng)
	t.eq(mode, "None")
	t.near(vx, 5, 1e-9, "1 stud over 0.2 s")
	vx = EvasionLogic.step(st2, EV.tiers[0], 0.3, 0, 0, 5, rng)
	t.eq(vx, 0, "knockback over")
end)

t.test("strafe: flips direction on its timer, ends when the alert does", function()
	local cfg = EV.tiers[2]
	local st = EvasionLogic.newState(2)
	EvasionLogic.alert(st, cfg, 0, 0, -10, seq({ 0.9, 0 }))
	local _, _, m0 = EvasionLogic.step(st, cfg, 0.01, 0, 0, 4, seq({ 0 }))
	t.eq(m0, "Strafe")
	local dir0 = st.strafeDir
	EvasionLogic.step(st, cfg, cfg.strafeSwitch[2] + 0.05, 0, 0, 4, seq({ 0 }))
	t.eq(st.strafeDir, -dir0)
	local _, _, m = EvasionLogic.step(st, cfg, cfg.alertSeconds + 0.1, 0, 0, 4, seq({ 0 }))
	t.eq(m, "None")
end)

t.test("flock pick: nearest neighbours within the radius, capped", function()
	local others = { { x = 5, z = 0 }, { x = 30, z = 0 }, { x = 2, z = 0 }, { x = 0, z = 0 }, { x = 0, z = 9 } }
	local pick = EvasionLogic.flockPick(0, 0, others, 10, 2)
	t.eq(#pick, 2)
	t.eq(pick[1], 3)
	t.eq(pick[2], 1)
	t.eq(#EvasionLogic.flockPick(0, 0, others, 0, 5), 0, "radius 0 = off (Meadow)")
end)

t.test("flee speed: tier multiplier and floor", function()
	t.near(EvasionLogic.fleeSpeed(10, EV.tiers[3]), 10 * EV.tiers[3].fleeSpeedMul, 1e-9)
	t.eq(EvasionLogic.fleeSpeed(0, EV.tiers[1]), 0, "a species that never flees still does not (tier 1)")
	t.eq(EvasionLogic.fleeSpeed(2, EV.tiers[4]), EV.tiers[4].fleeMin)
end)

-- Difficulty check: average shots to tame with the level-1 blaster at 30 studs, all dodges included.
-- Before pass 4 every number here was hitsToTame (a Common was 1 shot).
local function shotsToTame(rarity: string, island: string): number
	local rarityDef: any = nil
	for _, r in Rarities do
		if r.id == rarity then
			rarityDef = r
		end
	end
	local hp = CombatMath.maxHp(rarityDef.hitsToTame, rarity, nil, 1, 1, 1, Combat.hp)
	local tier = EvasionLogic.resolveTier(EV, rarity, island, nil, false, false, false)
	local cfg = EV.tiers[tier]
	local seed = 12345
	local function rng(): number
		seed = (seed * 1103515245 + 12345) % 2147483648
		return seed / 2147483648
	end
	local total, runs = 0, 300
	for _ = 1, runs do
		local st = EvasionLogic.newState(tier)
		local paint, shots, now = 0, 0, 0
		while paint < 1 and shots < 200 do
			shots += 1
			now += 1 / 2.5
			local travel = CombatMath.travelTime(30, Combat.blaster.projectileSpeed, Combat.blaster.maxTravelSeconds)
			if not EvasionLogic.onShotIncoming(st, cfg, now, now + travel, 0, 0, 0, -1, rng) then
				local dmg = CombatMath.rollDamage({ damage = 1, fireRate = 2.5, range = 40, critChance = Combat.blaster.baseCritChance, critMultiplier = Combat.blaster.critMultiplier }, rng())
				paint = select(1, CombatMath.applyDamage(paint, dmg, hp))
			end
		end
		total += shots
	end
	return total / runs
end

t.test("difficulty: rarer and higher-island creatures take clearly more work", function()
	local common = shotsToTame("Common", "Meadow")
	local rareMeadow = shotsToTame("Rare", "Meadow")
	local rareStorm = shotsToTame("Rare", "Storm")
	local legendStorm = shotsToTame("Legendary", "Storm")
	print(string.format("    shots to tame at level 1: Common Meadow %.1f, Rare Meadow %.1f, Rare Storm %.1f, Legendary Storm %.1f", common, rareMeadow, rareStorm, legendStorm))
	t.ok(common >= 3.2 and common <= 4.5, "a Common is about 4 shots (design pass, 13 Dec)")
	t.ok(rareMeadow > common, "Rare harder than Common")
	t.ok(rareStorm > rareMeadow, "Storm harder than Meadow")
	t.ok(legendStorm > rareStorm and legendStorm < 90, "Legendary hardest: a boss fight at level 1 power, but it ends")
end)

return t.finish()
