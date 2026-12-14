--!strict
-- Plot decoration tiers (pass 9, world/hub9). Each plot's dressing (hub.json plot pieces with role decor1..decor3)
-- appears as its owner progresses: tier n shows when the owner's Pen Space level reaches penLevel[n] OR their rebirth
-- count reaches rebirths[n] (whichever comes first). Tier 0 (always shown) has no entry. Free plots show tier 0.
-- Read by src/Server/World/PlotDecor (via Logic in PlotDecorLogic). Economy owns the tuning.

export type PlotDecor = {
	-- one entry per tier, tier 1 first; both lists the same length and non-decreasing
	penLevel: { number }, -- Config.Upgrades PenSpace level (1..maxLevel) that unlocks the tier
	rebirths: { number }, -- rebirth count that unlocks the tier
	incomeRefreshSeconds: number, -- how often the server re-reads each owner's income for the pen sign
}

local PlotDecor: PlotDecor = {
	penLevel = { 3, 6, 10 }, -- tier 1 lanterns and tulips, tier 2 Kaizen banners and daisies, tier 3 trophy and flower bed
	rebirths = { 1, 2, 3 },
	incomeRefreshSeconds = 2,
}

return PlotDecor
