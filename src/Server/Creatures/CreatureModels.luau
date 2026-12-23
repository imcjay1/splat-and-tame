--!strict
-- Builds and prepares creature Models. Model source is ReplicatedStorage.CreatureModels.<modelKey>;
-- when it is missing a clearly temporary grey-box stand-in is built, so art lands with no code change.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MotionLogic = require(script.Parent.MotionLogic)
local Placement = require(script.Parent.Placement)

local CreatureModels = {}

export type Prepared = {
	model: Model,
	root: BasePart,
	footOffset: number, -- pivot height above the model's lowest point
	centreOffset: number, -- model centre height above the pivot (aim point)
	radius: number,
	extentX: number, -- oriented bounding box (Model:GetBoundingBox follows the model), studs
	extentZ: number,
	height: number,
	pivotToRoot: CFrame, -- Root pose in pivot space; Root.CFrame = pivotCF * pivotToRoot
	hitCentre: Vector3, -- big1: centre of the visible bounds in pivot space (the hit volume's centre)
	hitSize: Vector3, -- big1: the visible bounds' size in pivot axes (HitVolume adds the margin)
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
	-- Pack templates carry their authored size as GetScale() (Bunny 2.0, Chick 2.2). That is the
	-- per-creature default: final scale = templateScale x `scale` (Rarities.scale x any override),
	-- so height = RestHeight x templateScale x Rarities.scale. Read once here per clone.
	local fit = 1
	if model:GetAttribute("GreyBox") ~= true then
		local _, size = model:GetBoundingBox()
		local rs = if type(rarity.scale) == "number" then rarity.scale else 1
		fit = Placement.fit(def.rarity, size.Y * rs, math.max(size.X, size.Z) * rs)
	end
	pcall(function()
		model:ScaleTo(model:GetScale() * scale * fit)
	end)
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
	local foot = pivot.Position.Y - (bbCF.Position.Y - bbSize.Y * 0.5)
	-- big1 hit volume: the bounds in pivot space; a bounds box turned against the pivot is wrapped in the
	-- pivot-axis box that encloses it (|R| * size), so the volume never comes out smaller than the body
	local rel = pivot:ToObjectSpace(bbCF)
	local hitCentre = rel.Position
	local rx, ry, rz = rel.RightVector, rel.UpVector, -rel.LookVector
	local hitSize = Vector3.new(
		math.abs(rx.X) * bbSize.X + math.abs(ry.X) * bbSize.Y + math.abs(rz.X) * bbSize.Z,
		math.abs(rx.Y) * bbSize.X + math.abs(ry.Y) * bbSize.Y + math.abs(rz.Y) * bbSize.Z,
		math.abs(rx.Z) * bbSize.X + math.abs(ry.Z) * bbSize.Y + math.abs(rz.Z) * bbSize.Z
	)
	if model:HasTag("VoxelAnimal") or model:GetAttribute("RestHover") ~= nil then
		foot = 0 -- pack templates put the pivot on the ground; a hovering body must not push it down
	end
	return {
		model = model,
		root = root,
		footOffset = foot,
		centreOffset = bbCF.Position.Y - pivot.Position.Y,
		radius = math.max(bbSize.X, bbSize.Z) * 0.5,
		extentX = bbSize.X,
		extentZ = bbSize.Z,
		height = bbSize.Y,
		pivotToRoot = pivot:ToObjectSpace(root.CFrame),
		hitCentre = hitCentre,
		hitSize = hitSize,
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

-- Glowing ring under a reserved creature (first-tame marker): a circle of small Neon blocks in the
-- island accent colour, welded to the root. The model gets attribute ReservedRing = true and the
-- client pulses the blocks' transparency (see Client/Blaster/RingPulse), so the server never animates it.
function CreatureModels.addRing(model: Model, root: BasePart, footOffset: number, colour: Color3, radius: number)
	local ringModel = Instance.new("Model")
	ringModel.Name = "ReservedRing"
	local pts = MotionLogic.ringPoints(14, radius)
	for i, p in pts do
		local block = Instance.new("Part")
		block.Name = "RingBlock" .. i
		block.Size = Vector3.new(1.1, 0.35, 1.1)
		block.Material = Enum.Material.Neon
		block.Color = colour
		block.Transparency = 0.2
		block.CanCollide = false
		block.CanTouch = false
		block.CanQuery = false
		block.CastShadow = false
		block.Massless = true
		block.Anchored = true
		-- pivot-relative: the root is not at the feet on pack models
		block.CFrame = model:GetPivot() * CFrame.new(p.x, -footOffset + 0.2, p.z) * CFrame.Angles(0, p.yaw, 0)
		block.Parent = ringModel
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = root
		weld.Part1 = block
		weld.Parent = block
		block.Anchored = false
	end
	ringModel.Parent = model
	model:SetAttribute("ReservedRing", true)
end

return CreatureModels
