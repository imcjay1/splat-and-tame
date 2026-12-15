--!strict
-- Rarity auras on wild creatures, so rare ones read from afar (Rare up): a subtle breathing ground ring,
-- slow sparkles round the body, and (pass 9) a rarity-coloured light column to the sky for every Rare+, scaled by
-- the aura's beamScale (a thin hint for Rare, the full column for Mythic and Secret). Nearest first, capped
-- per device (Config.Fx.caps). Works beside Blaster/RarityAura (close-up Epic-plus extras on 6 creatures);
-- this layer is the long-range "spot it" read.
-- Also the Shiny and Gold variant looks: Fx.applyVariant(model, "Shiny" | "Gold"), used on wild creatures,
-- follower pets and anything else that wants it.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local FxKit = require(script.Parent.FxKit)
local FxRarity = require(script.Parent.FxRarity)

local World = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Contracts"):WaitForChild("World")) :: any

local Cfg = FxKit.cfg
local FxAura = {}

---------------------------------------------------------------- auras
type Aura = {
	model: Model,
	rarity: string,
	spec: any,
	centre: BasePart,
	half: number,
	ring: Part?,
	decal: Decal?,
	sparkles: any?,
	beam: FxKit.BeamRig?,
	phase: number,
}

local tracked: { [Model]: string } = {} -- creature -> rarity (Rare up only)
local active: { [Model]: Aura } = {}
local seq = 0

local function newRing(colour: Color3, size: number): (Part, Decal)
	local p = FxKit.quietPart("FxAuraRing")
	p.Size = Vector3.new(size, 0.05, size)
	local d = Instance.new("Decal")
	d.Face = Enum.NormalId.Top
	d.Texture = FxKit.texture("vfx_ring")
	d.Color3 = colour
	d.Parent = p
	p.Parent = FxKit.folder()
	return p, d
end

local function stopAura(a: Aura)
	if a.ring then
		a.ring:Destroy()
	end
	if a.sparkles then
		a.sparkles.stop()
	end
	if a.beam then
		FxKit.releaseBeam(a.beam)
	end
	active[a.model] = nil
end

local function startAura(model: Model, rarity: string): Aura?
	local spec = FxRarity.aura(Cfg, rarity)
	local centre = FxKit.centrePart(model)
	if not spec or not centre then
		return nil
	end
	local p = FxRarity.profile(Cfg, rarity)
	local ext = FxKit.extent(model)
	local a: Aura = { model = model, rarity = rarity, spec = spec, centre = centre, half = ext.Y * 0.5,
		phase = math.random() * 10 }
	local main, light = FxKit.c3(p.colours[1]), FxKit.c3(p.colours[2])
	if spec.ring then
		local size = math.max(ext.X, ext.Z) * 1.6 + 2
		a.ring, a.decal = newRing(light, size)
	end
	if spec.sparkles > 0 then
		seq += 1
		local r = math.max(ext.X, ext.Z) * 0.6
		local s = FxKit.stream(centre, { tex = "sparkle_4pt", size = { 0.45, 0 }, life = { 0.8, 1.4 }, speed = { 0.3, 1 },
			light = 1, accel = { 0, 1.2, 0 }, shape = "Sphere", locked = false }, spec.sparkles, "aura:" .. seq, "reward",
			if p.prism then FxKit.prism else ColorSequence.new(light, main))
		-- emit from round the body, not the core
		s.emitter.Shape = Enum.ParticleEmitterShape.Sphere
		s.emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
		local _ = r
		a.sparkles = s
	end
	active[model] = a
	return a
end

local function camPos(): Vector3
	local cam = Workspace.CurrentCamera
	return if cam then cam.CFrame.Position else Vector3.zero
end

