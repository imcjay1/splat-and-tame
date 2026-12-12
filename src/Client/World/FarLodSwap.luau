--!strict
-- Client side of the island far LOD: hides Islands.<Island>.FarLod (tag IslandFarLod, attribute IslandId)
-- near its island and shows it from afar, by LocalTransparencyModifier only (the server copy is untouched).
-- Checked twice a second. Roblox runtime; the rules are in FarLodLogic.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local FarLodLogic = require(script.Parent.FarLodLogic)

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World")) :: any

local FarLodSwap = {}

local TAG = (World.Tags and World.Tags.IslandFarLod) or "IslandFarLod"
local shown: { [Instance]: boolean } = {}

local function boundsFor(id: string): FarLodLogic.Bounds?
	for _, isl in Config.Islands or {} do
		if isl.id == id then
			return isl.bounds
		end
	end
	return nil
end

local function apply(model: Instance, show: boolean)
	local m = if show then 0 else 1
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = m
		end
	end
	if model:IsA("BasePart") then
		model.LocalTransparencyModifier = m
	end
end

local function step()
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	local p = cam.CFrame.Position
	local pos = { x = p.X, y = p.Y, z = p.Z }
	for _, model in CollectionService:GetTagged(TAG) do
		local id = model:GetAttribute("IslandId")
		local b = if type(id) == "string" then boundsFor(id) else nil
		if b then
			local was = shown[model]
			local now = FarLodLogic.nextShown(if was == nil then true else was, FarLodLogic.distanceToBounds(pos, b))
			if now ~= was then
				shown[model] = now
				apply(model, now)
			end
		end
	end
end

function FarLodSwap.start()
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(m)
		shown[m] = nil
	end)
	CollectionService:GetInstanceAddedSignal(TAG):Connect(function(m)
		shown[m] = nil -- re-evaluated on the next step (parts may stream in later)
	end)
	task.spawn(function()
		while true do
			local ok, err = pcall(step)
			if not ok then
				warn("FarLodSwap: " .. tostring(err))
			end
			task.wait(0.5)
		end
	end)
end

return FarLodSwap
