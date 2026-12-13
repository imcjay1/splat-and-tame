--!strict
-- Pass 4b: Stage.toughness reaches creature health end to end, and the live combat rules (HP, crits, dodges with
-- their cooldowns) give the design's time to tame (docs/pass4_design.md section 1, "Target time to tame").
local t = require("./lib/t")
local CombatMath = require("../src/Server/Creatures/CombatMath")
local EvasionLogic = require("../src/Server/Creatures/EvasionLogic")
local StageRolls = require("../src/Server/Creatures/StageRolls")
local Combat = require("../src/Shared/Config/Combat")
local Rarities = require("../src/Shared/Config/Rarities")
local Stages = require("../src/Shared/Config/Stages")
local Rebalance = require("../src/Shared/Config/Rebalance")

local EV = Combat.evasion
local RAR = { "Common", "Uncommon", "Rare", "Epic", "Legendary" }
local rarity: { [string]: any } = {}
for _, r in Rarities do
	rarity[r.id] = r
end

-- the exact expression CreatureService.spawnCreature evaluates
local function runtimeHp(r: string, toughness: number, alpha: boolean, flock: boolean): number
	return StageRolls.hitsNeeded(CombatMath.maxHp(rarity[r].hitsToTame, r, nil, 1, 1, 1, Combat.hp), toughness, alpha, flock, 3, 0.5)
end

t.test("toughness: every stage's toughness scales creature hp exactly (runtime path = CombatMath.maxHp)", function()
	for _, st in Stages do
		for _, r in RAR do
			local direct = CombatMath.maxHp(rarity[r].hitsToTame, r, nil, st.toughness, 1, 1, Combat.hp)
			t.near(runtimeHp(r, st.toughness, false, false), direct, 1e-6 * direct, st.id .. " " .. r)
		end
	end
	t.near(runtimeHp("Common", 1, false, false), 4, 1e-9, "design: Common 4 on Meadow_01")
	t.near(runtimeHp("Uncommon", 1, false, false), 7, 1e-9)
	t.near(runtimeHp("Rare", 1, false, false), 14, 1e-9)
	t.near(runtimeHp("Epic", 1, false, false), 24, 1e-9)
	t.near(runtimeHp("Legendary", 1, false, false), 45, 1e-9)
	t.near(runtimeHp("Rare", 2, true, false), 14 * 2 * 3, 1e-9, "Alpha x3")
	-- the design's toughness table feeds the same path once econ4 folds it into Config.Stages
	for _, g in Rebalance.gates do
		t.near(runtimeHp("Common", g.toughness, false, false), 4 * g.toughness, 1e-6 * g.toughness, g.stageId)
	end
end)

-- Seconds of sustained fire to tame one creature, live rules, median over runs.
local function ttk(r: string, island: string, toughness: number, paintPerHit: number, shotsPerSecond: number): (number, number)
	local hp = runtimeHp(r, toughness, false, false)
	local tier = EvasionLogic.resolveTier(EV, r, island, nil, false, false, false)
	local cfg = EV.tiers[tier]
	local stats = { damage = paintPerHit, fireRate = shotsPerSecond, range = 40, critChance = Combat.blaster.baseCritChance, critMultiplier = Combat.blaster.critMultiplier }
	local seed = 99
	local function rng(): number
		seed = (seed * 1103515245 + 12345) % 2147483648
		return seed / 2147483648
	end
	local times, shotsTotal, landedTotal = {}, 0, 0
	for _ = 1, 201 do
		local st = EvasionLogic.newState(tier)
		local paint, now, shots, landed = 0, 0, 0, 0
		while paint < 1 and shots < 5000 do
			shots += 1
			now += 1 / shotsPerSecond
			local travel = CombatMath.travelTime(30, Combat.blaster.projectileSpeed, Combat.blaster.maxTravelSeconds)
			if not EvasionLogic.onShotIncoming(st, cfg, now, now + travel, 0, 0, 0, -1, rng) then
				landed += 1
				paint = select(1, CombatMath.applyDamage(paint, select(1, CombatMath.rollDamage(stats, rng())), hp))
			end
		end
		table.insert(times, now)
		shotsTotal += shots
		landedTotal += landed
	end
	table.sort(times)
	return times[101], shotsTotal / math.max(1, landedTotal)
