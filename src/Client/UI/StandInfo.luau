--!strict
-- What an upgrade stand billboard shows. Pure. `costs` is Shared/Logic/Costs (upgradeValue, upgradeCost);
-- StandInfo.fallbackCosts is the same formula as documented in Config/Upgrades.luau, used only if Logic is
-- missing at runtime. Tests assert the two agree with the config comment.

local StandInfo = {}

export type Upgrade = {
	id: string, displayName: string, unit: string, base: number, perLevel: number,
	maxLevel: number, costBase: number, costGrowth: number,
}
export type Costs = {
	upgradeValue: (Upgrade, number) -> number,
	upgradeCost: (Upgrade, number) -> number,
}

StandInfo.fallbackCosts = {
	upgradeValue = function(u: Upgrade, level: number): number
		return u.base + u.perLevel * (level - 1)
	end,
	upgradeCost = function(u: Upgrade, level: number): number
		return math.floor(u.costBase * u.costGrowth ^ (level - 2) + 0.5)
	end,
}

export type View = {
	id: string,
	name: string,
	level: number,
	maxLevel: number,
	isMax: boolean,
	valueNow: number,
	valueNext: number?,
	unit: string,
	cost: number?,
	canAfford: boolean,
	missing: number, -- coins still needed, 0 when affordable or maxed
}

-- extraNow: bonus on top of the level value that stays (the Bigger Pen pass adds slots to PenSpace).
function StandInfo.compute(u: Upgrade, level: number, coins: number, costs: Costs, extraNow: number?): View
	local lvl = math.max(1, level)
	local extra = extraNow or 0
	local isMax = lvl >= u.maxLevel
	local view: View = {
		id = u.id,
		name = u.displayName,
		level = lvl,
		maxLevel = u.maxLevel,
		isMax = isMax,
		valueNow = costs.upgradeValue(u, lvl) + extra,
		valueNext = nil,
		unit = u.unit,
		cost = nil,
		canAfford = false,
		missing = 0,
	}
	if not isMax then
		view.valueNext = costs.upgradeValue(u, lvl + 1) + extra
		local cost = costs.upgradeCost(u, lvl + 1)
		view.cost = cost
		view.canAfford = coins >= cost
		view.missing = math.max(0, cost - coins)
	end
	return view
end

return StandInfo
