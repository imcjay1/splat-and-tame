--!strict
-- Finish roll: a separate roll on every tame, layered on top of rarity as an income multiplier.
-- Our own names (never Gold/Rainbow/Shiny/Diamond). Rolled from the rarest down; first hit wins.
-- Luck multiplies every chance except None. Pure data.

export type Finish = {
	id: string,
	displayName: string,
	oneIn: number?, -- nil for None (the fallback)
	incomeMultiplier: number,
	look: string, -- brief for art: what it looks like
}

local Finishes: { Finish } = {
	{ id = "None", displayName = "", incomeMultiplier = 1, look = "Matte voxel paint." },
	{ id = "WetPaint", displayName = "Wet Paint", oneIn = 12, incomeMultiplier = 1.5,
		look = "Glossy, animated drips off the underside, specular highlight." },
	{ id = "Prism", displayName = "Prism", oneIn = 60, incomeMultiplier = 3,
		look = "Iridescent colour shift across the voxels as the camera moves." },
	{ id = "Aurora", displayName = "Aurora", oneIn = 400, incomeMultiplier = 8,
		look = "Slow colour flow plus glowing seams between voxel blocks." },
	{ id = "Stormglass", displayName = "Stormglass", oneIn = 4000, incomeMultiplier = 25,
		look = "Translucent glass body with lightning flickering inside." },
}

return Finishes
