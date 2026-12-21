--!strict
-- Plot tiers (pass 9, isle5). A plot's tier is the look of its pet stage (Logic/PetStage.THEMES: timber, stone, marble,
-- gold, crystal). Tier n is reached when the owner's Pen Space level reaches penLevel[n] OR their rebirth count reaches
-- rebirths[n], whichever comes first; a free plot shows tier 0. How many steps the stage has is separate: it follows
-- the pen capacity (PetStage.rowsFor). Read by src/Server/World/PlotDecor (via PlotDecorLogic). Economy owns the tuning.

export type PlotDecor = {
	-- one entry per tier, tier 1 first; both lists the same length and non-decreasing
	penLevel: { number }, -- Config.Upgrades PenSpace level (1..maxLevel) that unlocks the tier
	rebirths: { number }, -- rebirth count that unlocks the tier
	incomeRefreshSeconds: number, -- how often the server re-reads each owner's income for the pen sign
}

local PlotDecor: PlotDecor = {
	penLevel = { 3, 6, 9, 12 }, -- stone, marble, gold, crystal
	rebirths = { 1, 2, 3, 5 },
	incomeRefreshSeconds = 2,
}

return PlotDecor
