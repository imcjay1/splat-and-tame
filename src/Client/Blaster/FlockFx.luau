--!strict
-- Golden Flock look, all client-side and cosmetic:
--   * every flock creature (CreatureAttributes.IsFlock) is tinted gold: SurfaceAppearance.Color is
--     multiplied towards warm (the texture stays), plus a soft gold Highlight, a gold trail, a coin-glint
--     emitter and, on desktop and tablet, a PointLight;
--   * everything is restored when the flock ends (FlockState leaves Active), the attribute clears or the
--     creature is tamed (tag removed);
--   * the sky gets a warm ColorCorrection while the flock is active, plus gold air motes round the camera;
--     a Secret sky takeover overrides the tint while it runs.
-- BrickColor does nothing here: the creatures use SurfaceAppearance with our atlas.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Contracts"):WaitForChild("Net")) :: any
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World")) :: any
local Effects = require(script.Parent.Effects)
local FxAssets = require(script.Parent.FxAssets)
local FxSettings = require(script.Parent.FxSettings)
local GoldMath = require(script.Parent.GoldMath)
local SkyTakeover = require(script.Parent.SkyTakeover)
local VfxMath = require(script.Parent.VfxMath)
local Sfx = require(script.Parent.Sfx)

local FlockFx = {}

local A = World.CreatureAttributes
local SKY_TINT = Color3.fromRGB(0xFF, 0xF1, 0xD0)
local SKY_FADE = 1.2

type Surface = { sa: SurfaceAppearance, original: Color3 }
type MeshTint = { part: MeshPart, original: Color3 }
type Gold = {
	model: Model,
	surfaces: { Surface },
	meshes: { MeshTint },
	highlight: Highlight?,
	trail: Trail?,
	sparkle: ParticleEmitter?,
	light: PointLight?,
	extras: { Instance },
	height: number,
}

local golds: { [Model]: Gold } = {}
local flockPhase: string? = nil -- nil until the first FlockState arrives
local started = false
local skyCC: ColorCorrectionEffect? = nil
local skyWeight = 0
local motes: { part: Part, emitter: ParticleEmitter }? = nil
local accumulator = 0

local function shouldGold(model: Model): boolean
	return model:GetAttribute(A.IsFlock) == true and (flockPhase == nil or flockPhase == "Active")
end

local function tintColour(c: Color3, strength: number): Color3
	local r, g, b = GoldMath.tint(c.R, c.G, c.B, strength)
	return Color3.new(r, g, b)
end

-------------------------------------------------------------------------------- per creature
local function buildExtras(g: Gold, root: BasePart, centre: number)
	local a0 = Instance.new("Attachment")
	a0.Name = "FlockTrailTop"
	a0.Position = Vector3.new(0, centre + 0.8, 0)
	a0.Parent = root
	local a1 = Instance.new("Attachment")
	a1.Name = "FlockTrailBottom"
	a1.Position = Vector3.new(0, centre - 0.8, 0)
	a1.Parent = root
	table.insert(g.extras, a0)
	table.insert(g.extras, a1)

	local trail = Instance.new("Trail")
	trail.Name = "FlockTrail"
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = 0.5
	trail.MinLength = 0.1
	trail.LightEmission = 0.8
	trail.FaceCamera = true
	trail.Color = ColorSequence.new(Color3.fromRGB(0xFF, 0xF3, 0xB0), Color3.fromRGB(0xFF, 0xB3, 0x1A))
	trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	trail.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 0) })
	trail.Enabled = not FxSettings.low()
	trail.Parent = root
	g.trail = trail

	-- coin-glint sparkles
	local ap = Instance.new("Attachment")
	ap.Name = "FlockGlintPoint"
	ap.Position = Vector3.new(0, centre, 0)
	ap.Parent = root
	table.insert(g.extras, ap)
	local e = Instance.new("ParticleEmitter")
	e.Name = "FlockGlint"
	FxSettings.texture(e, FxAssets.sparkle_4pt)
	e.Color = ColorSequence.new(Color3.fromRGB(0xFF, 0xE0, 0x6A))
	e.LightEmission = 1
	e.Lifetime = NumberRange.new(0.5, 0.7)
	e.Speed = NumberRange.new(0.5, 2)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Rotation = NumberRange.new(0, 360)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 0) })
	e.Rate = GoldMath.sparkleRate(g.height, FxSettings.low())
	e.Parent = ap
	g.sparkle = e
