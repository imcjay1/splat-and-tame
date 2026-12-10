--!strict
-- Walk-up prompts for the other tagged world objects: pod stands, daily chest, rebirth stand, index board and
-- island gates. Each opens a panel (or calls UnlockIsland). Roblox runtime.

local CollectionService = game:GetService("CollectionService")

local AnchorTrack = require(script.Parent.AnchorTrack)
local Audio = require(script.Parent.Audio)
local ClientState = require(script.Parent.ClientState)
local Copy = require(script.Parent.Copy)
local Deps = require(script.Parent.Deps)
local PromptUi = require(script.Parent.PromptUi)
local Toasts = require(script.Parent.Toasts)
local Ui = require(script.Parent.UiKit)

local Interact = {}

local function makePrompt(anchor: Part, props: { action: string, object: string?, distance: number?, hold: number? }): ProximityPrompt
	local p = Ui.prompt(anchor, props)
	PromptUi.style(p)
	return p
end

local Net = Deps.Net
local Tags = Deps.World.Tags

-- Anchors wait for the model's parts to stream in and follow it if more arrive (never placed at the origin).
-- `parts`: names a Model should have first (Pad for the Sky Ladder); nil means any part will do.
local function hook(tag: string, build: (Instance, Part) -> (), parts: { string }?)
	local watching: { [Instance]: boolean } = {}
	local function attach(inst: Instance)
		if watching[inst] or not (inst:IsA("Model") or inst:IsA("BasePart")) then
			return
		end
		watching[inst] = true
		local anchor: Part? = nil
		AnchorTrack.watch(inst, if inst:IsA("Model") then parts else nil, function(cf, _size, first)
			if first or not anchor then
				anchor = Ui.anchor(inst, cf.Position, "InteractAnchor")
				build(inst, anchor :: Part)
			else
				anchor.Position = cf.Position
			end
		end)
		inst.Destroying:Once(function()
			watching[inst] = nil
		end)
	end
	for _, inst in CollectionService:GetTagged(tag) do
		attach(inst)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(attach)
end

function Interact.init(openPanel: (string, any?) -> ())
	hook(Tags.EggStand, function(inst, anchor)
		local prompt = makePrompt(anchor, { action = Copy.prompts.eggs.action, object = Copy.prompts.eggs.object, distance = 12 })
		prompt.Triggered:Connect(function()
			Audio.play("uiOpen", 0.7)
			openPanel("eggs", { slot = inst:GetAttribute("Slot") })
		end)
	end)
	hook(Tags.DailyGiftChest, function(_, anchor)
		local prompt = makePrompt(anchor, { action = Copy.prompts.daily.action, object = Copy.prompts.daily.object, distance = 12 })
		prompt.Triggered:Connect(function()
			openPanel("daily")
		end)
	end)
	hook(Tags.RebirthStand, function(_, anchor)
		local prompt = makePrompt(anchor, { action = Copy.prompts.rebirth.action, object = Copy.prompts.rebirth.object, distance = 12 })
		prompt.Triggered:Connect(function()
			openPanel("rebirth")
		end)
	end)
	hook(Tags.IndexBoard, function(_, anchor)
		local prompt = makePrompt(anchor, { action = Copy.prompts.index.action, object = Copy.prompts.index.object, distance = 12 })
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
		local prompt = makePrompt(anchor, { action = Copy.prompts.unlock.action, object = island.displayName, distance = 14 })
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
	end, { "Pad" })
end

return Interact
