--!strict
-- Voxel kit loader (Studio edit-time tool or server runtime). Builds one kit asset from assets/kit/manifest.json as
-- MeshParts, re-skinned for an island palette, pivoted at the bottom centre of its footprint so it snaps to the grid.
-- UNTESTED IN STUDIO (written while Studio was in a play session; see tools/voxel/README.md "Into Studio").
--
--   local KitLoader = require(game.ServerStorage.WorldTools.KitLoader)
--   local manifest = require(game.ServerStorage.Kit.Manifest) -- Rojo turns manifest.json into a ModuleScript table
--   local tree = KitLoader.spawn(manifest, "Tree", "candy", CFrame.new(0, 0, 0), workspace)
--
-- Two ways to get geometry, both from ids the pipeline records:
--   1. meshId per part  -> AssetService:CreateMeshPartAsync(Content.fromUri("rbxassetid://" .. meshId))  (used here)
--   2. modelAssetId     -> InsertService:LoadAsset(modelAssetId) gives the imported Model (one MeshPart per part,
--      primary-palette texture already on it); fine for a one-off drag-in, but this module needs per-palette textures.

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
			RenderFidelity = Enum.RenderFidelity.Precise,
		})
		templates[meshId] = t
	end
	return t
end

local function v3(t: { number }): Vector3
	return Vector3.new(t[1], t[2], t[3])
end

-- anchor: where the bottom centre of the asset's footprint goes (front of the asset faces the anchor's -Z).
function KitLoader.spawn(manifest: any, name: string, palette: string?, anchor: CFrame, parent: Instance): Model
	local a = manifest.assets[name]
	assert(a, "kit asset not in manifest: " .. name)
	local pal = palette or a.variants[1]
	local model = Instance.new("Model")
	model.Name = name
	model:SetAttribute("KitAsset", name)
	model:SetAttribute("KitPalette", pal)
	local walkable = table.find(a.tags, "walkable") ~= nil
	for _, p: Part in a.parts do
		assert(p.meshId, name .. "." .. p.name .. " has no meshId yet (upload it, then run rbxm_ids.py --record)")
		local mp = template(p.meshId :: string):Clone()
		mp.Name = p.name
		mp.Anchored = true
		mp.Size = v3(p.size) -- mesh bounds in studs; the GLB is authored 1 unit = 1 stud so this is a no-op check
		mp.CFrame = anchor * CFrame.new(v3(p.centre))
		if p.textured then
			local img = a.textures[pal]
			assert(img, name .. " has no uploaded texture for palette " .. pal)
			mp.TextureID = "rbxassetid://" .. img -- MeshPart.TextureID is scriptable at runtime; SurfaceAppearance is not
			mp.Material = Enum.Material.SmoothPlastic
			mp.Color = Color3.new(1, 1, 1)
		else
			mp.TextureID = ""
			mp.Material = (Enum.Material :: any)[p.material] or Enum.Material.SmoothPlastic
			local hex = p.colour and p.colour[pal]
			if hex then
				mp.Color = Color3.fromHex(string.sub(hex, 2))
			end
			mp.Transparency = p.transparency
		end
		mp.CastShadow = true
		mp.CanTouch = false
		mp.CanQuery = false -- shots and aim never hit art (same rule as BuildWorld)
		-- walkable ground: the mesh has tufts above groundY, so the art never collides; a flat collider does
		mp.CanCollide = not walkable and table.find(a.tags, "solid") ~= nil
		mp.Parent = model
	end
	if walkable and a.groundY then
		local c = Instance.new("Part")
		c.Name = "Collider"
		c.Anchored = true
		c.Transparency = 1
		c.CanQuery = true -- spawn raycasts land on the ground
		c.CanTouch = false
		c.Size = Vector3.new(a.footprintStuds[1], a.groundY, a.footprintStuds[3])
		c.CFrame = anchor * CFrame.new(0, a.groundY / 2, 0)
		c.Parent = model
	end
	-- pivot at the anchor so model:PivotTo(cf) and grid snapping use the footprint's bottom centre
	model.WorldPivot = anchor
	model.Parent = parent
	return model
end

return KitLoader
