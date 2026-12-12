--!strict
-- The only runtime reader of reward data on the client (see RewardModel for the shapes). Gate sign, stage strip,
-- goal card and the Index panel all ask here. Today it serves Config.Stages firstEntry and state.chests. The economy
-- work adds next-stage rewards, Index milestones and per-island chest counters through DataService: wire them into
-- `source` below and nothing else needs to change.

local ClientState = require(script.Parent.ClientState)
local Copy = require(script.Parent.Copy)
local Deps = require(script.Parent.Deps)
local Format = require(script.Parent.Format)
local RewardModel = require(script.Parent.RewardModel)

local RewardAdapter = {}

local Config = Deps.Config

-- Fill these when the new data exists. Each takes the client state (and the stage for extraRewards).
local source: RewardModel.Source = {
	extraRewards = nil, -- (stage, state) -> { Reward }: next-stage rewards (fraction of gate cost, non-coin every third stage from 31)
	indexMilestones = nil, -- (state) -> { Milestone }?: Index milestone rewards
	chestCounts = nil, -- (state) -> { [islandId]: { opened, total } }?: per-island chest counters
}

local function render(tpl: string, p: { [string]: any }?): string
	return Copy.render(tpl, p)
end

-- Reward lines for a stage ("Pet slot", "60 coins"), possibly empty.
function RewardAdapter.lines(stageId: string): { string }
	local stage = Deps.stages.byId[stageId]
	local state = ClientState.get()
	if not stage or not state then
		return {}
	end
	return RewardModel.lines(stage, state, Copy.stage, render, Format.coins, source)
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
		local cd = RewardAdapter.slotCountdown()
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
	return table.concat(lines, ", ")
end

function RewardAdapter.chestCounts(): { [string]: { opened: number, total: number } }
	return RewardModel.chestCounts(ClientState.get() or {}, Config.Stages, source)
end

function RewardAdapter.milestones(): { RewardModel.Milestone }?
	return RewardModel.milestones(ClientState.get() or {}, source)
end

return RewardAdapter
