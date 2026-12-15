--!strict
-- Pass 4 contract maths (Shared/Logic/Design4) against the numbers quoted in docs/pass4_design.md.
local t = require("./lib/t")
local D = require("../src/Shared/Logic/Design4")
local Tables = require("../src/Shared/Config/RarityTables") :: any
local PetPower = require("../src/Shared/Config/PetPower") :: any
local Progression = require("../src/Shared/Config/Progression") :: any
local StatTree = require("../src/Shared/Config/StatTree") :: any
local Retention = require("../src/Shared/Config/Retention") :: any
local Unlocks = require("../src/Shared/Config/Unlocks") :: any
local V = Tables.variants

t.test("bands", function()
	t.eq(D.bandOf(1), 1); t.eq(D.bandOf(5), 1); t.eq(D.bandOf(6), 2); t.eq(D.bandOf(15), 3); t.eq(D.bandOf(20), 4); t.eq(D.bandOf(99), 4)
	t.eq(D.bandFor(Tables, "Candy", 12).weights.Rare, 19); t.eq(D.bandFor(Tables, "Nowhere", 1), nil)
end)

t.test("pet attacks: slower and weaker than the player", function()
	local a = PetPower.attack
	t.near(D.petHitDamage(a, 10, "Common", 0, 0), 2.5, 1e-9)
	t.near(D.petHitDamage(a, 10, "Legendary", 3, 0.5), 0.25 * 10 * 1.8 * 1.3 * 1.5, 1e-9)
	t.eq(D.petHitDamage(a, 0 / 0, "Common", 0, 0), 0)
	t.eq(D.petAttackSeconds(a, 0), 3.1); t.near(D.petAttackSeconds(a, 0.25), 2.48, 1e-9); t.near(D.petAttackSeconds(a, 9), 2.48, 1e-9, "attack speed is capped")
end)

t.test("pet power: the doc's examples", function()
	local function power(rarity, finish, level, star, island, index)
		return D.petPower(PetPower, V, { rarity = rarity, finish = finish, petLevel = level, star = star, islandId = island, stageIndex = index })
	end
	t.eq(power("Common", "None", 1, 0, "Meadow", 1), 100, "the first Puff Bun")
	t.eq(power("Common", "WetPaint", 1, 0, "Meadow", 1), 150, "Shiny")
	t.eq(power("Common", "Prism", 1, 0, "Meadow", 1), 250, "Gold")
	t.eq(power("Epic", "None", 10, 0, "Meadow", 10), math.floor(100 * 4.2 * 1.54 * 1.02 ^ 9 + 0.5))
	t.ok(power("Common", "None", 1, 0, "Candy", 1) > power("Uncommon", "None", 1, 0, "Meadow", 20), "a later island's Common beats an earlier Uncommon")
	t.ok(power("Rare", "None", 1, 0, "Storm", 1) > power("Legendary", "None", 1, 0, "Meadow", 20), "higher maps give better pets")
	t.eq(power("Epic", "None", 1, 1, "Meadow", 1), math.floor(420 * 1.3 + 0.5), "one star")
	t.eq(power("Common", "None", 99, 0, "Meadow", 1), power("Common", "None", 10, 0, "Meadow", 1), "level is capped by rarity")
	t.eq(D.petLevelCap(PetPower, "Common", 0), 10); t.eq(D.petLevelCap(PetPower, "Legendary", 5), 55)
	t.eq(power("Nope", "None", 1, 0, "Meadow", 1), 0)
end)

