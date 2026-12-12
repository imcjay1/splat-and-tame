--!strict
-- Progress rewards (Economy, 12 Dec rework). Pure: Config tables are passed in, nothing is required, so the
-- server (Engine), the client UI and the Lune pacing model all use the same numbers.
--
-- Coin rewards are a fraction of the NEXT gate's coin cost, never seconds of income. Income-based payouts
-- ran inverted (Meadow_04's chest paid 207% of the next gate; Storm_02's first entry 3%). With fractions:
--   * first entry: Coins reward with gateFraction (Config.Stages, rising 0.15 -> 0.30 over the 80 stages);
--   * chest: Economy.chest.gateFractionFirst -> gateFractionLast by stage order (0.30 -> 0.45);
--   * index first catch: Economy.index.firstCatchGateFraction[rarity] of the player's current gate
--     (indexRewardBase: the gate of their highest stage);
--   * index milestones: every Economy.index.milestoneEvery species, rewards cycle through milestoneRewards
--     (Coins ones are a fraction of the same current gate).
-- "Next gate" of the last stage (or of a player who has opened everything) is its own gate x
-- Economy.rewards.lastStageGrowth, so a Storm_20 reward still scales.
--
-- The UI reads the same functions to show exact amounts, the chest counter, the next reward and the
-- next Index milestone (see nextRewards, chestCounts, indexStatus).

export type Requirement = { kind: string, amount: number? }
export type Reward = { kind: string, gateFraction: number?, incomeSeconds: number?, min: number?, [string]: any }
export type Stage = { id: string, island: string, index: number, order: number, gate: { Requirement }, firstEntry: { Reward } }
export type Creature = { id: string, rarity: string, island: string? }

local Progress = {}

-- Rewards that are not coins: what makes a stage "exciting" in the next-reward hint.
Progress.NON_COIN_KINDS = { Egg = true, LuckBoost = true, PetSlot = true, Alpha = true, Badge = true, PetXp = true } :: { [string]: boolean }

function Progress.gateCoins(stage: Stage?): number
	if stage == nil then
		return 0
	end
	for _, g in stage.gate do
		if g.kind == "Coins" then
			return g.amount or 0
		end
	end
	return 0
end

