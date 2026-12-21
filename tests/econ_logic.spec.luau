--!strict
local t = require("./lib/t")
local Rolls = require("../src/Shared/Logic/Rolls")
local Luck = require("../src/Shared/Logic/Luck")
local Costs = require("../src/Shared/Logic/Costs")
local Income = require("../src/Shared/Logic/Income")
local Prng = require("../src/Shared/Logic/Prng")
local Rarities = require("../src/Shared/Config/Rarities")
local Creatures = require("../src/Shared/Config/Creatures")
local Finishes = require("../src/Shared/Config/Finishes")
local Upgrades = require("../src/Shared/Config/Upgrades")
local Economy = require("../src/Shared/Config/Economy")

local rarities = Rarities :: any
local creatures = Creatures :: any
local finishes = Finishes :: any

local function byId(list: { any }): { [string]: any }
	local m = {}
	for _, v in list do
		m[v.id] = v
	end
	return m
end
local upgradeById = byId(Upgrades :: any)

t.test("prng is deterministic and uniform-ish", function()
	local a, b = Prng.new(42), Prng.new(42)
	local sum = 0
	for _ = 1, 20000 do
		local x = a()
		t.eq(x, b())
		t.ok(x >= 0 and x < 1)
		sum += x
	end
	t.near(sum / 20000, 0.5, 0.01)
	t.ok(Prng.new(1)() ~= Prng.new(2)())
end)