t.test("pet boosts: own trait, all traits once fused, caps", function()
	local b0 = D.petBoosts(PetPower, "Paint", 100, 0)
	t.near(b0.Paint, 0.05, 1e-9); t.eq(b0.Coins, 0); t.eq(b0.Luck, 0)
	local b3 = D.petBoosts(PetPower, "Paint", 100, 3)
	t.near(b3.Coins, 0.04 * 0.30, 1e-9); t.near(b3.Speed, 0.03 * 0.30, 1e-9)
	local big = D.petBoosts(PetPower, "Paint", 200000, 0)
	t.near(big.Paint, 0.05 * 2000 ^ 0.45, 1e-9)
	local sum = D.sumBoosts(PetPower, { b0, b3, big, big, big, big, big, big, big }, 0.25)
	t.eq(sum.Paint, PetPower.caps.Paint, "capped")
	t.near(sum.Coins, 0.012 * 1.25, 1e-9); t.eq(sum.Reach, 0.009 * 1.25)
end)

t.test("pet upgrade and fusion costs", function()
	t.eq(D.petUpgradeCost(PetPower, "Common", 1, 1), 40)
	t.eq(D.petUpgradeCost(PetPower, "Epic", 1, 3.802961275), math.floor(40 * 6 * 3.802961275 + 0.5))
	t.ok(D.petUpgradeCost(PetPower, "Common", 9, 1) > D.petUpgradeCost(PetPower, "Common", 8, 1))
	t.eq(D.fuseCopies(PetPower, "Star", "Common", 0), 5); t.eq(D.fuseCopies(PetPower, "Star", "Legendary", 4), 16)
	t.eq(D.fuseCopies(PetPower, "Star", "Rare", 5), nil, "5 stars is the top")
	t.eq(D.fuseCopies(PetPower, "Shiny", "Epic", 0), 8)
	t.eq(D.fuseCopies(PetPower, "Gold", "Epic", 1), nil, "Gold needs 2 stars"); t.eq(D.fuseCopies(PetPower, "Gold", "Epic", 2), 24)
	t.eq(D.fuseCost(PetPower, "Star", "Common", 0, 1), 100); t.eq(D.fuseCost(PetPower, "Shiny", "Common", 0, 1), 400)
	t.eq(D.fuseCost(PetPower, "Gold", "Common", 2, 1), 25 * 4 ^ 5)
end)

t.test("player level curve", function()
	-- pass 9 curve: 30 x L ^ 1.5
	t.eq(D.xpToNext(Progression, 1), 30); t.eq(D.xpToNext(Progression, 2), 85); t.eq(D.xpToNext(Progression, 100), 0)
	local level, xp, gained = D.addXp(Progression, 1, 0, 30 + 85 + 10)
	t.eq(level, 3); t.eq(xp, 10); t.eq(gained, 2)
	local l2, x2 = D.addXp(Progression, 99, 0, 1e12)
	t.eq(l2, 100); t.eq(x2, 0)
	local l3, x3, g3 = D.addXp(Progression, 5, 20, 0 / 0)
	t.eq(l3, 5); t.eq(x3, 20); t.eq(g3, 0)
	t.eq(D.pointsTotal(Progression, 50, 2, 6), 49 + 4 + 6)
	t.ok(D.pointsTotal(Progression, 100, 10, 20) < StatTree.totalCost, "nobody can buy the whole tree")
end)

