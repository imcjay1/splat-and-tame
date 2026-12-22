--!strict
-- Pulses the reserved-creature ring (the server builds a Model "ReservedRing" of Neon blocks and sets
-- the creature attribute ReservedRing = true; the glow is animated here so the server never writes it).
-- Static when low effects is on.

local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World")) :: any
local Smoothing = require(script.Parent.Smoothing)
local StateView = require(script.Parent.StateView)

local RingPulse = {}

local FAR = 120 -- studs from the camera: past this the ring keeps its last glow
local rings: { [Model]: { BasePart } } = {}
local shown: { [Model]: number } = {} -- the glow last written, so only a change is
local started = false
local accumulator = 0

local function collect(model: Instance)
	if not model:IsA("Model") then
		return
	end
	task.spawn(function()
		-- the ring's parts replicate after the model; wait briefly for them
		for _ = 1, 20 do
			if model:GetAttribute("ReservedRing") then
				local ring = model:FindFirstChild("ReservedRing")
				if ring then
					local parts: { BasePart } = {}
					for _, d in ring:GetChildren() do
						if d:IsA("BasePart") then
							table.insert(parts, d)
						end
					end
					if #parts > 0 then
						rings[model] = parts
						return
					end
				end
			end
			task.wait(0.25)
			if not model.Parent then
				return
			end
		end
	end)
end

local function step(dt: number)
	accumulator += dt
	if accumulator < 1 / 30 then
		return
	end
	accumulator = 0
	local low = StateView.lowEffects()
	local t = os.clock()
	local value = if low then 0.25 else math.floor(Smoothing.pulse(t, 0.05, 0.55, 3) * 40 + 0.5) / 40
	local camera = Workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else Vector3.zero
	for model, parts in rings do
		if not model.Parent then
			rings[model] = nil
			shown[model] = nil
		elseif shown[model] ~= value and (parts[1].Position - eye).Magnitude < FAR then
			shown[model] = value
			for _, p in parts do
				p.Transparency = value
			end
		end
	end
end

function RingPulse.start()
	if started then
		return
	end
	started = true
	for _, inst in CollectionService:GetTagged(World.Tags.LiveCreature) do
		collect(inst)
	end
	CollectionService:GetInstanceAddedSignal(World.Tags.LiveCreature):Connect(collect)
	CollectionService:GetInstanceRemovedSignal(World.Tags.LiveCreature):Connect(function(inst)
		if inst:IsA("Model") then
			rings[inst] = nil
			shown[inst] = nil
		end
	end)
	RunService.RenderStepped:Connect(step)
end

return RingPulse
