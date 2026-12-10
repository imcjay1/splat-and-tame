--!strict
-- Client-only creature FX, driven by attributes the orchestrator puts on the templates
-- (Contracts/World.luau PartFxAttributes and ModelFxAttributes):
--   * parts with FxKind (Drift, Pulse, Stretch, Spark) are animated locally every frame;
--   * models with AuraColour get a soft haze emitter and a PointLight, and with TrailColour a Trail
--     while moving, inside a shared budget: at most 6 auras active per client, nearest first, with
--     live-particle budgets per FxTier (Legendary 60, Mythic 200, Secret 200).
-- Covers wild creatures (tag LiveCreature) and pen creatures (Workspace.PenCreatures). One
-- RenderStepped loop; models beyond 120 studs are skipped. lowEffects halves rates and drops trails.
-- Everything is cosmetic: nothing here is replicated or trusted.

local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World")) :: any
local FxMath = require(script.Parent.FxMath)
local StateView = require(script.Parent.StateView)

local CreatureFx = {}

local P = World.PartFxAttributes
local M = World.ModelFxAttributes
local AURA_LIFETIME = 2.0 -- average haze particle life in seconds (rate = budget / this)
local SLOW_EVERY = 0.25 -- distance checks and aura selection

type FxPart = {
	part: BasePart,
	kind: string,
	period: number,
	offset: number,
	amount: number,
	baseSize: Vector3,
	baseColour: Color3,
	baseTransparency: number,
	joint: any?, -- Motor6D or Weld that holds the part, used to move it
	baseC0: CFrame?,
	spark: FxMath.SparkState?,
}

type Aura = {
	attachment: Attachment,
	emitter: ParticleEmitter,
	light: PointLight,
	trail: Trail?,
	a0: Attachment?,
	a1: Attachment?,
	enabled: boolean,
}

type Tracked = {
	id: string,
	model: Model,
	parts: { FxPart },
	near: boolean,
	tier: string,
	auraColour: Color3?,
	trailColour: Color3?,
	aura: Aura?,
	lastPos: Vector3,
	moving: boolean,
}

local tracked: { [Model]: Tracked } = {}
local activeAuras: { [string]: boolean } = {}
local nextId = 0
local started = false
local slowAccumulator = 0
local rng = Random.new()

local function rand(): number
	return rng:NextNumber()
end

---------------------------------------------------------------- scanning
local function findJoint(part: BasePart): (any?, CFrame?)
	for _, j in part:GetJoints() do
		if (j:IsA("Motor6D") or j:IsA("Weld")) and j.Part1 == part then
			return j, (j :: any).C0
		end
	end
	return nil, nil
end

local function scanParts(model: Model): { FxPart }
	local list: { FxPart } = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			local kind = d:GetAttribute(P.FxKind)
			if type(kind) == "string" then
				local joint, c0 = findJoint(d)
				local period = d:GetAttribute(P.FxPeriod)
				local offset = d:GetAttribute(P.FxOffset)
				local amount = d:GetAttribute(P.FxAmount)
				table.insert(list, {
					part = d,
					kind = kind,
					period = if type(period) == "number" then period else 2,
					offset = if type(offset) == "number" then offset else 0,
					amount = if type(amount) == "number" then amount else 1,
					baseSize = d.Size,
					baseColour = d.Color,
					baseTransparency = d.Transparency,
					joint = joint,
					baseC0 = c0,
					spark = if kind == "Spark" then FxMath.newSpark() else nil,
				})
			end
		end
	end
	return list
end

local function untrack(model: Instance)
	if not model:IsA("Model") then
		return
	end
	local t = tracked[model]
	if not t then
		return
	end
	tracked[model] = nil
	activeAuras[t.id] = nil
	-- a model leaving by the tame bubble keeps existing for a moment, so clean our additions
	local a = t.aura
	if a then
		a.emitter:Destroy()
		a.light:Destroy()
		a.attachment:Destroy()
		if a.trail then
			a.trail:Destroy()
		end
		if a.a0 then
			a.a0:Destroy()
		end
		if a.a1 then
			a.a1:Destroy()
		end
	end
	for _, fp in t.parts do
		if fp.part.Parent then
			fp.part.Size, fp.part.Color, fp.part.Transparency = fp.baseSize, fp.baseColour, fp.baseTransparency
			if fp.joint and fp.baseC0 then
				fp.joint.C0 = fp.baseC0
			end
		end
	end