end

local function apply(model: Model)
	if golds[model] or not model.Parent then
		return
	end
	local root = model.PrimaryPart
	if not root then
		return
	end
	local ok, cf, size = pcall(function()
		local c, s = model:GetBoundingBox()
		return c, s
	end)
	local centre = 1.5
	local height = 3
	if ok then
		centre = cf.Position.Y - model:GetPivot().Position.Y
		height = size.Y
		-- attachments sit on the root, so measure from the root, not the pivot
		centre = cf.Position.Y - root.Position.Y
	end
	local g: Gold = { model = model, surfaces = {}, meshes = {}, extras = {}, height = height }
	golds[model] = g

	for _, d in model:GetDescendants() do
		if d:IsA("SurfaceAppearance") then
			local original = d.Color
			table.insert(g.surfaces, { sa = d, original = original })
			d.Color = tintColour(original, 1)
		elseif d:IsA("MeshPart") and d:FindFirstChildOfClass("SurfaceAppearance") == nil then
			-- no SurfaceAppearance: MeshPart.Color multiplies TextureID, so tint it the same way
			table.insert(g.meshes, { part = d, original = d.Color })
			d.Color = tintColour(d.Color, 1)
		end
	end
	buildExtras(g, root, centre)
end

local function restore(model: Model)
	local g = golds[model]
	if not g then
		return
	end
	golds[model] = nil
	for _, s in g.surfaces do
		if s.sa.Parent then
			s.sa.Color = s.original
		end
	end
	for _, m in g.meshes do
		if m.part.Parent then
			m.part.Color = m.original
		end
	end
	if g.highlight then
		g.highlight:Destroy()
	end
	if g.trail then
		g.trail:Destroy()
	end
	if g.sparkle then
		g.sparkle:Destroy()
	end
	if g.light then
		g.light:Destroy()
	end
	for _, x in g.extras do
		x:Destroy()
	end
end

local function consider(model: Instance)
	if not model:IsA("Model") then
		return
	end
	if shouldGold(model) then
		if model.PrimaryPart then
			apply(model)
		else
			-- the root replicates a moment after the model
			task.spawn(function()
				for _ = 1, 25 do
					if not model.Parent or not shouldGold(model) then
						return
					end
					if model.PrimaryPart then
						apply(model)
						return
					end
					task.wait(0.2)
				end
			end)
		end
	else
		restore(model)
	end
end

local function watch(inst: Instance)
	if not inst:IsA("Model") then
		return
	end
	inst:GetAttributeChangedSignal(A.IsFlock):Connect(function()
		consider(inst)
	end)
	consider(inst)
end

-------------------------------------------------------------------------------- highlights, lights (nearest first)
local function slowPass()
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	local low = FxSettings.low()
	local lights = VfxMath.allowLights(FxSettings.form(), low)
	local camPos = cam.CFrame.Position
	local cands: { GoldMath.Cand } = {}
	local byId: { [string]: Gold } = {}
	local n = 0
	for model, g in golds do
		if not model.Parent or not shouldGold(model) then
			restore(model)
		else
			local root = model.PrimaryPart
			if root then
				n += 1
				local id = "g" .. n
				byId[id] = g
				table.insert(cands, { id = id, dist = (root.Position - camPos).Magnitude })
			end
			if g.trail and g.trail.Enabled == low then
				g.trail.Enabled = not low
			end
			if g.sparkle then
				g.sparkle.Rate = GoldMath.sparkleRate(g.height, low)
			end
		end
	end
	local picked = GoldMath.pickHighlights(cands, GoldMath.MAX_HIGHLIGHTS)
	for id, g in byId do
		if picked[id] then
			if not g.highlight then
				local h = Instance.new("Highlight")
				h.Name = "FlockGold"
				h.FillColor = Effects.colour3(GoldMath.HIGHLIGHT_FILL)
				h.FillTransparency = GoldMath.FILL_TRANSPARENCY
				h.OutlineColor = Effects.colour3(GoldMath.HIGHLIGHT_OUTLINE)
				h.OutlineTransparency = 0
				h.DepthMode = Enum.HighlightDepthMode.Occluded
				h.Adornee = g.model
				h.Parent = g.model
				g.highlight = h
			end
		elseif g.highlight then
			g.highlight:Destroy()
			g.highlight = nil
		end
		local root = g.model.PrimaryPart
		if lights and picked[id] and root and not g.light then
			local l = Instance.new("PointLight")
			l.Name = "FlockLight"
			l.Color = Effects.colour3(GoldMath.HIGHLIGHT_FILL)
			l.Brightness = 1.2
			l.Range = 10
			l.Shadows = false
			l.Parent = root
			g.light = l
		elseif g.light and not (lights and picked[id]) then
			g.light:Destroy()
			g.light = nil
		end
	end
