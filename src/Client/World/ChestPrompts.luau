--!strict
-- Paint Chest prompts on the client: use the shared prompt style and switch the prompt off once the
-- chest is opened (ClientState.chests[stageId]). The server does the claim (World/Chests.luau);
-- this is only so an opened chest stops inviting a press. Roblox runtime.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World"))

local WorldCopy = require(script.Parent.WorldCopy)

local ChestPrompts = {}

local ClientState: any = nil
local PromptUi: any = nil
local tracked: { [Instance]: string } = {} -- chest -> stageId

local function refresh(chest: Instance)
	local stageId = tracked[chest]
	local state = ClientState and ClientState.get()
	if not stageId or not state then
		return
	end
	local key = chest:GetAttribute("ChestKey")
	local opened: boolean
	if type(key) == "string" then
		opened = type(state.bonusChests) == "table" and state.bonusChests[key] == true
	else
		opened = type(state.chests) == "table" and state.chests[stageId] == true
	end
	for _, d in chest:GetDescendants() do
		if d:IsA("ProximityPrompt") then
			d.Enabled = not opened
		end
	end
end

local function style(chest: Instance)
	for _, d in chest:GetDescendants() do
		if d:IsA("ProximityPrompt") then
			if d.ActionText == "" or d.ActionText == "Interact" then -- "Interact" is a ProximityPrompt's default
				d.ActionText = WorldCopy.chestAction
			end
			if d.ObjectText == "" then
				d.ObjectText = WorldCopy.chestObject
			end
			if PromptUi then
				pcall(function()
					PromptUi.style(d, "StageChest")
				end)
			end
		end
	end
end

local function addChest(chest: Instance)
	if tracked[chest] then
		return
	end
	local id = chest:GetAttribute(World.StageAttributes.StageId)
	if type(id) ~= "string" then
		chest:GetAttributeChangedSignal(World.StageAttributes.StageId):Once(function()
			addChest(chest)
		end)
		return
	end
	tracked[chest] = id
	style(chest)
	refresh(chest)
	chest.DescendantAdded:Connect(function(d)
		if d:IsA("ProximityPrompt") then
			style(chest)
			refresh(chest)
		end
	end)
end

function ChestPrompts.start()
	local ui = script.Parent.Parent:WaitForChild("UI", 10)
	local csModule = ui and ui:WaitForChild("ClientState", 10)
	if not csModule then
		warn("World: UI/ClientState not found, chest prompts keep their default state")
		return
	end
	ClientState = require(csModule)
	local pu = ui and ui:FindFirstChild("PromptUi")
	if pu then
		local ok, mod = pcall(require, pu)
		if ok then
			PromptUi = mod
		end
	end
	ClientState.waitForReady()
	for _, tag in { World.Tags.StageChest, World.Tags.BonusChest } do
		for _, chest in CollectionService:GetTagged(tag) do
			addChest(chest)
		end
		CollectionService:GetInstanceAddedSignal(tag):Connect(addChest)
		CollectionService:GetInstanceRemovedSignal(tag):Connect(function(chest)
			tracked[chest] = nil
		end)
	end
	for _, path in { "chests", "bonusChests" } do
		ClientState.onChanged(path, function()
			for chest in tracked do
				refresh(chest)
			end
		end)
	end
end

return ChestPrompts
