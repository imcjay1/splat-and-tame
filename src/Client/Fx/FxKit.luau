--!strict
-- Runtime toolkit for the pass-4 FX layer: the client-only folder, the shared budget, pooled rigs (burst
-- emitters, ground rings, orbs, beams, lights, coin billboards), emitter specs from Config.Fx tables, and one
-- frame loop for everything that animates. Every effect module builds on this; none makes its own loop.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Cfg = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Fx")) :: any
local FxBudget = require(script.Parent.FxBudget)
local FxPool = require(script.Parent.FxPool)
local FxQuality = require(script.Parent.FxQuality)

-- Settings (Low effects, reduced motion, device form) come from the blaster's reader, read-only.
local FxSettings = require(script.Parent.Parent:WaitForChild("Blaster"):WaitForChild("FxSettings")) :: any

local FxKit = {}
FxKit.cfg = Cfg

local budget = FxBudget.new(Cfg.budget, "desktop", false)
FxKit.budget = budget

---------------------------------------------------------------- settings
function FxKit.low(): boolean
	local ok, v = pcall(FxSettings.low)
	return ok and v == true
end

-- Reduced motion: the blaster's reader (saved setting and Roblox's own flag) or the UI's Motion.isReduced (the
-- ui9/devices Settings toggle sets it at once, before the saved setting comes back). Motion is required lazily so
-- the FX layer never loads the UI at start.
local Motion: any = nil
local motionTried = false
function FxKit.reduced(): boolean
	local ok, v = pcall(FxSettings.reduced)
	if ok and v == true then
		return true
	end
	if not motionTried then
		motionTried = true
		local ui = script.Parent.Parent:FindFirstChild("UI")
		local mod = ui and ui:FindFirstChild("Motion")
		if mod and mod:IsA("ModuleScript") then
			local ok2, m = pcall(require, mod)
			if ok2 then
				Motion = m
			end
		end
	end
	if Motion then
		local ok3, r = pcall(Motion.isReduced)
		return ok3 and r == true
	end
	return false
end

-- The player's manual Roblox graphics quality (1..10), or nil for Automatic; re-read at most every 2 s.
local qualityAt = -10
local qualityLevel: number? = nil
local function savedQuality(): number?
	local now = os.clock()
	if now - qualityAt > 2 then
		qualityAt = now
		local ok, v = pcall(function()
			return (UserSettings():GetService("UserGameSettings") :: any).SavedQualityLevel
		end)
		qualityLevel = if ok and typeof(v) == "EnumItem" then FxQuality.levelOf(v.Name) else nil
	end
	return qualityLevel
end

-- Effect tier: the device form ("phone" | "tablet" | "desktop") stepped down by a low manual graphics quality
-- (FxQuality). Every cap in Config.Fx is keyed by this.
function FxKit.form(): string
	local ok, v = pcall(FxSettings.form)
	local form = if ok and type(v) == "string" then v else "phone"
	return FxQuality.tier(form, savedQuality(), Cfg.quality)
end

-- A per-tier count from a { desktop, tablet, phone, low? } table for this device and the Low effects setting.
function FxKit.pick(t: any): number
	return FxQuality.pick(t, FxKit.form(), FxKit.low())
end

function FxKit.refreshDevice()
	budget:setDevice(FxKit.form(), FxKit.low())
end

-- Count after the Low-effects scale for this priority (at least 1 when the base is above 0).
function FxKit.scaled(n: number, priority: string): number
	if n <= 0 then
		return 0
	end
	return math.max(1, math.floor(n * budget:scaleFor(priority) + 0.5))
end

---------------------------------------------------------------- colours and sequences
function FxKit.c3(hex: number): Color3
	return Color3.fromRGB(bit32.extract(hex, 16, 8), bit32.extract(hex, 8, 8), bit32.extract(hex, 0, 8))
end

function FxKit.seq(a: number, b: number): NumberSequence
	return NumberSequence.new({ NumberSequenceKeypoint.new(0, a), NumberSequenceKeypoint.new(1, b) })
end

