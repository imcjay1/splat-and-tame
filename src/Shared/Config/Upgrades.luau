--!strict
-- Upgrades bought at walk-up stands. Level 1 is the starting level (free).
-- value(level) = base + perLevel * (level - 1)
-- cost(level)  = cost to go FROM level-1 TO level = round(costBase * costGrowth ^ (level - 2)), level >= 2
-- Rebirth resets every upgrade to level 1. Pure data.
-- Economy rebase (world spec 4.5.5): PaintStrength maxLevel 15 -> 40 and costGrowth 1.65 -> 1.42, so
-- paint keeps pace with stage toughness (1.05 ^ (order - 1)) across 80 stages.

export type Upgrade = {
	id: string,
	displayName: string,
	unit: string,
	base: number,
	perLevel: number,
	maxLevel: number,
	costBase: number,
	costGrowth: number,
	standOrder: number, -- position of the stand on the home island, 1 = nearest spawn
}

local Upgrades: { Upgrade } = {
	{ id = "BlasterRange", displayName = "Range", unit = "studs", base = 40, perLevel = 8, maxLevel = 12,
		costBase = 30, costGrowth = 1.55, standOrder = 2 },
	{ id = "FireRate", displayName = "Fire Rate", unit = "shots/s", base = 2.5, perLevel = 0.4, maxLevel = 12,
		costBase = 25, costGrowth = 1.6, standOrder = 1 },
	{ id = "PaintStrength", displayName = "Paint Power", unit = "paint/hit", base = 1, perLevel = 0.35, maxLevel = 40,
		costBase = 60, costGrowth = 1.42, standOrder = 3 },
	{ id = "PenSpace", displayName = "Pen Space", unit = "slots", base = 8, perLevel = 2, maxLevel = 12,
		costBase = 120, costGrowth = 1.8, standOrder = 4 },
}

return Upgrades
