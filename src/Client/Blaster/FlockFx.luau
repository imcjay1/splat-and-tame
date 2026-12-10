--!strict
-- Golden Flock trails. Trails are made on each client (not the server) so the low-effects setting
-- can switch them off. The outline on flock and Legendary+ creatures is the animation kit's job and
-- is requested by the server (see VoxelKitAdapter.setOutline).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World")) :: any
local Config = require(Shared:WaitForChild("Config")) :: any
local StateView = require(script.Parent.StateView)
local Effects = require(script.Parent.Effects)

local FlockFx = {}

local A = World.CreatureAttributes
local trails: { [Model]: { trail: Trail, a0: Attachment, a1: Attachment } } = {}
local started = false

local function build(model: Model)
	local root = model.PrimaryPart
	if not root or trails[model] then
		return
	end
	local ok, centre = pcall(function()
		return model:GetBoundingBox().Position.Y - model:GetPivot().Position.Y
	end)
	local c = if ok then centre else 1.5
	local a0 = Instance.new("Attachment")
	a0.Name = "FlockTrailTop"
	a0.Position = Vector3.new(0, c + 0.8, 0)
	a0.Parent = root
	local a1 = Instance.new("Attachment")
	a1.Name = "FlockTrailBottom"
	a1.Position = Vector3.new(0, c - 0.8, 0)
	a1.Parent = root

	local rarity = Config.RarityById[model:GetAttribute(A.Rarity)]
	local gold = Effects.colour3(0xFFD54A)
	local tint = if rarity then Effects.colour3(rarity.colour) else gold
	local trail = Instance.new("Trail")
	trail.Name = "FlockTrail"
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = 0.9
	trail.MinLength = 0.1
	trail.LightEmission = 0.8
	trail.FaceCamera = true
	trail.Color = ColorSequence.new(gold, tint)
	trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	trail.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.2) })
	trail.Enabled = not StateView.lowEffects()
	trail.Parent = root
	trails[model] = { trail = trail, a0 = a0, a1 = a1 }
end

local function onTagged(inst: Instance)
	if not inst:IsA("Model") then
		return
	end
	task.spawn(function()
		for _ = 1, 20 do
			if inst:GetAttribute(A.IsFlock) ~= true then
				return
			end
			if inst.PrimaryPart then
				build(inst)
				return
			end
			task.wait(0.2)
			if not inst.Parent then
				return
			end
		end
	end)
end

local function remove(inst: Instance)
	if inst:IsA("Model") then
		local t = trails[inst]
		if t then
			t.trail:Destroy()
			t.a0:Destroy()
			t.a1:Destroy()
			trails[inst] = nil
		end
	end
end

function FlockFx.start()
	if started then
		return
	end
	started = true
	for _, inst in CollectionService:GetTagged(World.Tags.LiveCreature) do
		onTagged(inst)
	end
	CollectionService:GetInstanceAddedSignal(World.Tags.LiveCreature):Connect(onTagged)
	CollectionService:GetInstanceRemovedSignal(World.Tags.LiveCreature):Connect(remove)

	-- the setting can change mid-session, so re-check once a second
	task.spawn(function()
		while true do
			task.wait(1)
			local on = not StateView.lowEffects()
			for model, t in trails do
				if not model.Parent then
					trails[model] = nil
				elseif t.trail.Enabled ~= on then
					t.trail.Enabled = on
				end
			end
		end
	end)
end

return FlockFx