function FxKit.colours(list: any): ColorSequence
	if typeof(list) == "ColorSequence" then
		return list
	elseif typeof(list) == "Color3" then
		return ColorSequence.new(list)
	elseif type(list) == "number" then
		return ColorSequence.new(FxKit.c3(list))
	end
	-- a list may mix 0xRRGGBB numbers and Color3 values
	local function one(v: any): Color3
		return if typeof(v) == "Color3" then v else FxKit.c3(v)
	end
	local n = #list
	if n == 1 then
		return ColorSequence.new(one(list[1]))
	end
	local kps = {}
	for i, v in list do
		table.insert(kps, ColorSequenceKeypoint.new((i - 1) / (n - 1), one(v)))
	end
	return ColorSequence.new(kps)
end

-- Rainbow over a particle's life (Shiny, Mythic swirl).
FxKit.prism = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 120, 200)),
	ColorSequenceKeypoint.new(0.25, Color3.fromRGB(255, 230, 120)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(130, 255, 190)),
	ColorSequenceKeypoint.new(0.75, Color3.fromRGB(120, 200, 255)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(200, 140, 255)),
})

function FxKit.texture(key: string?): string
	if not key then
		return ""
	end
	local id = Cfg.textures[key]
	if id == nil or id == "" then
		local fb = Cfg.fallback[key]
		id = if fb then Cfg.textures[fb] else ""
	end
	return id or ""
end

---------------------------------------------------------------- folder
local folder: Folder? = nil
function FxKit.folder(): Folder
	if folder and folder.Parent then
		return folder
	end
	local f = Instance.new("Folder")
	f.Name = "ClientFx" -- client-only: made here, never replicated
	f.Parent = Workspace
	folder = f
	return f
end

local function quietPart(name: string): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Transparency = 1
	p.Size = Vector3.one * 0.2
	p.Locked = true
	return p
end
FxKit.quietPart = quietPart

---------------------------------------------------------------- emitter specs
-- Writes a Config.Fx emitter spec onto an emitter. colour overrides spec.colour.
function FxKit.apply(e: ParticleEmitter, spec: any, colour: any?)
	e.Texture = FxKit.texture(spec.tex)
	local col = colour or spec.colour or 0xFFFFFF
	e.Color = FxKit.colours(col)
	local size = spec.size or { 0.5, 0 }
	e.Size = if type(size) == "number" then NumberSequence.new(size) else FxKit.seq(size[1], size[2])
	local alpha = spec.alpha or { 0, 1 }
	e.Transparency = FxKit.seq(alpha[1], alpha[2])
	local life = spec.life or { 0.5, 1 }
	e.Lifetime = NumberRange.new(life[1], life[2])
	local speed = spec.speed or { 0, 0 }
	e.Speed = NumberRange.new(speed[1], speed[2])
	local spread = spec.spread or 180
	e.SpreadAngle = Vector2.new(spread, spread)
	local accel = spec.accel or { 0, 0, 0 }
	e.Acceleration = Vector3.new(accel[1], accel[2], accel[3])
	e.Drag = spec.drag or 0
	e.LightEmission = spec.light or 0
	e.LightInfluence = if (spec.light or 0) > 0 then 0 else 1
	local rot = spec.rot or { 0, 360 }
	e.Rotation = NumberRange.new(rot[1], rot[2])
	local rs = spec.rotSpeed or { 0, 0 }
	e.RotSpeed = NumberRange.new(rs[1], rs[2])
	e.ZOffset = spec.zOffset or 0
	e.LockedToPart = spec.locked == true
	e.Orientation = if spec.orient == "VelocityParallel" then Enum.ParticleOrientation.VelocityParallel else Enum.ParticleOrientation.FacingCamera
	e.Squash = NumberSequence.new(spec.squash or 0)
	e.ShapeInOut = if spec.inward then Enum.ParticleEmitterShapeInOut.Inward else Enum.ParticleEmitterShapeInOut.Outward
	e.ShapeStyle = if spec.surface then Enum.ParticleEmitterShapeStyle.Surface else Enum.ParticleEmitterShapeStyle.Volume
	e.Shape = if spec.shape == "Sphere" then Enum.ParticleEmitterShape.Sphere
		elseif spec.shape == "Box" then Enum.ParticleEmitterShape.Box
		elseif spec.shape == "Disc" then Enum.ParticleEmitterShape.Disc
		else Enum.ParticleEmitterShape.Box
	e.EmissionDirection = if spec.up then Enum.NormalId.Top else Enum.NormalId.Top
	e.TimeScale = 1
