--!strict
-- Orchestrator tool, run in Studio's command context (Edit mode) through the Studio MCP.
-- Builds ReplicatedStorage.CreatureModels.<Id> from the licensed pack template (which lives only
-- in the place file, synced by Rojo from the Mac) plus the art lead's <Id>_roblox.json add-on parts.
-- Paste SPECS from assets/creatures/ours/<Id>/<Id>_roblox.json (Mac only) and texture asset ids
-- once the recoloured atlases are uploaded. texture = nil keeps the pack base texture.
-- Never commit pack data or pack-derived atlases; this file holds only ids and offsets.

local CS = game:GetService("CollectionService")
local RS = game:GetService("ReplicatedStorage")

type PartSpec = { name: string, parentPart: string, offset: { number }, size: { number }, colour: string, material: string }
type Spec = { id: string, animal: string, texture: string?, parts: { PartSpec } }

local SPECS: { Spec } = {
	{ id = "PuffBun", animal = "Bunny", texture = nil, parts = {
		{ name = "PaintDab_1", parentPart = "Head", offset = { -0.268, -0.469, -0.536 }, size = { 0.268, 0.268, 0.134 }, colour = "#7BC96F", material = "SmoothPlastic" },
	} },
}

local folder = RS:FindFirstChild("CreatureModels") or Instance.new("Folder")
folder.Name = "CreatureModels"
folder.Parent = RS

local function find(animal: string): Model?
	for _, d in RS.CatchingAnimalsPack.Animals:GetDescendants() do
		if d:IsA("Model") and d:GetAttribute("AnimalId") == animal then
			return d
		end
	end
	return nil
end

local function build(spec: Spec): Model
	local old = folder:FindFirstChild(spec.id)
	if old then
		old:Destroy()
	end
	local src = find(spec.animal)
	assert(src, "pack template missing: " .. spec.animal)
	local m = src:Clone()
	m.Name = spec.id
	-- our finishes replace the pack's mutations, so strip them
	for _, a in { "Tex_Golden", "Tex_Crystal", "Tex_Fossil", "DisplayName" } do
		m:SetAttribute(a, nil)
	end
	m:SetAttribute("CreatureId", spec.id)
	m:SetAttribute("SourceAnimal", spec.animal)
	for _, d in m:GetDescendants() do
		if d:IsA("SurfaceAppearance") then
			d:Destroy()
		end
	end
	if spec.texture then
		m:SetAttribute("Tex_Base", spec.texture)
		for _, d in m:GetDescendants() do
			if d:IsA("MeshPart") then
				d.TextureID = spec.texture
			end
		end
	end
	for _, p in spec.parts do
		local parent = m:FindFirstChild(p.parentPart, true) :: BasePart
		local part = Instance.new("Part")
		part.Name = p.name
		part.Size = Vector3.new(p.size[1], p.size[2], p.size[3])
		part.Color = Color3.fromHex(p.colour)
		part.Material = (Enum.Material :: any)[p.material]
		part.CanCollide, part.CanQuery, part.CanTouch, part.Massless, part.Anchored = false, false, false, true, false
		part.CFrame = parent.CFrame * CFrame.new(p.offset[1], p.offset[2], p.offset[3])
		local w = Instance.new("WeldConstraint")
		w.Part0 = parent
		w.Part1 = part
		w.Parent = part
		part.Parent = parent
	end
	assert(CS:HasTag(m, "VoxelAnimal"), "template lost its VoxelAnimal tag")
	m.Parent = folder
	return m
end

for _, spec in SPECS do
	build(spec)
end
return #SPECS
