--!strict
-- Walk-up prompts for the other tagged world objects: pod stands, daily chest, rebirth stand, index board and
-- island gates. Each opens a panel (or calls UnlockIsland). Roblox runtime.

local CollectionService = game:GetService("CollectionService")

local Audio = require(script.Parent.Audio)
local ClientState = require(script.Parent.ClientState)
local Copy = require(script.Parent.Copy)
local Deps = require(script.Parent.Deps)
local Toasts = require(script.Parent.Toasts)
local Ui = require(script.Parent.UiKit)

local Interact = {}

local Net = Deps.Net
local Tags = Deps.World.Tags

local function anchorFor(inst: Instance): Part?
	if inst:IsA("Model") then
		local cf = inst:GetBoundingBox()
		return Ui.anchor(inst, cf.Position, "InteractAnchor")
	elseif inst:IsA("BasePart") then
		return Ui.anchor(inst, inst.Position, "InteractAnchor")
	end
	return nil
end

local function hook(tag: string, build: (Instance, Part) -> ())
	local function attach(inst: Instance)
		local a = anchorFor(inst)
		if a then
			build(inst, a)
		end
	end
	for _, inst in CollectionService:GetTagged(tag) do
		attach(inst)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(attach)
end

function Interact.init(openPanel: (string, any?) -> ())
	local P = Copy.buttons
	hook(Tags.EggStand, function(inst, anchor)
		local prompt = Ui.prompt(anchor, { action = P.eggs, object = "", distance = 12 })
		prompt.Triggered:Connect(function()
			Audio.play("uiOpen", 0.7)
			openPanel("eggs", { slot = inst:GetAttribute("Slot") })
		end)
	end)
	hook(Tags.DailyGiftChest, function(_, anchor)
		local prompt = Ui.prompt(anchor, { action = P.daily, object = Copy.panels.dailyTitle, distance = 12 })
		prompt.Triggered:Connect(function()
			openPanel("daily")
		end)
	end)
	hook(Tags.RebirthStand, function(_, anchor)
		local prompt = Ui.prompt(anchor, { action = P.rebirth, object = "", distance = 12 })
		prompt.Triggered:Connect(function()
			openPanel("rebirth")
		end)
	end)
	hook(Tags.IndexBoard, function(_, anchor)
		local prompt = Ui.prompt(anchor, { action = P.index, object = "", distance = 12 })
		prompt.Triggered:Connect(function()
			openPanel("index")
		end)
	end)
	hook(Tags.IslandGate, function(inst, anchor)
		local islandId = inst:GetAttribute("IslandId")
		local island = if type(islandId) == "string" then Deps.Config.IslandById[islandId] else nil
		if not island then
			return
		end
		local prompt = Ui.prompt(anchor, { action = "Unlock", object = island.displayName, distance = 14 })
		local busy = false
		prompt.Triggered:Connect(function()
			if busy then
				return
			end
			busy = true
			local res = Net.invoke("UnlockIsland", islandId)
			busy = false
			if res.ok then
				Toasts.show("IslandUnlocked", { island = island.displayName })
			else
				Toasts.showCode(res.code)
			end
		end)
		local function sync()
			local state = ClientState.get()
			prompt.Enabled = not (state and state.islands and state.islands[islandId])
		end
		ClientState.onChanged("islands", sync)
		task.spawn(function()
			ClientState.waitForReady()
			sync()
		end)
	end)
end

return Interact
