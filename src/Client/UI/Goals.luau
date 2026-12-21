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
	currentStage: string?, -- the CurrentStage player attribute: a StageId, "Home" (the hub plot), or nil (not set yet = Home)
	upgradeCost: ((upgrade: any, level: number) -> number)?, -- Costs.upgradeCost; the same formula is used when absent
}

-- Does this stage have an upgrade stand? Taken from the built layouts: Meadow has them at stages 5, 10, 15 and 20,
-- the other islands also at stage 1. (Config.Stages mechanics lists "Outpost" on Meadow_01 too, but it has no stands.)
function Goals.hasStand(stage: any): boolean
	local n = stage.index
	if type(n) ~= "number" then
		return false
	end
	return n % 5 == 0 or (n == 1 and stage.island ~= "Meadow")
end

-- Is an upgrade stand within sensible reach: the player is on their hub plot, or on a stage with a stand or next to
-- one (the stage before or after, by order).
local function standInReach(ctx: Ctx): boolean
	local cur = ctx.currentStage
	if cur == nil or cur == "Home" then
		return true
	end
	local here = ctx.stages.byId[cur]
	if not here then
		return false
	end
	for _, order in { here.order - 1, here.order, here.order + 1 } do
		local st = ctx.stages.byOrder[order]
		if st and Goals.hasStand(st) then
			return true
		end
	end
	return false
end

local function nextUpgradeCost(ctx: Ctx, upgrade: any, level: number): number
	if ctx.upgradeCost then
		return ctx.upgradeCost(upgrade, level)
	end
	if level > upgrade.maxLevel then
		return math.huge
	end
	return math.floor(upgrade.costBase * upgrade.costGrowth ^ (level - 2) + 0.5)
end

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

	-- Equip your first pet: shown as soon as there is a free pet slot and a pet that is not equipped (the first slot
	-- arrives at Meadow_03 first entry). Before the upgrade nag: it costs nothing and is one tap.
	local pets = state.pets
	local pen0 = state.pen or {}
	if pets and (pets.slots or 0) > #(pets.equipped or {}) and #pen0 > 0 then
		local worn: { [string]: boolean } = {}
		for _, uid in pets.equipped or {} do
			worn[uid] = true
		end
		for _, o in pen0 do
			if not worn[o.uid] then
				return { id = "EquipPet", panelId = "pets" }
			end
		end
	end

	-- first upgrade: the goal names one stand (the glowing one), so only that upgrade completes it. Buying another
	-- upgrade first used to tick "Buy Fire Rate" off (QA 10 Dec issue 14). It only nags when the player can pay for it
	-- and a stand is near, so it never pulls them away from play (QA round 2: Meadow_06 and _07 paced 20 to 24 percent
	-- slow partly because of this); otherwise the goal falls through to the next gate.
	local firstUpgrade = upgradesList[1]
	local bought = ((state.upgrades and state.upgrades[firstUpgrade.id]) or 1) > 1
	if not bought then
		local level = (state.upgrades and state.upgrades[firstUpgrade.id]) or 1
		if coins >= nextUpgradeCost(ctx, firstUpgrade, level + 1) and standInReach(ctx) then
			return { id = "BuyUpgrade", params = { upgrade = firstUpgrade.displayName }, standUpgradeId = firstUpgrade.id }
		end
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
			elseif not r.ok and r.kind == "PlayerLevel" then
				-- QA4: reach the level first (tames give XP); never "open it at its gate" before the level is there
				return { id = "LevelFor", params = { level = r.need, stage = stage.displayName }, progress = r.have / math.max(r.need, 1), stageId = stage.id }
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
