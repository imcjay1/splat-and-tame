--!strict
-- Paint blaster tiers (pass 9, blasters9). Pure data; the rules are Shared/Logic/BlasterTiers.
--
-- Six toy paint blasters that visibly grow with the player: each is a voxel model (tools/voxel/defs/weapons,
-- KitIds W_*), held in the right hand, with a glowing paint tank in the tier's paintColour. A tier OPENS when the
-- player's highest stage reaches unlockStage, then it is BOUGHT once with coins and can be EQUIPPED any time.
-- Rebirth keeps every tier bought (they are a visible collection, like the Index), so buying is never wasted.
--
-- Price: priceGateShare x the coins of the gate after unlockStage (EconBudget.nextGate), rounded to two
-- significant figures. Prices follow the stage, never the player's income (docs/economy9.md section 5, rule 4).
-- A tier is a coin SINK, not a reward source: it pays nothing, so it is outside the EconBudget reward cap. Its
-- stat bump shortens tames; tests/lib/pacing.luau buys the tiers from the sink pot and the econ9 pins hold.
--
-- Stats are fractions added through CombatService's "Blasters" stat provider, on top of the stands, the stat
-- tree, pets and perks: damage and fireRate are percent (stat = (base + flat) x (1 + sum of percents)); splash
-- is flat (the share of a hit that also paints creatures within Combat.blaster.splashRadius, capped with the
-- tree's by Combat.blaster.targetCaps.splash). Only the EQUIPPED tier counts.
--
-- holdScale: the models are built at about twice their held size (F tier voxels read as 0.14 studs in the hand).
-- grip and muzzle points come from the built entry's sockets (BlasterArt); the rig welds the grip to the hand.

export type Tier = {
	id: string,
	order: number, -- 1..n, the display and unlock order
	kitId: string, -- the voxel kit piece (assets/kit/entries/<kitId>.json)
	name: string, -- display name (the UI copy table has the same names; Schema checks they match)
	paintColour: number, -- 0xRRGGBB: the tank glow and the card accent
	unlockStage: number, -- Stage.order the player's highestStage must reach
	priceGateShare: number, -- share of the gate after unlockStage (0 = free)
	damage: number, -- percent, e.g. 0.10 = +10% paint per hit
	fireRate: number, -- percent
	splash: number, -- flat share of a hit that splashes
}

local Blasters = {
	starter = "SplatPistol",
	holdScale = 0.55,
	priceSigFigs = 2,
	-- the reveal moment when a tier opens (UI): seconds the model spins on screen
	revealSeconds = 3.2,
	tiers = {
		{ id = "SplatPistol", order = 1, kitId = "W_SplatPistol", name = "Splat Pistol", paintColour = 0xFF4F6D,
			unlockStage = 1, priceGateShare = 0, damage = 0, fireRate = 0, splash = 0 },
		{ id = "Sprinkler", order = 2, kitId = "W_Sprinkler", name = "Sprinkler", paintColour = 0x2FE6C8,
			unlockStage = 5, priceGateShare = 0.5, damage = 0.05, fireRate = 0.03, splash = 0 },
		{ id = "BubbleBlaster", order = 3, kitId = "W_BubbleBlaster", name = "Bubble Blaster", paintColour = 0x4FB8FF,
			unlockStage = 12, priceGateShare = 0.5, damage = 0.08, fireRate = 0.04, splash = 0.04 },
		{ id = "RainbowRepeater", order = 4, kitId = "W_RainbowRepeater", name = "Rainbow Repeater", paintColour = 0xFFD23C,
			unlockStage = 21, priceGateShare = 0.5, damage = 0.10, fireRate = 0.05, splash = 0.06 },
		{ id = "StormCannon", order = 5, kitId = "W_StormCannon", name = "Storm Cannon", paintColour = 0x9B6BFF,
			unlockStage = 36, priceGateShare = 0.8, damage = 0.18, fireRate = 0.09, splash = 0.08 },
		{ id = "PrismLauncher", order = 6, kitId = "W_PrismLauncher", name = "Prism Launcher", paintColour = 0xFF5FD2,
			unlockStage = 52, priceGateShare = 1.0, damage = 0.24, fireRate = 0.11, splash = 0.10 },
	} :: { Tier },
}

return Blasters
