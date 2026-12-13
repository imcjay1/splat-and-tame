--!strict
-- The only runtime reader of quest data on the client (the Quests panel and the HUD chip both ask here): saved
-- state, Config.Quests, the player's next gate and the clock go into QuestModel (Lune-tested). Roblox runtime.

local ClientState = require(script.Parent.ClientState)
local Copy = require(script.Parent.Copy)
local Deps = require(script.Parent.Deps)
local Format = require(script.Parent.Format)
local QuestModel = require(script.Parent.QuestModel)

local QuestAdapter = {}

local Config = Deps.Config

function QuestAdapter.view(): QuestModel.View
	local state = ClientState.get()
	local gate = Deps.Progress.nextGateCoins(Config.Stages, if state then state.highestStage or 1 else 1, Config.Economy)
	return QuestModel.view(state, Deps.Quests, Config.Quests, gate, os.time())
end

function QuestAdapter.islandName(id: string): string?
	local island = Config.IslandById[id]
	return if island then island.displayName else nil
end

function QuestAdapter.text(row: QuestModel.Row): string
	return QuestModel.text(Copy.quests, row, Format.coins, QuestAdapter.islandName)
end

function QuestAdapter.rewardText(row: QuestModel.Row): string
	if row.expired then
		return Copy.quests.expired
	end
	local coins = string.gsub(Copy.quests.reward, "{coins}", Format.coins(row.coins))
	local bonus = QuestModel.bonusText(row.bonus, Copy.quests)
	return if bonus ~= "" then coins .. "  +  " .. bonus else coins
end

function QuestAdapter.progressText(row: QuestModel.Row): string
	if row.expired then
		return Copy.quests.expired
	end
	local out = string.gsub(Copy.quests.progress, "{have}", Format.coins(row.progress))
	return (string.gsub(out, "{need}", Format.coins(row.target)))
end

function QuestAdapter.countdownText(view: QuestModel.View): string
	return QuestModel.countdownText(view, Copy.quests.allDoneSub, Copy.quests.allDoneSubMinutes)
end

-- Tames the player has done (the chip stays hidden until the opening goals are, Economy.onboarding.goalCardTames).
function QuestAdapter.tames(): number
	local state = ClientState.get()
	return if state and state.stats then state.stats.tames or 0 else 0
end

function QuestAdapter.chipState(view: QuestModel.View): string
	return QuestModel.chipState(view, QuestAdapter.tames(), Config.Economy.onboarding.goalCardTames)
end

return QuestAdapter
