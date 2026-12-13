--!strict
-- Client-only paint visuals: muzzle flash, projectile with trail, impact bursts and splats. Everything is
-- pooled and capped (spec 6.1 and 6.4); lowEffects shrinks counts and drops lights and trails. No gameplay
-- lives here.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World")) :: any
local FxAssets = require(script.Parent.FxAssets)
local FxSettings = require(script.Parent.FxSettings)
local Stickers = require(script.Parent.Stickers)
local VfxMath = require(script.Parent.VfxMath)
local FeelMath = require(script.Parent.FeelMath)
local Combat = require(Shared:WaitForChild("Config"):WaitForChild("Combat")) :: any

local Effects = {}

local BL = Combat.blaster -- projectile speed, travel cap and lob (the server waits the same travel time)
local MAX_ACTIVE = 40
local POOL_CAP = 40
local BURST_LIFE = 0.8

type Projectile = {
	part: Part,
	trail: Trail,
	from: Vector3,
	to: Vector3,
	dir: Vector3,
	right: Vector3,
	t0: number,
	dur: number,
	colour: Color3,
	hit: boolean,
	id: number,
	target: Model?, -- a predicted hit homes onto the creature as it moves
	dist: number,
	small: boolean,
	callbacks: { (Vector3?) -> () },
}
type Burst = {
	part: Part,
	star: ParticleEmitter,
	drops: ParticleEmitter,
	splat: ParticleEmitter,
	puff: ParticleEmitter,
	smoke: ParticleEmitter,
	sweat: ParticleEmitter,
	spark: ParticleEmitter,
	light: PointLight,
	t0: number,
	lightOffAt: number,
}

local folder: Folder
local projectiles: { Projectile } = {}
local projectilePool: { Projectile } = {}
local bursts: { Burst } = {}
local burstPool: { Burst } = {}
local started = false
local lightsLive = 0
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
local worldParams = RaycastParams.new()
worldParams.FilterType = Enum.RaycastFilterType.Exclude

local function colour3(hex: number): Color3
	return Color3.fromRGB(bit32.extract(hex, 16, 8), bit32.extract(hex, 8, 8), bit32.extract(hex, 0, 8))
end
Effects.colour3 = colour3

local function seq(a: number, b: number): NumberSequence
	return NumberSequence.new({ NumberSequenceKeypoint.new(0, a), NumberSequenceKeypoint.new(1, b) })
end

-------------------------------------------------------------------------------- pooled objects
local function newProjectile(): Projectile
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.one * 0.55
	p.Material = Enum.Material.Neon
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 0.22, 0)
	a0.Parent = p
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -0.22, 0)
	a1.Parent = p
	local tr = Instance.new("Trail")
	tr.Attachment0 = a0
	tr.Attachment1 = a1
	tr.Lifetime = 0.12
	tr.MinLength = 0.05
	tr.LightEmission = 0.4
	tr.FaceCamera = true
	tr.Transparency = seq(0.15, 1)
	tr.WidthScale = seq(1, 0)
	if FxAssets.vfx_paint_streak ~= "" then
		tr.Texture = FxAssets.vfx_paint_streak
	end
	tr.Parent = p
	return { part = p, trail = tr, from = Vector3.zero, to = Vector3.zero, dir = Vector3.zAxis, right = Vector3.xAxis, t0 = 0, dur = 0, colour = Color3.new(1, 1, 1), hit = false, id = 0, target = nil, dist = 0, small = false, callbacks = {} }
end

local function emitter(parent: Instance, tex: string): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	e.Rate = 0
	FxSettings.texture(e, tex)
	e.Parent = parent
	return e
end