local function rerank()
	local form = FxKit.form()
	local cap = Cfg.caps.auras[form] or 5
	local beamCap = Cfg.caps.skyBeams[form] or 2
	if FxKit.low() then
		cap = math.max(1, math.floor(cap * Cfg.budget.lowScale))
		beamCap = math.max(1, math.floor(beamCap * Cfg.budget.lowScale))
	end
	local cp = camPos()
	local list = {}
	for model, rarity in tracked do
		if model.Parent and model:GetAttribute("Revealed") ~= true then
			local c = model.PrimaryPart or FxKit.centrePart(model)
			if c then
				table.insert(list, { model = model, rarity = rarity, d = (c.Position - cp).Magnitude, rank = FxRarity.rank(Cfg, rarity) })
			end
		else
			tracked[model] = nil
		end
	end
	-- rarer first within range, then nearer
	table.sort(list, function(x, y)
		if x.rank ~= y.rank then
			return x.rank > y.rank
		end
		return x.d < y.d
	end)
	local keep: { [Model]: boolean } = {}
	local beams = 0
	local n = 0
	for _, e in list do
		local spec = FxRarity.aura(Cfg, e.rarity)
		local wantsBeam = spec and spec.beam and e.d <= Cfg.beamRange and beams < beamCap
		if spec and (e.d <= Cfg.auraRange and n < cap or wantsBeam) then
			local a = active[e.model] or startAura(e.model, e.rarity)
			if a then
				keep[e.model] = true
				n += 1
				if wantsBeam then
					beams += 1
					if not a.beam then
						local p = FxRarity.profile(Cfg, e.rarity)
						local col = if p.prism then ColorSequence.new({
							ColorSequenceKeypoint.new(0, FxKit.c3(p.colours[2])),
							ColorSequenceKeypoint.new(0.5, FxKit.c3(p.colours[1])),
							ColorSequenceKeypoint.new(1, FxKit.c3(p.colours[3])),
						}) else ColorSequence.new(FxKit.c3(p.colours[2]))
						local base = a.centre.Position
						local k = a.spec.beamScale or 1
						a.beam = FxKit.beam(base, base + Vector3.new(0, Cfg.beam.height * k, 0), "fx_sky_beam", col,
							Cfg.beam.width * k, Cfg.beam.widthTop * k, 1)
						a.beam.beam.FaceCamera = true
						a.beam.beam.TextureSpeed = Cfg.beam.textureSpeed
					end
				elseif a.beam then
					FxKit.releaseBeam(a.beam)
					a.beam = nil
				end
				-- out of the ring range: keep only the beam
				local close = e.d <= Cfg.auraRange
				if a.ring then
					a.ring.Parent = if close then FxKit.folder() else nil
				end
				if a.sparkles then
					a.sparkles.setRate(if close then a.spec.sparkles else 0)
				end
			end
		end
	end
	for model, a in active do
		if not keep[model] then
			stopAura(a)
		end
	end
end

local function step(_dt: number, age: number): boolean
	for model, a in active do
		if not model.Parent then
			stopAura(a)
		else
			local c = a.centre
			local pos = c.Position
			if a.ring and a.decal and a.ring.Parent then
				local breathe = 0.5 + 0.5 * math.sin((age + a.phase) * math.pi * 2 / Cfg.ringPulse)
				a.ring.CFrame = CFrame.new(pos.X, pos.Y - a.half + 0.1, pos.Z)
				a.decal.Transparency = 1 - (1 - a.spec.ringAlpha) * (0.6 + 0.4 * breathe)
			end
			if a.beam then
				local k = a.spec.beamScale or 1
				a.beam.a.CFrame = CFrame.new(pos)
				a.beam.b.CFrame = CFrame.new(pos + Vector3.new(0, Cfg.beam.height * k, 0))
				local pulse = 0.5 + 0.5 * math.sin((age + a.phase) * math.pi * 2 / Cfg.beam.pulse)
				local alpha = 1 - Cfg.beam.alpha * math.min(1, 0.5 + 0.5 * k) * (0.7 + 0.3 * pulse)
				a.beam.beam.Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, alpha),
					NumberSequenceKeypoint.new(0.7, alpha + (1 - alpha) * 0.4),
					NumberSequenceKeypoint.new(1, 1),
				})
			end
		end
	end
	return true
end

local function watch(inst: Instance)
	if not inst:IsA("Model") then
		return
	end
	local model = inst :: Model
	local function read()
		local r = model:GetAttribute("Rarity")
		if type(r) == "string" and FxRarity.aura(Cfg, r) then
			tracked[model] = r
		else
			tracked[model] = nil
		end
	end
	read()
	model:GetAttributeChangedSignal("Rarity"):Connect(read)
	FxAura.watchFinish(model)
end

---------------------------------------------------------------- variants
-- Shiny (WetPaint), Gold (Prism), Aurora and Stormglass looks, per assets/creatures/pass4_variants.json:
-- an Attachment "VariantFX" at the body centre raised a quarter of the height, one sparkle emitter (a
-- budgeted standing load), one pulsing PointLight (capped per device), a Highlight tint only on follower
-- pets (the 31-Highlight limit), and for Gold and Stormglass a thin Neon glint that sweeps across the body.
-- Paused beyond Config.Fx.variantRange. Texture swaps (the baked Shiny and Gold atlases) are the pets
-- builder's job; this is the shimmer on top.