-- Coin cost of the gate after `order` (order + 1), never below the gate of `order` itself: a gate that
-- needs a rebirth may be cheaper than the one before it (coins were just reset), and the rewards of the
-- stage before it must not shrink because of that. Past the last stage: the last gate x lastStageGrowth.
function Progress.nextGateCoins(stages: { Stage }, order: number, economy: any): number
	local o = math.max(1, math.floor(order))
	local nxt = stages[o + 1]
	if nxt ~= nil then
		return math.max(Progress.gateCoins(nxt), Progress.gateCoins(stages[o]))
	end
	local last = stages[#stages]
	local growth = (economy.rewards and economy.rewards.lastStageGrowth) or 1.25
	return Progress.gateCoins(last) * growth
end

-- Reference for Index rewards: the gate the player last opened (highest stage), or the next gate while
-- that is free (Meadow_01). Index rewards follow the CURRENT gate, not the next one: right after an island
-- gate a player catches 4 or 5 new species at once, and pricing those on the next gate inflated it.
function Progress.indexRewardBase(stages: { Stage }, highestStage: number, economy: any): number
	local here = Progress.gateCoins(stages[math.clamp(math.floor(highestStage), 1, #stages)])
	if here > 0 then
		return here
	end
	return Progress.nextGateCoins(stages, highestStage, economy)
end

-- Linear 0..1 position of a stage order in the list (1 -> 0, last -> 1).
function Progress.position(order: number, count: number): number
	if count <= 1 then
		return 0
	end
	return math.clamp((order - 1) / (count - 1), 0, 1)
end

-- Coins for one first-entry Coins reward. gateFraction decides; incomeSeconds is only a fallback for rows
-- written before the rework (pass incomePerSecond for it, or it reads as 0). Never below reward.min.
function Progress.firstEntryCoins(stage: Stage, reward: Reward, stages: { Stage }, economy: any, incomePerSecond: number?): number
	local min = reward.min or 0
	if type(reward.gateFraction) == "number" then
		return math.max(min, math.floor(reward.gateFraction * Progress.nextGateCoins(stages, stage.order, economy)))
	end
	return math.max(min, math.floor((reward.incomeSeconds or 0) * (incomePerSecond or 0)))
end

-- Chest fraction for a stage: Economy.chest.gateFractionFirst at order 1 rising to gateFractionLast.
function Progress.chestFraction(order: number, count: number, economy: any): number
	local c = economy.chest
	local a, b = c.gateFractionFirst or 0.3, c.gateFractionLast or c.gateFractionFirst or 0.3
	return a + (b - a) * Progress.position(order, count)
end

function Progress.chestCoins(stage: Stage, stages: { Stage }, economy: any): number
	local frac = Progress.chestFraction(stage.order, #stages, economy)
	return math.max(economy.chest.min or 0, math.floor(frac * Progress.nextGateCoins(stages, stage.order, economy)))
end

-- Chests found per island: { [IslandId] = { found, opened, total } } plus .all. `opened` = `found` (the
-- name the UI's RewardModel.Source.chestCounts uses).
export type ChestCount = { found: number, opened: number, total: number }
function Progress.chestCounts(stages: { Stage }, chests: { [string]: boolean }?): { [string]: ChestCount }
	local out: { [string]: ChestCount } = { all = { found = 0, opened = 0, total = 0 } }
	for _, st in stages do
		local row = out[st.island]
		if row == nil then
			row = { found = 0, opened = 0, total = 0 }
			out[st.island] = row
		end
		row.total += 1
		out.all.total += 1
		if chests ~= nil and chests[st.id] == true then
			row.found += 1
			row.opened += 1
			out.all.found += 1
			out.all.opened += 1
		end
	end
	return out
end

-- Upcoming stages (after the player's highest unlocked stage) whose first entry has a non-coin reward.
-- stagesAway = order - highestStage (1 = the very next gate). Returns at most `limit` rows (default 3).
export type NextReward = { stageId: string, order: number, stagesAway: number, kinds: { string } }
function Progress.nextRewards(stages: { Stage }, highestStage: number, limit: number?): { NextReward }
	local out: { NextReward } = {}
	local cap = limit or 3
	for _, st in stages do
		if st.order > highestStage then
			local kinds: { string } = {}
			for _, r in st.firstEntry do
				if Progress.NON_COIN_KINDS[r.kind] then
					table.insert(kinds, r.kind)
				end
			end
			if #kinds > 0 then
				table.insert(out, { stageId = st.id, order = st.order, stagesAway = st.order - highestStage, kinds = kinds })
				if #out >= cap then
					break
				end
			end
		end
	end
	return out
end

-- Distinct species in the index (any rarity, Mythic and Secret included).
function Progress.indexCount(creatures: { Creature }, index: { [string]: any }?): number
	local n = 0
	if index == nil then
		return 0
	end
	for _, c in creatures do
		local e = index[c.id]
		if type(e) == "table" and (e.count or 0) >= 1 then
			n += 1
		end
	end
	return n
end

-- Milestone k (1-based) is reached at k x every species. Reward k cycles through milestoneRewards.
function Progress.milestoneReward(k: number, economy: any): Reward
	local list = economy.index.milestoneRewards
	return list[((math.max(1, math.floor(k)) - 1) % #list) + 1]
end

export type IndexStatus = { species: number, total: number, reached: number, nextAt: number?, nextReward: Reward? }
-- Index milestone status for the UI: species found, total species, milestones reached and the next one.
function Progress.indexStatus(creatures: { Creature }, index: { [string]: any }?, economy: any): IndexStatus
	local every = economy.index.milestoneEvery
	local species = Progress.indexCount(creatures, index)
	local total = #creatures
	local reached = math.floor(species / every)
	local nextAt = (reached + 1) * every
	local maxMilestones = math.floor(total / every)
	if reached >= maxMilestones then
		return { species = species, total = total, reached = reached, nextAt = nil, nextReward = nil }
	end
	return { species = species, total = total, reached = reached, nextAt = nextAt, nextReward = Progress.milestoneReward(reached + 1, economy) }
end

-- Every milestone as a list in the UI's RewardModel.Milestone shape: { id, need, have, done, kind, reward }.
-- id = "M<k>", need = k x every species, have = species found, done when reached (granted automatically).
export type Milestone = { id: string, need: number, have: number, done: boolean, kind: string, reward: Reward }
function Progress.milestoneList(creatures: { Creature }, index: { [string]: any }?, economy: any): { Milestone }
	local every = economy.index.milestoneEvery
	local have = Progress.indexCount(creatures, index)
	local out: { Milestone } = {}
	for k = 1, math.floor(#creatures / every) do
		local r = Progress.milestoneReward(k, economy)
		table.insert(out, { id = "M" .. k, need = k * every, have = have, done = have >= k * every, kind = r.kind, reward = r })
	end
	return out
end

-- First catch of a species: a fraction of `base` (indexRewardBase), by rarity.
function Progress.firstCatchCoins(rarity: string, base: number, economy: any): number
	local f = economy.index.firstCatchGateFraction[rarity] or 0
	return math.floor(f * base)
end

-- Coins of an index milestone reward (Coins kind), from `base` (indexRewardBase).
function Progress.milestoneCoins(reward: Reward, base: number): number
	return math.max(reward.min or 0, math.floor((reward.gateFraction or 0) * base))
end

return Progress
