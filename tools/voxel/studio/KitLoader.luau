--!strict
-- Voxel kit loader (Studio edit-time tool or server runtime). Builds one kit piece from the kit manifest as
-- MeshParts, skinned for a palette, pivoted at the bottom centre of its footprint so it snaps to the grid.
-- Checked in the Splat & Tame Edit place on 11 Dec 2026 (G_GateArch_Meadow, meadow_a and candy_a skins, Neon runes);
-- the test instances were deleted afterwards and the place was not saved.
--
--   local Kit = game.ServerStorage.Kit                      -- Rojo: default.project.json
--   local KitLoader = require(Kit.KitLoader)
--   local manifest = require(Kit.Manifest)                  -- compact Luau manifest (assets/kit/Manifest.luau)
--   local tree = KitLoader.spawn(manifest, "N_Tree_Puff_M_A", "meadow_c", CFrame.new(0, 0, 0), workspace)
--
-- Reads either manifest form: assets/kit/Manifest.luau (compact) or manifest.json. Geometry comes from each part's
-- meshId (AssetService:CreateMeshPartAsync, one fetch per mesh per session). A piece that is not uploaded yet (no
-- meshId, or the fetch fails) becomes placeholder boxes of the same size, tagged KitPlaceholder, when
-- opts.placeholder is set, so stages can be built before their uploads.
-- world_spec 2.4: art never collides or blocks queries; collision is separate invisible Parts from the manifest's
-- collision boxes (walkable pieces get one flat box up to groundY).

local AssetService = game:GetService("AssetService")
local CollectionService = game:GetService("CollectionService")

local KitLoader = {}

export type Box = { c: { number }, s: { number } }

export type Options = {
	placeholder: boolean?, -- build boxes for pieces with no mesh yet instead of erroring
	collision: boolean?, -- false: no collision Parts (BuildStages makes its own, merged)
	placeholderColour: Color3?,
}

local PLACEHOLDER_TAG = "KitPlaceholder"
local NEUTRAL = Color3.fromRGB(154, 150, 144)

local templates: { [string]: MeshPart | false } = {} -- meshId -> template (false: fetch failed)

local function template(meshId: string): MeshPart?
	local t = templates[meshId]
	if t == nil then
		local ok, res = pcall(function()
			return AssetService:CreateMeshPartAsync(Content.fromUri("rbxassetid://" .. meshId), {
				CollisionFidelity = Enum.CollisionFidelity.Box,
				RenderFidelity = Enum.RenderFidelity.Automatic,
			})
		end)
		if not ok then
			warn("KitLoader: mesh " .. meshId .. " failed to load: " .. tostring(res))
		end
		t = if ok then res else false
		templates[meshId] = t
	end
	return if t then t else nil
end

local function v3(t: { number }): Vector3
	return Vector3.new(t[1], t[2], t[3])
end

-- Material from the manifest; Neon is the important one (the importer leaves glow parts as Plastic).
local function material(name: string?): Enum.Material
	if not name then
		return Enum.Material.SmoothPlastic
	end
	local ok, m = pcall(function()
		return (Enum.Material :: any)[name]
	end)
	return if ok and m then m else Enum.Material.SmoothPlastic
end

-- The asset record for a KitId, with the compact manifest's short forms expanded (cached on the record).
function KitLoader.asset(manifest: any, kitId: string): any
	local a = (manifest.assets or manifest.pieces)[kitId]
	if a == nil or a._norm then
		return a
	end
	for _, p in a.parts do
		p.name = p.name or kitId
		p.material = p.material or "SmoothPlastic"
		p.textured = p.textured == true
		p.transparency = p.transparency or 0
	end
	local col = a.collision
	if col and type(col[1]) == "number" then -- flat {cx, cy, cz, sx, sy, sz, ...}
		local boxes = {}
		for i = 1, #col, 6 do
			table.insert(boxes, { c = { col[i], col[i + 1], col[i + 2] }, s = { col[i + 3], col[i + 4], col[i + 5] } })
		end
		a.collision = boxes
	end
	a.tags = a.tags or {}
	a.variants = a.variants or {}
	a._norm = true
	return a
end

-- Stairs count as walkable: the T_Ramp_Stairs_H5/H10/H15 gate ramps are tagged "stairs" and "ramp" but neither
-- "walkable" nor solid, so their step boxes were never built and every stage gate was a bare 5 to 15 stud step
-- (QA, 12 Dec 2026). validate_layout.py and voxkit/reach.py follow the same rule.
function KitLoader.isWalkable(a: any): boolean
	return table.find(a.tags, "walkable") ~= nil or table.find(a.tags, "stairs") ~= nil
end

-- Collision boxes of a placed piece in world space: { { cframe, size, walkable } }. Empty for pieces that are
-- neither solid nor walkable.
function KitLoader.collisionBoxes(manifest: any, kitId: string, anchor: CFrame): { { cframe: CFrame, size: Vector3, walkable: boolean } }
	local a = KitLoader.asset(manifest, kitId)
	local out = {}
	if not a then
		return out
	end
	local walk = KitLoader.isWalkable(a)
	if not (a.solid or walk) then
		return out
	end
	for _, b: Box in a.collision or {} do
		table.insert(out, { cframe = anchor * CFrame.new(v3(b.c)), size = v3(b.s), walkable = walk })
	end
	return out
end