local RarityTables: any = nil
do
	local cfgFolder = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
	local mod = cfgFolder:FindFirstChild("RarityTables")
	if mod and mod:IsA("ModuleScript") then
		local ok, m = pcall(require, mod)
		if ok then
			RarityTables = m
		end
	end
end

type Variant = {
	model: Model,
	kind: string,
	spec: any,
	centre: BasePart,
	ext: Vector3,
	fx: Attachment,
	stream: any,
	rate: number,
	light: PointLight?,
	hl: Highlight?,
	sweep: Part?,
	offset: number,
	key: string,
	paused: boolean,
}

local variants: { [Model]: Variant } = {}
local highlights = 0
local lightCount = 0
local vseq = 0

local function isFollower(model: Model): boolean
	return model:GetAttribute("PetClone") == true or CollectionService:HasTag(model, "FollowerPet")
end

function FxAura.clearVariant(model: Model)
	local v = variants[model]
	if not v then
		return
	end
	variants[model] = nil
	if v.hl then
		highlights = math.max(0, highlights - 1)
		v.hl:Destroy()
	end
	if v.light then
		lightCount = math.max(0, lightCount - 1)
	end
	if v.sweep then
		v.sweep:Destroy()
	end
	v.stream.stop()
	task.delay(1.5, function()
		v.fx:Destroy()
	end)
end

-- Gives a model a variant look: "Shiny" | "Gold" | "Aurora" | "Stormglass", or a finish id (WetPaint, Prism).
-- Replaces an earlier variant on the same model. Returns a function that removes it.
function FxAura.applyVariant(model: Model, variant: string): () -> ()
	local kind = FxRarity.variantOf(Cfg, variant)
	FxAura.clearVariant(model)
	local centre = FxKit.centrePart(model)
	if not kind or not centre or not Cfg.variant[kind] then
		return function() end
	end
	local spec = Cfg.variant[kind]
	local ext = FxKit.extent(model)
	vseq += 1
	local fx = Instance.new("Attachment")
	fx.Name = "VariantFX"
	fx.Position = Vector3.new(0, ext.Y * 0.25, 0)
	fx.Parent = centre
	local power = FxRarity.variantPower(RarityTables and RarityTables.variants, Cfg.variantFinish[kind])
	local rate = FxRarity.variantRate(Cfg, kind, FxKit.form(), FxKit.low(), power)
	local colours = if spec.prism then FxKit.prism else spec.colours
	local stream = FxKit.stream(centre, { tex = "sparkle_4pt", size = { spec.size, 0 }, life = spec.life, speed = spec.speed,
		light = 1 }, rate, "variant:" .. vseq, "reward", colours)
	stream.emitter.Name = "VariantSparkles"
	stream.emitter.Shape = Enum.ParticleEmitterShape.Box
	stream.emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	local v: Variant = { model = model, kind = kind, spec = spec, centre = centre, ext = ext, fx = fx, stream = stream,
		rate = rate, offset = math.random() * 10, key = "variant:" .. vseq, paused = false }
	local lightCap = Cfg.variantLights[FxKit.form()] or 0
	if lightCount < lightCap and not FxKit.low() then
		lightCount += 1
		local l = Instance.new("PointLight")
		l.Name = "VariantGlow"
		l.Shadows = false
		l.Color = FxKit.c3(spec.light)
		l.Range = spec.lightRange
		l.Brightness = spec.lightMin
		l.Parent = fx
		v.light = l
	end
	if isFollower(model) and highlights < Cfg.caps.highlights then
		highlights += 1
		local hl = Instance.new("Highlight")
		hl.Name = "VariantTint"
		hl.DepthMode = Enum.HighlightDepthMode.Occluded
		hl.FillTransparency = spec.fill
		hl.OutlineTransparency = spec.outline
		hl.FillColor = FxKit.c3(spec.colour or spec.colours[2])
		hl.OutlineColor = FxKit.c3(spec.glint or 0xFFFFFF)
		hl.Adornee = model
		hl.Parent = model
		v.hl = hl
	end
	if spec.kind == "sheen" then
		local p = FxKit.quietPart("VariantGlint")
		p.Material = Enum.Material.Neon
		p.Color = Color3.new(1, 1, 1)
		p.Size = Vector3.new(0.15, math.max(0.5, ext.Y), 0.15)
		p.Parent = FxKit.folder()
		v.sweep = p
	end
	variants[model] = v
	return function()
		if variants[model] == v then
			FxAura.clearVariant(model)
		end
	end
