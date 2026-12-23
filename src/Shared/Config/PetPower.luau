--!strict
-- Pass 4 pets: power, levels, upgrades, fusion (docs/pass4_design.md section 3). Pure data; the maths is
-- Shared/Logic/Design4. Config.Pets keeps follow rendering, slots and the pass; traitBase, finishMultiplier,
-- levelBonus, maxLevel, islandTier and caps there are superseded by this file once pets4 lands.
--
-- POWER, the one number on every pet card:
--   power = round(100 x rarityPower x variant petMultiplier x (1 + levelBonus x (level - 1)) x starMultiplier[star]
--           x islandPower[island tamed on] x stagePowerGrowth ^ (stage index - 1))
-- BOOST a pet gives when equipped, on its own trait (Creatures.petTrait):
--   boost = traitScale[trait] x (power / 100) ^ traitExponent[trait]
-- and from 1 star up it also adds starAllTraitShare[star] x that boost (re-scaled per trait) to the other four,
-- so a fused pet boosts every stat. Equipped pets add up per trait, then caps[trait] applies.
-- LEVELS: petXp banks from tames (xp per tame = rarity rank x Progression.islandXp). Going from L to L + 1 needs
--   banked XP >= totalXp(L + 1) (Config.Pets.xpBase and xpStep, unchanged) AND coins:
--   cost = round(upgradeCostBase x rarityCost[rarity] x upgradeCostGrowth ^ (L - 1) x Stages[stageOrder].incomeScale)
-- Level cap = levelCap[rarity] + starLevelCap x star.
-- COPIES: every tame adds 1 copy of that species (2 if Shiny, 5 if Gold or better), whether or not the creature
--   reaches the pen. Releasing a pen creature adds 1 too. Copies are what fusion spends, so a duplicate is never wasted.
-- FUSION (three actions, all on one pet, all spend that species' copies plus coins):
--   Star up: star s - 1 -> s costs starCopies[rarity][s] copies. Up to 5 stars.
--   Make Shiny: a normal pet becomes Shiny for shinyCopies[rarity] copies.
--   Make Gold: a Shiny pet with goldMinStar stars becomes Gold for goldCopies[rarity] copies.
--   Coins: fuseCostBase x rarityCost x fuseCostGrowth ^ (star reached, or shinyCostStar / goldCostStar) x incomeScale.
--   Substitute: copies of another species of the SAME rarity count at substituteRatio to 1.

local PetPower = {
	rarityPower = { Common = 1, Uncommon = 1.6, Rare = 2.6, Epic = 4.2, Legendary = 7, Mythic = 14, Secret = 30 },
	levelBonus = 0.06,
	levelCap = { Common = 10, Uncommon = 15, Rare = 20, Epic = 25, Legendary = 30, Mythic = 40, Secret = 50 },
	starLevelCap = 5,
	maxStar = 5,
	starMultiplier = { [0] = 1, 1.3, 1.7, 2.2, 2.9, 3.8 },
	starAllTraitShare = { [0] = 0, 0.10, 0.20, 0.30, 0.40, 0.50 },
	islandPower = { Home = 1, Meadow = 1, Candy = 2.5, Crystal = 6, Storm = 15 },
	stagePowerGrowth = 1.02,
	traitScale = { Paint = 0.05, Coins = 0.04, Luck = 0.03, Speed = 0.03, Reach = 0.03 },
	traitExponent = { Paint = 0.45, Coins = 0.40, Luck = 0.30, Speed = 0.20, Reach = 0.20 },
	caps = { Paint = 8.0, Coins = 4.0, Luck = 1.0, Speed = 0.4, Reach = 0.3 },
	traitDisplay = { Paint = "Damage", Coins = "Coins", Luck = "Luck", Speed = "Speed", Reach = "Range" },
	rarityCost = { Common = 1, Uncommon = 2, Rare = 3.5, Epic = 6, Legendary = 15, Mythic = 60, Secret = 250 },
	upgradeCostBase = 40,
	upgradeCostGrowth = 1.22,
	copiesPerTame = { None = 1, WetPaint = 2, Prism = 5, Aurora = 5, Stormglass = 5 },
	copiesPerRelease = 1,
	copiesCap = 9999,
	starCopies = {
		Common = { 5, 10, 20, 40, 80 },
		Uncommon = { 4, 8, 16, 32, 64 },
		Rare = { 3, 6, 12, 24, 48 },
		Epic = { 2, 4, 8, 16, 32 },
		Legendary = { 1, 2, 4, 8, 16 },
		Mythic = { 1, 1, 2, 3, 4 },
		Secret = { 1, 1, 1, 2, 2 },
	},
	shinyCopies = { Common = 20, Uncommon = 15, Rare = 10, Epic = 8, Legendary = 5, Mythic = 3, Secret = 2 },
	goldCopies = { Common = 60, Uncommon = 45, Rare = 30, Epic = 24, Legendary = 15, Mythic = 9, Secret = 6 },
	goldMinStar = 2,
	substituteRatio = 3,
	fuseCostBase = 25,
	fuseCostGrowth = 4,
	shinyCostStar = 2, -- Make Shiny costs coins like reaching 2 stars
	goldCostStar = 5, -- Make Gold costs coins like reaching 5 stars
	-- Auto-attack. Each equipped pet attacks the creature its owner last hit (within targetMemorySeconds) through
	-- CombatService.applyDamage(owner, creature, amount, "pet", { fromPos }):
	--   amount = hitShare x CombatService.getStats(owner).damage x rarityAttack[rarity] x (1 + starAttack x star) x (1 + tree PetDamage)
	--   interval = attackSeconds / (1 + tree PetAttackSpeed), pets staggered evenly: 7 pets land one hit about every 0.44 s (0.35 s with Frenzy maxed)
	-- Config.Combat.pets holds the hard limits the combat pipeline enforces (one pet hit per 0.35 s per owner, 25% of a
	-- bar per hit, 40 studs); these numbers sit inside them.
	attack = {
		-- 17 Dec pet reach: hitShare 0.25 -> 0.5 and attackSeconds 3.1 -> 2.0, so a starter team of 4 adds about
		-- one extra player hit a second (tests/pets_reach.spec: 30 to 40 percent off the time to tame).
		-- 23 Dec (Cameron: "still quite weak and barely deal any damage"): 0.5 -> 0.8 and 2.0 -> 1.8, 1.8 times the damage a
		-- second: a starter team of 4 takes about half off the time to tame. More than this and the gates arrive too early.
		hitShare = 0.8,
		attackSeconds = 1.8,
		targetMemorySeconds = 8,
		-- Studs from the owner to the creature a pet will attack. The tree's Whistle (PetRange, +10% a rank)
		-- raises it toward Config.Combat.pets.range (40), the hard limit the combat pipeline enforces.
		-- 17 Dec: 28 -> 70 (2.5x). A pet's own reach = range x rarityRange x (1 + starRange x star) x finishRange,
		-- then x (1 + tree PetRange + Pet Range stand), never past Config.Combat.pets.rangeMax.
		-- 23 Dec: 70 -> 110, and the pets run out to the animal (Client/Pets/PetChase).
		range = 110,
		rarityRange = { Common = 1, Uncommon = 1.08, Rare = 1.16, Epic = 1.25, Legendary = 1.35, Mythic = 1.5, Secret = 1.7 },
		starRange = 0.04,
		finishRange = { None = 1, WetPaint = 1.1, Prism = 1.25, Aurora = 1.35, Stormglass = 1.5 },
		-- damage: rarityAttack x (1 + starAttack x star) x finishAttack, then x (1 + tree PetDamage + Pet Power stand)
		finishAttack = { None = 1, WetPaint = 1.15, Prism = 1.4, Aurora = 1.6, Stormglass = 2 },
		-- How often one pet looks for a target (Hz cap per pet): the search is one pass over the stage's creature list.
		searchHz = 4,
		rarityAttack = { Common = 1, Uncommon = 1.1, Rare = 1.25, Epic = 1.4, Legendary = 1.6, Mythic = 1.9, Secret = 2.5 },
		starAttack = 0.10,
		maxAttackSpeedBonus = 0.25, -- tree PetAttackSpeed tops out here so 7 pets stay under the combat limit
	},
	-- Pet XP (replaces "XP = rarity rank"): rank x Progression.islandXp[island of the tame] x (1 + tree PetXp).
	-- Equip slots: unchanged. One per PetSlot stage reward (Meadow_03, Meadow_08, Meadow_15, Candy_01, Candy_10),
	-- plus Config.Pets.passSlots for the PetSlots pass (product 2121176626, already sold: never remove it).
}

return PetPower
