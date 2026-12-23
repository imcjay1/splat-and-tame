--!strict
-- Pets (world spec section 5, simple launch version: equip, follow, 5 traits, levels, slots, the
-- +2 slots pass). Fusion and evolution come after launch. Pure data; the maths lives in
-- Shared/Logic/PetMath (Economy), equip and follow in Server/Pets and Client/Pets (Pets).
--
-- Trait value of one pet = traitBase[rarity] x finishMultiplier[finish] x (1 + levelBonus x (level - 1))
--   x islandTier[island it was tamed on] (12 Dec).
-- Equipped pets' values add up per trait, then caps[trait] applies. Example: 3 Epic Paint pets at
-- level 10 give 3 x 0.12 x 1.36 = +0.49 paint (+49%).
-- Traits: Paint = paint per hit, Coins = all income including offline, Luck = multiplies luck (the
-- Economy.luck.cap still applies), Speed = WalkSpeed from 16, Reach = blaster range.
-- XP: every tame by the owner gives each equipped pet XP = the tamed creature's Rarities rank (1..7).
-- XP to go from level L to L+1 = xpBase + xpStep x L (level 25 needs 1,344 XP in total).
-- Slots: 0 at the start; +1 for each PetSlot first-entry reward (Meadow_03, Meadow_08, Meadow_15,
-- Candy_01, Candy_10) up to slotsMax; the PetSlots pass adds passSlots on top.

export type PetsConfig = {
	traitBase: { [string]: number }, -- RarityId -> fraction at level 1
	finishMultiplier: { [string]: number }, -- FinishId -> multiplier
	levelBonus: number,
	maxLevel: number,
	xpBase: number,
	xpStep: number,
	caps: { [string]: number }, -- PetTrait -> max summed bonus
	traits: { string }, -- every PetTrait, in UI order
	slotsMax: number, -- slots from stage rewards
	passSlots: number, -- extra slots from the PetSlots pass
	passProductId: string,
	renderCap: { phone: number, tablet: number, desktop: number }, -- pets drawn per client; lowEffects halves
	renderRadius: number, -- other players' pets drawn within this many studs
	followRadius: number, -- studs behind the owner
	followSpacing: number, -- studs between pets on the arc
	floatHeight: number, -- Hover and Fly species float this high
	groundSampleSeconds: number, -- ground raycast interval
	walkClipSpeed: number, -- Walk clip above this speed (studs/s), Idle below
	heightCap: { [string]: number }, -- RarityId -> max pet height in studs
	islandTier: { [string]: number }, -- 12 Dec: IslandId (where tamed) -> trait multiplier; later islands give better pets
}

local Pets: PetsConfig = {
	traitBase = { Common = 0.03, Uncommon = 0.05, Rare = 0.08, Epic = 0.12, Legendary = 0.18, Mythic = 0.30, Secret = 0.50 },
	finishMultiplier = { None = 1, WetPaint = 1.25, Prism = 1.6, Aurora = 2.2, Stormglass = 3 },
	levelBonus = 0.04,
	maxLevel = 25,
	xpBase = 6,
	xpStep = 4,
	caps = { Paint = 2.0, Coins = 1.5, Luck = 1.0, Speed = 0.4, Reach = 0.3 },
	traits = { "Paint", "Coins", "Luck", "Speed", "Reach" },
	slotsMax = 5,
	passSlots = 2,
	passProductId = "PetSlots",
	renderCap = { phone = 12, tablet = 20, desktop = 32 },
	renderRadius = 80,
	followRadius = 7, -- 23 Dec: 5 and 3 had a team walking through each other
	followSpacing = 5,
	floatHeight = 2,
	groundSampleSeconds = 0.2,
	walkClipSpeed = 2,
	heightCap = { Common = 3.5, Uncommon = 3.5, Rare = 3.5, Epic = 3.5, Legendary = 4.5, Mythic = 6, Secret = 6 },
	-- A Thunderhead Epic Paint pet at level 10 is 0.12 x 1.36 x 1.6 = +26% where a Puffmeadow one is +16%.
	-- The caps below are unchanged, so tiers speed up reaching them rather than raising them.
	islandTier = { Home = 1, Meadow = 1, Candy = 1.2, Crystal = 1.4, Storm = 1.6 },
}

return Pets