local function textureFor(manifest: any, a: any, pal: string): string?
	if a.texture == "shared" then
		return manifest.atlases and manifest.atlases[pal]
	end
	return a.textures and (a.textures[pal] or a.textures[a.variants[1]])
end

local function flatColour(manifest: any, a: any, p: any, pal: string): Color3?
	local hex = p.colour and (p.colour[pal] or p.colour[a.variants[1]])
	if not hex and manifest.colours then
		local key = p.role or p.name
		local c = manifest.colours[pal] or manifest.colours[a.variants[1]]
		hex = c and c[key]
	end
	return if hex then Color3.fromHex(string.sub(hex, 2)) else nil
end

local function placeholderPart(p: any, colour: Color3): Part
	local b = Instance.new("Part")
	b.Name = p.name
	b.Size = Vector3.new(math.max(p.size[1], 0.2), math.max(p.size[2], 0.2), math.max(p.size[3], 0.2))
	b.Material = if p.material == "Neon" then Enum.Material.Neon else Enum.Material.SmoothPlastic
	b.Color = colour
	b.Transparency = p.transparency or 0
	return b
end

-- anchor: where the bottom centre of the piece's footprint goes (the piece's front faces the anchor's -Z).
function KitLoader.spawn(manifest: any, kitId: string, palette: string?, anchor: CFrame, parent: Instance, opts: Options?): Model
	local o: Options = opts or {}
	local a = KitLoader.asset(manifest, kitId)
	assert(a, "kit piece not in manifest: " .. kitId)
	local pal = palette or a.variants[1]
	local model = Instance.new("Model")
	model.Name = kitId
	model:SetAttribute("KitId", kitId)
	model:SetAttribute("Palette", pal)
	CollectionService:AddTag(model, "KitPiece")
	local placeholder = false
	for _, p in a.parts do
		local mp: BasePart
		local t = p.meshId and template(p.meshId)
		if t then
			local m = t:Clone()
			-- mesh bounds in studs (GLBs are authored 1 unit = 1 stud); a flat part (Neon inlay: one face, zero
			-- depth) keeps the importer's size, since a zero axis cannot be scaled
			if p.size[1] > 0.01 and p.size[2] > 0.01 and p.size[3] > 0.01 then
				m.Size = v3(p.size)
			end
			if p.textured then
				local tex = textureFor(manifest, a, pal)
				if tex then
					m.TextureID = "rbxassetid://" .. tex -- scriptable at runtime; SurfaceAppearance is not
					m.Color = Color3.new(1, 1, 1)
				else
					-- mesh is up but this palette's atlas is not: grey until upload.py records it
					m.TextureID = ""
					m.Color = NEUTRAL
					model:SetAttribute("NeedsTexture", true)
				end
			else
				m.TextureID = ""
				m.Color = flatColour(manifest, a, p, pal) or NEUTRAL
			end
			m.Material = material(p.material)
			m.Transparency = p.transparency or 0
			m.Reflectance = 0
			mp = m
		else
			assert(o.placeholder, kitId .. "." .. p.name .. " has no mesh yet (upload it, then upload.py rbxm-batch)")
			placeholder = true
			local colour = if p.textured then (o.placeholderColour or NEUTRAL) else (flatColour(manifest, a, p, pal) or NEUTRAL)
			mp = placeholderPart(p, colour)
		end
		mp.Name = p.name
		mp.Anchored = true
		mp.CFrame = anchor * CFrame.new(v3(p.centre))
		mp.CastShadow = p.size[2] > 4 and p.material ~= "Neon"
		mp.CanCollide = false
		mp.CanQuery = false
		mp.CanTouch = false
		mp.Parent = model
	end
	if placeholder then
		model:SetAttribute("Placeholder", true)
		CollectionService:AddTag(model, PLACEHOLDER_TAG)
	end
	if o.collision ~= false then
		for i, b in KitLoader.collisionBoxes(manifest, kitId, anchor) do
			local c = Instance.new("Part")
			c.Name = "Collision" .. i
			c.Anchored = true
			c.Transparency = 1
			c.CanCollide = true
			c.CanQuery = b.walkable -- spawn raycasts land on ground, never on props
			c.CanTouch = false
			c.Size = b.size
			c.CFrame = b.cframe
			c.Parent = model
		end
	end
	model.WorldPivot = anchor
	model.Parent = parent
	return model
end

-- Box for a KitId the manifest does not have at all (layout ahead of the kit): size from the layout's "est".
function KitLoader.missing(kitId: string, size: Vector3, anchor: CFrame, parent: Instance, colour: Color3?): Model
	local model = Instance.new("Model")
	model.Name = kitId
	model:SetAttribute("KitId", kitId)
	model:SetAttribute("Placeholder", true)
	model:SetAttribute("Missing", true)
	CollectionService:AddTag(model, "KitPiece")
	CollectionService:AddTag(model, PLACEHOLDER_TAG)
	local b = Instance.new("Part")
	b.Name = kitId
	b.Anchored = true
	b.Size = size
	b.CFrame = anchor * CFrame.new(0, size.Y / 2, 0)
	b.Color = colour or Color3.fromRGB(230, 80, 230)
	b.Material = Enum.Material.SmoothPlastic
	b.CanCollide = false
	b.CanQuery = false
	b.CanTouch = false
	b.Parent = model
	model.WorldPivot = anchor
	model.Parent = parent
	return model
end

return KitLoader
