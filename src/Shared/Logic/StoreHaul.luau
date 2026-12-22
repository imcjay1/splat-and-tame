--!strict
-- What a Coin Haul pays, and the cap on Double it (docs/robux12.md B4). Pure: Config and Logic/EconBudget are passed in,
-- so the store card and the server can never disagree about the number.

local StoreHaul = {}

-- The smaller of a time (minutes of the typical player's progress) and a number of gates. 0 for an unknown size.
function StoreHaul.amount(config: any, budget: any, size: string, highestStage: number): number
	local h = config.Store.hauls[size]
	if h == nil then
		return 0
	end
	local rate = budget.progressRate(config.EconBudget, config.Stages, config.Economy, highestStage)
	local gate = budget.nextGate(config.Stages, config.Economy, highestStage)
	return math.max(1, math.floor(math.min(h.minutes * 60 * rate, h.gates * gate)))
end

-- The coins Double it would add for a stay of `seconds` that earned `coins`: nothing for a short stay.
function StoreHaul.offline(config: any, budget: any, coins: number, seconds: number, highestStage: number): number
	local o = config.Store.offlineDouble
	if coins ~= coins or coins <= 0 or seconds < o.minSecondsAway then
		return 0
	end
	return math.floor(math.min(coins, o.maxGates * budget.nextGate(config.Stages, config.Economy, highestStage)))
end

return StoreHaul
