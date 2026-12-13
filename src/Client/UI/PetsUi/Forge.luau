--!strict
-- The Fusion Forge in the hub (Roblox runtime): anything tagged World.Tags.FusionForge gets a walk-up prompt that
-- opens the Pets panel on the Fuse tab. The orchestrator places and tags the model; nothing here builds geometry.
-- While Fusion is locked the prompt still shows, and using it says what unlocks Fusion instead of opening.

local CollectionService = game:GetService("CollectionService")

local AnchorTrack = require(script.Parent.Parent.AnchorTrack)
local Audio = require(script.Parent.Parent.Audio)
local Deps = require(script.Parent.Parent.Deps)
local Locks = require(script.Parent.Parent.Locks)
local PromptUi = require(script.Parent.Parent.PromptUi)
local Toasts = require(script.Parent.Parent.Toasts)
local Ui: any = require(script.Parent.Parent.UiKit)
local PetsCopy = require(script.Parent.PetsCopy)

local Forge = {}

local REACH = 12
local watching: { [Instance]: boolean } = {}
local started = false

local function attach(inst: Instance, open: () -> ())
	if watching[inst] or not (inst:IsA("Model") or inst:IsA("BasePart")) then
		return
	end
	watching[inst] = true
	local anchor: Part? = nil
	AnchorTrack.watch(inst, nil, function(cf: CFrame, size: Vector3, first: boolean)
		local at = cf.Position - Vector3.new(0, math.max(0, size.Y / 2 - 4), 0)
		local a = anchor
		if first or not a then
			local made: Part = Ui.anchor(inst, at, "FusionForgeAnchor")
			anchor = made
			local prompt: ProximityPrompt = Ui.prompt(made, {
				action = PetsCopy.forge.action, object = PetsCopy.forge.object, distance = REACH + math.max(size.X, size.Z) / 2,
			})
			PromptUi.style(prompt)
			prompt.Triggered:Connect(function()
				if Locks.isLocked("Fusion") then
					Audio.play("denied", 0.5)
					Toasts.showText("Lock:Fusion", Locks.text("Fusion"), "info", 2.4)
					return
				end
				Audio.play("uiOpen", 0.7)
				open()
			end)
		else
			a.Position = at
		end
	end)
	inst.Destroying:Once(function()
		watching[inst] = nil
	end)
end

function Forge.start(open: () -> ())
	if started then
		return
	end
	started = true
	local tag: string = Deps.World.Tags.FusionForge or "FusionForge"
	for _, inst in CollectionService:GetTagged(tag) do
		attach(inst, open)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(function(inst: Instance)
		attach(inst, open)
	end)
end

return Forge