end

local function stepVariants(_dt: number, age: number): boolean
	local cam = Workspace.CurrentCamera
	local cp = if cam then cam.CFrame.Position else Vector3.zero
	local low = FxKit.low()
	for model, v in variants do
		if not model.Parent or not v.centre.Parent then
			FxAura.clearVariant(model)
			continue
		end
		local spec = v.spec
		local far = (v.centre.Position - cp).Magnitude > Cfg.variantRange
		if far ~= v.paused then
			v.paused = far
			v.stream.setRate(if far then 0 else v.rate)
		end
		local t = age + v.offset
		if v.light then
			v.light.Enabled = not far
			v.light.Brightness = spec.lightMin + (spec.lightMax - spec.lightMin) * FxRarity.pulse(t, spec.pulseEvery, spec.pulseTime)
		end
		if v.hl and spec.hueSpeed then
			local h = FxRarity.hue(t, spec.hueSpeed, 0)
			v.hl.OutlineColor = Color3.fromHSV(h, 0.5, 1)
		end
		if v.sweep then
			local s = if far or low then nil else FxRarity.sweep(t, spec.sweepEvery, spec.sweepTime)
			if s then
				-- across the front of the body, left to right, tilted a little
				local cf = v.centre.CFrame
				local x = (s - 0.5) * v.ext.X
				v.sweep.CFrame = cf * CFrame.new(x, 0, -v.ext.Z * 0.5 - 0.05) * CFrame.Angles(0, 0, math.rad(-20))
				v.sweep.Transparency = 0.35 + 0.65 * (math.abs(s - 0.5) * 2) ^ 2
				if v.hl then
					v.hl.FillTransparency = spec.fill - (spec.fill - spec.fillPeak) * math.sin(s * math.pi)
				end
			else
				v.sweep.Transparency = 1
				if v.hl then
					v.hl.FillTransparency = spec.fill
				end
			end
		end
	end
	return true
end

-- Applies the variant look from the PetVariant or Finish attribute, and follows changes.
local watchedFinish: { [Model]: boolean } = {}
function FxAura.watchFinish(model: Model)
	if watchedFinish[model] then
		return
	end
	watchedFinish[model] = true
	local function read()
		local kind = FxRarity.modelVariant(Cfg, model:GetAttribute("PetVariant"), model:GetAttribute("Finish"))
		local cur = variants[model]
		if kind then
			if not cur or cur.kind ~= kind then
				FxAura.applyVariant(model, kind)
			end
		elseif cur then
			FxAura.clearVariant(model)
		end
	end
	read()
	model:GetAttributeChangedSignal("PetVariant"):Connect(read)
	model:GetAttributeChangedSignal("Finish"):Connect(read)
	model.AncestryChanged:Connect(function()
		if not model.Parent then
			watchedFinish[model] = nil
		end
	end)
end

-- Pen display copies (Workspace.PenCreatures.<userId>) get the variant shimmer too.
local function watchPens()
	local pens = Workspace:WaitForChild(World.Folders.PenCreatures, 60)
	if not pens then
		return
	end
	local function onModel(m: Instance)
		if m:IsA("Model") then
			FxAura.watchFinish(m)
		end
	end
	local function onPen(folder: Instance)
		if folder:IsA("Model") and folder.Name ~= "LocalPets" then
			onModel(folder) -- a model straight in PenCreatures
			return
		end
		for _, m in folder:GetChildren() do
			onModel(m)
		end
		folder.ChildAdded:Connect(onModel)
	end
	for _, f in pens:GetChildren() do
		onPen(f)
	end
	pens.ChildAdded:Connect(onPen)
end

function FxAura.start()
	local tag = World.Tags.LiveCreature
	for _, inst in CollectionService:GetTagged(tag) do
		watch(inst)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(watch)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(function(inst)
		if inst:IsA("Model") then
			tracked[inst] = nil
			local a = active[inst]
			if a then
				stopAura(a)
			end
		end
	end)
	FxKit.every(step)
	FxKit.every(stepVariants)
	task.spawn(watchPens)
	task.spawn(function()
		while true do
			local ok, err = pcall(rerank)
			if not ok then
				warn("Fx aura rerank: " .. tostring(err))
			end
			task.wait(Cfg.auraRefresh)
		end
	end)
end

return FxAura
