--!strict
-- Egg shop. Display names are provisional; the reveal is always the paint-splat tame, never an
-- egg-hatch animation. Pool = creatures of that island weighted by Rarities.spawnWeight, then the
-- normal Mythic/Secret tame roll and finish roll apply (with luckBonus multiplied into luck).
-- Pure data.

export type Egg = {
	id: string,
	displayName: string,
	island: string, -- pool and unlock: shown only once this island is unlocked
	price: number,
	luckBonus: number, -- multiplies the buyer's luck for this roll
	minRarity: string?, -- re-roll floor (rare slot only)
}

local Eggs: { Egg } = {
	{ id = "MeadowPod", displayName = "Meadow Pod", island = "Meadow", price = 150, luckBonus = 1 },
	{ id = "CandyPod", displayName = "Candy Pod", island = "Candy", price = 2500, luckBonus = 1 },
	{ id = "CrystalPod", displayName = "Crystal Pod", island = "Crystal", price = 60000, luckBonus = 1 },
	{ id = "StormPod", displayName = "Storm Pod", island = "Storm", price = 1500000, luckBonus = 1 },
	-- Rare slot: costs 5x the island's pod, never below Rare, triple luck.
	{ id = "PrismPod", displayName = "Prism Pod", island = "Meadow", price = 750, luckBonus = 3, minRarity = "Rare" },
}

-- Stage eggs (world spec 4.5.7): sold only at the egg altar of their stage (Outpost and Summit stages
-- 5, 10, 15 and 20 of each island), never in the hub shop, so they sit in their own list that
-- EggShop.build never sees. Pool = Stages[stageId].species weighted by that stage's rarityWeights, then
-- the normal Mythic/Secret and finish rolls. price = StageShop.priceGateFraction (1.0, was 0.4) x the stage's gate
-- coins (2 significant figures). Pass 9 altar rework (16 Dec): altars never sell out (no stock, no restock), cost
-- 2.5x what they did and weight Rare and better by StageShop.rareWeightBoost, so each pod is a bigger, rarer moment.
-- The Meadow_05 egg is "Windmill Pod" (the spec's "Meadow Pod") because MeadowPod is already the hub pod.
-- Island stage-1 altars (Candy_01, Crystal_01, Storm_01) sell that island's pod from the Eggs list.
export type StageEgg = {
	id: string,
	displayName: string,
	stageId: string,
	island: string,
	price: number,
	luckBonus: number, -- 1.5 on the summit pod
}

local StageEggs: { StageEgg } = {
	{ id = "WindmillPod", displayName = "Windmill Pod", stageId = "Meadow_05", island = "Meadow", price = 9200, luckBonus = 1 },
	{ id = "OrchardPod", displayName = "Orchard Pod", stageId = "Meadow_10", island = "Meadow", price = 270000, luckBonus = 1 },
	{ id = "BluffPod", displayName = "Bluff Pod", stageId = "Meadow_15", island = "Meadow", price = 850000, luckBonus = 1 },
	{ id = "CrownPod", displayName = "Crown Pod", stageId = "Meadow_20", island = "Meadow", price = 2400000, luckBonus = 1.5 },
	{ id = "GumdropPod", displayName = "Gumdrop Pod", stageId = "Candy_05", island = "Candy", price = 20000000, luckBonus = 1 },
	{ id = "JellyPod", displayName = "Jelly Pod", stageId = "Candy_10", island = "Candy", price = 54000000, luckBonus = 1 },
	{ id = "FizzPod", displayName = "Fizz Pod", stageId = "Candy_15", island = "Candy", price = 420000000, luckBonus = 1 },
	{ id = "SugarloafPod", displayName = "Sugarloaf Pod", stageId = "Candy_20", island = "Candy", price = 7700000000, luckBonus = 1.5 },
	{ id = "FrostPod", displayName = "Frost Pod", stageId = "Crystal_05", island = "Crystal", price = 110000000000, luckBonus = 1 },
	{ id = "GlassPod", displayName = "Glass Pod", stageId = "Crystal_10", island = "Crystal", price = 390000000000, luckBonus = 1 },
	{ id = "QuarryPod", displayName = "Quarry Pod", stageId = "Crystal_15", island = "Crystal", price = 950000000000, luckBonus = 1 },
	{ id = "CrownShardPod", displayName = "Crown Shard Pod", stageId = "Crystal_20", island = "Crystal", price = 3800000000000, luckBonus = 1.5 },
	{ id = "SquallPod", displayName = "Squall Pod", stageId = "Storm_05", island = "Storm", price = 63000000000000, luckBonus = 1 },
	{ id = "AnvilPod", displayName = "Anvil Pod", stageId = "Storm_10", island = "Storm", price = 210000000000000, luckBonus = 1 },
	{ id = "NimbusPod", displayName = "Nimbus Pod", stageId = "Storm_15", island = "Storm", price = 740000000000000, luckBonus = 1 },
	{ id = "ThunderPod", displayName = "Thunder Pod", stageId = "Storm_20", island = "Storm", price = 2500000000000000, luckBonus = 1.5 },
}

local StageShop = {
	priceGateFraction = 1.0, -- 16 Dec: 0.4 -> 1.0 (one pod costs one gate)
	-- 16 Dec: relative weight on Rare and better at an altar (1.2 = +20%); the hub pods and free first-entry pods
	-- keep the stage's own weights.
	rareWeightBoost = 1.2,
	rareBoostMinRarity = "Rare",
	altarRadius = 14, -- studs from the EggAltar for BuyStageEgg
}

local Shop = {
	restockSeconds = 900, -- global clock: restockId = floor(os.time() / restockSeconds)
	slots = 4, -- slots 1-3 roll from unlocked islands' pods (an island is unlocked when its _01 stage is), slot 4 is the rare slot (PrismPod scaled)
	stockPerSlot = { 3, 3, 2, 1 },
	rareSlotPriceMultiplierPerIsland = 5, -- PrismPod floor price = highest unlocked island pod price x this
	-- 12 Dec: prices follow progress (Logic/EggShop.applyProgress). A pod costs podGateFraction x the gate after
	-- its reference stage (the player's highest stage; an older island's pod uses that island's last stage),
	-- never below its Eggs price, and its tame counts for that pod island's stages only. The rare slot (Prism:
	-- Rare or better, triple luck) costs rareGateFraction x the player's next gate.
	podGateFraction = 0.35,
	rareGateFraction = 1.0,
}

-- Pass 9 egg hatch: one BuyEggs call opens up to maxPerBuy pods of one kind (the server stops early when stock or
-- coins run out). multiCount is the "Open 3" button; "Open all" asks for maxPerBuy. The altar's Open Max (BuyStageEgg
-- with a count) uses the same cap.
local Hatch = {
	multiCount = 3,
	maxPerBuy = 10,
}

return { Eggs = Eggs, Shop = Shop, StageEggs = StageEggs, StageShop = StageShop, Hatch = Hatch }