end

---------------------------------------------------------------- frame loop
type Task = (dt: number, age: number) -> boolean
local tasks: { { fn: Task, born: number } } = {}
local loop: RBXScriptConnection? = nil

-- Runs fn every frame with (dt, seconds since added) until it returns false.
function FxKit.every(fn: Task)
	table.insert(tasks, { fn = fn, born = os.clock() })
	if not loop then
		loop = RunService.RenderStepped:Connect(function(dt: number)
			local now = os.clock()
			local i = 1
			while i <= #tasks do
				local t = tasks[i]
				local ok, keep = pcall(t.fn, dt, now - t.born)
				if not ok then
					warn("Fx task failed: " .. tostring(keep))
				end
				if ok and keep then
					i += 1
				else
					tasks[i] = tasks[#tasks]
					tasks[#tasks] = nil
				end
			end
			if #tasks == 0 and loop then
				loop:Disconnect()
				loop = nil
			end
		end)
	end
end

---------------------------------------------------------------- burst rigs
type Rig = { part: Part, emitter: ParticleEmitter }

local rigs: any = FxPool.new(function(): Rig
	local p = quietPart("FxBurst")
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	e.Parent = p
	p.Parent = FxKit.folder()
	return { part = p, emitter = e }
end, function(r: Rig)
	r.emitter.Enabled = false
	r.emitter.Rate = 0
	r.emitter:Clear()
	r.part.CFrame = CFrame.new(0, -10000, 0)
end, function(r: Rig)
	r.part:Destroy()
end, Cfg.pools.burst)

-- Emits `count` particles of `spec` at pos (budgeted). opts: colour, priority (default "tame"), radius
-- (emit from a sphere of this radius), box (a Vector3: emit from that box, downwards), cframe (orientation of the
-- emission), scale (count multiplier).
-- A colour list with perParticle = true splits the count across the colours so each particle has one.
-- Returns how many particles were emitted.
function FxKit.burst(pos: Vector3, spec: any, count: number, opts: any?): number
	local o = opts or {}
	local priority = o.priority or "tame"
	local n = FxKit.scaled(count * (o.scale or 1), priority)
	local life = (spec.life and spec.life[2]) or 1
	local granted = budget:request(priority, n, life, os.clock())
	if granted <= 0 then
		return 0
	end
	local colours = o.colour or spec.colour
	local groups: { any } = { colours }
	if (o.perParticle or spec.perParticle) and type(colours) == "table" and #colours > 1 then
		groups = {}
		for _, c in colours do
			table.insert(groups, c)
		end
	end
	local per = math.max(1, math.floor(granted / #groups))
	local emitted = 0
	for gi, col in groups do
		local n2 = if gi == #groups then granted - emitted else per
		if n2 > 0 then
			local rig = rigs:acquire()
			local r = o.radius or spec.radius
			local box: Vector3? = o.box
			rig.part.Size = if box then box elseif r then Vector3.one * (r * 2) else Vector3.one * 0.2
			rig.part.CFrame = if o.cframe then o.cframe else CFrame.new(pos)
			FxKit.apply(rig.emitter, spec, col)
			if box then
				-- emit from the whole box (falling confetti over a gateway), drifting down from its bottom face
				rig.emitter.Shape = Enum.ParticleEmitterShape.Box
				rig.emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
				rig.emitter.EmissionDirection = Enum.NormalId.Bottom
			elseif r then
				rig.emitter.Shape = Enum.ParticleEmitterShape.Sphere
			end
			rig.emitter:Emit(n2)
			emitted += n2
			task.delay(life + 0.15, function()
				rigs:release(rig)
			end)
		end
	end
	return emitted
end

local streams: { [any]: boolean } = {}

-- Re-reads the device and Low effects, then re-rates every live stream (the budget may have squeezed or
-- freed room since). Fx calls this a few times a second.
function FxKit.refreshAll()
	FxKit.refreshDevice()
	budget:tick(os.clock())
	budget:rebalance()
	for h in streams do
		h.refresh()
	end
end

-- A continuous emitter at a part or attachment, rated by the budget as a standing load under `key`.
-- Returns the emitter and a stop function. setRate(r) changes the asked rate later.
function FxKit.stream(parent: Instance, spec: any, rate: number, key: string, priority: string, colour: any?)
	local e = Instance.new("ParticleEmitter")
	FxKit.apply(e, spec, colour)
	e.Rate = 0
	e.Parent = parent
	local life = ((spec.life and spec.life[1] or 1) + (spec.life and spec.life[2] or 1)) * 0.5
	local asked = rate
	local function refresh()
		local want = FxKit.scaled(asked, priority) * life
		local s = budget:setStanding(key, priority, want)
		e.Rate = if want > 0 then FxKit.scaled(asked, priority) * s else 0
	end
	refresh()
	local handle = {}
	handle.emitter = e
	streams[handle] = true
	function handle.setRate(r: number)
		asked = r
		refresh()
	end
	handle.refresh = refresh
	function handle.stop()
		streams[handle] = nil
		budget:release(key)
		e.Enabled = false
		local lifeMax = (spec.life and spec.life[2]) or 1
		task.delay(lifeMax, function()
			e:Destroy()
		end)
	end
	return handle
end

---------------------------------------------------------------- ground rings
type Ring = { part: Part, decal: Decal }
local rings: any = FxPool.new(function(): Ring
	local p = quietPart("FxRing")
	p.Size = Vector3.new(1, 0.05, 1)
	local d = Instance.new("Decal")
	d.Face = Enum.NormalId.Top
	d.Texture = FxKit.texture("vfx_ring")
	d.Parent = p
	p.Parent = FxKit.folder()
	return { part = p, decal = d }
end, function(r: Ring)
	r.decal.Transparency = 1
	r.part.CFrame = CFrame.new(0, -10000, 0)
end, function(r: Ring)
	r.part:Destroy()
end, Cfg.pools.ring)

-- An expanding flat ring at pos: size from..to over dur, fading out. cf overrides the flat orientation
-- (for a vertical shock ring). Rings are cheap but still pooled.
function FxKit.ring(pos: Vector3, colour: Color3, from: number, to: number, dur: number, cf: CFrame?, alpha0: number?)
	local r = rings:acquire()
	r.decal.Color3 = colour
	local base = cf or CFrame.new(pos)
	local a0 = alpha0 or 0.1
	FxKit.every(function(_dt, age)
		local a = math.clamp(age / dur, 0, 1)
		local e = 1 - (1 - a) ^ 3
		local s = from + (to - from) * e
		r.part.Size = Vector3.new(s, 0.05, s)
		r.part.CFrame = base
		r.decal.Transparency = a0 + (1 - a0) * a * a
		if a >= 1 then
			rings:release(r)
			return false
		end
		return true
	end)
end

---------------------------------------------------------------- orbs (pet shots, fuse orbs, swirl heads)
export type Orb = { part: Part, a0: Attachment, a1: Attachment, trail: Trail, light: PointLight }
local orbs: any = FxPool.new(function(): Orb
	local p = quietPart("FxOrb")
	p.Shape = Enum.PartType.Ball
	p.Material = Enum.Material.Neon
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 0.25, 0)
	a0.Parent = p
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -0.25, 0)
	a1.Parent = p
	local tr = Instance.new("Trail")
	tr.Attachment0 = a0
	tr.Attachment1 = a1
	tr.FaceCamera = true
	tr.LightEmission = 0.6
	tr.Enabled = false
	tr.Parent = p
	local l = Instance.new("PointLight")
	l.Enabled = false
	l.Shadows = false
	l.Parent = p
	p.Parent = FxKit.folder()
	return { part = p, a0 = a0, a1 = a1, trail = tr, light = l }
end, function(o: Orb)
	o.trail.Enabled = false
	o.trail:Clear()
	o.light.Enabled = false
	o.part.Transparency = 1
	o.part.CFrame = CFrame.new(0, -10000, 0)
end, function(o: Orb)
	o.part:Destroy()
end, Cfg.pools.orb)

local lightsOn = 0

-- A glowing orb with a trail. width: trail width in studs; light: brightness (0 none; capped per device).
function FxKit.orb(pos: Vector3, size: number, colour: Color3, colour2: Color3?, width: number, trailLife: number, light: number?): Orb
	local o = orbs:acquire()
	o.part.Size = Vector3.one * size
	o.part.Color = colour
	o.part.Transparency = 0
	o.part.CFrame = CFrame.new(pos)
	o.a0.Position = Vector3.new(0, width * 0.5, 0)
	o.a1.Position = Vector3.new(0, -width * 0.5, 0)
	o.trail.Color = ColorSequence.new(colour2 or colour, colour)
	o.trail.Transparency = FxKit.seq(0.1, 1)
	o.trail.WidthScale = FxKit.seq(1, 0)
	o.trail.Lifetime = trailLife
	o.trail.Enabled = not FxKit.low() or trailLife <= 0.2
	local cap = Cfg.caps.lights[FxKit.form()] or 0
	if light and light > 0 and lightsOn < cap and not FxKit.low() then
		lightsOn += 1
		o.light.Color = colour
		o.light.Brightness = light
		o.light.Range = 8 + light * 2
		o.light.Enabled = true
	end
	return o
end

function FxKit.releaseOrb(o: Orb)
	if o.light.Enabled then
		lightsOn = math.max(0, lightsOn - 1)
	end
	o.trail.Enabled = false
	o.part.Transparency = 1
	-- let the trail fade before the orb goes back to the pool
	task.delay(o.trail.Lifetime + 0.05, function()
		orbs:release(o)
	end)
end

-- A one-off point flash (fuse, level-up, rare flare, gate). Skipped on phones, Low effects and reduced motion
-- (pass 9: reduced motion means fewer flashes, so none of these light pops at all).
function FxKit.flash(pos: Vector3, colour: Color3, brightness: number, range: number, dur: number)
	local cap = Cfg.caps.lights[FxKit.form()] or 0
	if cap <= 0 or FxKit.low() or FxKit.reduced() or lightsOn >= cap then
		return
	end
	lightsOn += 1
	local p = quietPart("FxFlash")
	p.CFrame = CFrame.new(pos)
	local l = Instance.new("PointLight")
	l.Color = colour
	l.Range = range
	l.Shadows = false
	l.Parent = p
	p.Parent = FxKit.folder()
	local peak = brightness
	FxKit.every(function(_dt, age)
		local a = age / dur
		l.Brightness = peak * math.max(0, 1 - a) ^ 2
		if a >= 1 then
			lightsOn = math.max(0, lightsOn - 1)
			p:Destroy()
			return false
		end
		return true
	end)
end

---------------------------------------------------------------- beams (pillars, sky beams, bolts)
export type BeamRig = { a: Part, b: Part, a0: Attachment, a1: Attachment, beam: Beam }
local beams: any = FxPool.new(function(): BeamRig
	local pa, pb = quietPart("FxBeamA"), quietPart("FxBeamB")
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Parent = pa
	a1.Parent = pb
	local bm = Instance.new("Beam")
	bm.Attachment0 = a0
	bm.Attachment1 = a1
	bm.FaceCamera = true
	bm.Segments = 1
	bm.Enabled = false
	bm.Parent = pa
	pa.Parent = FxKit.folder()
	pb.Parent = FxKit.folder()
	return { a = pa, b = pb, a0 = a0, a1 = a1, beam = bm }
end, function(r: BeamRig)
	r.beam.Enabled = false
	r.a.CFrame = CFrame.new(0, -10000, 0)
	r.b.CFrame = CFrame.new(0, -10000, 0)
end, function(r: BeamRig)
	r.a:Destroy()
	r.b:Destroy()
end, Cfg.pools.beam)

function FxKit.beam(from: Vector3, to: Vector3, tex: string?, colour: ColorSequence, w0: number, w1: number, light: number): BeamRig
	local r = beams:acquire()
	r.a.CFrame = CFrame.new(from)
	r.b.CFrame = CFrame.new(to)
	r.beam.Texture = FxKit.texture(tex)
	r.beam.TextureMode = Enum.TextureMode.Stretch
	r.beam.TextureSpeed = 0
	r.beam.Color = colour
	r.beam.Width0 = w0
	r.beam.Width1 = w1
	r.beam.LightEmission = light
	r.beam.LightInfluence = 0
	r.beam.Transparency = NumberSequence.new(0.2)
	r.beam.Enabled = true
	return r
end

function FxKit.releaseBeam(r: BeamRig)
	beams:release(r)
end

---------------------------------------------------------------- coin billboards
export type Coin = { part: Part, gui: BillboardGui, image: ImageLabel }
local coins: any = FxPool.new(function(): Coin
	local p = quietPart("FxCoin")
	local g = Instance.new("BillboardGui")
	g.LightInfluence = 0
	g.AlwaysOnTop = false
	g.Size = UDim2.fromScale(Cfg.coins.size, Cfg.coins.size)
	g.Enabled = false
	g.Parent = p
	local img = Instance.new("ImageLabel")
	img.BackgroundTransparency = 1
	img.Size = UDim2.fromScale(1, 1)
	img.Image = FxKit.texture("coin")
	img.Parent = g
	p.Parent = FxKit.folder()
	return { part = p, gui = g, image = img }
end, function(c: Coin)
	c.gui.Enabled = false
	c.part.CFrame = CFrame.new(0, -10000, 0)
end, function(c: Coin)
	c.part:Destroy()
end, Cfg.pools.coin)

function FxKit.coin(pos: Vector3): Coin
	local c = coins:acquire()
	c.part.CFrame = CFrame.new(pos)
	c.gui.Size = UDim2.fromScale(Cfg.coins.size, Cfg.coins.size)
	c.image.ImageTransparency = 0
	c.image.Rotation = 0
	c.gui.Enabled = true
	return c
end

function FxKit.releaseCoin(c: Coin)
	coins:release(c)
end

---------------------------------------------------------------- helpers
-- Root part of the local character, or nil.
function FxKit.root(player: Player): BasePart?
	local ch = player.Character
	local r = ch and ch:FindFirstChild("HumanoidRootPart")
	return if r and r:IsA("BasePart") then r else nil
end

-- A model's most central BasePart: PrimaryPart, then "Root", then the biggest part.
function FxKit.centrePart(model: Model): BasePart?
	if model.PrimaryPart then
		return model.PrimaryPart
	end
	local r = model:FindFirstChild("Root")
	if r and r:IsA("BasePart") then
		return r
	end
	local best: BasePart? = nil
	local bestV = -1
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			local v = d.Size.X * d.Size.Y * d.Size.Z
			if v > bestV then
				best, bestV = d, v
			end
		end
	end
	return best
end

-- Bounding-box size of a model (falls back to 3 studs).
function FxKit.extent(model: Model): Vector3
	local ok, _cf, size = pcall(function()
		local cf, s = model:GetBoundingBox()
		return cf, s
	end)
	if ok and typeof(size) == "Vector3" then
		return size
	end
	return Vector3.one * 3
end

-- Everything ends here for live counts in DevChecks: budget live particles and pool use.
function FxKit.stats(): { [string]: number }
	return {
		live = budget:live(),
		cap = budget:cap(),
		rigs = rigs:inUse(),
		rings = rings:inUse(),
		orbs = orbs:inUse(),
		beams = beams:inUse(),
		coins = coins:inUse(),
		lights = lightsOn,
		tasks = #tasks,
	}
end

return FxKit
