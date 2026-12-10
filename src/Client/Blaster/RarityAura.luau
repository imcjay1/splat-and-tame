--!strict
-- Rarity auras (spec 6.2), the extras on top of CreatureFx's haze emitter and light:
--   Ring (Epic)      two pulsing ground rings, half a cycle apart
--   Haze (Legendary) orbiting sparkles (the soft haze itself stays in CreatureFx)
--   Full (Mythic)    + rising motes, a Highlight rim, a double ground ring
--   Weather (Secret) + aurora ribbons circling the body, a slow mote cloud, aurora-cycling colour
-- CreatureFx decides which models hold one of the (at most 6) aura slots; this module builds and drives
-- the extras for those models only, and tears them down when a model loses its slot. Sizes come from the
-- model's real bounding box, rates scale by lowEffects, graphics quality and the model's AuraStrength.

local FxAssets = require(script.Parent.FxAssets)
local FxMath = require(script.Parent.FxMath)
local FxSettings = require(script.Parent.FxSettings)
local VfxMath = require(script.Parent.VfxMath)

local RarityAura = {}

type Extras = {
	model: Model,
	root: BasePart,
	kind: string,
	glow: Color3,
	rings: { Part },
	orbit: { Attachment },
	orbitEmitters: { ParticleEmitter },
	centre: Attachment,
	motes: ParticleEmitter?,
	cloud: ParticleEmitter?,
	rim: Highlight?,
	ribbons: { Beam },
	ribbonParts: { Attachment },
	extentX: number,
	extentY: number,
	extentZ: number,
	bottomOffset: number, -- bounding-box bottom relative to the root, so rings follow the creature
	strength: number,
	on: boolean,
	aurora: boolean,
}

local live: { [Model]: Extras } = {}

local function colour3(hex: number): Color3
	return Color3.fromRGB(bit32.extract(hex, 16, 8), bit32.extract(hex, 8, 8), bit32.extract(hex, 0, 8))
end

local function seq(a: number, b: number): NumberSequence
	return NumberSequence.new({ NumberSequenceKeypoint.new(0, a), NumberSequenceKeypoint.new(1, b) })
end

local function newRing(colour: Color3): Part
	local p = Instance.new("Part")
	p.Name = "AuraRing"
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Shape = Enum.PartType.Cylinder
	p.Material = Enum.Material.Neon
	p.Color = colour
	p.Size = Vector3.new(0.08, 4, 4)
	p.Transparency = 1
	if FxAssets.vfx_ring ~= "" then
		-- the ring image replaces the neon disc: the disc stays invisible and carries a decal
		p.Transparency = 1
		local d = Instance.new("Decal")
		d.Texture = FxAssets.vfx_ring
		d.Face = Enum.NormalId.Right
		d.Color3 = colour
		d.Name = "RingDecal"
		d.Parent = p
	end
	return p
end

local function emitter(parent: Instance, tex: string): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e:SetAttribute("FxOwned", true) -- not a baked template effect: CreatureFx leaves it alone
	e.Rate = 0
	e.Enabled = false
	FxSettings.texture(e, tex)
	e.Parent = parent
	return e
end

