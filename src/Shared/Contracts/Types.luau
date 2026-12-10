--!strict
-- Shared type names. Orchestrator-owned. Builders import these; never redefine them.
-- Pure module: no Roblox globals, safe to require from Lune tests.

export type RarityId = "Common" | "Uncommon" | "Rare" | "Epic" | "Legendary" | "Mythic" | "Secret"
export type FinishId = "None" | "WetPaint" | "Prism" | "Aurora" | "Stormglass"
export type UpgradeId = "BlasterRange" | "FireRate" | "PaintStrength" | "PenSpace"
export type IslandId = "Home" | "Meadow" | "Candy" | "Crystal" | "Storm"
export type CreatureId = string -- key into Config.Creatures
export type CreatureUid = string -- unique per owned or live creature, "c_<serverJobShort>_<counter>"

-- A creature the player owns (lives in the pen). Saved inside PlayerData.pen.
export type OwnedCreature = {
	uid: CreatureUid,
	creatureId: CreatureId,
	rarity: RarityId,
	finish: FinishId,
	tamedAt: number, -- os.time()
	islandId: IslandId, -- where it was tamed
}

-- Result of one tame, sent to the tamer and used for the cinematic.
export type TameResult = {
	uid: CreatureUid,
	creatureId: CreatureId,
	rarity: RarityId,
	finish: FinishId,
	oddsOneIn: number, -- shown on the banner, after luck, rounded
	luckMultiplier: number, -- luck that applied to this roll
	isNewToIndex: boolean,
	penFull: boolean, -- true: creature was not added to the pen (see Economy rules)
	incomePerSecond: number, -- this creature's contribution
	source: "Tag" | "Egg" | "Flock" | "Lure" | "Pity",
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

export type ActionResult = {
	ok: boolean,
	code: ResultCode,
	data: any?,
}

return {}
