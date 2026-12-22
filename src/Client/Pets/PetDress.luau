--!strict
-- Dresses a follower pet by its PetVariant and FuseTier attributes (pass 4, PASS4_VARIANTS.md). Roblox runtime; the
-- numbers are VariantSpec (mirrored from assets/creatures/pass4_variants.json).
--
--   surface   Shiny / Gold atlas swap when VariantSpec.atlasIds has the species; otherwise the no-upload fallback:
--             Shiny keeps the Base texture and gets a tinted Highlight (own equipped pets only, 31-Highlight limit),
--             Gold clears TextureID and goes Colour E6AE2E, Material Metal. Neon add-ons follow the variant.
--   tier      FuseTier 2 and 3: x1.15 / x1.3 scale, then a crown on the head, shards on the back, and at tier 3 wings
--             and a halo, coloured per pet (VariantSpec.tierLooks) or by the island accent.
--   sparkle   Only when the Client/Fx library is missing: one Attachment, one ParticleEmitter and one PointLight.
--             When Client/Fx (vfx4) is there it owns the shimmer, read from the same PetVariant attribute.
--
-- Re-dressing is safe: the first dress records every part's original look, and each call restores it before
-- applying the new one, so a pet that is fused while equipped just changes in place.

local ContentProvider = game:GetService("ContentProvider")

local VariantSpec = require(script.Parent.VariantSpec)

local PetDress = {}

local DRESS_FOLDER = "PetDressing"
local HIGHLIGHT = "VariantHighlight"
local FX_HIGHLIGHT = "VariantTint" -- the Highlight Client/Fx/FxAura puts on a follower pet
local FX_ATTACHMENT = "VariantFX"

-- skin: the part's SurfaceAppearance. It is drawn INSTEAD of TextureID, so swapping the atlas under it changed nothing:
-- Shiny and Gold pets looked like plain ones until look12 (seen in Studio, 21 Dec). The skin comes off while an atlas
-- is worn and goes back with the original look; a tint (Cosmic) colours it in place.
type Orig = { textureId: string?, colour: Color3, material: Enum.Material, reflectance: number, skin: SurfaceAppearance?, skinColour: Color3? }
local originals: { [Model]: { [BasePart]: Orig } } = setmetatable({}, { __mode = "k" }) :: any
local baseScale: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any

local function c3(hex: number): Color3
	local r, g, b = VariantSpec.hex(hex)
	return Color3.fromRGB(r, g, b)
end

-- Remembers every part's own look the first time it is seen (parts that stream in later join on the next dress).
local function record(model: Model)
	local map = originals[model]
	if not map then
		map = {}
		originals[model] = map
		baseScale[model] = model:GetScale()
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and (map :: any)[d] == nil and not (d.Parent and d.Parent.Name == DRESS_FOLDER) then
			local part = d :: BasePart
			local skin = part:FindFirstChildOfClass("SurfaceAppearance");
			(map :: any)[part] = {
				skin = skin, skinColour = if skin then (skin :: any).Color else nil,
				textureId = if part:IsA("MeshPart") then (part :: MeshPart).TextureID else nil,
				colour = part.Color, material = part.Material, reflectance = part.Reflectance,
			}
		end
	end
end

local function restoreSurface(model: Model)
	for part, o in (originals[model] or {}) :: { [BasePart]: Orig } do
		if part.Parent then
			if o.textureId ~= nil and part:IsA("MeshPart") then
				(part :: MeshPart).TextureID = o.textureId
			end
			part.Color = o.colour
			part.Material = o.material
			part.Reflectance = o.reflectance
			if o.skin then
				pcall(function()
					(o.skin :: any).Color = o.skinColour;
					(o.skin :: any).Parent = part
				end)
			end
		end
	end
	local old = model:FindFirstChild(HIGHLIGHT)
	if old then
		old:Destroy()
	end
end

local function restore(model: Model)
	restoreSurface(model)
	local addons = model:FindFirstChild(DRESS_FOLDER)
	if addons then
		addons:Destroy()
	end
	local root = model.PrimaryPart
	local fx = root and root:FindFirstChild(FX_ATTACHMENT)
	if fx and fx:GetAttribute("PetDress") == true then
		fx:Destroy()
	end
end

local function hasFxLibrary(): boolean
	local client = script.Parent.Parent
	local fx = client:FindFirstChild("Fx")
	return fx ~= nil and fx:FindFirstChild("Fx") ~= nil