t.test("spawn rarity distribution matches weights (luck 1, Meadow)", function()
	-- Meadow gained a Legendary (Bloomtrunk) in the world spec, so all five rarities are available.
	local avail = Rolls.availableRarities(rarities, creatures, "Meadow")
	t.eq(#avail, 5)
	local rng = Prng.new(7)
	local n, counts = 100000, {}
	for _ = 1, n do
		local r = Rolls.pickSpawnRarity(rarities, avail, 1, rng)
		counts[r] = (counts[r] or 0) + 1
	end
	-- weights 60/25/10/4/0.8 over 99.8
	t.near(counts.Common / n, 60 / 99.8, 0.01)
	t.near(counts.Uncommon / n, 25 / 99.8, 0.01)
	t.near(counts.Rare / n, 10 / 99.8, 0.01)
	t.near(counts.Epic / n, 4 / 99.8, 0.006)
	t.near(counts.Legendary / n, 0.8 / 99.8, 0.003)
end)

t.test("luck shifts weight to luck-affected rarities only", function()
	local avail = Rolls.availableRarities(rarities, creatures, "Meadow")
	local rng = Prng.new(8)
	local n, counts = 100000, {}
	for _ = 1, n do
		local r = Rolls.pickSpawnRarity(rarities, avail, 3, rng)
		counts[r] = (counts[r] or 0) + 1
	end
	local total = 60 + 25 + 30 + 12 + 2.4
	t.near(counts.Common / n, 60 / total, 0.01)
	t.near(counts.Epic / n, 12 / total, 0.008)
end)

t.test("pickSpawnRarity only returns available ids and errors on empty", function()
	local rng = Prng.new(9)
	for _ = 1, 500 do
		local r = Rolls.pickSpawnRarity(rarities, { "Rare", "Legendary" }, 1, rng)
		t.ok(r == "Rare" or r == "Legendary")
	end
	t.ok(not pcall(Rolls.pickSpawnRarity, rarities, {}, 1, rng))
end)

t.test("availableRarities respects island contents and minRank", function()
	-- Since the world spec every island has all five rarities, so a fixture covers the gap case.
	local crystal = Rolls.availableRarities(rarities, creatures, "Crystal")
	t.eq(table.concat(crystal, ","), "Common,Uncommon,Rare,Epic,Legendary")
	t.eq(table.concat(Rolls.availableRarities(rarities, creatures, "Meadow", 3), ","), "Rare,Epic,Legendary")
	local fixture: any = {
		{ id = "A", rarity = "Uncommon", island = "X" }, { id = "B", rarity = "Epic", island = "X" },
		{ id = "C", rarity = "Common", island = "Y" },
	}
	t.eq(table.concat(Rolls.availableRarities(rarities, fixture, "X"), ","), "Uncommon,Epic")
	t.eq(table.concat(Rolls.availableRarities(rarities, fixture, "X", 3), ","), "Epic")
end)

t.test("pickSpecies stays on island and rarity, falls back sanely", function()
	local rng = Prng.new(3)
	-- Candy has five Rares since the pass 4 pets: every one comes up, nothing else does.
	local want = { Sugarflick = true, Swirlpus = true, Gummiboo = true, Jamclaw = true, Taffyhorse = true }
	local seen = {}
	for _ = 1, 300 do
		local id = Rolls.pickSpecies(creatures, "Candy", "Rare", rng)
		t.ok(want[id], id)
		seen[id] = true
	end
	for id in want do t.ok(seen[id], id) end
	-- An island with no species of that rarity falls back to any creature of the island (fixture,
	-- since every shipped island now has all five rarities).
	local fixture: any = { { id = "A", rarity = "Uncommon", island = "X" }, { id = "C", rarity = "Common", island = "Y" } }
	t.eq(Rolls.pickSpecies(fixture, "X", "Common", rng), "A")
	t.ok(not pcall(Rolls.pickSpecies, creatures, "Nowhere", "Common", rng))
end)

-- The island-less tame roll on a fixture ladder (the shipped ladder's tameOneIn is set so high since pass 4 that
-- this roll never fires: the band roll, Rolls.rollTameUpgradeAt, is the live one; tests/econ_pass4_fold.spec).
local oldLadder: any = table.clone(rarities)
for i, r in oldLadder do
	if r.id == "Mythic" then oldLadder[i] = table.clone(r); oldLadder[i].tameOneIn = 5000 end
	if r.id == "Secret" then oldLadder[i] = table.clone(r); oldLadder[i].tameOneIn = 250000 end
end

t.test("tame upgrade rate: Mythic 1/5000, Secret 1/250000, luck scales", function()
	local rng = Prng.new(11)
	local n, m, s = 2000000, 0, 0
	for _ = 1, n do
		local r = Rolls.rollTameUpgrade(oldLadder, 1, rng)
		if r == "Mythic" then m += 1 elseif r == "Secret" then s += 1 end
	end
	t.near(m / n, 1 / 5000, 0.00006)
	t.ok(s >= 1 and s <= 25, "secret count " .. s)
	local pM, pS = Rolls.tameUpgradeChances(oldLadder, 10)
	t.near(pM, 10 / 5000, 1e-12)
	t.near(pS, 10 / 250000, 1e-12)
end)

t.test("rollTameUpgrade bands: forced rng values", function()
	t.eq(Rolls.rollTameUpgrade(oldLadder, 1, function() return 0 end), "Secret")
	t.eq(Rolls.rollTameUpgrade(oldLadder, 1, function() return 1 / 250000 + 1e-9 end), "Mythic")
	t.eq(Rolls.rollTameUpgrade(oldLadder, 1, function() return 0.5 end), nil)
end)

t.test("the shipped ladder's island-less roll never gives a Mythic or Secret (pass 4)", function()
	local rng = Prng.new(12)
	for _ = 1, 200000 do
		t.eq(Rolls.rollTameUpgrade(rarities, 10, rng), nil)
	end
end)

t.test("pickRareSpecies picks the right rarity, launch Mythic reachable", function()
	local rng = Prng.new(5)
	local seen = {}
	for _ = 1, 200 do
		seen[Rolls.pickRareSpecies(creatures, "Mythic", rng)] = true
	end
	t.ok(seen.HaloRam and not seen.RibbonKite)
	t.ok(not seen.StormLeviathan)
	t.eq(Rolls.pickRareSpecies(creatures, "Common2", rng), nil, "an empty pool is not an error")
end)

t.test("finish roll distribution at luck 1", function()
	local rng = Prng.new(13)
	local n, c = 400000, {}
	for _ = 1, n do
		local f = Rolls.rollFinish(finishes, 1, rng)
		c[f] = (c[f] or 0) + 1
	end
	-- pass 4: Shiny 1 in 200, Gold 1 in 5,000 (the Puffmeadow odds; per island: Rolls.rollVariant)
	t.near((c.WetPaint or 0) / n, 1 / 200, 0.0006)
	t.near((c.Prism or 0) / n, 1 / 5000, 0.00012)
	t.ok((c.Aurora or 0) <= 40)
	t.ok((c.Stormglass or 0) <= 15)
	t.near((c.None or 0) / n, 1 - 0.005 - 0.0002, 0.001)
end)

t.test("finish luck never makes None more likely and caps at certainty", function()
	local always = function() return 0.0 end
	t.eq(Rolls.rollFinish(finishes, 1, always), "Stormglass")
	t.eq(Rolls.rollFinish(finishes, 1, function() return 0.999999 end), "None")
	t.eq(Rolls.rollFinish(finishes, 1e6, function() return 0.9999 end), "Stormglass")
end)

t.test("oddsOneIn", function()
	local avail = Rolls.availableRarities(rarities, creatures, "Meadow")
	t.eq(Rolls.oddsOneIn(rarities, "Common", avail, 1), 2) -- 60/99 = 1 in 1.65 -> 2
	t.eq(Rolls.oddsOneIn(rarities, "Epic", avail, 1), 25) -- 99/4 = 24.75
	t.eq(Rolls.oddsOneIn(oldLadder, "Mythic", avail, 1), 5000)
	t.eq(Rolls.oddsOneIn(oldLadder, "Mythic", avail, 2), 2500)
	t.eq(Rolls.oddsOneIn(oldLadder, "Secret", avail, 10), 25000)
	t.eq(Rolls.oddsOneIn(rarities, "Legendary", avail, 1), 125) -- 99.8/0.8 = 124.75 (Meadow has Bloomtrunk now)
	t.eq(Rolls.oddsOneIn(rarities, "Legendary", { "Common", "Uncommon", "Rare", "Epic" }, 1), math.huge, "not on this island")
	t.ok(Rolls.oddsOneIn(rarities, "Epic", avail, 3) < Rolls.oddsOneIn(rarities, "Epic", avail, 1))
end)

t.test("luck compute: multiplies, caps, ignores junk extra", function()
	local none = { vip = false, luckBoost = false, paintStorm = false }
	t.eq(Luck.compute(none, Economy), 1)
	t.near(Luck.compute({ vip = true, luckBoost = false, paintStorm = false }, Economy), 1.25, 1e-9)
	t.near(Luck.compute({ vip = true, luckBoost = true, paintStorm = true }, Economy), 1.25 * 2 * 2, 1e-9)
	t.eq(Luck.compute({ vip = true, luckBoost = true, paintStorm = true, extra = 100 }, Economy), 10)
	t.eq(Luck.compute({ vip = false, luckBoost = false, paintStorm = false, extra = 0 / 0 }, Economy), 1)
	t.eq(Luck.compute({ vip = false, luckBoost = false, paintStorm = false, extra = -5 }, Economy), 1)
	t.eq(Luck.compute({ vip = false, luckBoost = false, paintStorm = false, extra = 3 }, Economy), 3)
end)

t.test("cost curves: monotonic, level 2 equals costBase, max level gate", function()
	for _, u in Upgrades :: any do
		t.eq(Costs.upgradeValue(u, 1), u.base)
		t.eq(Costs.upgradeCost(u, 1), 0)
		t.eq(Costs.upgradeCost(u, 2), u.costBase)
		t.eq(Costs.upgradeCost(u, u.maxLevel + 1), math.huge)
		local prev = 0
		for lv = 2, u.maxLevel do
			local c = Costs.upgradeCost(u, lv)
			t.ok(c > prev, u.id .. " cost rises at level " .. lv)
			prev = c
			t.ok(Costs.upgradeValue(u, lv) > Costs.upgradeValue(u, lv - 1))
		end
		t.eq(Costs.upgradeValue(u, 999), Costs.upgradeValue(u, u.maxLevel), "value clamps")
	end
	t.eq(Costs.upgradeCost(upgradeById.PenSpace, 3), 216) -- 120 * 1.8
	t.near(Costs.upgradeValue(upgradeById.FireRate, 12), 2.5 + 0.4 * 11, 1e-9)
end)

t.test("pen capacity with and without BiggerPen", function()
	local u = upgradeById.PenSpace
	t.eq(Costs.penCapacity(u, 1, false), 8)
	t.eq(Costs.penCapacity(u, 1, true), 18)
	t.eq(Costs.penCapacity(u, 12, false), 30)
end)

t.test("rebirth cost and multiplier (12 Dec: schedule, then endgameGrowth; income doubles)", function()
	local r = Economy.rebirth
	t.eq(Costs.rebirthCost(Economy, 0), r.costSchedule[1])
	t.eq(Costs.rebirthCost(Economy, 1), r.costSchedule[2])
	t.eq(Costs.rebirthCost(Economy, 2), r.costSchedule[3])
	t.near(Costs.rebirthCost(Economy, 3), r.costSchedule[3] * r.endgameGrowth, 1)
	t.near(Costs.rebirthCost(Economy, 5), r.costSchedule[3] * r.endgameGrowth ^ 3, r.costSchedule[3] * 1e-9)
	t.eq(Costs.rebirthMultiplier(Economy, 0), 1)
	t.eq(Costs.rebirthMultiplier(Economy, 1), 2)
	t.eq(Costs.rebirthMultiplier(Economy, 4), 16)
	-- each rebirth costs more than the one before, for ever
	for n = 1, 30 do
		t.ok(Costs.rebirthCost(Economy, n) > Costs.rebirthCost(Economy, n - 1), "rebirth " .. n)
	end
	-- the pre-rework formula is still the fallback without a schedule
	local legacy = { rebirth = { baseCost = 2e8, costGrowth = 6, multiplierPerRebirth = 0.5 } }
	t.eq(Costs.rebirthCost(legacy :: any, 2), 7.2e9)
	t.eq(Costs.rebirthMultiplier(legacy :: any, 4), 3)
end)

t.test("rebirth perks: per level, capped at maxLevel, unknown or missing reads 0", function()
	local perks = Economy.rebirth.perks
	t.eq(Costs.perkBonus(perks, { Income = 2 }, "Income"), 0.5)
	t.eq(Costs.perkBonus(perks, { Pen = 3 }, "Pen"), 3)
	t.eq(Costs.perkBonus(perks, { Income = 999 }, "Income"), 0.25 * 20)
	t.eq(Costs.perkBonus(perks, { Income = 0 / 0 }, "Income"), 0)
	t.eq(Costs.perkBonus(perks, nil, "Income"), 0)
	t.eq(Costs.perkBonus(perks, { Ghost = 4 }, "Ghost"), 0)
end)

t.test("income: creature, total, multipliers", function()
	local cb, fb = byId(creatures), byId(finishes)
	t.eq(Income.creatureIncome(cb.Emberbrush, fb.Prism), 30) -- Gold x5
	local pen = {
		{ creatureId = "PuffBun", finish = "None" },
		{ creatureId = "Emberbrush", finish = "WetPaint" },
		{ creatureId = "Ghost", finish = "None" }, -- unknown id earns nothing
	}
	local base = { rebirth = 1, doubleCoins = false, invite = false, indexBoost = 0 }
	t.eq(Income.total(pen :: any, cb, fb, base), 1 + 12) -- Shiny x2
	t.eq(Income.total(pen :: any, cb, fb, { rebirth = 2, doubleCoins = true, invite = false, indexBoost = 0.1 }), 13 * 2 * 2 * 1.1)
	-- pass 4: sets, pet Coins and the bonus (tree, streak, set steps) add in ONE bracket
	t.near(Income.total(pen :: any, cb, fb, { rebirth = 2, doubleCoins = false, invite = false, indexBoost = 0.1, petCoins = 0.2, bonus = 0.3 }), 13 * 2 * 1.6, 1e-9)
	t.eq(Income.total({}, cb, fb, base), 0)
end)

t.test("offline: rate, cap, minimum", function()
	t.eq(select(1, Income.offline(10, 60, Economy)), 0)
	local c, s = Income.offline(10, 3600, Economy)
	t.eq(c, 10800); t.eq(s, 3600) -- 30% (pass 9; pass 4 was 40%)
	local c2, s2 = Income.offline(10, 30 * 3600, Economy)
	t.eq(s2, 2 * 3600); t.eq(c2, 10 * 0.3 * 2 * 3600)
	t.eq(select(1, Income.offline(0, 99999, Economy)), 0)
	t.eq(select(1, Income.offline(5, -10, Economy)), 0)
end)

return t.finish()
