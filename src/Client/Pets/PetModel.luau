--!strict
-- Builds a pet's client-only Model. The source is the same one the wild creatures and the pen
-- display use, ReplicatedStorage.CreatureModels.<modelKey> (Server/Creatures/CreatureModels does the
-- same clone on the server, but ServerScriptService is not visible to clients, so the few lines are
-- repeated here); when art is missing a temporary grey box stands in so pets work before the models
-- land. Nothing is replicated: the clone only exists on this client.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FormationMath = require(script.Parent.FormationMath)
local PetKit = require(script.Parent.PetKit)

local PetModel = {}

-- Pets are drawn smaller than the wild creatures, like the pen copies (Server PenDisplay uses 0.6),
-- then held under Config.Pets.heightCap.
PetModel.SIZE_FACTOR = 0.6

export type Built = {
	model: Model,
	root: BasePart,
	pivotToRoot: CFrame, -- Root pose in pivot space; Root.CFrame = pivotCF * pivotToRoot
	footOffset: number, -- pivot height above the lowest point
	restHoverLift: number, -- the template's own authored hover, scaled (0 if none)
	height: number,
	radius: number,
}

local function colour3(hex: number): Color3
	return Color3.fromRGB(bit32.extract(hex, 16, 8), bit32.extract(hex, 8, 8), bit32.extract(hex, 0, 8))
end

local function greyBox(def: any, rarity: any): Model
	local model = Instance.new("Model")
	model.Name = def.id
	local size = Vector3.new(3, 3, 3)
	if def.movement == "Fly" then
		size = Vector3.new(4, 1.5, 5)
	elseif def.movement == "Hover" then
		size = Vector3.new(2.5, 2.5, 2.5)
	end
	local body = Instance.new("Part")
	body.Name = "Body"
	body.Size = size
	body.Color = colour3(rarity.colour)
	body.Material = Enum.Material.SmoothPlastic
	body.Anchored = true
	body.Parent = model
	model.PrimaryPart = body
	model:SetAttribute("GreyBox", true)
	return model
end

-- The part list is walked once: pets never collide, are never queried by the blaster, and are
-- welded to the root so one CFrame write moves the whole thing (the same trick the server rig uses).
local function prepare(model: Model, root: BasePart)
	-- The model is a fresh clone, not in the Workspace yet, so BasePart:GetJoints() would warn for every part and
	-- return nothing (QA round 2). Read the joint instances directly: any part named by a Motor6D, Weld or
	-- WeldConstraint is already attached and gets no extra weld.
	local jointed: { [Instance]: boolean } = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Motor6D") or d:IsA("Weld") or d:IsA("ManualWeld") or d:IsA("WeldConstraint") then
			local j: any = d
			if j.Part0 ~= nil then
				jointed[j.Part0] = true
			end
			if j.Part1 ~= nil then
				jointed[j.Part1] = true
			end
		end
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false -- the blaster and aim assist must never hit a pet
			if d ~= root then
				if not jointed[d] then
					local weld = Instance.new("WeldConstraint")
					weld.Part0 = root
					weld.Part1 = d
					weld.Parent = d
				end
				d.Massless = true
				d.Anchored = false
			end
		elseif d:IsA("Script") or d:IsA("LocalScript") then
			d:Destroy() -- art models must not carry code
		end
	end
	root.Anchored = true
end

function PetModel.build(def: any, rarity: any, heightCap: number): Built?
	local folder = ReplicatedStorage:FindFirstChild("CreatureModels")
	local source = folder and folder:FindFirstChild(def.modelKey)
	local model: Model
	if source and source:IsA("Model") then
		model = source:Clone()
	else
		model = greyBox(def, rarity)
	end
	model.Name = def.id
	if not model.PrimaryPart then
		model.PrimaryPart = model:FindFirstChildWhichIsA("BasePart", true)
	end
	local root = model.PrimaryPart
	if not root then
		model:Destroy()
		return nil
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true -- held still while it is resized
		end
	end

	local ok, _, size = pcall(function()
		return model:GetBoundingBox()
	end)
	local naturalHeight = if ok then size.Y else 3
	local grown = if def.exclusive == true then 1 else rarity.scale -- robux12: a store animal is built at its finished size
	pcall(function()
		model:ScaleTo(model:GetScale() * FormationMath.fitScale(naturalHeight, PetModel.SIZE_FACTOR * grown, heightCap))
	end)

	prepare(model, root)

	local pivot = model:GetPivot()
	local bbCF, bbSize = model:GetBoundingBox()
	local foot = pivot.Position.Y - (bbCF.Position.Y - bbSize.Y * 0.5)
	if PetKit.isPackModel(model) then
		foot = 0 -- pack templates put the pivot on the ground; a hovering body must not push it down
	end
	local restHover = model:GetAttribute("RestHover")
	local restLift = if type(restHover) == "number" then restHover * model:GetScale() else 0
	return {
		model = model,
		root = root,
		pivotToRoot = pivot:ToObjectSpace(root.CFrame),
		footOffset = foot,
		restHoverLift = restLift,
		height = bbSize.Y,
		radius = math.max(bbSize.X, bbSize.Z) * 0.5,
	}
end

return PetModel