end

------------------------------------------------------------------------ surface
local function applySurface(model: Model, creatureId: string, variant: string, islandId: string, highlight: boolean)
	if variant == "Cosmic" then
		-- its own skin under a starlit violet, so the face and markings stay
		for part, o in pairs(originals[model] or {}) do
			if part.Parent and o.skin then
				(o.skin :: any).Color = c3(VariantSpec.luck.Cosmic.skin)
			elseif part.Parent and part.Transparency < 1 and not part:IsA("MeshPart") then
				part.Color = c3(VariantSpec.luck.Cosmic.ring)
			end
		end
		return
	end
	local atlas = VariantSpec.atlas(creatureId, variant)
	local map: { [BasePart]: Orig } = originals[model] or {}
	for part, o in pairs(map) do
		if not part.Parent then
			continue
		end
		if part.Material == Enum.Material.Neon then
			if variant == "Gold" then
				part.Color = c3(VariantSpec.gold.neon)
			else
				local h, s, v = o.colour:ToHSV()
				part.Color = Color3.fromHSV(VariantSpec.shiftHue(h, VariantSpec.shiny.neonHueShift), math.max(s, 0.18), v)
			end
		elseif part:IsA("MeshPart") and atlas then
			(part :: MeshPart).TextureID = atlas
			if o.skin then
				(o.skin :: any).Parent = nil -- it would hide the atlas
			end
			if variant == "Gold" then
				part.Reflectance = VariantSpec.gold.reflectance
			end
		elseif variant == "Gold" then
			-- documented no-upload fallback: flat metal gold, loses the per-voxel jitter until the atlas is uploaded
			if part:IsA("MeshPart") then
				(part :: MeshPart).TextureID = ""
				if o.skin then
					(o.skin :: any).Parent = nil
				end
			end
			part.Color = c3(VariantSpec.gold.metal)
			part.Material = Enum.Material.Metal
		end
	end
	-- One Highlight per pet. Client/Fx (FxAura.applyVariant) tints follower pets with its own "VariantTint"; when it
	-- has (or later adds) one, that is the one kept, and this fallback is only for a place without Fx or a pet Fx
	-- skipped. Two stacked Highlights doubled the fill and spent two of the 31 the engine draws.
	if variant == "Shiny" and not atlas and highlight and model:FindFirstChild(FX_HIGHLIGHT) == nil then
		local hs = VariantSpec.shiny.highlight
		local hl = Instance.new("Highlight")
		hl.Name = HIGHLIGHT
		hl.DepthMode = Enum.HighlightDepthMode.Occluded
		hl.FillColor = c3(VariantSpec.shiny.shinyTint[islandId] or VariantSpec.shiny.shinyTint.Meadow)
		hl.FillTransparency = hs.fillTransparency
		hl.OutlineColor = c3(hs.outline)
		hl.OutlineTransparency = hs.outlineTransparency
		hl.Adornee = model
		hl.Parent = model
		local conn: RBXScriptConnection
		conn = model.ChildAdded:Connect(function(child: Instance)
			if child.Name == FX_HIGHLIGHT and child:IsA("Highlight") then
				conn:Disconnect()
				hl:Destroy()
			end
		end)
		hl.Destroying:Once(function()
			conn:Disconnect()
		end)
	end
end

local function applySparkle(model: Model, variant: string, phone: boolean, low: boolean)
	local root = model.PrimaryPart
	if not root then
		return
	end
	local ok, cf, size = pcall(function()
		return model:GetBoundingBox()
	end)
	if not ok then
		return
	end
	local att = Instance.new("Attachment")
	att.Name = FX_ATTACHMENT
	att:SetAttribute("PetDress", true)
	att.WorldPosition = cf.Position + Vector3.new(0, size.Y * 0.25, 0)
	local spec: any = if variant == "Gold" then VariantSpec.gold.shine else VariantSpec.shiny.sparkle
	local light: any = if variant == "Gold" then VariantSpec.gold.light else VariantSpec.shiny.light
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = spec.texture
	pe.Color = ColorSequence.new(c3(spec.colours[1]), c3(spec.colours[2]))
	pe.LightEmission = spec.lightEmission
	local kp = {}
	for _, k in spec.size do
		table.insert(kp, NumberSequenceKeypoint.new(k[1], k[2]))
	end
	pe.Size = NumberSequence.new(kp)
	pe.Lifetime = NumberRange.new(spec.lifetime[1], spec.lifetime[2])
	pe.Speed = NumberRange.new(spec.speed[1], spec.speed[2])
	if spec.spread then
		pe.SpreadAngle = Vector2.new(spec.spread[1], spec.spread[2])
	end
	pe.Shape = Enum.ParticleEmitterShape.Box
	pe.Rate = VariantSpec.rate(spec, phone, low)
	pe.Parent = att
	local pl = Instance.new("PointLight")
	pl.Color = c3(light.colour)
	pl.Brightness = light.brightness
	pl.Range = light.range
	pl.Shadows = false
	pl.Parent = att
	att.Parent = root