end

local function track(model: Instance)
	if not model:IsA("Model") or tracked[model] then
		return
	end
	nextId += 1
	local id = "fx" .. nextId
	local entry: Tracked = {
		id = id, model = model, parts = {}, near = false, tier = "Legendary",
		lastPos = Vector3.zero, moving = false,
	}
	tracked[model] = entry
	model.Destroying:Connect(function()
		untrack(model)
	end)
	-- parts, attributes and the rig replicate a moment after the model: wait for the root, then scan
	-- twice (the second pass catches late streaming)
	task.spawn(function()
		for _ = 1, 25 do
			if model.PrimaryPart or not model.Parent then
				break
			end
			task.wait(0.2)
		end
		if not model.Parent or tracked[model] ~= entry then
			return
		end
		for pass = 1, 2 do
			entry.parts = scanParts(model)
			local aura = model:GetAttribute(M.AuraColour)
			local trail = model:GetAttribute(M.TrailColour)
			entry.auraColour = if typeof(aura) == "Color3" then aura else nil
			entry.trailColour = if typeof(trail) == "Color3" then trail else nil
			local tier = model:GetAttribute(M.FxTier)
			entry.tier = if type(tier) == "string" then tier else "Legendary"
			if model.PrimaryPart then
				entry.lastPos = model.PrimaryPart.Position
			end
			if pass == 1 then
				task.wait(1.5)
				if not model.Parent or tracked[model] ~= entry then
					return
				end
			end
		end
	end)
end

---------------------------------------------------------------- aura objects
local function buildAura(t: Tracked): Aura?
	local root = t.model.PrimaryPart
	local colour = t.auraColour
	if not root or not colour then
		return nil
	end
	local bbCF, bbSize = t.model:GetBoundingBox()
	local height = math.max(1, bbSize.Y)
	local centre = root.CFrame:PointToObjectSpace(bbCF.Position)

	local attachment = Instance.new("Attachment")
	attachment.Name = "AuraAttachment"
	attachment.Position = centre
	attachment.Parent = root

	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "AuraHaze"
	emitter.Color = ColorSequence.new(colour)
	emitter.LightEmission = 0.6
	emitter.Lifetime = NumberRange.new(AURA_LIFETIME - 0.4, AURA_LIFETIME + 0.4)
	emitter.Speed = NumberRange.new(0.3, 1.2)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, height * 0.25), NumberSequenceKeypoint.new(1, height * 0.6) })
	emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 1) })
	emitter.Rate = 0
	emitter.Enabled = false
	emitter.Parent = attachment

	local light = Instance.new("PointLight")
	light.Name = "AuraLight"
	light.Color = colour
	light.Range = 8 + height
	light.Brightness = 1.2
	light.Shadows = false
	light.Enabled = false
	light.Parent = attachment

	local trail: Trail? = nil
	local a0: Attachment? = nil
	local a1: Attachment? = nil
	if t.trailColour then
		a0 = Instance.new("Attachment")
		a0.Name = "AuraTrailTop"
		a0.Position = centre + Vector3.new(0, height * 0.25, 0)
		a0.Parent = root
		a1 = Instance.new("Attachment")
		a1.Name = "AuraTrailBottom"
		a1.Position = centre - Vector3.new(0, height * 0.25, 0)
		a1.Parent = root
		trail = Instance.new("Trail")
		trail.Name = "AuraTrail"
		trail.Attachment0 = a0
		trail.Attachment1 = a1
		trail.Lifetime = 0.7
		trail.MinLength = 0.1
		trail.LightEmission = 0.7
		trail.FaceCamera = true
		trail.Color = ColorSequence.new(t.trailColour)
		trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
		trail.Enabled = false
		trail.Parent = root
	end
	return { attachment = attachment, emitter = emitter, light = light, trail = trail, a0 = a0, a1 = a1, enabled = false }
end

local function setAura(t: Tracked, on: boolean, low: boolean)
	if on and not t.aura then
		t.aura = buildAura(t)
	end
	local a = t.aura
	if not a then
		return
	end
	a.enabled = on
	a.emitter.Enabled = on
	if on then
		a.emitter.Rate = FxMath.auraRate(t.tier, AURA_LIFETIME, low)
	end
	a.light.Enabled = on
	if a.trail and (not on or low) then
		a.trail.Enabled = false
	end
