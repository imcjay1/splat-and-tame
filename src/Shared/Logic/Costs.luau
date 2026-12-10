--!strict
-- Upgrade values and costs, rebirth cost and multiplier, pen capacity. Pure.

export type Upgrade = {
	id: string,
	base: number,
	perLevel: number,
	maxLevel: number,
	costBase: number,
	costGrowth: number,
}
export type RebirthConfig = { baseCost: number, costGrowth: number, multiplierPerRebirth: number }

local Costs = {}

Costs.BIGGER_PEN_SLOTS = 10 -- BiggerPen pass: "+10 pen slots" (Config.Products)

local function clampLevel(upgrade: Upgrade, level: number): number
	return math.max(1, math.min(upgrade.maxLevel, math.floor(level)))
end

function Costs.upgradeValue(upgrade: Upgrade, level: number): number
	return upgrade.base + upgrade.perLevel * (clampLevel(upgrade, level) - 1)
end

-- Cost to reach `level` from level - 1. Level 1 is free; levels above max are not purchasable (math.huge).
function Costs.upgradeCost(upgrade: Upgrade, level: number): number
	if level < 2 then
		return 0
	end
	if level > upgrade.maxLevel then
		return math.huge
	end
	return math.floor(upgrade.costBase * upgrade.costGrowth ^ (level - 2) + 0.5)
end

function Costs.rebirthCost(economy: { rebirth: RebirthConfig }, rebirths: number): number
	local r = economy.rebirth
	return math.floor(r.baseCost * r.costGrowth ^ math.max(0, rebirths) + 0.5)
end

function Costs.rebirthMultiplier(economy: { rebirth: RebirthConfig }, rebirths: number): number
	return 1 + math.max(0, rebirths) * economy.rebirth.multiplierPerRebirth
end

function Costs.penCapacity(upgrade: Upgrade, level: number, biggerPenPass: boolean): number
	return Costs.upgradeValue(upgrade, level) + (if biggerPenPass then Costs.BIGGER_PEN_SLOTS else 0)
end

return Costs
