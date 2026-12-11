--!strict
-- Voxel kit loader (Studio edit-time tool or server runtime). Builds one kit piece from assets/kit/manifest.json as
-- MeshParts, skinned for a palette, pivoted at the bottom centre of its footprint so it snaps to the grid.
-- Checked in the Splat & Tame Edit place on 11 Dec 2026 (G_GateArch_Meadow, meadow_a and candy_a skins, Neon runes);
-- the test instances were deleted afterwards and the place was not saved.
--
--   local KitLoader = require(game.ServerStorage.WorldTools.KitLoader)
--   local manifest = require(game.ServerStorage.Kit.Manifest) -- Rojo turns manifest.json into a ModuleScript table
--   local tree = KitLoader.spawn(manifest, "N_Tree_Puff_M_A", "meadow_c", CFrame.new(0, 0, 0), workspace)
--
-- Geometry comes from each part's meshId (AssetService:CreateMeshPartAsync). InsertService:LoadAsset(modelAssetId)
-- also works for a one-off drag-in, but the importer does not know about Neon and only carries the primary palette.
-- world_spec 2.4: art never collides or blocks queries; collision is separate invisible Parts from the manifest's
-- collision boxes (walkable pieces get one flat box up to groundY).

local AssetService = game:GetService("AssetService")

local KitLoader = {}

type Part = {
	name: string,
	material: string,
	textured: boolean,
	transparency: number,
	colour: { [string]: string }?,
	size: { number },
	centre: { number },
	meshId: string?,
}

local templates: { [string]: MeshPart } = {} -- meshId -> template, so each mesh is fetched once per server

local function template(meshId: string): MeshPart
	local t = templates[meshId]
	if not t then
		t = AssetService:CreateMeshPartAsync(Content.fromUri("rbxassetid://" .. meshId), {
			CollisionFidelity = Enum.CollisionFidelity.Box,
			RenderFidelity = Enum.RenderFidelity.Automatic,
		})
		templates[meshId] = t
	end
	return t
end

local function v3(t: { number }): Vector3
	return Vector3.new(t[1], t[2], t[3])
end

-- Material from the manifest; Neon is the important one (the importer leaves glow parts as Plastic).
local function material(name: string): Enum.Material
	local ok, m = pcall(function()
		return (Enum.Material :: any)[name]
	end)
	return if ok and m then m else Enum.Material.SmoothPlastic
end

-- anchor: where the bottom centre of the piece's footprint goes (the piece's front faces the anchor's -Z).
function KitLoader.spawn(manifest: any, kitId: string, palette: string?, anchor: CFrame, parent: Instance): Model
	local a = (manifest.assets or manifest.pieces)[kitId]
	assert(a, "kit piece not in manifest: " .. kitId)
	local pal = palette or a.variants[1]
	local model = Instance.new("Model")
	model.Name = kitId
	model:SetAttribute("KitId", kitId)
	model:SetAttribute("Palette", pal)
	for _, p: Part in a.parts do
		assert(p.meshId, kitId .. "." .. p.name .. " has no meshId yet (upload it, then upload.py rbxm-batch)")
		local mp = template(p.meshId :: string):Clone()
		mp.Name = p.name
		mp.Anchored = true
		-- mesh bounds in studs (GLBs are authored 1 unit = 1 stud); a flat part (Neon inlay: one face, zero depth)
		-- keeps the importer's size, since a zero axis cannot be scaled
		if p.size[1] > 0.01 and p.size[2] > 0.01 and p.size[3] > 0.01 then
			mp.Size = v3(p.size)
		end
		mp.CFrame = anchor * CFrame.new(v3(p.centre))
		if p.textured then
			local tex: string? = nil
			if a.texture == "shared" then
				tex = manifest.atlases and manifest.atlases[pal]
			else
				tex = a.textures and a.textures[pal]
			end
			assert(tex, kitId .. " has no uploaded texture for palette " .. pal)
			mp.TextureID = "rbxassetid://" .. tex -- TextureID is scriptable at runtime; SurfaceAppearance is not
			mp.Color = Color3.new(1, 1, 1)
		else
			mp.TextureID = ""
			local hex = p.colour and p.colour[pal]
			if hex then
				mp.Color = Color3.fromHex(string.sub(hex, 2))
			end
		end
		mp.Material = material(p.material)
		mp.Transparency = p.transparency or 0
		mp.Reflectance = 0
		mp.CastShadow = p.size[2] > 4
		mp.CanCollide = false
		mp.CanQuery = false
		mp.CanTouch = false
		mp.Parent = model
	end
	if a.solid or table.find(a.tags, "walkable") then
		for i, b in a.collision or {} do
			local c = Instance.new("Part")
			c.Name = "Collision" .. i
			c.Anchored = true
			c.Transparency = 1
			c.CanCollide = true
			c.CanQuery = table.find(a.tags, "walkable") ~= nil -- spawn raycasts land on ground, never on props
			c.CanTouch = false
			c.Size = v3(b.s)
			c.CFrame = anchor * CFrame.new(v3(b.c))
			c.Parent = model
		end
	end
	model.WorldPivot = anchor
	model.Parent = parent
	return model
end

return KitLoader
