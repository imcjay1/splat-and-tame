--!strict
-- Pass 4 difficulty and combat numbers (docs/pass4_design.md section 1). Pure data.
-- Readers: combat/feel4 (Server/Creatures, Client/Blaster), pets server (auto-attack), econ4 (pacing model).
--
-- Health of a wild creature, in paint:
--   hp = rarityHp[rarity] x toughness(stage) x (alpha.hpMultiplier if Alpha) x (flock.hpMultiplier if flock)
-- toughness(stage) is Config.Stages[order].toughness once econ4 has folded Config.Rebalance.gates into Stages;
-- until then read Rebalance.gates[order - 1].toughness (Meadow_01 = 1). rarityHp replaces Rarities.hitsToTame.
-- Paint per blaster hit:
--   hit = PaintStrength stand value x (1 + tree PaintDamage) x (1 + pet Paint boost) x (1 + rebirth Paint perk)
--   a crit (tree CritChance) multiplies it by crit.baseMultiplier + tree CritDamage
--   Rare and above take hit x (1 + tree TamePower); Alphas take hit x (1 + tree AlphaDamage)
-- Shots per second = FireRate stand value x (1 + tree FireRate), never above fireRateCap (FireShot's limit is 12/s).

export type EvasionTier = {
	fleeSpeedMultiplier: number, -- x Creatures.fleeSpeed
	fleeRadiusMultiplier: number, -- x Creatures.fleeRadius
	dodgeChance: number, -- chance a hit triggers a sidestep burst (the hit still lands)
	dodgeStuds: number,
	paintDecayPerSecond: number, -- fraction of max hp lost per second once unhit for decayDelaySeconds
	decayDelaySeconds: number,
	escapeSeconds: number, -- fleeing this long without being hit: it gives up, heals fully and despawns (0 = never)
}

local Combat = {
	rarityHp = { Common = 4, Uncommon = 7, Rare = 14, Epic = 24, Legendary = 45, Mythic = 45, Secret = 45 },
	onboardingFirstCreatureHp = 3, -- the reserved first Puff Bun: exactly 3 hits
	fireRateCap = 9,
	crit = { baseChance = 0, baseMultiplier = 1.5 },
	alpha = { hpMultiplier = 4, evasion = "Legendary" },
	flock = { hpMultiplier = 0.5 },
	-- Seconds of sustained fire for the TYPICAL player (70% accuracy, the power the sim says they hold there).
	-- The design target; toughness per stage is derived from the Common row (tools/sim/pass4_sim.py).
	targetSecondsToTame = {
		Meadow = { Common = { 1.6, 2.2 }, Uncommon = { 2.7, 3.9 }, Rare = { 5.6, 8.8 }, Epic = { 14, 18 }, Legendary = { 39, 39 } },
		Candy = { Common = { 2.2, 2.5 }, Uncommon = { 3.7, 4.5 }, Rare = { 8.6, 10 }, Epic = { 16, 20 }, Legendary = { 37, 45 } },
		Crystal = { Common = { 2.5, 2.8 }, Uncommon = { 4.4, 5.3 }, Rare = { 10, 12 }, Epic = { 19, 23 }, Legendary = { 42, 50 } },
		Storm = { Common = { 2.8, 3.6 }, Uncommon = { 5.3, 6.8 }, Rare = { 12, 16 }, Epic = { 23, 30 }, Legendary = { 50, 65 } },
	},
	-- Evasion by rarity. Commons stand still or amble; a Legendary is a chase.
	evasion = {
		Common = { fleeSpeedMultiplier = 1, fleeRadiusMultiplier = 1, dodgeChance = 0, dodgeStuds = 0, paintDecayPerSecond = 0, decayDelaySeconds = 0, escapeSeconds = 0 },
		Uncommon = { fleeSpeedMultiplier = 1.1, fleeRadiusMultiplier = 1.25, dodgeChance = 0, dodgeStuds = 0, paintDecayPerSecond = 0.02, decayDelaySeconds = 4, escapeSeconds = 0 },
		Rare = { fleeSpeedMultiplier = 1.25, fleeRadiusMultiplier = 1.5, dodgeChance = 0.10, dodgeStuds = 6, paintDecayPerSecond = 0.04, decayDelaySeconds = 3, escapeSeconds = 0 },
		Epic = { fleeSpeedMultiplier = 1.4, fleeRadiusMultiplier = 1.75, dodgeChance = 0.18, dodgeStuds = 8, paintDecayPerSecond = 0.05, decayDelaySeconds = 3, escapeSeconds = 25 },
		Legendary = { fleeSpeedMultiplier = 1.6, fleeRadiusMultiplier = 2, dodgeChance = 0.25, dodgeStuds = 10, paintDecayPerSecond = 0.06, decayDelaySeconds = 2.5, escapeSeconds = 20 },
	} :: { [string]: EvasionTier },
	-- Later islands add to the tier: x fleeSpeed, and a flee speed ceiling so nothing outruns a player for ever
	-- (WalkSpeed 16, up to 22.4 with pets).
	islandFleeSpeed = { Meadow = 1, Candy = 1.1, Crystal = 1.2, Storm = 1.3 },
	fleeSpeedCap = 21,
	-- The first two stages teach aiming: nothing flees or decays there.
	calmStages = 2,
	-- Equipped pets attack (section 3). One hit per pet every attackSeconds on the owner's current target:
	--   damage = hitShare x owner's paint per hit x rarityAttack[pet rarity] x (1 + starAttack x star) x (1 + tree PetDamage)
	--   interval = attackSeconds / (1 + tree PetAttackSpeed)
	-- A pet only attacks a creature its owner has hit in the last targetMemorySeconds, within range studs of the owner.
	pet = {
		hitShare = 0.12,
		attackSeconds = 1.5,
		range = 30,
		targetMemorySeconds = 6,
		rarityAttack = { Common = 1, Uncommon = 1.15, Rare = 1.3, Epic = 1.5, Legendary = 1.8, Mythic = 2.2, Secret = 3 },
		starAttack = 0.10,
		maxAttackers = 7, -- slotsMax + passSlots
	},
}

return Combat
