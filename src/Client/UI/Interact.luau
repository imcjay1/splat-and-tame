--!strict
-- Walk-up prompts for the other tagged world objects: pod stands, daily chest, rebirth stand, index board and
-- stage gates and egg altars. Each opens a panel or a sign. Roblox runtime.

local CollectionService = game:GetService("CollectionService")

local AnchorTrack = require(script.Parent.AnchorTrack)
local Anchoring = require(script.Parent.Anchoring)
local Audio = require(script.Parent.Audio)
local Copy = require(script.Parent.Copy)
local Deps = require(script.Parent.Deps)
local PromptUi = require(script.Parent.PromptUi)
local GateSigns = require(script.Parent.GateSigns)
local Ui = require(script.Parent.UiKit)

local Interact = {}

local function makePrompt(anchor: Part, props: { action: string, object: string?, distance: number?, hold: number? }): ProximityPrompt
	local p = Ui.prompt(anchor, props)
	PromptUi.style(p)
	return p
end

local Tags = Deps.World.Tags

-- Anchors wait for the model's parts to stream in and follow it if more arrive (never placed at the origin).
-- `parts`: names a Model should have first (Pad for the Sky Ladder); nil means any part will do.
-- `place`: where the anchor sits and how far its prompt may reach, from the model's bounds (default: the centre).
local function hook(tag: string, build: (Instance, Part) -> (), parts: { string }?, place: ((CFrame, Vector3) -> (Vector3, number?))?)
	local watching: { [Instance]: boolean } = {}
	local function attach(inst: Instance)
		if watching[inst] or not (inst:IsA("Model") or inst:IsA("BasePart")) then
			return
		end
		watching[inst] = true
		local anchor: Part? = nil
		AnchorTrack.watch(inst, if inst:IsA("Model") then parts else nil, function(cf, size, first)
			local at, reach = cf.Position, nil :: number?
			if place then
				at, reach = place(cf, size)
			end
			if first or not anchor then
				anchor = Ui.anchor(inst, at, "InteractAnchor")
				build(inst, anchor :: Part)
			else
				anchor.Position = at
			end
			local pr = if anchor then anchor:FindFirstChildOfClass("ProximityPrompt") else nil
			if pr and reach then
				pr.MaxActivationDistance = reach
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

-- 16 Dec (walk-up buying): the pod shop and egg altars open their buy panel by themselves when the player walks up
-- (once per approach) and close it when they walk away; E or a tap still opens it too.
local function autoOpen(prompt: ProximityPrompt, name: string, open: () -> (), panels: any?)
	local opened = false
	prompt.PromptShown:Connect(function()
		if not opened and not (panels and panels.isOpen()) then
			opened = true
			open()
		end
	end)
	prompt.PromptHidden:Connect(function()
		if opened and panels and panels.current() == name then
			panels.close()
		end
		opened = false
	end)
end

function Interact.init(openPanel: (string, any?) -> (), panels: any?)
	hook(Tags.EggStand, function(inst, anchor)
		local prompt = makePrompt(anchor, { action = Copy.prompts.eggs.action, object = Copy.prompts.eggs.object, distance = Deps.World.EggStandBuyRadius })
		local function open()
			Audio.play("uiOpen", 0.7)
			openPanel("eggs", { slot = inst:GetAttribute("Slot") })
		end
		prompt.Triggered:Connect(open)
		autoOpen(prompt, "eggs", open, panels)
	end, nil, function(cf: CFrame, size: Vector3): (Vector3, number?)
		-- same rule as the upgrade stands: chest-height anchor, reach matching the server's nearest-part check
		local at, reach = Anchoring.promptSpec(cf.Position, size, Deps.World.EggStandBuyRadius)
		return Vector3.new(at.x, at.y, at.z), reach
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
	-- Stage gates: a sign over the arch and a prompt that calls UnlockStage (GateSigns). Replaces the old island gate prompt.
	hook(Tags.StageGate, function(inst, anchor)
		local stageId = inst:GetAttribute(Deps.World.StageAttributes.StageId)
		if type(stageId) == "string" then
			GateSigns.attach(anchor, stageId)
		end
	end)
	-- Egg altars on Outpost and Summit stages: one prompt, the confirm card is the stageEgg panel.
	hook(Tags.EggAltar, function(inst, anchor)
		local stageId = inst:GetAttribute(Deps.World.StageAttributes.StageId)
		local stage = if type(stageId) == "string" then Deps.stages.byId[stageId] else nil
		if not stage or not stage.eggId then
			return
		end
		local egg = Deps.Config.StageEggById[stage.eggId]
		local prompt = makePrompt(anchor, { action = Copy.prompts.stageEgg.action, object = if egg then egg.displayName else stage.displayName, distance = 14 })
		local function open()
			Audio.play("uiOpen", 0.7)
			openPanel("stageEgg", { stageId = stageId })
		end
		prompt.Triggered:Connect(open)
		autoOpen(prompt, "stageEgg", open, panels)
	end)
end

return Interact
