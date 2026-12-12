--!strict
-- What the next gate gives, as view data. Pure: no requires, config and state are passed in.
--
-- This is the ONE place the client reads reward data. Today it reads Config.Stages[..].firstEntry. The economy
-- work adds next-stage rewards as a fraction of gate cost, non-coin rewards every third stage from 31, Index
-- milestones and per-island chest counters, exposed through DataService. When those land, only the three hooks in
-- `Source` below change (extraRewards, indexMilestones, chestCounts); every caller keeps the same shapes.

local RewardModel = {}

export type Reward = {
	kind: string, -- "PetSlot" | "Egg" | "Alpha" | "LuckBoost" | "Coins" | "Badge" (anything else is passed through)
	coins: number?, -- Coins: the number shown (seconds of income, never below min)
	minutes: number?, -- LuckBoost
	eggId: string?, -- Egg
	creatureId: string?, -- Alpha
	badgeKey: string?, -- Badge
	amount: number?, -- PetXp: XP every equipped pet gains
}

-- Hooks for data the economy agent has not shipped yet. All optional; nil means "not available".
export type Source = {
	extraRewards: ((stage: any, state: any) -> { Reward })?, -- next-stage rewards (fraction of gate cost, non-coin every third stage)
	indexMilestones: ((state: any) -> { Milestone }?)?, -- Index milestone rewards
	chestCounts: ((state: any) -> { [string]: { opened: number, total: number } }?)?, -- per-island chest counters
	-- 12 Dec: exact coins of one first-entry Coins reward (Progress.firstEntryCoins: a fraction of the next gate).
	-- Without it forStage falls back to the pre-rework rule (incomeSeconds x income).
	coinsFor: ((stage: any, reward: any, state: any) -> number?)?,
}

export type Milestone = { id: string, need: number, have: number, done: boolean, label: string?, kind: string?, reward: any? }

local function floorN(n: number): number
	return math.floor(n + 1e-6)
end

-- The rewards a stage's first entry pays, in config order, with coin rewards turned into a number.
function RewardModel.forStage(stage: any, state: any, source: Source?): { Reward }
	local out: { Reward } = {}
	if not stage then
		return out
	end
	local income = (state and state.incomePerSecond) or 0
	for _, r in stage.firstEntry or {} do
		if r.kind == "Coins" then
			local coins: number? = nil
			if source and source.coinsFor then
				local ok, v = pcall(source.coinsFor, stage, r, state)
				if ok and type(v) == "number" and v == v then
					coins = v
				end
			end
			table.insert(out, { kind = "Coins", coins = coins or math.max(r.min or 0, floorN(income * (r.incomeSeconds or 0))) })
		elseif r.kind == "PetXp" then
			table.insert(out, { kind = "PetXp", amount = r.amount })
		elseif r.kind == "LuckBoost" then
			table.insert(out, { kind = "LuckBoost", minutes = r.minutes })
		elseif r.kind == "Egg" then
			table.insert(out, { kind = "Egg", eggId = r.eggId })
		elseif r.kind == "Alpha" then
			table.insert(out, { kind = "Alpha", creatureId = r.creatureId })
		elseif r.kind == "Badge" then
			table.insert(out, { kind = "Badge", badgeKey = r.badgeKey })
		elseif r.kind == "PetSlot" then
			table.insert(out, { kind = "PetSlot" })
		end
	end
	if source and source.extraRewards then
		local ok, extra = pcall(source.extraRewards, stage, state)
		if ok and type(extra) == "table" then
			for _, r in extra do
				table.insert(out, r)
			end
		end
	end
	return out
end

-- Short text for one reward. `copy` is Copy.stage (strings), `fmt` abbreviates numbers (Format.coins).
function RewardModel.text(r: Reward, copy: any, render: (string, { [string]: any }?) -> string, fmt: (number) -> string): string
	if r.kind == "Coins" then
		return render(copy.rewardCoins, { coins = fmt(r.coins or 0) })
	elseif r.kind == "LuckBoost" then
		return render(copy.rewardLuck, { minutes = r.minutes or 0 })
	elseif r.kind == "Egg" then
		return copy.rewardEgg
	elseif r.kind == "PetSlot" then
		return copy.rewardPetSlot
	elseif r.kind == "Alpha" then
		return copy.rewardAlpha
	elseif r.kind == "Badge" then
		return copy.rewardBadge
	elseif r.kind == "PetXp" then
		return render(copy.rewardPetXp, { xp = fmt(r.amount or 0) })
	end
	return ""
end

-- The late-stage finish bonus (Stage.finishLuck, 1 or nil for none): "Finish chance x3". nil when the stage has none.
function RewardModel.finishLuckLine(stage: any, copy: any, render: (string, { [string]: any }?) -> string): string?
	local f = stage and stage.finishLuck
	if type(f) ~= "number" or f ~= f or f <= 1 then
		return nil
	end
	return render(copy.finishLuck, { n = floorN(f * 10) / 10 })
end

