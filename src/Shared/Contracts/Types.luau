--!strict
-- Shared type names. Orchestrator-owned. Builders import these; never redefine them.
-- Pure module: no Roblox globals, safe to require from Lune tests.

export type RarityId = "Common" | "Uncommon" | "Rare" | "Epic" | "Legendary" | "Mythic" | "Secret"
export type FinishId = "None" | "WetPaint" | "Prism" | "Aurora" | "Stormglass"
export type UpgradeId = "BlasterRange" | "FireRate" | "PaintStrength" | "PenSpace" | "PetRange" | "PetPower"
export type IslandId = "Home" | "Meadow" | "Candy" | "Crystal" | "Storm"
export type CreatureId = string -- key into Config.Creatures
export type CreatureUid = string -- unique per owned or live creature, "c_<serverJobShort>_<counter>"
export type StageId = string -- "<IslandId>_<NN>", NN = 01..20, e.g. "Meadow_07"; "Home" = hub (travel target only)
-- Pass 4. Variants are finishes by another name: Shiny = "WetPaint", Gold = "Prism" (Config.RarityTables.variants).
export type FuseAction = "Star" | "Shiny" | "Gold"
export type StatTotals = { [string]: number } -- Config.StatTree stat -> summed value (Logic/Design4.treeStats)
export type FeatureId = string -- Config.Unlocks id
export type PetTrait = "Paint" | "Coins" | "Luck" | "Speed" | "Reach"
export type StageMechanic = "Outpost" | "Alpha" | "Chest" | "FlockNest" | "BouncePads" | "Spotlight" | "Weather" | "Summit"

-- One requirement of a stage gate (Config.Stages[i].gate). All must hold to unlock.
export type GateRequirement =
	{ kind: "Coins", amount: number } -- spent when the gate opens; every other kind is only checked
	| { kind: "Tames", count: number } -- lifetime tames (stats.tames)
	| { kind: "IndexSpecies", islandId: IslandId, count: number } -- distinct Common..Legendary species of that island in the index
	| { kind: "Rebirths", count: number }
	| { kind: "Upgrade", upgradeId: UpgradeId, level: number }
	| { kind: "PlayerLevel", level: number } -- pass 4: PlayerData.level (Config.Rebalance.gates[].playerLevel)
-- The previous stage (order - 1) must always be unlocked; it is implicit, never listed.

-- What the first entry into a stage grants, once (Config.Stages[i].firstEntry; PlayerData.stageVisited).
export type FirstEntryReward =
	{ kind: "Coins", incomeSeconds: number, min: number, gateFraction: number? } -- 12 Dec: gateFraction x the next gate's coins (Logic/Progress); incomeSeconds is the fallback; never below min
	| { kind: "Egg", eggId: string } -- free egg roll (TameResult source "Egg")
	| { kind: "LuckBoost", minutes: number }
	| { kind: "PetSlot" } -- +1 pet slot, up to Config.Pets.slotsMax
	| { kind: "Alpha", creatureId: CreatureId } -- reserved Alpha spawn on this stage
	| { kind: "Badge", badgeKey: string } -- Roblox badge, id in Config.Badges
	| { kind: "PetXp", amount: number } -- 12 Dec: every equipped pet gains `amount` XP

-- A creature the player owns (lives in the pen). Saved inside PlayerData.pen.
export type OwnedCreature = {
	uid: CreatureUid,
	creatureId: CreatureId,
	rarity: RarityId,
	finish: FinishId,
	tamedAt: number, -- os.time()
	islandId: IslandId, -- where it was tamed
	stageOrder: number, -- Stage.order where tamed (stage eggs: the altar's stage; hub eggs: max(1, highestStage - 2))
	petXp: number, -- lifetime pet XP banked from tames
	petLevel: number, -- pass 4: the pet's level (coins + XP), see Config.PetPower
	star: number, -- pass 4: fusion stars 0..5
	tier: string?, -- pass 11 luck tier (Config.LuckTiers): nil = Normal
	exclusive: boolean?, -- robux12: a bought animal (Config.StoreAnimals)
	baseIncome: number?, -- robux12, exclusives only: base coins a second, written by the server
}

-- Summed pet buffs after Config.Pets.caps (0.25 = +25%). In ClientState.petBuffs.
export type PetBuffs = { Paint: number, Coins: number, Luck: number, Speed: number, Reach: number }

-- Result of one tame, sent to the tamer and used for the cinematic.
export type TameResult = {
	uid: CreatureUid,
	creatureId: CreatureId,
	rarity: RarityId,
	finish: FinishId,
	oddsOneIn: number, -- shown on the banner, after luck, rounded
	luckMultiplier: number, -- luck that applied to this roll
	isNewToIndex: boolean,
	isNewFinish: boolean?, -- pass 4: first time the player gets this finish (variant) of the creature; false for "None"
	penFull: boolean, -- true: creature was not added to the pen (see Economy rules)
	incomePerSecond: number, -- this creature's contribution
	source: "Tag" | "Egg" | "Flock" | "Lure" | "Pity" | "Alpha", -- chests pay coins only, never a TameResult
	-- pass 4 (optional so older senders still type-check; Economy fills all of them):
	isNewVariant: boolean?, -- same value as isNewFinish, under the name UI/CollectRule prefers; Economy sends both
	copies: number?, -- the species' copies after this tame
	copiesGained: number?,
	playerXp: number?, -- player XP this tame paid
	petHits: number?, -- how many of the hits were pet hits (for the "your pets helped" line)
	-- pass 9 R3, optional and additive: the pity made this result certain (a pity spawn's Legendary or better, or the
	-- Mythic pity's forced roll). The reveal stamps it "Guaranteed!".
	guaranteed: boolean?,
	nestTier: string?, -- pass 9 R9: the Paint Nest tier a nested pod was opened from (Quick, Nap, Overnight); source stays "Egg"
	-- pass 9 Team Tame (R7), optional and additive:
	assist: boolean?, -- true: this player helped paint it and another player finished it (no Mythic/Secret upgrade roll)
	teamUserIds: { number }?, -- the other players on a team tame (finisher and helpers), absent on a solo tame
	-- pass 11 luck tiers (W3), optional and additive: the tier landed (Normal | Gold | Rainbow | Cosmic), the tier
	-- luck it rolled at, and true when it was forced (first-session jackpot). The client plays the upgrade spin.
	tier: string?,
	tierLuck: number?,
	tierForced: boolean?,
	-- live11, optional and additive: the uid of the wild creature that was caught (its model's Uid attribute). `uid` is
	-- the new pet's own uid and never matches a model in Creatures or CreatureBubbles. Absent on rewards and eggs.
	wildUid: string?,
}

export type ResultCode =
	"Ok"
	| "NotEnoughCoins"
	| "MaxLevel"
	| "Locked"
	| "PenFull"
	| "AlreadyClaimed"
	| "NotReady"
	| "OutOfStock"
	| "Invalid"
	| "RateLimited"
	| "Busy"
	| "NoSlot" -- EquipPet: every pet slot is in use
	| "TooFar" -- UnlockStage / BuyStageEgg: not close enough to the gate or altar
	| "NotEnoughXp" -- UpgradePet: the pet has not banked the XP for the next level
	| "NotEnoughCopies" -- FusePet
	| "NotEnoughPoints" -- BuyNode

export type ActionResult = {
	ok: boolean,
	code: ResultCode,
	data: any?,
}

return {}