local function newBurst(): Burst
	local p = Instance.new("Part")
	p.Transparency = 1
	p.Size = Vector3.one * 0.2
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false

	local star = emitter(p, FxAssets.vfx_muzzle_star)
	star.Lifetime = NumberRange.new(0.08)
	star.Speed = NumberRange.new(0)
	star.Size = seq(1.8, 0)
	star.LightEmission = 1
	star.Rotation = NumberRange.new(0, 360)
	star.ZOffset = 1

	local drops = emitter(p, FxAssets.vfx_paint_droplet)
	drops.Lifetime = NumberRange.new(0.2, 0.3)
	drops.Speed = NumberRange.new(10, 16)
	drops.SpreadAngle = Vector2.new(25, 25)
	drops.Acceleration = Vector3.new(0, -30, 0)
	drops.Size = seq(0.35, 0)
	drops.LightEmission = 0.5

	local splat = emitter(p, FxAssets.vfx_splat_burst)
	splat.Lifetime = NumberRange.new(0.3)
	splat.Speed = NumberRange.new(0)
	splat.Size = NumberSequence.new(2.2)
	splat.Transparency = seq(0, 0.2)
	if FxAssets.vfx_splat_burst ~= "" then
		splat.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
		splat.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
		splat.FlipbookFramerate = NumberRange.new(60)
	end

	-- the existing round puff
	local puff = emitter(p, "")
	puff.Lifetime = NumberRange.new(0.25, 0.5)
	puff.Speed = NumberRange.new(8, 18)
	puff.SpreadAngle = Vector2.new(180, 180)
	puff.Acceleration = Vector3.new(0, -25, 0)
	puff.Size = seq(0.7, 0)
	puff.LightEmission = 0.6

	-- flee puff: pale smoke
	local smoke = emitter(p, FxAssets.vfx_smoke_puff)
	smoke.Color = ColorSequence.new(colour3(0xF4F1FF))
	smoke.Lifetime = NumberRange.new(0.4, 0.6)
	smoke.Speed = NumberRange.new(4, 8)
	smoke.SpreadAngle = Vector2.new(180, 180)
	smoke.Drag = 4
	smoke.Rotation = NumberRange.new(0, 360)
	smoke.Size = seq(1.2, 2.4)
	smoke.Transparency = seq(0.3, 1)

	local sweat = emitter(p, FxAssets.vfx_sweat_drop)
	sweat.Lifetime = NumberRange.new(0.5)
	sweat.Speed = NumberRange.new(6)
	sweat.SpreadAngle = Vector2.new(45, 45)
	sweat.Acceleration = Vector3.new(0, -25, 0)
	sweat.Size = seq(0.5, 0.3)

	local spark = emitter(p, FxAssets.sparkle_4pt)
	spark.Lifetime = NumberRange.new(0.4, 0.7)
	spark.Speed = NumberRange.new(2, 7)
	spark.SpreadAngle = Vector2.new(180, 180)
	spark.Rotation = NumberRange.new(0, 360)
	spark.Size = seq(0.8, 0)
	spark.LightEmission = 1

	local light = Instance.new("PointLight")
	light.Brightness = 2
	light.Range = 7
	light.Shadows = false
	light.Enabled = false
	light.Parent = p

	return { part = p, star = star, drops = drops, splat = splat, puff = puff, smoke = smoke, sweat = sweat, spark = spark, light = light, t0 = 0, lightOffAt = 0 }
end

local function release(b: Burst)
	if b.light.Enabled then
		b.light.Enabled = false
		lightsLive = math.max(0, lightsLive - 1)
	end
	b.part.Parent = nil
	if #burstPool < POOL_CAP then
		table.insert(burstPool, b)
	else
		b.part:Destroy()
	end
end

local function acquireBurst(): Burst
	-- over the cap: recycle the oldest burst at once so emitters never pile up
	local cap = VfxMath.burstCap(FxSettings.form(), FxSettings.low())
	while #bursts >= cap do
		local idx = 1
		local oldest = math.huge
		for i, b in bursts do
			if b.t0 < oldest then
				idx, oldest = i, b.t0
			end
		end
		local old = table.remove(bursts, idx) :: Burst
		release(old)
	end
	local b = table.remove(burstPool) or newBurst()
	b.t0 = os.clock()
	b.part.Parent = folder
	table.insert(bursts, b)
	return b