-- "Next reward" hint lines from Progress.nextRewards rows ({ stageId, order, stagesAway, kinds }): one short line for
-- the nearest, "Pet slot in 2 stages". kinds are Progress.NON_COIN_KINDS names. nil when there is nothing ahead.
function RewardModel.nextRewardLine(rows: { any }?, copy: any, render: (string, { [string]: any }?) -> string): string?
	local row = rows and rows[1]
	if not row then
		return nil
	end
	local names: { string } = {}
	for _, k in row.kinds or {} do
		local t = copy.kindName[k]
		if t then
			-- joined with "and": only the first name keeps its capital ("Free egg and an Alpha", not "An Alpha")
			if #names > 0 and (string.sub(t, 1, 3) == "An " or string.sub(t, 1, 2) == "A ") then
				t = string.lower(string.sub(t, 1, 1)) .. string.sub(t, 2)
			end
			table.insert(names, t)
		end
	end
	if #names == 0 then
		return nil
	end
	local what = table.concat(names, " and ")
	if row.stagesAway <= 1 then
		return render(copy.nextRewardNext, { what = what })
	end
	return render(copy.nextRewardIn, { what = what, n = row.stagesAway })
end

-- All reward lines for a stage, non-empty, in order.
function RewardModel.lines(stage: any, state: any, copy: any, render: any, fmt: (number) -> string, source: Source?): { string }
	local out: { string } = {}
	for _, r in RewardModel.forStage(stage, state, source) do
		local line = RewardModel.text(r, copy, render, fmt)
		if line ~= "" then
			table.insert(out, line)
		end
	end
	return out
end

-- The line the goal card and the HUD chip show: "Gives: Pet slot, Free egg". nil when nothing to say.
function RewardModel.givesLine(lines: { string }, lead: string): string?
	if #lines == 0 then
		return nil
	end
	return lead .. table.concat(lines, ", ")
end

-- "Next pet slot in N stages": how many gates the player must still open to reach the next PetSlot reward.
-- Counted from the first locked stage onwards: 1 means the very next gate. nil when no slot is left on the
-- stages, or when the player already holds slotsMax from stages.
function RewardModel.stagesToNextSlot(state: any, stages: { any }, nextLocked: any?, slotsMax: number): number?
	if not nextLocked then
		return nil
	end
	local owned = (state and state.pets and state.pets.slots) or 0
	if owned >= slotsMax then
		return nil
	end
	for _, st in stages do
		if st.order >= nextLocked.order then
			for _, r in st.firstEntry or {} do
				if r.kind == "PetSlot" then
					return st.order - nextLocked.order + 1
				end
			end
		end
	end
	return nil
end

-- Text for the countdown. Hidden when the slot is the very next gate (the "gives" line already says so).
function RewardModel.slotCountdownText(n: number?, copy: any, render: (string, { [string]: any }?) -> string): string?
	if not n or n < 2 then
		return nil
	end
	return render(copy.slotIn, { n = n })
end

------------------------------------------------------------------------ index panel: chest counters and milestones
-- Chests opened per island, from state.chests (StageId -> true) and the stage list. Always available today.
-- The economy's own counters (when they exist) win through Source.chestCounts.
function RewardModel.chestCounts(state: any, stages: { any }, source: Source?): { [string]: { opened: number, total: number } }
	if source and source.chestCounts then
		local ok, r = pcall(source.chestCounts, state)
		if ok and type(r) == "table" then
			return r
		end
	end
	local out: { [string]: { opened: number, total: number } } = {}
	local chests = (state and state.chests) or {}
	for _, st in stages do
		local c = out[st.island]
		if not c then
			c = { opened = 0, total = 0 }
			out[st.island] = c
		end
		c.total += 1
		if chests[st.id] == true then
			c.opened += 1
		end
	end
	return out
end

-- Index milestones to show, or nil when the data does not exist yet ("coming soon").
function RewardModel.milestones(state: any, source: Source?): { Milestone }?
	if source and source.indexMilestones then
		local ok, r = pcall(source.indexMilestones, state)
		if ok and type(r) == "table" and #r > 0 then
			return r
		end
	end
	return nil
end

-- The few milestones worth showing: the last one reached (for context) then the next ones to come, `max` rows in all.
-- A list that is all done shows its last `max`. Rows keep their order.
function RewardModel.milestoneWindow(list: { Milestone }, max: number): { Milestone }
	local firstOpen = #list + 1
	for i, m in list do
		if not m.done then
			firstOpen = i
			break
		end
	end
	local from = math.max(1, firstOpen - 1)
	if firstOpen > #list then
		from = math.max(1, #list - max + 1)
	end
	local out: { Milestone } = {}
	for i = from, math.min(#list, from + max - 1) do
		table.insert(out, list[i])
	end
	return out
end

-- Text for one Index milestone reward row (Progress.milestoneList reward) once its coins are known.
function RewardModel.milestoneLabel(m: { kind: string, reward: any }, coins: number, copy: any, render: (string, { [string]: any }?) -> string, fmt: (number) -> string): string
	local r = m.reward or {}
	if m.kind == "Coins" then
		return RewardModel.text({ kind = "Coins", coins = coins }, copy, render, fmt)
	elseif m.kind == "LuckBoost" then
		return RewardModel.text({ kind = "LuckBoost", minutes = r.minutes }, copy, render, fmt)
	elseif m.kind == "PetXp" then
		return RewardModel.text({ kind = "PetXp", amount = r.amount }, copy, render, fmt)
	end
	return m.kind
end

return RewardModel
