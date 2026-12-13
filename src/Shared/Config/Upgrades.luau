--!strict
-- Upgrades bought at walk-up stands. Level 1 is the starting level (free).
-- value(level) = base + perLevel * (level - 1), or base * valueGrowth ^ (level - 1) when valueGrowth is set
-- cost(level)  = cost to go FROM level-1 TO level = round(costBase * costGrowth ^ (level - 2)), level >= 2
-- Pure data.
-- Pass 4 (docs/pass4_design.md 9.3, folded from Config.Rebalance.stands): the stands are the COIN sink and
-- give the base values; the stat tree and pets multiply them.
--   Paint Power is geometric (x1.06 a level, 100 levels, 60 x 1.20^n) so it can keep pace with stage toughness
--   for 80 stages: level 30 costs 9,900, level 60 2.3 million, level 100 3.5 billion.
--   Fire Rate (40 x 3.0^n) and Range (50 x 2.6^n) cost real money: they were maxed inside 10 minutes for 14,000.
-- Rebirth keeps every stand level (Economy.rebirth.keepUpgrades, design 9.4).

export type Upgrade = {
	id: string,
	displayName: string,
	unit: string,
	base: number,
	perLevel: number,
	valueGrowth: number?, -- set: geometric value (Logic/Costs.upgradeValue); perLevel is then only the label's first step
	maxLevel: number,
	costBase: number,
	costGrowth: number,
	standOrder: number, -- position of the stand on the home island, 1 = nearest spawn
}

local Upgrades: { Upgrade } = {
	{ id = "BlasterRange", displayName = "Range", unit = "studs", base = 40, perLevel = 8, maxLevel = 12,
		costBase = 50, costGrowth = 2.6, standOrder = 2 },
	{ id = "FireRate", displayName = "Fire Rate", unit = "shots/s", base = 2.5, perLevel = 0.4, maxLevel = 12,
		costBase = 40, costGrowth = 3.0, standOrder = 1 },
	{ id = "PaintStrength", displayName = "Paint Power", unit = "paint/hit", base = 1, perLevel = 0.06, valueGrowth = 1.06, maxLevel = 100,
		costBase = 60, costGrowth = 1.20, standOrder = 3 },
	{ id = "PenSpace", displayName = "Pen Space", unit = "slots", base = 8, perLevel = 2, maxLevel = 12,
		costBase = 120, costGrowth = 1.8, standOrder = 4 },
}

return Upgrades