end

-------------------------------------------------------------------------------- generic burst
export type EmitSpec = {
	pos: Vector3,
	colour: Color3,
	dir: Vector3?, -- emission direction (muzzle droplets)
	star: number?,
	drops: number?,
	dropSpeed: NumberRange?,
	dropSpread: number?,
	dropAccel: number?,
	splat: number?,
	puff: number?,
	smoke: number?,
	sweat: number?,
	spark: number?,
	sparkColour: Color3?,
	light: boolean?,
}

-- One call spawns one pooled burst with the requested counts (scaled down in lowEffects).
function Effects.emit(spec: EmitSpec)
	local low = FxSettings.low()
	local b = acquireBurst()
	local cf = if spec.dir then CFrame.lookAt(spec.pos, spec.pos + spec.dir) else CFrame.new(spec.pos)
	b.part.CFrame = cf
	local cs = ColorSequence.new(spec.colour)
	if spec.star and spec.star > 0 then
		local r, g, bl = VfxMath.muzzleColour(spec.colour.R, spec.colour.G, spec.colour.B)
		b.star.Color = ColorSequence.new(Color3.new(r, g, bl))
		b.star:Emit(1)
	end
	if spec.drops and spec.drops > 0 then
		b.drops.Color = cs
		b.drops.Speed = spec.dropSpeed or NumberRange.new(10, 16)
		b.drops.SpreadAngle = Vector2.new(spec.dropSpread or 25, spec.dropSpread or 25)
		b.drops.Acceleration = Vector3.new(0, spec.dropAccel or -30, 0)
		b.drops:Emit(VfxMath.count(spec.drops, low))
	end
	if spec.splat and spec.splat > 0 and FxAssets.vfx_splat_burst ~= "" then
		b.splat.Color = cs
		b.splat:Emit(1)
	end
	if spec.puff and spec.puff > 0 then
		b.puff.Color = cs
		b.puff:Emit(VfxMath.count(spec.puff, low))
	end
	if spec.smoke and spec.smoke > 0 then
		b.smoke:Emit(VfxMath.count(spec.smoke, low))
	end
	if spec.sweat and spec.sweat > 0 then
		b.sweat:Emit(VfxMath.count(spec.sweat, low))
	end
	if spec.spark and spec.spark > 0 then
		b.spark.Color = ColorSequence.new(spec.sparkColour or Color3.new(1, 1, 1))
		b.spark:Emit(VfxMath.count(spec.spark, low))
	end
	-- a short point light, desktop and tablet only, at most 2 at once
	if spec.light and VfxMath.allowLights(FxSettings.form(), low) and lightsLive < 2 then
		b.light.Color = spec.colour
		b.light.Enabled = true
		b.lightOffAt = b.t0 + 0.06
		lightsLive += 1
	end
end

-------------------------------------------------------------------------------- muzzle and shots
function Effects.muzzle(origin: Vector3, dir: Vector3, colourHex: number)
	Effects.emit({ pos = origin, colour = colour3(colourHex), dir = dir, star = 1, drops = 5, dropSpeed = NumberRange.new(10, 16), dropSpread = 25, dropAccel = -30, light = true })
end

local rng = Random.new()

local function trailsLive(): number
	local n = 0
	for _, p in projectiles do
		if p.trail.Enabled then
			n += 1
		end
	end
	return n
end

local nextId = 0
local targetPoint: (Model) -> Vector3? = function(m: Model)
	local pp = m.PrimaryPart
	return if pp then pp.Position else nil
end

-- Where a homing glob aims on a creature (BlasterController passes its aim-point function).
function Effects.setTargetResolver(fn: (Model) -> Vector3?)
	targetPoint = fn
end

