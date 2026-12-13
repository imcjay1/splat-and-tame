--!strict
-- Upgrade values and costs, rebirth cost and multiplier, pen capacity. Pure.

export type Upgrade = {
	id: string,
	base: number,
	perLevel: number,
	maxLevel: number,
	costBase: number,
	costGrowth: number,
	valueGrowth: number?, -- pass 4: set = geometric, value = base x valueGrowth ^ (level - 1) (Paint Power)
}
export type RebirthConfig = {
	baseCost: number,
	costGrowth: number,
	multiplierPerRebirth: number,
	multiplierGrowth: number?, -- set: multiplier = multiplierGrowth ^ rebirths (12 Dec); nil: 1 + rebirths x multiplierPerRebirth
	costSchedule: { number }?, -- set: cost of rebirth r+1 = costSchedule[r+1]; past the list x endgameGrowth each
	endgameGrowth: number?,
}

local Costs = {}

Costs.BIGGER_PEN_SLOTS = 10 -- BiggerPen pass: "+10 pen slots" (Config.Products)

local function clampLevel(upgrade: Upgrade, level: number): number
	return math.max(1, math.min(upgrade.maxLevel, math.floor(level)))
end

-- Linear (base + perLevel x (level - 1)) unless the upgrade has valueGrowth: then it is geometric, so Paint
-- Power can keep pace with stage toughness for 80 stages (pass 4).
function Costs.upgradeValue(upgrade: Upgrade, level: number): number
	local l = clampLevel(upgrade, level)
	local growth = upgrade.valueGrowth
	if growth ~= nil and growth == growth and growth > 1 then
		return upgrade.base * growth ^ (l - 1)
	end
	return upgrade.base + upgrade.perLevel * (l - 1)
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

-- Cost of the NEXT rebirth when `rebirths` are done. With costSchedule (Economy, 12 Dec) the island rebirths
-- (Glassreach, Thunderhead) and the first endgame one are listed, then each costs endgameGrowth x the last,
-- so endgame rebirths after stage 80 take a little longer each time (the multiplier doubles, the cost grows
-- by endgameGrowth). Without a schedule: baseCost x costGrowth ^ rebirths (the old formula).
function Costs.rebirthCost(economy: { rebirth: RebirthConfig }, rebirths: number): number
	local r = economy.rebirth
	local n = math.max(0, math.floor(rebirths))
	local schedule = r.costSchedule
	if schedule ~= nil and #schedule > 0 then
		if n < #schedule then
			return schedule[n + 1]
		end
		local growth = r.endgameGrowth or r.costGrowth
		return math.floor(schedule[#schedule] * growth ^ (n - #schedule + 1) + 0.5)
	end
	return math.floor(r.baseCost * r.costGrowth ^ n + 0.5)
end

-- Income multiplier from rebirths alone (perks are added by the caller): multiplierGrowth ^ rebirths when
-- set (x2, x4, x8 ...), else 1 + rebirths x multiplierPerRebirth.
function Costs.rebirthMultiplier(economy: { rebirth: RebirthConfig }, rebirths: number): number
	local r = economy.rebirth
	local n = math.max(0, rebirths)
	if r.multiplierGrowth ~= nil then
		return r.multiplierGrowth ^ n
	end
	return 1 + n * r.multiplierPerRebirth
end

-- Rebirth perks (Economy.rebirth.perks): each rebirth levels one perk the player picks. Returns the bonus
-- of one perk kind at the given levels (0.25 = +25%, or extra pen slots for "Pen").
export type Perk = { id: string, perLevel: number, maxLevel: number }
function Costs.perkBonus(perks: { Perk }?, levels: { [string]: number }?, perkId: string): number
	if perks == nil or levels == nil then
		return 0
	end
	for _, p in perks do
		if p.id == perkId then
			local lv = levels[perkId]
			if type(lv) ~= "number" or lv ~= lv or lv <= 0 then
				return 0
			end
			return p.perLevel * math.min(math.floor(lv), p.maxLevel)
		end
	end
	return 0
end

function Costs.penCapacity(upgrade: Upgrade, level: number, biggerPenPass: boolean): number
	return Costs.upgradeValue(upgrade, level) + (if biggerPenPass then Costs.BIGGER_PEN_SLOTS else 0)
end

return Costs