t.test("stat tree: totals, prerequisites and gates", function()
	local ranks = { HeavyPaint = 5, ThickPaint = 2, LongBarrel = 1, CoinSense = 3, Junk = 9, QuickTrigger = 99 }
	local stats = D.treeStats(StatTree, ranks)
	t.near(stats.PaintDamage, 5 * 0.04 + 2 * 0.08, 1e-9); t.near(stats.Coins, 0.12, 1e-9); t.near(stats.FireRate, 5 * 0.02, 1e-9, "ranks above the maximum are clamped")
	t.eq(stats.PetDamage, 0, "every stat is present"); t.eq(stats.OfflineHours, 0)
	t.eq(D.pointsSpent(StatTree, ranks), 5 + 4 + 1 + 3 + 5)
	local function can(id, r, level, stage, points)
		return D.canBuyNode(StatTree, r, id, level, stage, points)
	end
	t.eq(select(2, can("Nope", {}, 50, 80, 9)), "Invalid")
	t.eq((can("HeavyPaint", {}, 3, 1, 1)), true)
	t.eq(select(2, can("HeavyPaint", {}, 3, 1, 0)), "Points")
	t.eq(select(2, can("HeavyPaint", { HeavyPaint = 5 }, 3, 1, 9)), "MaxLevel")
	t.eq(select(2, can("QuickTrigger", {}, 3, 1, 9)), "Requires")
	t.eq(select(2, can("SplatCrit", { HeavyPaint = 1, QuickTrigger = 1 }, 7, 1, 9)), "Level")
	t.eq(select(2, can("PackBond", {}, 9, 2, 9)), "Stage", "Companion opens with pets")
	t.eq(select(2, can("Overcharge", { Splash = 1, RapidFire = 1 }, 60, 29, 9)), "Stage", "capstones need island progress")
	t.eq((can("Overcharge", { Splash = 1, RapidFire = 1 }, 60, 30, 5)), true)
end)

t.test("feature gating", function()
	t.eq(D.featureUnlocked(Unlocks, "StatTree", 1, 2, 50), false); t.eq(D.featureUnlocked(Unlocks, "StatTree", 1, 3, 0), true)
	t.eq(D.featureUnlocked(Unlocks, "Fusion", 7, 99, 9999), false); t.eq(D.featureUnlocked(Unlocks, "Fusion", 8, 1, 0), true)
	t.eq(D.featureUnlocked(Unlocks, "NoSuchFeature", 80, 100, 1e6), false, "an unknown feature is locked")
	t.eq(D.nextLocked(Unlocks, 1, 1, 0).id, "StandFireRate"); t.eq(D.nextLocked(Unlocks, 7, 9, 99).id, "Fusion")
	t.eq(D.nextLocked(Unlocks, 80, 100, 1e6), nil)
end)

t.test("unlock attributes for the UI locks", function()
	local ids = { [3] = "Meadow_03", [8] = "Meadow_08" }
	local by: { [string]: any } = {}
	for _, f in Unlocks do
		by[f.id] = f
	end
	t.eq(D.unlockAttribute(by.Fusion, 7, 9, 99, ids), "Stage:Meadow_08"); t.eq(D.unlockAttribute(by.Fusion, 8, 1, 0, ids), true)
	t.eq(D.unlockAttribute(by.StatTree, 1, 2, 0, ids), "Level:3"); t.eq(D.unlockAttribute(by.StandFireRate, 1, 1, 0, ids), "Tames:1")
	t.eq(D.unlockAttribute(by.Pets, 2, 50, 500, ids), "Stage:Meadow_03")
end)

t.test("offline earnings and streak tiers", function()
	local coins, seconds, cap, rate = D.offlineCoins(Retention, 100, 10 * 3600, 0, 0, 0)
	-- pass 9: 30% (was 40%) for 2 hours
	t.eq(cap, 2 * 3600); t.eq(seconds, 2 * 3600); t.eq(rate, 0.3); t.eq(coins, 100 * 7200 * 0.3)
	local c2, _, cap2, rate2 = D.offlineCoins(Retention, 100, 3600, 0.2, 4, 4)
	t.eq(cap2, 10 * 3600); t.near(rate2, 0.5, 1e-9); t.eq(c2, math.floor(100 * 3600 * rate2))
	local _, _, cap3, rate3 = D.offlineCoins(Retention, 100, 3600, 5, 50, 50)
	t.eq(cap3, 12 * 3600, "hard ceiling"); t.eq(rate3, 0.6)
	t.eq((D.offlineCoins(Retention, 100, -5, 0, 0, 0)), 0)
	t.eq(D.streakTier(Retention, 2), nil); t.eq(D.streakTier(Retention, 7).coins, 0.10); t.eq(D.streakTier(Retention, 400).days, 30)
end)

return t.finish()
