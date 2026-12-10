--!strict
-- Which one-line goal the goal card shows. Pure: state in, copy key + params out.
-- Order follows the first-three-minutes script: tag, tame 3, first stand upgrade, island 2, then the long game.

local Goals = {}

export type Goal = {
	id: string, -- key into Copy.goals
	params: { [string]: any }?,
	progress: number?, -- 0..1 for the bar, nil = no bar
	standUpgradeId: string?, -- the stand to point at
	islandId: string?,
}

export type Ctx = {
	islands: { { id: string, order: number, displayName: string, unlock: { tames: number?, blasterRangeLevel: number?, coins: number? } } },
	upgrades: { { id: string, displayName: string, standOrder: number, maxLevel: number, base: number } },
	goalTames: number, -- Config.Economy.onboarding.goalCardTames
	rebirthCost: number?, -- next rebirth cost if known
}

local function sortedUpgrades(ctx: Ctx): { any }
	local list = table.clone(ctx.upgrades :: any)
	table.sort(list, function(a, b)
		return a.standOrder < b.standOrder
	end)
	return list
end

local function nextLockedIsland(state: any, ctx: Ctx): any?
	local list = table.clone(ctx.islands :: any)
	table.sort(list, function(a, b)
		return a.order < b.order
	end)
	for _, island in list do
		if not (state.islands and state.islands[island.id]) then
			return island
		end
	end
	return nil
end

function Goals.current(state: any, ctx: Ctx): Goal
	local tames = (state.stats and state.stats.tames) or 0
	local coins = state.coins or 0
	local upgradesList = sortedUpgrades(ctx)

	if tames < 1 then
		return { id = "FirstTame", progress = 0 }
	end
	if tames < ctx.goalTames then
		return { id = "Tame3", progress = tames / ctx.goalTames }
	end

	-- first upgrade: the goal names one stand (the glowing one), so only that upgrade completes it. Buying another
	-- upgrade first used to tick "Buy Fire Rate" off (QA 10 Dec issue 14).
	local first = upgradesList[1]
	local bought = ((state.upgrades and state.upgrades[first.id]) or 1) > 1
	if not bought then
		return { id = "BuyUpgrade", params = { upgrade = first.displayName }, standUpgradeId = first.id }
	end

	local pen = state.pen or {}
	if #pen >= (state.penCapacity or math.huge) then
		for _, u in upgradesList do
			if u.id == "PenSpace" and ((state.upgrades and state.upgrades.PenSpace) or 1) < u.maxLevel then
				return { id = "PenSpace", standUpgradeId = "PenSpace" }
			end
		end
	end

	local island = nextLockedIsland(state, ctx)
	if island then
		local req = island.unlock
		local rangeLevel = (state.upgrades and state.upgrades.BlasterRange) or 1
		if req.tames and tames < req.tames then
			return { id = "Tame3", progress = tames / req.tames, islandId = island.id }
		end
		if req.blasterRangeLevel and rangeLevel < req.blasterRangeLevel then
			return {
				id = "RangeFor",
				params = { level = req.blasterRangeLevel, island = island.displayName },
				progress = rangeLevel / req.blasterRangeLevel,
				standUpgradeId = "BlasterRange",
				islandId = island.id,
			}
		end
		if req.coins and coins < req.coins then
			return {
				id = "SaveFor",
				params = { coins = req.coins, island = island.displayName },
				progress = coins / req.coins,
				islandId = island.id,
			}
		end
		if req.coins or req.blasterRangeLevel then
			return { id = "UnlockReady", params = { island = island.displayName }, islandId = island.id }
		end
		return { id = "Ladder", params = { island = island.displayName }, islandId = island.id }
	end

	if ctx.rebirthCost and coins >= ctx.rebirthCost then
		return { id = "Rebirth" }
	end
	return { id = "Explore" }
end

return Goals
