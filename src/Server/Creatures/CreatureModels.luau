--!strict
-- Builds and prepares creature Models. Model source is ReplicatedStorage.CreatureModels.<modelKey>;
-- when it is missing a clearly temporary grey-box stand-in is built, so art lands with no code change.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CreatureModels = {}

export type Prepared = {
	model: Model,
	root: BasePart,
	footOffset: number, -- pivot height above the model's lowest point
	centreOffset: number, -- model centre height above the pivot (aim point)
	radius: number,
	height: number,
}

function CreatureModels.colour3(hex: number): Color3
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
	body.Color = CreatureModels.colour3(rarity.colour)
	body.Material = Enum.Material.SmoothPlastic
	body.TopSurface = Enum.SurfaceType.Smooth
	body.BottomSurface = Enum.SurfaceType.Smooth
	body.Anchored = true
	body.CanCollide = false
	body.Parent = model
	model.PrimaryPart = body

	local gui = Instance.new("BillboardGui")
	gui.Name = "GreyBoxName"
	gui.Size = UDim2.fromOffset(140, 26)
	gui.StudsOffset = Vector3.new(0, size.Y * 0.5 + 2, 0)
	gui.MaxDistance = 120
	gui.Parent = body
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextSize = 14
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.4
	label.Text = tostring(def.displayName)
	label.Parent = gui

	model:SetAttribute("GreyBox", true)
	return model
end

-- Clones the art model if it exists, otherwise a grey-box. scale is applied on top of the pack default.
function CreatureModels.build(def: any, rarity: any, scale: number): Model
	local model: Model
	local folder = ReplicatedStorage:FindFirstChild("CreatureModels")
	local source = folder and folder:FindFirstChild(def.modelKey)
	if source and source:IsA("Model") then
		model = source:Clone()
	else
		model = greyBox(def, rarity)
	end
	model.Name = def.id
	if not model.PrimaryPart then
		model.PrimaryPart = model:FindFirstChildWhichIsA("BasePart", true)
	end
	if scale ~= 1 then
		pcall(function()
			model:ScaleTo(scale)
		end)
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true -- held still until rigged, so nothing falls before it is placed
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
		elseif d:IsA("Script") or d:IsA("LocalScript") then
			d:Destroy() -- art models must not carry code
		end
	end
	return model
end

function CreatureModels.measure(model: Model): Prepared
	local root = model.PrimaryPart :: BasePart
	local pivot = model:GetPivot()
	local bbCF, bbSize = model:GetBoundingBox()
	return {
		model = model,
		root = root,
		footOffset = pivot.Position.Y - (bbCF.Position.Y - bbSize.Y * 0.5),
		centreOffset = bbCF.Position.Y - pivot.Position.Y,
		radius = math.max(bbSize.X, bbSize.Z) * 0.5,
		height = bbSize.Y,
	}
end

-- Call after the model is parented and placed. Welds every loose part to the root and leaves only
-- the root anchored, so one CFrame write moves the whole creature (cheap to replicate).
function CreatureModels.rig(model: Model, root: BasePart)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d ~= root then
			if #d:GetJoints() == 0 then
				local weld = Instance.new("WeldConstraint")
				weld.Part0 = root
				weld.Part1 = d
				weld.Parent = d
			end
			d.Massless = true
			d.Anchored = false
		end
	end
	root.Anchored = true
end

-- Glowing ring on the ground under a reserved creature (first-tame marker).
function CreatureModels.addRing(root: BasePart, footOffset: number, colour: Color3, diameter: number)
	local ring = Instance.new("Part")
	ring.Name = "ReservedRing"
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.25, diameter, diameter)
	ring.Material = Enum.Material.Neon
	ring.Color = colour
	ring.Transparency = 0.3
	ring.CanCollide = false
	ring.CanTouch = false
	ring.CanQuery = false
	ring.Massless = true
	ring.Anchored = true
	ring.CFrame = root.CFrame * CFrame.new(0, -footOffset + 0.15, 0) * CFrame.Angles(0, 0, math.pi / 2)
	ring.Parent = root.Parent
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = root
	weld.Part1 = ring
	weld.Parent = ring
	ring.Anchored = false
end

return CreatureModels
