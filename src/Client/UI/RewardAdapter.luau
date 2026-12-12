--!strict
-- The only runtime reader of reward data on the client (see RewardModel for the shapes). Gate sign, stage strip,
-- goal card, stage banner and the Index panel all ask here. Coin amounts, chest counters, Index milestones and the
-- next reward come from Shared/Logic/Progress (12 Dec economy rework), the same functions the server grants with.

local ClientState = require(script.Parent.ClientState)
local Copy = require(script.Parent.Copy)
local Deps = require(script.Parent.Deps)
local Format = require(script.Parent.Format)
local RewardModel = require(script.Parent.RewardModel)

local RewardAdapter = {}

local Config = Deps.Config

local Progress = Deps.Progress

local function render(tpl: string, p: { [string]: any }?): string
	return Copy.render(tpl, p)
end

-- The economy hooks (12 Dec rework). Each takes the client state; ClientState has chests, index, highestStage and
-- incomePerSecond, so the client computes the same numbers as Shared/Logic/Progress on the server.
local source: RewardModel.Source = {
	extraRewards = nil, -- everything is in Config.Stages firstEntry now (coins are exact through coinsFor)
	coinsFor = function(stage: any, reward: any, state: any): number?
		return Progress.firstEntryCoins(stage, reward, Config.Stages, Config.Economy, (state and state.incomePerSecond) or 0)
	end,
	chestCounts = function(state: any): { [string]: { opened: number, total: number } }?
		return Progress.chestCounts(Config.Stages, (state and state.chests) or {})
	end,
	indexMilestones = function(state: any): { RewardModel.Milestone }?
		local base = Progress.indexRewardBase(Config.Stages, (state and state.highestStage) or 1, Config.Economy)
		local list = Progress.milestoneList(Config.Creatures, (state and state.index) or {}, Config.Economy)
		for _, m in list do
			local coins = if m.kind == "Coins" then Progress.milestoneCoins(m.reward, base) else 0
			m.label = RewardModel.milestoneLabel(m, coins, Copy.stage, render, Format.coins)
		end
		return list
	end,
}

-- First-entry reward lines for a stage ("Pet slot", "4.2K coins", "Pet XP 100"), possibly empty. No finish line:
-- the stage banner shows rewards only.
function RewardAdapter.rewardLines(stageId: string): { string }
	local stage = Deps.stages.byId[stageId]
	local state = ClientState.get()
	if not stage or not state then
		return {}
	end
	return RewardModel.lines(stage, state, Copy.stage, render, Format.coins, source)
end

-- The same plus "Finish chance x3" for the late stages that have it (gate signs, the strip and the goal card).
function RewardAdapter.lines(stageId: string): { string }
	local out = RewardAdapter.rewardLines(stageId)
	local stage = Deps.stages.byId[stageId]
	local finish = if stage then RewardModel.finishLuckLine(stage, Copy.stage, render) else nil
	if finish then
		table.insert(out, finish)
	end
	return out
end

-- Exact coins a stage's first entry pays for the current player (all Coins rewards added), 0 when none.
function RewardAdapter.firstEntryCoins(stageId: string): number
	local stage = Deps.stages.byId[stageId]
	local state = ClientState.get()
	if not stage or not state then
		return 0
	end
	local total = 0
	for _, r in RewardModel.forStage(stage, state, source) do
		if r.kind == "Coins" then
			total += r.coins or 0
		end
	end
	return total
end

-- Coins a stage's Paint Chest pays on its first open (a fraction of the next gate, Progress.chestCoins).
function RewardAdapter.chestCoins(stageId: string): number
	local stage = Deps.stages.byId[stageId]
	if not stage then
		return 0
	end
	return Progress.chestCoins(stage, Config.Stages, Config.Economy)
end

-- The first unopened chest on an island and what it pays, or nil when all are open.
function RewardAdapter.nextChest(islandId: string): (string?, number)
	local state = ClientState.get()
	local chests = (state and state.chests) or {}
	for _, st in Config.Stages do
		if st.island == islandId and chests[st.id] ~= true then
			return st.id, RewardAdapter.chestCoins(st.id)
		end
	end
	return nil, 0
end

-- "Pet slot in 4 stages": the nearest non-coin reward at least two gates away (the very next gate is on its sign
-- already). nil when nothing is ahead.
function RewardAdapter.nextRewardText(): string?
	local state = ClientState.get()
	if not state then
		return nil
	end
	local rows = Progress.nextRewards(Config.Stages, state.highestStage or 1, 3)
	local far: { any } = {}
	for _, row in rows do
		if row.stagesAway >= 2 then
			table.insert(far, row)
		end
	end
	return RewardModel.nextRewardLine(far, Copy.stage, render)
end

-- Index status for the milestone card: species found, total, milestones reached and the next one.
function RewardAdapter.indexStatus(): any
	local state = ClientState.get()
	return Progress.indexStatus(Config.Creatures, (state and state.index) or {}, Config.Economy)
end

-- "Gives: Pet slot, Free egg" for a stage, or nil.
function RewardAdapter.gives(stageId: string): string?
	return RewardModel.givesLine(RewardAdapter.lines(stageId), Copy.stage.gives)
end

-- "Next pet slot in N stages" (nil when none is coming, or it is the very next gate).
function RewardAdapter.slotCountdown(): string?
	local state = ClientState.get()
	if not state then
		return nil
	end
	local nextStage = Deps.StageModel.nextLocked(state, Deps.stages)
	local n = RewardModel.stagesToNextSlot(state, Config.Stages, nextStage, Config.Pets.slotsMax)
	return RewardModel.slotCountdownText(n, Copy.stage, render)
end

-- One short line for the strip chip and the goal card, which have room for one thing at a time: the countdown when
-- `countdown` is set and one is coming, else what the gate gives (comma-separated, no lead).
function RewardAdapter.tail(stageId: string?, countdown: boolean): string?
	if countdown then
		local cd = RewardAdapter.slotCountdown() or RewardAdapter.nextRewardText()
		if cd then
			return cd
		end
	end
	if not stageId then
		return nil
	end
	local lines = RewardAdapter.lines(stageId)
	if #lines == 0 then
		return nil
	end
	-- labelled, so the chip never reads like "Next gate: 250 - 106 coins" (what the gate costs vs what it pays)
	return Copy.render(Copy.stage.givesTail, { what = table.concat(lines, ", ") })
end

function RewardAdapter.chestCounts(): { [string]: { opened: number, total: number } }
	return RewardModel.chestCounts(ClientState.get() or {}, Config.Stages, source)
end

function RewardAdapter.milestones(): { RewardModel.Milestone }?
	return RewardModel.milestones(ClientState.get() or {}, source)
end

-- A handful of milestones to show (the last one reached, then what is next), or nil with no data.
function RewardAdapter.milestoneWindow(max: number): { RewardModel.Milestone }?
	local list = RewardAdapter.milestones()
	return if list then RewardModel.milestoneWindow(list, max) else nil
end

return RewardAdapter