end

------------------------------------------------------------------------ fuse tier add-ons
local function addPart(folder: Folder, root: BasePart, name: string, size: Vector3, cf: CFrame, colour: Color3, material: Enum.Material, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = colour
	p.Material = material
	if shape then
		p.Shape = shape
	end
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Massless = true
	p.Anchored = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	local w = Instance.new("WeldConstraint")
	w.Part0 = root
	w.Part1 = p
	w.Parent = p
	p.Parent = folder
	return p
end

local function applyTier(model: Model, creatureId: string, tier: number, variant: string, islandId: string)
	local spec = VariantSpec.tiers[tier]
	if not spec or tier <= 1 then
		return
	end
	local root = model.PrimaryPart
	if not root then
		return
	end
	local okBox, cf, size = pcall(function()
		return model:GetBoundingBox()
	end)
	if not okBox then
		return
	end
	local look = VariantSpec.tierLooks[creatureId]
	local accentHex = if look then look.accent else (VariantSpec.islandAccent[islandId] or VariantSpec.genericCrown)
	local crownHex = if look then look.crown else VariantSpec.genericCrown
	local wingsHex = if look then look.wings else 0xF4F8FF
	if variant == "Gold" then
		crownHex, accentHex = VariantSpec.gold.neon, VariantSpec.gold.neon
	end
	local folder = Instance.new("Folder")
	folder.Name = DRESS_FOLDER
	-- add-ons are laid out on the model's own frame (its pivot faces where it walks)
	local pivot = model:GetPivot()
	local up, look3, right = pivot.UpVector, pivot.LookVector, pivot.RightVector
	local top = cf.Position + up * (size.Y * 0.5)
	local unit = math.max(0.25, math.min(size.X, size.Z) * 0.18)
	if spec.crown then
		local base = top + look3 * (size.Z * 0.12)
		addPart(folder, root, "CrownBand", Vector3.new(unit * 2.2, unit * 0.5, unit * 2.2), CFrame.fromMatrix(base + up * unit * 0.25, right, up),
			Color3.fromRGB(VariantSpec.hex(crownHex)), Enum.Material.Metal)
		for i = 0, 2 do
			local a = (i - 1) * 0.9
			local spike = base + up * unit * 0.8 + right * math.sin(a) * unit * 0.8 + look3 * math.cos(a) * unit * 0.4
			addPart(folder, root, "CrownSpike", Vector3.new(unit * 0.4, unit * 0.9, unit * 0.4), CFrame.fromMatrix(spike, right, up),
				Color3.fromRGB(VariantSpec.hex(crownHex)), Enum.Material.Neon)
		end
	end
	if spec.shards then
		for i = 1, 3 do
			local along = (i - 2) * size.Z * 0.22
			local at = top - up * unit * 0.4 - look3 * along - look3 * size.Z * 0.1
			addPart(folder, root, "Shard", Vector3.new(unit * 0.5, unit * (1.1 - math.abs(i - 2) * 0.25), unit * 0.5),
				CFrame.fromMatrix(at, right, up) * CFrame.Angles(0, math.rad(45), 0), Color3.fromRGB(VariantSpec.hex(accentHex)), Enum.Material.Neon)
		end
	end
	if spec.wings then
		for _, side in { -1, 1 } do
			local at = cf.Position + up * size.Y * 0.18 - look3 * size.Z * 0.15 + right * side * (size.X * 0.5 + unit * 0.9)
			addPart(folder, root, "Wing", Vector3.new(unit * 2.2, unit * 0.18, unit * 1.4),
				CFrame.fromMatrix(at, right, up) * CFrame.Angles(0, 0, side * math.rad(25)), Color3.fromRGB(VariantSpec.hex(wingsHex)), Enum.Material.SmoothPlastic)
		end
	end
	if spec.halo then
		addPart(folder, root, "Halo", Vector3.new(unit * 0.12, unit * 1.9, unit * 1.9),
			CFrame.fromMatrix(top + up * unit * 1.6, up, right) , Color3.fromRGB(VariantSpec.hex(VariantSpec.haloColour)), Enum.Material.Neon, Enum.PartType.Cylinder).Transparency = 0.25
	end
	folder.Parent = model
end

------------------------------------------------------------------------ public
export type Opts = { highlight: boolean, phone: boolean, low: boolean }

-- Dress a pet model by its current PetVariant and FuseTier attributes. Returns the scale factor applied relative to
-- the undressed model (1 for tier 1), so the caller can re-measure its offsets.
function PetDress.apply(model: Model, creatureId: string, islandId: string, opts: Opts): number
	record(model)
	restore(model)
	local v = VariantSpec.lookOf(model:GetAttribute("PetVariant"))
	local tierAttr = model:GetAttribute("FuseTier")
	local tier = if type(tierAttr) == "number" then math.clamp(math.floor(tierAttr), 1, 3) else 1
	local scaleAttr = model:GetAttribute("FuseScale")
	local factor = if type(scaleAttr) == "number" and scaleAttr >= 1 and scaleAttr <= 2 then scaleAttr else (VariantSpec.tiers[tier] or VariantSpec.tiers[1]).scale
	local base = baseScale[model] or model:GetScale()
	pcall(function()
		model:ScaleTo(base * factor)
	end)
	local body = VariantSpec.bodyLook(v, model:GetAttribute("LuckTier"))
	if body ~= "None" then
		applySurface(model, creatureId, body, islandId, opts.highlight)
	end
	if v == "Shiny" or v == "Gold" then
		if not hasFxLibrary() then
			applySparkle(model, v, opts.phone, opts.low)
		end
	end
	applyTier(model, creatureId, tier, v, islandId)
	return factor
end

-- look12: only the body of an already dressed follower, after its luck tier becomes known (UI/LuckAura).
function PetDress.reskin(model: Model)
	if not originals[model] then
		return -- PetController has not dressed it yet; its own dress reads the LuckTier attribute
	end
	restoreSurface(model)
	local creatureId = model:GetAttribute("PetCreatureId")
	local body = VariantSpec.bodyLook(VariantSpec.lookOf(model:GetAttribute("PetVariant")), model:GetAttribute("LuckTier"))
	if body ~= "None" and type(creatureId) == "string" then
		applySurface(model, creatureId, body, "Meadow", false)
	end
end

-- look12: a model whose size is not ours to change (a pen copy the server lays out, the caught animal in a reveal):
-- the body for its variant and luck tier, plus the crown, shards, wings and halo its stars have earned.
function PetDress.still(model: Model, creatureId: string, islandId: string, finish: string?, star: number?)
	record(model)
	restore(model)
	local v = VariantSpec.variantOf(finish)
	local body = VariantSpec.bodyLook(v, model:GetAttribute("LuckTier"))
	if body ~= "None" then
		applySurface(model, creatureId, body, islandId, false)
	end
	applyTier(model, creatureId, VariantSpec.fuseTier(star), body, islandId)
end

-- 22 Dec: asks for the skin a pet is about to turn into (Gold, or the Shiny base under Rainbow). It was first asked for
-- at the moment it went on, so the first one of a species stood there as a blank shape. Loaded on a spare part, because
-- that is how it will be drawn. Never waits.
function PetDress.warm(template: Instance, creatureId: string, finish: string?, luckTier: string?)
	local atlas = VariantSpec.atlas(creatureId, VariantSpec.bodyLook(VariantSpec.lookOf(VariantSpec.variantOf(finish)), luckTier))
	local mesh = template:FindFirstChildWhichIsA("MeshPart", true)
	if not atlas or not mesh then
		return
	end
	local spare = mesh:Clone()
	spare:ClearAllChildren()
	spare.TextureID = atlas
	task.spawn(function()
		pcall(ContentProvider.PreloadAsync, ContentProvider, { spare })
		spare:Destroy()
	end)
end

return PetDress
