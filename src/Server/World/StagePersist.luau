--!strict
-- Sends each player the working parts of the few stages they are playing, wherever they stand (Logic/StageWindow). The
-- stages' Functional models are PersistentPerPlayer: for everyone else they stream in with distance. Roblox runtime.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World")) :: any
local Config = require(Shared:WaitForChild("Config")) :: any
local StageWindow = require(Shared:WaitForChild("Logic"):WaitForChild("StageWindow"))

local StagePersist = {}

local sent: { [Player]: { [number]: Model } } = {}

local function functional(order: number): Model?
	local stage = Config.Stages[order]
	local islands = Workspace:FindFirstChild(World.Folders.Islands)
	local isl = stage and islands and islands:FindFirstChild((string.match(stage.id, "^(%a+)_")) or "")
	local stages = isl and isl:FindFirstChild(World.Folders.Stages)
	local s = stages and stages:FindFirstChild(stage.id)
	local f = s and s:FindFirstChild("Functional")
	return if f and f:IsA("Model") and f.ModelStreamingMode == Enum.ModelStreamingMode.PersistentPerPlayer then f else nil
end

local function update(player: Player)
	local highest = player:GetAttribute(World.PlayerAttributes.HighestStage)
	if type(highest) ~= "number" or not player.Parent then
		return
	end
	local have = sent[player] or {}
	sent[player] = have
	local want: { [number]: boolean } = {}
	for _, order in StageWindow.orders(highest, #Config.Stages) do
		want[order] = true
		if not have[order] then
			local f = functional(order)
			if f then
				f:AddPersistentPlayer(player)
				have[order] = f
			end
		end
	end
	for order, f in have do
		if not want[order] then
			f:RemovePersistentPlayer(player)
			have[order] = nil
		end
	end
end

local function watch(player: Player)
	player:GetAttributeChangedSignal(World.PlayerAttributes.HighestStage):Connect(function()
		update(player)
	end)
	update(player)
end

function StagePersist.start()
	Players.PlayerAdded:Connect(watch)
	for _, p in Players:GetPlayers() do
		task.spawn(watch, p)
	end
	Players.PlayerRemoving:Connect(function(player)
		sent[player] = nil
	end)
end

return StagePersist
