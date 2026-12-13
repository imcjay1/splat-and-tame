--!strict
-- The Skill Shrine in the hub (Roblox runtime): anything tagged World.Tags.SkillShrine gets a walk-up prompt that
-- opens the stat tree. The orchestrator places and tags the model; nothing here builds geometry. While the feature
-- is locked the prompt still shows, and using it says what unlocks Skills (TreeController.open goes through Locks).

local CollectionService = game:GetService("CollectionService")

local UI = script.Parent.Parent:WaitForChild("UI")
local AnchorTrack = require(UI:WaitForChild("AnchorTrack"))
local Audio = require(UI:WaitForChild("Audio"))
local Deps = require(UI:WaitForChild("Deps"))
local PromptUi = require(UI:WaitForChild("PromptUi"))
local Ui: any = require(UI:WaitForChild("UiKit"))

local TreeController = require(script.Parent.TreeController)
local TreeCopy = require(script.Parent.TreeCopy)

local Shrine = {}

local REACH = 12
local watching: { [Instance]: boolean } = {}

local function attach(inst: Instance)
	if watching[inst] or not (inst:IsA("Model") or inst:IsA("BasePart")) then
		return
	end
	watching[inst] = true
	local anchor: Part? = nil
	-- the anchor waits for the model's parts to stream in and follows it if more arrive
	AnchorTrack.watch(inst, nil, function(cf: CFrame, size: Vector3, first: boolean)
		-- chest height on a tall shrine, so the prompt is in reach from the ground
		local at = cf.Position - Vector3.new(0, math.max(0, size.Y / 2 - 4), 0)
		local a = anchor
		if first or not a then
			local made: Part = Ui.anchor(inst, at, "SkillShrineAnchor")
			anchor = made
			local prompt: ProximityPrompt = Ui.prompt(made, {
				action = TreeCopy.prompt.action, object = TreeCopy.prompt.object, distance = REACH + math.max(size.X, size.Z) / 2,
			})
			PromptUi.style(prompt)
			prompt.Triggered:Connect(function()
				Audio.play("uiOpen", 0.7)
				TreeController.open(nil)
			end)
		else
			a.Position = at
		end
	end)
	inst.Destroying:Once(function()
		watching[inst] = nil
	end)
end

function Shrine.start()
	local tag: string = Deps.World.Tags.SkillShrine
	for _, inst in CollectionService:GetTagged(tag) do
		attach(inst)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(attach)
end

return Shrine
