--!strict
-- Which one-line goal the goal card shows. Pure: state in, copy key + params out.
-- Order follows the first-three-minutes script: tag, tame 3, first stand upgrade, island 2, then the long game.

local Goals = {}

export type Goal = {
	id: string, -- key into Copy.goals
	params: { [string]: any }?,
	progress: number?, -- 0..1 for the bar, nil = no bar
	standUpgradeId: string?, -- the stand to point at
	stageId: string?, -- the gate the goal is about (the next locked stage); for CrossBridge the stage to walk to
	panelId: string?, -- the HUD button to point at (EquipPet -> "pets")
}

export type Ctx = {
	model: any, -- the StageModel module (pure modules never require each other)
	stages: any, -- StageModel.Index
	creatures: { any }, -- Config.Creatures (IndexSpecies gates)
	rarityById: { [string]: any },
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

function Goals.current(state: any, ctx: Ctx): Goal
	local StageModel = ctx.model
	local tames = (state.stats and state.stats.tames) or 0
	local coins = state.coins or 0
	local upgradesList = sortedUpgrades(ctx)

	if tames < 1 then
		return { id = "FirstTame", progress = 0 }
	end
	-- Cross the Puff Bridge: the first tame happens on the plot, the stages start across the bridge. Done on the
	-- first entry into Meadow_01 (the server marks stageVisited). A save from before the bridge had no visit, so a
	-- player who already unlocked stage 2 is never sent back.
	local first = ctx.stages.byOrder[1]
	local visited = state.stageVisited or {}
	if first and visited[first.id] ~= true and not (state.stages and state.stages[(ctx.stages.byOrder[2] or {}).id or ""]) then
		return { id = "CrossBridge", stageId = first.id }
	end
	if tames < ctx.goalTames then
		local gateStage = ctx.stages.byOrder[3]
		return { id = "Tame3", params = { n = ctx.goalTames, stage = if gateStage then gateStage.displayName else "" }, progress = tames / ctx.goalTames }
	end

	-- first upgrade: the goal names one stand (the glowing one), so only that upgrade completes it. Buying another
	-- upgrade first used to tick "Buy Fire Rate" off (QA 10 Dec issue 14).
	local firstUpgrade = upgradesList[1]
	local bought = ((state.upgrades and state.upgrades[firstUpgrade.id]) or 1) > 1
	if not bought then
		return { id = "BuyUpgrade", params = { upgrade = firstUpgrade.displayName }, standUpgradeId = firstUpgrade.id }
	end

	-- Equip your first pet: the first pet slot has arrived (Meadow_03 first entry) and nothing is equipped yet.
	local pets = state.pets
	if pets and (pets.slots or 0) > 0 and #(pets.equipped or {}) == 0 and #(state.pen or {}) > 0 then
		return { id = "EquipPet", panelId = "pets" }
	end

	local pen = state.pen or {}
	if #pen >= (state.penCapacity or math.huge) then
		for _, u in upgradesList do
			if u.id == "PenSpace" and ((state.upgrades and state.upgrades.PenSpace) or 1) < u.maxLevel then
				return { id = "PenSpace", standUpgradeId = "PenSpace" }
			end
		end
	end

	-- The long game is the next closed gate. Each missing requirement gets its own line, cheapest to fix first:
	-- tames, an upgrade, Index species, rebirths, then the coins.
	local stage = StageModel.nextLocked(state, ctx.stages)
	if stage then
		local gate = StageModel.gateView(state, stage, coins, { creatures = ctx.creatures, rarityById = ctx.rarityById })
		for _, r in gate.reqs do
			if not r.ok and r.kind == "Tames" then
				return { id = "TamesFor", params = { n = r.need, stage = stage.displayName }, progress = r.have / math.max(r.need, 1), stageId = stage.id }
			elseif not r.ok and r.kind == "Upgrade" then
				local u: any = nil
				for _, cand in ctx.upgrades do
					if cand.id == r.upgradeId then
						u = cand
					end
				end
				return {
					id = "UpgradeFor", params = { upgrade = if u then u.displayName else r.upgradeId, level = r.need, stage = stage.displayName },
					progress = r.have / math.max(r.need, 1), standUpgradeId = r.upgradeId, stageId = stage.id,
				}
			elseif not r.ok and r.kind == "IndexSpecies" then
				local isl = r.islandId or stage.island
				return { id = "IndexFor", params = { n = r.need, island = isl, stage = stage.displayName }, progress = r.have / math.max(r.need, 1), stageId = stage.id }
			elseif not r.ok and r.kind == "Rebirths" then
				return { id = "RebirthFor", params = { n = r.need, stage = stage.displayName }, progress = r.have / math.max(r.need, 1), stageId = stage.id }
			end
		end
		if not gate.affordable then
			return { id = "SaveFor", params = { coins = gate.cost, stage = stage.displayName }, progress = StageModel.coinRatio(coins, gate.cost), stageId = stage.id }
		end
		return { id = "UnlockReady", params = { stage = stage.displayName }, stageId = stage.id }
	end

	if ctx.rebirthCost and coins >= ctx.rebirthCost then
		return { id = "Rebirth" }
	end
	return { id = "AllStages" }
end

return Goals