local function build(model: Model, root: BasePart, aura: string, rarityId: string): Extras?
	local ok, cf, size = pcall(function()
		local c, s = model:GetBoundingBox()
		return c, s
	end)
	if not ok then
		return nil
	end
	local kinds = VfxMath.auraKinds(aura)
	local isSecret = rarityId == "Secret"
	local glow = colour3(VfxMath.glow(rarityId))
	local x: Extras = {
		model = model, root = root, kind = aura, glow = glow, rings = {}, orbit = {}, orbitEmitters = {}, ribbons = {}, ribbonParts = {},
		centre = Instance.new("Attachment"), extentX = size.X, extentY = size.Y, extentZ = size.Z,
		bottomOffset = (cf.Position.Y - size.Y * 0.5) - root.Position.Y, strength = 1, on = false, aurora = isSecret,
	}
	x.centre.Name = "RarityAuraCentre"
	x.centre.Position = root.CFrame:PointToObjectSpace(cf.Position)
	x.centre.Parent = root

	if kinds.ring then
		for _ = 1, 2 do -- a pair, half a cycle apart
			table.insert(x.rings, newRing(glow))
		end
	end
	if kinds.orbit then
		for i = 1, 4 do
			local a = Instance.new("Attachment")
			a.Name = "AuraOrbit" .. i
			a.Parent = root
			local e = emitter(a, FxAssets.sparkle_4pt)
			e.Lifetime = NumberRange.new(0.5)
			e.Speed = NumberRange.new(0)
			e.Size = seq(0.6, 0)
			e.LightEmission = 1
			e.Color = ColorSequence.new(glow)
			e.Rotation = NumberRange.new(0, 360)
			table.insert(x.orbit, a)
			table.insert(x.orbitEmitters, e)
		end
	end
	if kinds.motes then
		local e = emitter(x.centre, FxAssets.glow_soft)
		e.Lifetime = NumberRange.new(1.5)
		e.Speed = NumberRange.new(2, 3)
		e.EmissionDirection = Enum.NormalId.Top
		e.SpreadAngle = Vector2.new(25, 25)
		e.Shape = Enum.ParticleEmitterShape.Box
		e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		e.Size = seq(0.35, 0)
		e.LightEmission = 0.8
		e.Color = ColorSequence.new(glow)
		x.motes = e
	end
	if kinds.rim then
		local h = Instance.new("Highlight")
		h.Name = "AuraRim"
		h.FillTransparency = 1
		h.OutlineColor = glow
		h.OutlineTransparency = 0.25
		h.DepthMode = Enum.HighlightDepthMode.Occluded
		h.Adornee = model
		h.Enabled = false
		h.Parent = model
		x.rim = h
	end
	if kinds.cloud then
		local e = emitter(x.centre, FxAssets.glow_soft)
		e.Lifetime = NumberRange.new(2.5, 3.5)
		e.Speed = NumberRange.new(0.2, 0.6)
		e.SpreadAngle = Vector2.new(180, 180)
		e.Shape = Enum.ParticleEmitterShape.Sphere
		e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		e.Size = seq(0.5, 0.2)
		e.LightEmission = 1
		e.Color = ColorSequence.new(glow)
		x.cloud = e
	end
	if kinds.ribbons then
		local width = math.clamp(math.max(size.X, size.Y, size.Z) * 0.5, 1, 7)
		for i = 1, 2 do
			local a0 = Instance.new("Attachment")
			a0.Name = "AuraRibbonLow" .. i
			a0.Parent = root
			local a1 = Instance.new("Attachment")
			a1.Name = "AuraRibbonHigh" .. i
			a1.Parent = root
			local b = Instance.new("Beam")
			b.Name = "AuraRibbon"
			b.Attachment0 = a0
			b.Attachment1 = a1
			b.Width0 = width
			b.Width1 = width
			b.CurveSize0 = 4
			b.CurveSize1 = -4
			b.FaceCamera = true
			b.LightEmission = 1
			b.LightInfluence = 0
			b.Segments = 8
			b.TextureSpeed = 0.3
			b.TextureMode = Enum.TextureMode.Stretch
			if FxAssets.vfx_aurora_ribbon ~= "" then
				b.Texture = FxAssets.vfx_aurora_ribbon
			end
			b.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.45), NumberSequenceKeypoint.new(1, 1) })
			b.Enabled = false
			b.Parent = a0
			table.insert(x.ribbons, b)
			table.insert(x.ribbonParts, a0)
			table.insert(x.ribbonParts, a1)
		end
	end
	return x
end

local function teardown(x: Extras)
	for _, r in x.rings do
		r:Destroy()
	end
	for _, a in x.orbit do
		a:Destroy()
	end
	if x.rim then
		x.rim:Destroy()
	end
	for _, a in x.ribbonParts do
		a:Destroy()
	end
	x.centre:Destroy() -- also frees the mote and cloud emitters parented to it
end

