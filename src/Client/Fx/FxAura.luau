--!strict
-- Rarity auras on wild creatures, so rare ones read from afar (Rare up): a subtle breathing ground ring,
-- slow sparkles round the body, and for Mythic and Secret a light column to the sky. Nearest first, capped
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
						a.beam = FxKit.beam(base, base + Vector3.new(0, Cfg.beam.height, 0), "fx_sky_beam", col, Cfg.beam.width, Cfg.beam.widthTop, 1)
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
				a.beam.a.CFrame = CFrame.new(pos)
				a.beam.b.CFrame = CFrame.new(pos + Vector3.new(0, Cfg.beam.height, 0))
				local pulse = 0.5 + 0.5 * math.sin((age + a.phase) * math.pi * 2 / Cfg.beam.pulse)
				local alpha = 1 - Cfg.beam.alpha * (0.7 + 0.3 * pulse)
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
type Variant = {
	model: Model,
	kind: string,
	hl: Highlight?,
	stream: any?,
	sweep: Attachment?,
	sweepEmitter: ParticleEmitter?,
	half: number,
	centre: BasePart,
	offset: number,
	key: string,
}

local variants: { [Model]: Variant } = {}
local highlights = 0
local vseq = 0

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
	if v.stream then
		v.stream.stop()
	end
	if v.sweep then
		v.sweep:Destroy()
	end
end

-- Gives a model the Shiny shimmer (prismatic outline and sparkles) or the Gold shine (gold fill, a shine
-- sweep up the body every few seconds, gold glints). Replaces an earlier variant on the same model.
-- variant may also be a finish id (WetPaint, Prism). Returns a function that removes it.
function FxAura.applyVariant(model: Model, variant: string): () -> ()
	local kind = FxRarity.variantOf(Cfg, variant)
	FxAura.clearVariant(model)
	local centre = FxKit.centrePart(model)
	if not kind or not centre then
		return function() end
	end
	local spec = Cfg.variant[kind]
	local ext = FxKit.extent(model)
	vseq += 1
	local v: Variant = { model = model, kind = kind, half = ext.Y * 0.5, centre = centre, offset = math.random(), key = "variant:" .. vseq }
	if highlights < Cfg.caps.highlights then
		highlights += 1
		local hl = Instance.new("Highlight")
		hl.Name = "FxVariant"
		hl.DepthMode = Enum.HighlightDepthMode.Occluded
		hl.FillTransparency = spec.fill
		hl.OutlineTransparency = spec.outline
		if kind == "Gold" then
			hl.FillColor = FxKit.c3(spec.colour)
			hl.OutlineColor = FxKit.c3(spec.glint)
		end
		hl.Adornee = model
		hl.Parent = model
		v.hl = hl
	end
	local sparkSpec = if kind == "Shiny"
		then { tex = "sparkle_4pt", size = { spec.size, 0 }, life = spec.sparkleLife, speed = { 0.2, 0.8 }, light = 1, accel = { 0, 0.8, 0 } }
		else { tex = "sparkle_4pt", size = { spec.size, 0 }, life = spec.glintLife, speed = { 0, 0.3 }, light = 1 }
	local stream = FxKit.stream(centre, sparkSpec, if kind == "Shiny" then spec.sparkles else spec.glints, v.key, "reward",
		if kind == "Shiny" then FxKit.prism else { spec.glint, spec.colour })
	stream.emitter.Name = "FxVariantSparkles"
	stream.emitter.Shape = Enum.ParticleEmitterShape.Box
	v.stream = stream
	if kind == "Gold" then
		local a = Instance.new("Attachment")
		a.Name = "FxShineSweep"
		a.Parent = centre
		local se = Instance.new("ParticleEmitter")
		FxKit.apply(se, { tex = "fx_shine_band", size = { math.max(ext.X, ext.Z) * 0.9, math.max(ext.X, ext.Z) * 1.1 },
			alpha = { 0.55, 1 }, life = { 0.18, 0.22 }, speed = { 0, 0 }, light = 1, rot = { -20, -20 } }, spec.glint)
		se.Rate = 0
		se.Parent = a
		v.sweep = a
		v.sweepEmitter = se
	end
	variants[model] = v
	return function()
		if variants[model] == v then
			FxAura.clearVariant(model)
		end
	end
end

local function stepVariants(_dt: number, age: number): boolean
	for model, v in variants do
		if not model.Parent then
			FxAura.clearVariant(model)
		elseif v.kind == "Shiny" then
			if v.hl then
				local h = FxRarity.hue(age, Cfg.variant.Shiny.hueSpeed, v.offset)
				v.hl.OutlineColor = Color3.fromHSV(h, 0.55, 1)
				v.hl.FillColor = Color3.fromHSV((h + 0.33) % 1, 0.35, 1)
			end
		else
			local g = Cfg.variant.Gold
			local s = FxRarity.sweep(age + v.offset * g.sweepEvery, g.sweepEvery, g.sweepTime)
			if v.hl then
				local peak = if s then math.sin(s * math.pi) else 0
				v.hl.FillTransparency = g.fill - (g.fill - g.fillPeak) * peak
			end
			if v.sweep and v.sweepEmitter then
				if s and not FxKit.low() then
					v.sweep.Position = Vector3.new(0, -v.half + s * v.half * 2, 0)
					v.sweepEmitter:Emit(1)
				end
			end
		end
	end
	return true
end

-- Applies the variant look whenever a model carries a Finish attribute of WetPaint or Prism.
function FxAura.watchFinish(model: Model)
	local function read()
		local f = model:GetAttribute("Finish")
		if FxRarity.variantOf(Cfg, f) then
			FxAura.applyVariant(model, f :: string)
		else
			FxAura.clearVariant(model)
		end
	end
	read()
	model:GetAttributeChangedSignal("Finish"):Connect(read)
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