end

---------------------------------------------------------------- loops
local function slowPass(low: boolean)
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	local camPos = cam.CFrame.Position
	local cands: { FxMath.AuraCandidate } = {}
	local byId: { [string]: Tracked } = {}
	for model, t in tracked do
		local root = model.PrimaryPart
		if root and model.Parent then
			local dist = (root.Position - camPos).Magnitude
			t.near = dist <= FxMath.MAX_DISTANCE
			if t.auraColour and t.near then
				table.insert(cands, { id = t.id, dist = dist })
				byId[t.id] = t
			end
		end
	end
	local selected = FxMath.selectAuras(cands, FxMath.MAX_AURAS, FxMath.MAX_DISTANCE, activeAuras)
	for _, t in tracked do
		local want = selected[t.id] == true
		if want ~= (t.aura ~= nil and t.aura.enabled) or (want and t.aura and t.aura.enabled) then
			setAura(t, want, low)
		end
	end
	activeAuras = selected
end

local function offsetJoint(fp: FxPart, x: number, y: number, z: number)
	local joint = fp.joint
	if joint and fp.baseC0 then
		joint.C0 = fp.baseC0 * CFrame.new(x, y, z)
	end
end

local function animate(fp: FxPart, now: number)
	local part = fp.part
	if not part.Parent then
		return
	end
	local kind = fp.kind
	if kind == "Drift" then
		local rise, size, transparency = FxMath.drift(now, fp.period, fp.offset, fp.amount)
		part.Size = fp.baseSize * math.max(0.02, size)
		part.Transparency = transparency
		offsetJoint(fp, 0, rise, 0)
	elseif kind == "Pulse" then
		local m, glow = FxMath.pulse(now, fp.period, fp.offset, fp.amount)
		part.Size = fp.baseSize * m
		part.Color = fp.baseColour:Lerp(Color3.new(1, 1, 1), glow * 0.5)
	elseif kind == "Stretch" then
		local k = FxMath.stretch(now, fp.period, fp.offset, fp.amount)
		part.Size = Vector3.new(fp.baseSize.X, fp.baseSize.Y * k, fp.baseSize.Z)
		offsetJoint(fp, 0, (k - 1) * fp.baseSize.Y * 0.5, 0) -- base stays put, the tip extends
	elseif kind == "Spark" then
		local s = FxMath.sparkStep(fp.spark :: FxMath.SparkState, now, fp.period, fp.amount, rand)
		part.Transparency = if s.visible then fp.baseTransparency else 1
		offsetJoint(fp, s.jx, s.jy, s.jz)
	end
end

local function step(dt: number)
	local now = os.clock()
	slowAccumulator += dt
	local low = false
	if slowAccumulator >= SLOW_EVERY then
		slowAccumulator = 0
		low = StateView.lowEffects()
		slowPass(low)
	end
	for model, t in tracked do
		if t.near then
			for _, fp in t.parts do
				animate(fp, now)
			end
			-- trails only while moving, and only on creatures that hold an aura slot
			local a = t.aura
			local root = model.PrimaryPart
			if a and a.enabled and a.trail and root then
				local p = root.Position
				local moving = (p - t.lastPos).Magnitude > 0.02
				t.lastPos = p
				a.trail.Enabled = moving and not StateView.lowEffects()
			end
		end
	end
end

function CreatureFx.start()
	if started then
		return
	end
	started = true
	for _, inst in CollectionService:GetTagged(World.Tags.LiveCreature) do
		track(inst)
	end
	CollectionService:GetInstanceAddedSignal(World.Tags.LiveCreature):Connect(track)
	CollectionService:GetInstanceRemovedSignal(World.Tags.LiveCreature):Connect(untrack)

	-- pen creatures live under Workspace.PenCreatures.<userId>; the server sets PenUid before parenting
	task.spawn(function()
		local pens = Workspace:WaitForChild(World.Folders.PenCreatures, 60)
		if not pens then
			return
		end
		local function consider(d: Instance)
			if d:IsA("Model") and d:GetAttribute("PenUid") ~= nil then
				track(d)
			end
		end
		for _, d in pens:GetDescendants() do
			consider(d)
		end
		pens.DescendantAdded:Connect(consider)
	end)

	RunService.RenderStepped:Connect(step)
end

return CreatureFx