-- Fired locally at once (prediction) and from ShotFx for other players. hit: the shot is expected to
-- paint a creature; target: that creature (the glob homes onto it); small: a pet's glob. Returns an id
-- for setMiss and onImpact (0 when the effect was skipped for budget).
function Effects.shoot(origin: Vector3, hitPos: Vector3, colourHex: number, hit: boolean?, target: Model?, small: boolean?): number
	if #projectiles >= MAX_ACTIVE then
		return 0
	end
	local proj = table.remove(projectilePool) or newProjectile()
	local colour = colour3(colourHex)
	local delta = hitPos - origin
	local dist = delta.Magnitude
	local dir = if dist > 1e-3 then delta / dist else Vector3.zAxis
	local right = dir:Cross(Vector3.yAxis)
	right = if right.Magnitude > 1e-3 then right.Unit else Vector3.xAxis
	proj.part.Color = colour
	proj.part.Position = origin
	proj.trail.Color = ColorSequence.new(colour, colour:Lerp(Color3.new(1, 1, 1), 0.4))
	proj.trail.Enabled = not FxSettings.low() and trailsLive() < VfxMath.maxTrails(FxSettings.form())
	proj.trail:Clear()
	proj.part.Parent = folder
	proj.from, proj.to, proj.dir, proj.right = origin, hitPos, dir, right
	proj.t0, proj.dur, proj.colour, proj.hit = os.clock(), FeelMath.travelTime(dist, BL.projectileSpeed, BL.maxTravelSeconds), colour, hit == true
	nextId += 1
	proj.id, proj.target, proj.dist, proj.small = nextId, if hit then target else nil, dist, small == true
	table.clear(proj.callbacks)
	proj.part.Size = Vector3.one * (if small then 0.35 else 0.55)
	table.insert(projectiles, proj)
	if not small then
		Effects.muzzle(origin, dir, colourHex)
	end
	return nextId
end

local function find(id: number): Projectile?
	for _, p in projectiles do
		if p.id == id then
			return p
		end
	end
	return nil
end

-- The server said this shot missed (dodged, or the creature was taken): stop homing and splat on the world.
function Effects.setMiss(id: number)
	local p = find(id)
	if p then
		p.hit = false
		p.target = nil
	end
end

-- fn(pos) runs when the glob lands (pos = where); straight away with nil if it already landed or was skipped.
function Effects.onImpact(id: number, fn: (Vector3?) -> ())
	local p = if id ~= 0 then find(id) else nil
	if p then
		table.insert(p.callbacks, fn)
	else
		task.spawn(fn, nil)
	end
end

-- Finds what the shot ended on. A creature part when `hit`, else the world surface.
local function impact(p: Projectile)
	local colour = p.colour
	local back = p.to - p.dir * 2.5
	if p.hit then
		local creatures = Workspace:FindFirstChild(World.Folders.Creatures)
		local hitPart: BasePart? = nil
		local pos, normal = p.to, -p.dir
		if creatures then
			rayParams.FilterDescendantsInstances = { creatures }
			local r = Workspace:Raycast(back, p.dir * 5, rayParams)
			if r then
				hitPart = r.Instance :: BasePart
				pos, normal = r.Position, r.Normal
			end
		end
		Effects.emit({ pos = pos, colour = colour, dir = normal, drops = 10, dropSpeed = NumberRange.new(8, 18), dropSpread = 80, dropAccel = -40, splat = 1, puff = 8 })
		if hitPart then
			local model = hitPart:FindFirstAncestorOfClass("Model")
			while model and model.Parent and model.Parent ~= creatures and model.Parent:IsA("Model") do
				model = model.Parent :: Model
			end
			Stickers.onCreature(hitPart, pos, normal, colour, model, rng:NextNumber())
		end
	else
		local char = Players.LocalPlayer.Character
		local ex: { Instance } = {}
		if char then
			table.insert(ex, char)
		end
		local live = Workspace:FindFirstChild(World.Folders.Creatures)
		if live then
			table.insert(ex, live)
		end
		local fx = Workspace:FindFirstChild("BlasterEffects")
		if fx then
			table.insert(ex, fx)
		end
		worldParams.FilterDescendantsInstances = ex
		local r = Workspace:Raycast(back, p.dir * 5, worldParams)
		if r then
			Effects.emit({ pos = r.Position, colour = colour, dir = r.Normal, drops = 6, dropSpeed = NumberRange.new(6, 12), dropSpread = 70, dropAccel = -40, puff = 5 })
			Stickers.onGround(r.Position, r.Normal, colour, rng:NextNumber())
		else
			Effects.emit({ pos = p.to, colour = colour, puff = 6 })
		end
	end
