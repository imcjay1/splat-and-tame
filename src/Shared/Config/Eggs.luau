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

local Shop = {
	restockSeconds = 900, -- global clock: restockId = floor(os.time() / restockSeconds)
	slots = 4, -- slots 1-3 roll from unlocked islands' pods, slot 4 is the rare slot (PrismPod scaled)
	stockPerSlot = { 3, 3, 2, 1 },
	rareSlotPriceMultiplierPerIsland = 5, -- PrismPod price = highest unlocked island pod price x this
}

return { Eggs = Eggs, Shop = Shop }
