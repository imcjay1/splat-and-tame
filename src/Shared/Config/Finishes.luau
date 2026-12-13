--!strict
-- Finish roll: a separate roll on every tame, layered on top of rarity as an income multiplier.
-- Pass 4 (Cameron, 13 Dec): the ladder is shown as Shiny and Gold by name. The saved ids do NOT change, so no
-- save, art key or UI key moves: WetPaint IS Shiny and Prism IS Gold (Config.RarityTables.shinyFinishId and
-- goldFinishId). Nothing the player reads says Wet Paint or Prism any more.
-- Odds are per island and live in Config.RarityTables.variants (Logic/Rolls.rollVariant); oneIn here is the
-- Puffmeadow number for Shiny and Gold and the first island that has it for the rest (Aurora: Sugar Shelf,
-- Stormglass: Thunderhead), kept for readers that have no island to hand (pod value estimates).
-- incomeMultiplier is the pen multiplier and equals RarityTables.variants[].incomeMultiplier (Schema checks).
-- Pure data.

export type Finish = {
	id: string,
	displayName: string,
	oneIn: number?, -- nil for None (the fallback)
	incomeMultiplier: number,
	look: string, -- brief for art: what it looks like
}

local Finishes: { Finish } = {
	{ id = "None", displayName = "", incomeMultiplier = 1, look = "Matte voxel paint." },
	{ id = "WetPaint", displayName = "Shiny", oneIn = 200, incomeMultiplier = 2,
		look = "Shiny: glossy, sparkles drift off it, specular highlight (assets/creatures/PASS4_VARIANTS.md)." },
	{ id = "Prism", displayName = "Gold", oneIn = 5000, incomeMultiplier = 5,
		look = "Gold: a gold sheen across the voxels that moves with the camera." },
	{ id = "Aurora", displayName = "Aurora", oneIn = 40000, incomeMultiplier = 12,
		look = "Slow colour flow plus glowing seams between voxel blocks." },
	{ id = "Stormglass", displayName = "Stormglass", oneIn = 150000, incomeMultiplier = 30,
		look = "Translucent glass body with lightning flickering inside." },
}

return Finishes
