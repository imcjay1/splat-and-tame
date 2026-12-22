--!strict
-- The exclusive animals (docs/robux12.md F). They are NOT in Config.Creatures, on purpose: every spawn table, pod pool,
-- Index page, stamp, set and gate count reads that list, so nothing here can ever be rolled, hatched or needed for
-- free progress. Config/init adds them to CreatureById only, so names, models and pet boosts resolve.
--   coinShare: coins a second as a multiple of the owner's best ordinary pen animal (Logic/Income.exclusiveShares;
--     all of a player's exclusives together are capped by Config.Store.exclusives.penShareCap).
--   incomePerSecond is 0: the rung is never used, the server writes baseIncome on the pen entry instead.
--   petTrait is never Luck: a bought animal must not change the odds of anything random.
-- modelKey: ReplicatedStorage.CreatureModels.<modelKey>. An item whose model is missing stays hidden. Pure data.

local StoreAnimals = {
	{ id = "Dribbles", displayName = "Dribbles", rarity = "Legendary", island = "Home", incomePerSecond = 0, coinShare = 1.0,
		exclusive = true, source = "original", modelKey = "Dribbles", movement = "Walk", walkSpeed = 5, fleeSpeed = 0, fleeRadius = 0,
		petTrait = "Coins", artBrief = "A pup whose ears are two loaded paintbrushes." },
	{ id = "Rollodillo", displayName = "Rollodillo", rarity = "Legendary", island = "Home", incomePerSecond = 0, coinShare = 1.5,
		exclusive = true, source = "original", modelKey = "Rollodillo", movement = "Walk", walkSpeed = 5, fleeSpeed = 0, fleeRadius = 0,
		petTrait = "Paint", artBrief = "An armadillo that curls up into a paint roller." },
	{ id = "Sledgehog", displayName = "Sledgehog", rarity = "Legendary", island = "Home", incomePerSecond = 0, coinShare = 1.5,
		exclusive = true, source = "original", modelKey = "Sledgehog", movement = "Walk", walkSpeed = 6, fleeSpeed = 0, fleeRadius = 0,
		petTrait = "Speed", artBrief = "A hedgehog with icicle spines who never gets off his sledge." },
	{ id = "Blendle", displayName = "Blendle", rarity = "Legendary", island = "Home", incomePerSecond = 0, coinShare = 1.25,
		exclusive = true, source = "original", modelKey = "Blendle", movement = "Walk", walkSpeed = 3, fleeSpeed = 0, fleeRadius = 0,
		petTrait = "Reach", artBrief = "A chameleon that takes the colour of whatever it stands on." },
	{ id = "Swatchtail", displayName = "Swatchtail", rarity = "Legendary", island = "Home", incomePerSecond = 0, coinShare = 1.75,
		exclusive = true, source = "original", modelKey = "Swatchtail", movement = "Walk", walkSpeed = 4, fleeSpeed = 0, fleeRadius = 0,
		petTrait = "Coins", artBrief = "A peacock whose tail is a fan of paint swatches." },
	{ id = "Astrotter", displayName = "Astrotter", rarity = "Legendary", island = "Home", incomePerSecond = 0, coinShare = 2.5,
		exclusive = true, source = "original", modelKey = "Astrotter", movement = "Hover", walkSpeed = 4, fleeSpeed = 0, fleeRadius = 0,
		petTrait = "Paint", artBrief = "An otter astronaut floating on his back, juggling a tiny planet." },
}

return StoreAnimals
