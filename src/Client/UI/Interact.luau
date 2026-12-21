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
local WalkUp = require(script.Parent.WalkUp)

local Interact = {}

local function makePrompt(anchor: Part, props: { action: string, object: string?, distance: number?, hold: number?, gate: string }): ProximityPrompt
	local p = Ui.prompt(anchor, props)
	PromptUi.style(p, props.gate)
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
-- approach11: this used to follow PromptShown / PromptHidden, which looped (Panels.open turns every prompt off, the
-- prompt hid, the panel closed, prompts came back, it opened again: Cameron's "opens and closes so fast"). Now one
-- distance check at 10 Hz runs the WalkUp rule (open at the reach, close only 6 studs further out after 0.4 s, not
-- while the player is tapping it, no re-open for 0.5 s after they close it).
type Walk = { anchor: Part, prompt: ProximityPrompt, inst: Instance, name: string, open: () -> () }
local walks: { [string]: Walk } = {}
local walkN = 0
local function autoOpen(prompt: ProximityPrompt, name: string, open: () -> (), inst: Instance)
	walkN += 1
	local key = name .. ":" .. walkN
	walks[key] = { anchor = prompt.Parent :: Part, prompt = prompt, inst = inst, name = name, open = open }
	inst.Destroying:Once(function()
		walks[key] = nil
	end)
end

local function runWalkUp(panels: any)
	local Players = game:GetService("Players")
	local UserInputService = game:GetService("UserInputService")
	local state = WalkUp.new()
	local function showing(): boolean
		local cur = state.current
		local w = cur and walks[cur]
		return w ~= nil and panels.current() == w.name
	end
	-- a tap or click on the open panel keeps it open while the player drifts
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed and showing() then
			local t = input.UserInputType
			if t == Enum.UserInputType.Touch or t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Gamepad1 then
				WalkUp.touch(state, os.clock())
			end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(0.1)
			local char = Players.LocalPlayer.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				local targets: { [string]: WalkUp.Target } = {}
				for key, w in walks do
					if w.anchor.Parent and w.inst:GetAttribute("FgHidden") ~= true and w.prompt.Enabled ~= false then
						targets[key] = { d = (w.anchor.Position - root.Position).Magnitude, r = w.prompt.MaxActivationDistance }
					end
				end
				local mine = showing()
				local blocked = panels.isOpen() and not mine
				local act = WalkUp.step(state, os.clock(), targets, mine or state.current == nil, blocked)
				if act then
					local w = walks[act.key]
					if act.kind == "close" then
						local was = w and w.name
						if was and panels.current() == was then
							panels.close()
						end
					elseif w and not (act.kind == "switch" and w.name == "eggs" and panels.current() == "eggs") then
						w.open() -- one pod shop panel lists every pod: walking between pod slots keeps it as it is
					end
				end
			end
		end
	end)
end

-- spawn11 (prompt audit): the world build and the Luck stand's server script leave plain Roblox prompts in the world.
-- `each(prompt)` runs on every one under a tagged instance that PromptUi has not styled, now and as they stream in.
local function rawPrompts(tag: string, each: (ProximityPrompt) -> ())
	local function look(d: Instance)
		if d:IsA("ProximityPrompt") and not d:GetAttribute("SplatPromptUi") and d.Style == Enum.ProximityPromptStyle.Default
			and not (d.Parent and d.Parent.Name == "InteractAnchor") then
			each(d)
		end
	end
	local function attach(inst: Instance)
		for _, d in inst:GetDescendants() do
			look(d)
		end
		inst.DescendantAdded:Connect(look)
	end
	for _, inst in CollectionService:GetTagged(tag) do
		attach(inst)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(attach)
end

function Interact.init(openPanel: (string, any?) -> (), panels: any?)
	if panels then
		runWalkUp(panels)
	end
	hook(Tags.EggStand, function(inst, anchor)
		local prompt = makePrompt(anchor, { gate = "EggStand", action = Copy.prompts.eggs.action, object = Copy.prompts.eggs.object, distance = Deps.World.EggStandBuyRadius })
		local function open()
			Audio.play("uiOpen", 0.7)
			openPanel("eggs", { slot = inst:GetAttribute("Slot") })
		end
		prompt.Triggered:Connect(open)
		autoOpen(prompt, "eggs", open, inst)
	end, nil, function(cf: CFrame, size: Vector3): (Vector3, number?)
		-- same rule as the upgrade stands: chest-height anchor, reach matching the server's nearest-part check
		local at, reach = Anchoring.promptSpec(cf.Position, size, Deps.World.EggStandBuyRadius)
		return Vector3.new(at.x, at.y, at.z), reach
	end)
	hook(Tags.DailyGiftChest, function(_, anchor)
		local prompt = makePrompt(anchor, { gate = "DailyGiftChest", action = Copy.prompts.daily.action, object = Copy.prompts.daily.object, distance = 12 })
		prompt.Triggered:Connect(function()
			openPanel("daily")
		end)
	end)
	hook(Tags.RebirthStand, function(_, anchor)
		local prompt = makePrompt(anchor, { gate = "RebirthStand", action = Copy.prompts.rebirth.action, object = Copy.prompts.rebirth.object, distance = 12 })
		prompt.Triggered:Connect(function()
			openPanel("rebirth")
		end)
	end)
	hook(Tags.IndexBoard, function(_, anchor)
		local prompt = makePrompt(anchor, { gate = "IndexBoard", action = Copy.prompts.index.action, object = Copy.prompts.index.object, distance = 12 })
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
		local prompt = makePrompt(anchor, { gate = "EggAltar", action = Copy.prompts.stageEgg.action, object = if egg then egg.displayName else stage.displayName, distance = 14 })
		local function open()
			Audio.play("uiOpen", 0.7)
			openPanel("stageEgg", { stageId = stageId })
		end
		prompt.Triggered:Connect(open)
		autoOpen(prompt, "stageEgg", open, inst)
	end)
	-- the altar's own built-in prompt ("Interact") does nothing: ours above is the one
	rawPrompts(Tags.EggAltar, function(p: ProximityPrompt)
		p.Enabled = false
	end)
	-- the Luck stand's prompt is the server's (LuckService); it gets the shared card and the gate here
	rawPrompts("LuckStand", function(p: ProximityPrompt)
		p.ActionText = Copy.prompts.luck.action
		p.ObjectText = Copy.prompts.luck.object
		p:SetAttribute("PromptIcon", "stat_luck")
		PromptUi.style(p, "LuckStand")
	end)
end

return Interact