end

-- Typical player on arrival (design section 9 table: paint/hit, shots/s) and the design's band target.
local SAMPLES = {
	{ "Meadow_05", "Meadow", 2.53, 3.8, 1 }, { "Meadow_10", "Meadow", 6.38, 5.0, 2 }, { "Meadow_15", "Meadow", 17.9, 6.0, 3 },
	{ "Meadow_20", "Meadow", 33.9, 6.4, 4 }, { "Candy_10", "Candy", 203, 7.5, 2 }, { "Candy_20", "Candy", 547, 7.7, 4 },
	{ "Crystal_10", "Crystal", 1110, 8.0, 2 }, { "Crystal_20", "Crystal", 1250, 8.2, 4 }, { "Storm_10", "Storm", 1600, 8.3, 2 },
}
local TARGET = { -- docs/pass4_design.md: Common, Uncommon, Rare, Epic, Legendary by island band
	Meadow = { { 1.4, 2.5, 5.5 }, { 1.6, 2.8, 7.0 }, { 1.8, 3.2, 7.7, 15.0 }, { 2.0, 3.6, 8.8, 17.4, 35.1 } },
	Candy = { { 2.0, 3.6, 8.9, 17.5, 30.9 }, { 2.2, 3.9, 9.6, 18.6, 38.7 }, { 2.3, 4.0, 10.0, 19.5, 36.6 }, { 2.3, 4.1, 10.2, 20.1, 38.0 } },
	Crystal = { { 2.5, 4.4, 10.8, 21.0, 39.7 }, { 2.7, 4.7, 11.8, 23.1, 43.3 }, { 2.9, 5.1, 12.7, 24.7, 46.6 }, { 3.1, 5.4, 13.6, 26.7, 50.0 } },
	Storm = { { 2.9, 5.1, 12.9, 25.3, 46.7 }, { 3.2, 5.6, 14.1, 27.7, 51.8 }, { 3.6, 6.3, 15.7, 30.8, 57.0 }, { 4.0, 6.9, 17.3, 33.9, 64.4 } },
}
local DESIGN_EVADE = { Common = 1.0, Uncommon = 1.0, Rare = 1.25, Epic = 1.43, Legendary = 1.43 }

local toughnessOf: { [string]: number } = {}
for _, g in Rebalance.gates do
	toughnessOf[g.stageId] = g.toughness
end

t.test("time to tame: the live rules land near the design table (sim at the design's arrival power)", function()
	print("    time to tame, live rules at the design's toughness and arrival power (s; design band target in brackets)")
	local worst = 0
	for _, s in SAMPLES do
		local id, island, ph, sps, band = s[1], s[2], s[3], s[4], s[5]
		local row = {}
		for i, r in RAR do
			local target = TARGET[island][band][i]
			if target then
				local secs = ttk(r, island, toughnessOf[id], ph, sps)
				table.insert(row, string.format("%s %.1f (%.1f)", string.sub(r, 1, 3), secs, target))
				worst = math.max(worst, math.abs(math.log(secs / target)))
			end
		end
		print("    " .. id .. ": " .. table.concat(row, "  "))
	end
	print(string.format("    worst ratio to target: x%.2f", math.exp(worst)))
	-- arrival power is the low point of each band, so the live number may sit above the band median;
	-- it must never be wildly off (that would mean HP or toughness is not wired the way the design assumes)
	t.ok(math.exp(worst) < 2.5, "every sample within x2.5 of its band target")
end)

t.test("time to tame: dodge losses with cooldowns never exceed the design's evade allowance (Meadow, Candy)", function()
	for _, island in { "Meadow", "Candy" } do
		for _, r in RAR do
			local _, perLanded = ttk(r, island, 1, 1, 6)
			t.ok(perLanded <= DESIGN_EVADE[r] + 0.02, string.format("%s %s: %.2f shots per landed hit", island, r, perLanded))
		end
	end
end)

return t.finish()