end

-- Blaster kick: the equipped Tool's Grip rotates -6 degrees and settles back over 0.1 s (local view only).
local kickTool: Tool? = nil
local kickBase = CFrame.identity
local kickAt = -1

function Effects.kick()
	if FxSettings.reduced() then
		return
	end
	local char = Players.LocalPlayer.Character
	local tool = char and char:FindFirstChildOfClass("Tool")
	if not tool then
		return
	end
	if kickTool ~= tool or kickAt < 0 then
		kickBase = tool.Grip
	end
	kickTool = tool
	kickAt = os.clock()
end

-- Celebration burst when no UI cinematic exists. rank is the rarity rank (1..7).
function Effects.pop(at: Vector3, colourHex: number, rank: number)
	Effects.emit({ pos = at, colour = colour3(colourHex), puff = 10 + rank * 8 })
end

-------------------------------------------------------------------------------- step
local function step()
	local now = os.clock()
	if kickAt >= 0 and kickTool then
		local tool = kickTool
		local deg = VfxMath.kickDegrees(now - kickAt)
		if deg == 0 and now - kickAt >= 0.1 then
			tool.Grip = kickBase
			kickAt = -1
		else
			tool.Grip = kickBase * CFrame.Angles(math.rad(deg), 0, 0)
		end
	end
	local i = 1
	while i <= #projectiles do
		local p = projectiles[i]
		local age = now - p.t0
		local a = age / p.dur
		local tgt = p.target
		if tgt then
			if tgt.Parent then
				local tp = targetPoint(tgt)
				if tp then
					p.to = tp
				end
			else
				p.target = nil
			end
		end
		if a >= 1 then
			local ok, err = pcall(impact, p)
			if not ok then
				warn("Effects.impact failed: " .. tostring(err))
			end
			for _, cb in p.callbacks do
				task.spawn(cb, p.to)
			end
			table.clear(p.callbacks)
			p.target = nil
			p.part.Parent = nil
			p.trail.Enabled = false
			if #projectilePool < POOL_CAP then
				table.insert(projectilePool, p)
			else
				p.part:Destroy()
			end
			projectiles[i] = projectiles[#projectiles]
			projectiles[#projectiles] = nil
		else
			-- the core wobbles sideways so the paint reads as liquid
			local w = if FxSettings.reduced() then 0 else VfxMath.projectileWobble(age)
			-- a gentle lob: the glob arcs up and drops onto the point it was aimed at
			local lift = FeelMath.arcOffset(a, p.dist, BL.arcPerStud, BL.arcMax)
			p.part.Position = p.from:Lerp(p.to, a) + p.right * w + Vector3.new(0, lift, 0)
			i += 1
		end
	end
	i = 1
	while i <= #bursts do
		local b = bursts[i]
		if b.light.Enabled and now >= b.lightOffAt then
			b.light.Enabled = false
			lightsLive = math.max(0, lightsLive - 1)
		end
		if now - b.t0 > BURST_LIFE then
			release(b)
			bursts[i] = bursts[#bursts]
			bursts[#bursts] = nil
		else
			i += 1
		end
	end
end

function Effects.start()
	if started then
		return
	end
	started = true
	folder = Instance.new("Folder")
	folder.Name = "BlasterEffects"
	folder.Parent = Workspace
	Stickers.start()
	RunService.RenderStepped:Connect(step)
end

return Effects
