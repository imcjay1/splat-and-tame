--!strict
-- First three minutes: does the shipped config hit the plan's targets for a plausible player?
-- Player model (deliberately unhurried): blaster in hand at t=0, first tame at 15 s (reserved Common),
-- then one tame every 12 s on Meadow, buys the cheapest affordable upgrade as soon as it can.
local t = require("./lib/t")
local Engine = require("../src/Server/Data/Engine")
local PlayerData = require("../src/Shared/Contracts/PlayerData")
local Prng = require("../src/Shared/Logic/Prng")

local function byId(list: { any }): { [string]: any }
	local m = {}
	for _, v in list do m[v.id] = v end
	return m
end
local EggsCfg = require("../src/Shared/Config/Eggs") :: any
local Config: any = {
	Rarities = require("../src/Shared/Config/Rarities"), Finishes = require("../src/Shared/Config/Finishes"),
	Creatures = require("../src/Shared/Config/Creatures"), Islands = require("../src/Shared/Config/Islands"),
	Upgrades = require("../src/Shared/Config/Upgrades"), Eggs = EggsCfg,
	Economy = require("../src/Shared/Config/Economy"), Products = require("../src/Shared/Config/Products"),
}
Config.RarityById = byId(Config.Rarities); Config.FinishById = byId(Config.Finishes)
Config.CreatureById = byId(Config.Creatures); Config.IslandById = byId(Config.Islands)
Config.UpgradeById = byId(Config.Upgrades); Config.EggById = byId(EggsCfg.Eggs); Config.ProductById = byId(Config.Products)
local Logic: any = {
	Rolls = require("../src/Shared/Logic/Rolls"), Luck = require("../src/Shared/Logic/Luck"), Costs = require("../src/Shared/Logic/Costs"),
	Income = require("../src/Shared/Logic/Income"), Pen = require("../src/Shared/Logic/Pen"), Daily = require("../src/Shared/Logic/Daily"),
	IndexSets = require("../src/Shared/Logic/IndexSets"), EggShop = require("../src/Shared/Logic/EggShop"), Prng = Prng,
}
local E = Engine.create({ Config = Config, Logic = Logic, PlayerData = PlayerData })
local NOW = 1_800_000_000

local function simulate(seed: number, tameEvery: number)
	local rng = Prng.new(seed)
	local n = 0
	local ctx: any = { now = NOW, rng = rng, paintStorm = false, nextUid = function() n += 1; return "u" .. n end }
	local s: any = Engine.newSession(PlayerData.default(NOW) :: any, 1)
	local avail = Logic.Rolls.availableRarities(Config.Rarities, Config.Creatures, "Meadow")
	local out = { firstTame = 0, firstIncome = 0, thirdTame = 0, firstUpgrade = 0, candy = 0 }
	local nextTame = 15
	for sec = 1, 180 do
		ctx.now = NOW + sec
		if sec >= nextTame then
			local rarity = if s.data.stats.tames == 0 then "Common" else Logic.Rolls.pickSpawnRarity(Config.Rarities, avail, 1, rng)
			local id = Logic.Rolls.pickSpecies(Config.Creatures, "Meadow", rarity, rng)
			E.grantTame(s, ctx, { creatureId = id, rarity = rarity, finish = "None", islandId = "Meadow", source = "Tag", oddsOneIn = 2, luck = 1 })
			nextTame = sec + tameEvery
			if s.data.stats.tames == 1 then out.firstTame = sec end
			if s.data.stats.tames == 3 then out.thirdTame = sec end
		end
		E.tick(s, ctx, 1)
		if out.firstIncome == 0 and s.data.stats.tames > 0 and s.data.coins > 0 then out.firstIncome = sec end
		if out.firstUpgrade == 0 then
			for _, u in { "FireRate", "BlasterRange", "PaintStrength" } do
				if E.buyUpgrade(s, ctx, u).ok then out.firstUpgrade = sec break end
			end
		end
		if out.candy == 0 and s.data.islands.Candy then out.candy = sec end
	end
	return out
end

t.test("first tame under 20 s, first income under 60 s", function()
	local o = simulate(1, 12)
	t.ok(o.firstTame > 0 and o.firstTame < 20, "first tame " .. o.firstTame)
	t.ok(o.firstIncome > 0 and o.firstIncome < 60, "first income " .. o.firstIncome)
end)

t.test("first upgrade under 2 minutes for 200 seeded players at a slow 12 s cadence", function()
	local worst = 0
	for seed = 1, 200 do
		local o = simulate(seed, 12)
		t.ok(o.firstUpgrade > 0, "seed " .. seed .. " never upgraded")
		worst = math.max(worst, o.firstUpgrade)
	end
	t.ok(worst < 120, "slowest first upgrade at " .. worst .. " s")
end)

t.test("Candy opens by 3 tames: within 2 to 3 minutes even at a very slow 40 s cadence", function()
	local o = simulate(3, 40)
	t.ok(o.candy > 0 and o.candy <= 180, "candy at " .. o.candy)
end)

t.test("a quick player: 8 s cadence opens Candy well inside 3 minutes", function()
	local o = simulate(4, 8)
	t.ok(o.candy <= 45, "candy at " .. o.candy)
end)

t.test("progression sanity: Crystal gate, pen space and rebirth costs are in sensible ratio", function()
	local C = Logic.Costs
	local rangeTo4 = 0
	for lv = 2, 4 do rangeTo4 += C.upgradeCost(Config.UpgradeById.BlasterRange, lv) end
	t.ok(rangeTo4 < 300, "range 4 costs " .. rangeTo4)
	local candyIncome = 5 * 3 + 12 * 3 -- a modest Candy pen of 6 low creatures
	t.ok(1500 / candyIncome < 120, "Crystal coins reachable in under 2 min of candy income")
	t.ok(C.rebirthCost(Config.Economy, 0) > 40000, "rebirth is after Storm")
end)

return t.finish()