local function setOn(x: Extras, on: boolean, strength: number, low: boolean, quality: number?)
	x.strength = strength
	x.on = on and strength > 0
	local scale = FxMath.rateScale(low, quality) * strength
	local fx = workspace:FindFirstChild("BlasterEffects")
	for _, r in x.rings do
		r.Parent = if x.on then (fx or workspace) else nil
	end
	for _, e in x.orbitEmitters do
		e.Enabled = x.on
		e.Rate = 3 * scale
	end
	if x.motes then
		x.motes.Enabled = x.on
		x.motes.Rate = 10 * scale
	end
	if x.cloud then
		x.cloud.Enabled = x.on
		x.cloud.Rate = 6 * scale
	end
	if x.rim then
		x.rim.Enabled = x.on
		x.rim.OutlineTransparency = VfxMath.fadeByStrength(0.25, strength)
	end
	for _, b in x.ribbons do
		b.Enabled = x.on and not low
	end
end

-- Switch a model's rarity extras on or off. aura is Config.Rarities[..].aura. Builds lazily on first use.
function RarityAura.set(model: Model, rarityId: string, aura: string, on: boolean, strength: number, low: boolean, quality: number?)
	local x = live[model]
	if not x then
		if not on or aura == "None" then
			return
		end
		local root = model.PrimaryPart
		if not root then
			return
		end
		x = build(model, root, aura, rarityId)
		if not x then
			return
		end
		live[model] = x
	end
	setOn(x :: Extras, on, strength, low, quality)
end

function RarityAura.remove(model: Model)
	local x = live[model]
	if x then
		live[model] = nil
		teardown(x)
	end
end

-- Per frame for models holding a slot: drive rings, orbits, ribbons and the aurora colour cycle.
function RarityAura.step(now: number)
	for model, x in live do
		if not model.Parent or not x.root.Parent then
			live[model] = nil
			teardown(x)
		elseif x.on then
			local reduced = FxSettings.reduced()
			local rootPos = x.root.Position
			local centreWorld = x.root.CFrame:PointToWorldSpace(x.centre.Position)
			local radius = VfxMath.auraRadius(x.extentX, x.extentZ)
			local colour = x.glow
			if x.aurora then
				local r, g, b = VfxMath.auroraColour(now, 6)
				colour = Color3.new(r, g, b)
				if x.rim then
					x.rim.OutlineColor = colour
				end
			end
			for i, ring in x.rings do
				local scale, tr = VfxMath.ringPulse(now, (i - 1) * 0.8)
				if reduced then
					scale, tr = 1.2, 0.6
				end
				local d = math.max(1, radius * 2 * scale)
				ring.Size = Vector3.new(0.08, d, d)
				ring.Transparency = if FxAssets.vfx_ring ~= "" then 1 else VfxMath.fadeByStrength(tr, x.strength)
				ring.Color = colour
				local decal = ring:FindFirstChild("RingDecal")
				if decal and decal:IsA("Decal") then
					decal.Transparency = VfxMath.fadeByStrength(tr, x.strength)
					decal.Color3 = colour
				end
				ring.CFrame = CFrame.new(centreWorld.X, rootPos.Y + x.bottomOffset + 0.1, centreWorld.Z) * CFrame.Angles(0, 0, math.rad(90))
			end
			if #x.orbit > 0 and not reduced then
				for i, a in x.orbit do
					local ox, oz = VfxMath.orbit(now, i, #x.orbit, radius)
					a.WorldPosition = centreWorld + Vector3.new(ox, 0, oz)
				end
			end
			if #x.ribbons > 0 then
				for i = 1, #x.ribbons do
					local lowAtt, highAtt = x.ribbonParts[i * 2 - 1], x.ribbonParts[i * 2]
					local ang = now * 0.3 * 2 * math.pi + (i - 1) * math.pi
					local rr = radius * 1.1
					lowAtt.WorldPosition = centreWorld + Vector3.new(math.cos(ang) * rr, -x.extentY * 0.4, math.sin(ang) * rr)
					highAtt.WorldPosition = centreWorld + Vector3.new(math.cos(ang + 1.6) * rr, x.extentY * 0.4, math.sin(ang + 1.6) * rr)
					x.ribbons[i].Color = ColorSequence.new(colour, Color3.new(1, 1, 1):Lerp(colour, 0.5))
				end
			end
		end
	end
end

return RarityAura