end

-------------------------------------------------------------------------------- sky tint and air motes
local function ensureSky()
	if skyCC and skyCC.Parent then
		return skyCC :: ColorCorrectionEffect
	end
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "SplatFlockTint"
	cc.Parent = Lighting
	skyCC = cc
	return cc
end

local function ensureMotes()
	if motes and motes.part.Parent then
		return motes :: any
	end
	local part = Instance.new("Part")
	part.Name = "FlockMotes"
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Transparency = 1
	part.Size = Vector3.new(40, 20, 40)
	local e = Instance.new("ParticleEmitter")
	FxSettings.texture(e, FxAssets.glow_soft)
	e.Color = ColorSequence.new(Color3.fromRGB(0xFF, 0xD5, 0x4A))
	e.LightEmission = 0.8
	e.Lifetime = NumberRange.new(2.5, 3.5)
	e.Speed = NumberRange.new(0.2, 0.8)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.4), NumberSequenceKeypoint.new(1, 1) })
	e.Shape = Enum.ParticleEmitterShape.Box
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	e.Rate = 0
	e.Parent = part
	part.Parent = Workspace
	motes = { part = part, emitter = e }
	return motes :: any
end

local sparkleLoop: any = nil

local function stepSky(dt: number)
	local active = flockPhase == "Active" and not SkyTakeover.isActive()
	-- sparkle bed while the flock is on (a no-op handle until flockSparkle has an id)
	if active and not sparkleLoop then
		sparkleLoop = Sfx.loop("flockSparkle", 0.2)
	elseif not active and sparkleLoop then
		sparkleLoop.stop(1.2)
		sparkleLoop = nil
	end
	local target = if active then 1 else 0
	if skyWeight == target and target == 0 and not skyCC then
		return
	end
	skyWeight = GoldMath.stepWeight(skyWeight, target, dt, SKY_FADE)
	local w = GoldMath.sine(skyWeight)
	if w > 0 then
		local cc = ensureSky()
		cc.TintColor = Color3.new(1, 1, 1):Lerp(SKY_TINT, w)
		cc.Brightness = 0.03 * w
		cc.Saturation = 0.12 * w
		local m = ensureMotes()
		local low = FxSettings.low()
		m.emitter.Rate = (if low then 4 else 10) * w
		local cam = Workspace.CurrentCamera
		if cam then
			m.part.CFrame = CFrame.new(cam.CFrame.Position + Vector3.new(0, 4, 0))
		end
	elseif skyCC then
		skyCC:Destroy()
		skyCC = nil
		if motes then
			motes.part:Destroy()
			motes = nil
		end
	end
end

local function onFlockState(phase: string)
	flockPhase = phase
	-- re-evaluate every live creature: gold on at Active, off when the flock ends
	for _, inst in CollectionService:GetTagged(World.Tags.LiveCreature) do
		consider(inst)
	end
	for model in golds do
		if not shouldGold(model) then
			restore(model)
		end
	end
end

function FlockFx.start()
	if started then
		return
	end
	started = true
	Net.onEvent("FlockState", function(phase: string)
		onFlockState(phase)
	end)
	for _, inst in CollectionService:GetTagged(World.Tags.LiveCreature) do
		watch(inst)
	end
	CollectionService:GetInstanceAddedSignal(World.Tags.LiveCreature):Connect(watch)
	-- tamed (tag removed): put the model back as it was, it may linger for a reveal or the bubble flight
	CollectionService:GetInstanceRemovedSignal(World.Tags.LiveCreature):Connect(function(inst)
		if inst:IsA("Model") then
			restore(inst)
		end
	end)
	RunService.RenderStepped:Connect(function(dt)
		stepSky(dt)
		accumulator += dt
		if accumulator >= 0.5 then
			accumulator = 0
			slowPass()
		end
	end)
end

-- Exposed for tests in Studio and the orchestrator: is this model gold right now?
function FlockFx.isGold(model: Model): boolean
	return golds[model] ~= nil
end

return FlockFx
