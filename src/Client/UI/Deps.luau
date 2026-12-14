--!strict
-- One place that resolves the shared modules the UI needs (Roblox runtime only).
-- Contracts: ReplicatedStorage.Shared.Contracts.<Name>; Config: ReplicatedStorage.Shared.Config.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage:WaitForChild("Shared")
local contracts = shared:WaitForChild("Contracts")

local StandInfo = require(script.Parent.StandInfo)
local PanelModels = require(script.Parent.PanelModels)
local StageModel = require(script.Parent.StageModel)

local Deps = {}

Deps.Net = require(contracts:WaitForChild("Net")) :: any
Deps.Events = require(contracts:WaitForChild("Events")) :: any
Deps.World = require(contracts:WaitForChild("World")) :: any
Deps.Analytics = require(contracts:WaitForChild("Analytics")) :: any
Deps.Config = require(shared:WaitForChild("Config")) :: any
Deps.StageModel = StageModel
Deps.stages = StageModel.index(Deps.Config.Stages) -- the 80 stages by id, order and island

-- Shared/Logic/Costs is owned by Economy and may not exist yet: fall back to the documented formulas.
local costs: any = StandInfo.fallbackCosts
local rebirthCosts: any = PanelModels.fallbackRebirth
local logic = shared:FindFirstChild("Logic")
if logic then
	local costsModule = logic:FindFirstChild("Costs")
	if costsModule then
		local ok, mod = pcall(require, costsModule)
		if ok and type(mod) == "table" and mod.upgradeValue and mod.upgradeCost then
			costs = mod
			if mod.rebirthCost and mod.rebirthMultiplier then
				rebirthCosts = mod
			end
		end
	end
end
-- 12 Dec economy pure logic: the UI shows the same reward amounts, chest counts, milestones and resting creatures
-- the server works out (Shared/Logic/Progress, Pen, Income, Spawning).
Deps.Progress = require(shared:WaitForChild("Logic"):WaitForChild("Progress")) :: any
Deps.Quests = require(shared:WaitForChild("Logic"):WaitForChild("Quests")) :: any -- 12 Dec rotating quests
Deps.Pen = require(shared:WaitForChild("Logic"):WaitForChild("Pen")) :: any
Deps.EggValue = require(shared:WaitForChild("Logic"):WaitForChild("EggValue")) :: any -- hub pod value labels (Eggs panel)
Deps.Income = require(shared:WaitForChild("Logic"):WaitForChild("Income")) :: any
-- pass 9: Stage Stamps (the same sets and hints the server claims) and the pity thresholds for the Legendary meter
Deps.StageStamps = require(shared:WaitForChild("Logic"):WaitForChild("StageStamps")) :: any
Deps.Rolls = require(shared:WaitForChild("Logic"):WaitForChild("Rolls")) :: any
Deps.costs = costs :: StandInfo.Costs
Deps.rebirthCosts = rebirthCosts :: PanelModels.CostFns

function Deps.rarityColour(id: string): number?
	local r = Deps.Config.RarityById[id]
	return if r then r.colour else nil
end

return Deps
