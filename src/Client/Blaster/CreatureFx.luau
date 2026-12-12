--!strict
-- Client-only creature FX, driven by attributes the orchestrator puts on the templates
-- (Contracts/World.luau PartFxAttributes and ModelFxAttributes):
--   * parts with FxKind (Drift, Pulse, Stretch, Spark) are animated locally every frame;
--   * models with AuraColour get a soft haze emitter and a PointLight, and with TrailColour a Trail
--     while moving, inside a shared budget: at most 6 auras active per client, nearest first, with
--     live-particle budgets per FxTier (Legendary 60, Mythic 200, Secret 200).
-- Covers wild creatures (tag LiveCreature) and pen creatures (Workspace.PenCreatures). One
-- RenderStepped loop; models beyond 120 studs are skipped. lowEffects scales every emitter
-- (including the ones baked into the templates) to 0.3x, dims lights and drops trails.
-- Everything is cosmetic: nothing here is replicated or trusted.

local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World")) :: any
local FxMath = require(script.Parent.FxMath)
local StateView = require(script.Parent.StateView)
local VfxMath = require(script.Parent.VfxMath)
local RarityAura = require(script.Parent.RarityAura)
local EmitterBudget = require(script.Parent.EmitterBudget)
local Config = require(Shared:WaitForChild("Config")) :: any

local CreatureFx = {}

local P = World.PartFxAttributes
local M = World.ModelFxAttributes
local AURA_LIFETIME = 2.0 -- average haze particle life in seconds (rate = budget / this)
local SLOW_EVERY = 0.25 -- distance checks and aura selection
local BASE_RATE = "FxBaseRate" -- authored Rate of a baked emitter, so scaling is always base * scale
local BASE_BRIGHT = "FxBaseBrightness"
local BASE_ENABLED = "FxBaseEnabled"
local OWNED = "FxOwned" -- set on effects built at runtime (ours or other client modules): never rescaled here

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
	trails: { Trail },
	puffs: { { emitter: ParticleEmitter, rate: number } }, -- wake and cloud emitters, rate at scale 1
	extras: { Instance }, -- helper attachments to clean up
	enabled: boolean,
}

type VeinGroup = { parts: { BasePart }, colours: { Color3 }, flicker: FxMath.Flicker }
type Halo = { joint: any, base: CFrame, pivot: Vector3 }
type Reveal = { startAt: number, window: number, beats: { number }, lights: { PointLight } }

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
	veins: { VeinGroup },
	halos: { Halo },
	reveal: Reveal?,
	scanned: boolean,
	rarityId: string,
	rarityActive: boolean?,
	rarityAura: string, -- Config.Rarities aura kind, "None" for Common to Rare
	baked: { emitters: { ParticleEmitter }, lights: { Light }, trails: { Trail }, seen: { [Instance]: boolean } },
	bakedSig: string?,
	bakedConn: RBXScriptConnection?,
	strength: number, -- 1 wild; pen display copies carry AuraStrength (0.25) so rares do not glare in the pen
}

local tracked: { [Model]: Tracked } = {}
local activeAuras: { [string]: boolean } = {}
local nextId = 0
local qualityLevel: number? = nil
local started = false
local slowAccumulator = 0
local lowNow = false
local rng = Random.new()

local function rand(): number
	return rng:NextNumber()
end

---------------------------------------------------------------- scanning
-- BasePart:GetJoints() warns ("not parented to the Workspace or a WorldModel") and returns nothing for a model that
-- is not in the world yet or lives in a ViewportFrame (QA round 2: about 40 warnings a session). The joints are just
-- instances, so read them straight off the model: Part1 -> its Motor6D/Weld.
local function jointsByPart1(model: Model): { [Instance]: any }
	local map: { [Instance]: any } = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Motor6D") or d:IsA("Weld") then
			local p1 = (d :: any).Part1
			if p1 ~= nil and map[p1] == nil then
				map[p1] = d
			end
		end
	end
	return map
end

local function scanParts(model: Model): { FxPart }
	local list: { FxPart } = {}
	local joints = jointsByPart1(model)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			local kind = d:GetAttribute(P.FxKind)
			if type(kind) == "string" then
				local joint = joints[d]
				local c0: CFrame? = if joint then (joint :: any).C0 else nil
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

local scanAccents: (Tracked) -> ()
local slowPass: (boolean) -> ()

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
	if t.bakedConn then
		t.bakedConn:Disconnect()
	end
	RarityAura.remove(model)
	-- a model leaving by the tame bubble keeps existing for a moment, so clean our additions
	local a = t.aura
	if a then
		a.emitter:Destroy()
		a.light:Destroy()
		for _, tr in a.trails do
			tr:Destroy()
		end
		for _, pf in a.puffs do
			pf.emitter:Destroy()
		end
		for _, x in a.extras do
			x:Destroy()
		end
		-- the AuraCore attachment belongs to the template; only ours is removed
		if a.attachment.Name == "AuraAttachment" then
			a.attachment:Destroy()
		end
	end
	if t.reveal then
		for _, l in t.reveal.lights do
			l:Destroy()
		end
	end
	for _, h in t.halos do
		if h.joint.Parent then
			h.joint.C0 = h.base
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

---------------------------------------------------------------- baked effects (templates)
-- Emitters, lights and trails that came with the model. Each stores its authored value in an attribute
-- the first time it is seen, and every later write is base * budget, so repeated scans never compound.
local function registerBaked(t: Tracked, inst: Instance)
	if t.baked.seen[inst] or inst:GetAttribute(OWNED) == true then
		return
	end
	if inst:IsA("ParticleEmitter") then
		t.baked.seen[inst] = true
		if inst:GetAttribute(BASE_RATE) == nil then
			inst:SetAttribute(BASE_RATE, inst.Rate)
		end
		table.insert(t.baked.emitters, inst)
		t.bakedSig = nil
	elseif inst:IsA("Light") then
		t.baked.seen[inst] = true
		if inst:GetAttribute(BASE_BRIGHT) == nil then
			inst:SetAttribute(BASE_BRIGHT, inst.Brightness)
			inst:SetAttribute(BASE_ENABLED, inst.Enabled)
		end
		table.insert(t.baked.lights, inst)
		t.bakedSig = nil
	elseif inst:IsA("Trail") then
		t.baked.seen[inst] = true
		if inst:GetAttribute(BASE_ENABLED) == nil then
			inst:SetAttribute(BASE_ENABLED, inst.Enabled)
		end
		table.insert(t.baked.trails, inst)
		t.bakedSig = nil
	end
end

local function registerAllBaked(t: Tracked)
	for _, d in t.model:GetDescendants() do
		registerBaked(t, d)
	end
end

-- Writes the budget onto every baked effect, only when the budget (or the set of effects) changed.
local function applyBaked(t: Tracked, low: boolean)
	local sig = EmitterBudget.signature(low, qualityLevel, t.strength)
	if sig == t.bakedSig then
		return
	end
	t.bakedSig = sig
	local scale = EmitterBudget.scale(low, qualityLevel, t.strength)
	for _, e in t.baked.emitters do
		local base = e:GetAttribute(BASE_RATE)
		if e.Parent and type(base) == "number" then
			e.Rate = EmitterBudget.rate(base, scale)
		end
	end
	local lightScale = EmitterBudget.lightScale(low)
	for _, l in t.baked.lights do
		local base = l:GetAttribute(BASE_BRIGHT)
		if l.Parent and type(base) == "number" then
			l.Brightness = base * lightScale
			l.Enabled = l:GetAttribute(BASE_ENABLED) ~= false and t.strength > 0
		end
	end
	local trailsOn = EmitterBudget.trailsOn(low, t.strength)
	for _, tr in t.baked.trails do
		if tr.Parent then
			tr.Enabled = trailsOn and tr:GetAttribute(BASE_ENABLED) ~= false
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
		lastPos = Vector3.zero, moving = false, baked = { emitters = {}, lights = {}, trails = {}, seen = {} }, veins = {}, halos = {}, reveal = nil, scanned = false, strength = 1, rarityId = "", rarityAura = "None",
	}
	tracked[model] = entry
	entry.bakedConn = model.DescendantAdded:Connect(function(d)
		registerBaked(entry, d)
	end)
	registerAllBaked(entry)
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
			registerAllBaked(entry)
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
			if pass == 2 or entry.tier ~= "Legendary" then
				scanAccents(entry)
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
local function attachmentsOf(model: Model): { [string]: Attachment }
	local map: { [string]: Attachment } = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Attachment") and map[d.Name] == nil then
			map[d.Name] = d
		end
	end
	return map
end

local function names(map: { [string]: Attachment }): { string }
	local list = {}
	for n in map do
		table.insert(list, n)
	end
	return list
end

local function makeTrail(a0: Attachment, a1: Attachment, colour: Color3, lifetime: number): Trail
	local trail = Instance.new("Trail")
	trail.Name = "AuraTrail"
	trail:SetAttribute(OWNED, true)
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = lifetime
	trail.MinLength = 0.1
	trail.LightEmission = 0.7
	trail.FaceCamera = true
	trail.Color = ColorSequence.new(colour)
	trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	trail.Enabled = false
	trail.Parent = a0.Parent
	return trail
end

local function softPuff(parent: Attachment, colour: Color3, size: number, life: number): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e:SetAttribute(OWNED, true)
	e.Color = ColorSequence.new(colour)
	e.LightEmission = 0.3
	e.Lifetime = NumberRange.new(life * 0.7, life * 1.3)
	e.Speed = NumberRange.new(0.5, 2)
	e.SpreadAngle = Vector2.new(60, 60)
	e.Rotation = NumberRange.new(0, 360)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size * 0.5), NumberSequenceKeypoint.new(1, size) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1) })
	e.Rate = 0
	e.Enabled = false
	e.Parent = parent
	return e
end

-- Everything is found by attachment name (AuraCore, Trail*, *Wake*, *Cloud*), never by species.
local function buildAura(t: Tracked): Aura?
	local root = t.model.PrimaryPart
	local colour = t.auraColour
	if not root or not colour then
		return nil
	end
	local bbCF, bbSize = t.model:GetBoundingBox()
	local height = math.max(1, bbSize.Y)
	local atts = attachmentsOf(t.model)

	local attachment = atts.AuraCore
	if not attachment then
		attachment = Instance.new("Attachment")
		attachment.Name = "AuraAttachment"
		attachment.Position = root.CFrame:PointToObjectSpace(bbCF.Position)
		attachment.Parent = root
	end

	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "AuraHaze"
	emitter:SetAttribute(OWNED, true)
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
	light:SetAttribute(OWNED, true)
	light.Color = colour
	light.Range = 8 + height
	light.Brightness = 1.2
	light.Shadows = false
	light.Enabled = false
	light.Parent = attachment

	local trails: { Trail } = {}
	local extras: { Instance } = {}
	local puffs: { { emitter: ParticleEmitter, rate: number } } = {}
	local tc = t.trailColour
	if tc then
		local plan = FxMath.trailPlan(names(atts))
		for _, pair in plan.pairs do
			table.insert(trails, makeTrail(atts[pair[1]], atts[pair[2]], tc, 0.7))
		end
		for _, n in plan.singles do
			-- a single point: pair it with a helper attachment just above for a short trail
			local base = atts[n]
			local helper = Instance.new("Attachment")
			helper.Name = "AuraTrailHelper"
			helper.Position = base.Position + Vector3.new(0, 0.6, 0)
			helper.Parent = base.Parent
			table.insert(extras, helper)
			table.insert(trails, makeTrail(base, helper, tc, 0.35))
		end
		if #trails == 0 then
			local a0 = Instance.new("Attachment")
			a0.Name = "AuraTrailTop"
			a0.Position = attachment.Position + Vector3.new(0, height * 0.25, 0)
			a0.Parent = root
			local a1 = Instance.new("Attachment")
			a1.Name = "AuraTrailBottom"
			a1.Position = attachment.Position - Vector3.new(0, height * 0.25, 0)
			a1.Parent = root
			table.insert(extras, a0)
			table.insert(extras, a1)
			table.insert(trails, makeTrail(a0, a1, tc, 0.7))
		end
	end
	-- soft white puffs: wake (moving water or cloud) and cloud (fleece)
	for n, att in atts do
		if string.find(n, "Wake", 1, true) then
			table.insert(puffs, { emitter = softPuff(att, Color3.new(1, 1, 1), math.max(2, height * 0.3), 1.6), rate = 7 })
		elseif string.find(n, "Cloud", 1, true) then
			table.insert(puffs, { emitter = softPuff(att, Color3.new(1, 1, 1), math.max(1.2, height * 0.2), 1.8), rate = 2 })
		end
	end
	return { attachment = attachment, emitter = emitter, light = light, trails = trails, puffs = puffs, extras = extras, enabled = false }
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
	local scale = FxMath.rateScale(low, qualityLevel)
	local strength = t.strength
	a.emitter.Enabled = on and strength > 0
	if on then
		-- the aura already halves for lowEffects; the graphics scale takes the lower of the two
		a.emitter.Rate = FxMath.auraRate(t.tier, AURA_LIFETIME, false) * scale * strength
	end
	for _, pf in a.puffs do
		pf.emitter.Enabled = on and strength > 0
		pf.emitter.Rate = pf.rate * scale * strength
	end
	a.light.Enabled = on and strength > 0
	a.light.Brightness = 1.2 * strength
	for _, tr in a.trails do
		-- thinner trail on a pen copy
		tr.WidthScale = NumberSequence.new(strength)
	end
	if not on or low then
		for _, tr in a.trails do
			tr.Enabled = false
		end
	end
end

---------------------------------------------------------------- accents
scanAccents = function(t: Tracked)
	local model = t.model
	if t.scanned or not model.PrimaryPart then
		return
	end
	local atts = attachmentsOf(model)
	-- veins: Veins* parts flicker with the nearest VeinFlicker* attachment
	local flickerNames: { string } = {}
	local anchors: { { number } } = {}
	for n, att in atts do
		if string.sub(n, 1, 11) == "VeinFlicker" then
			table.insert(flickerNames, n)
		end
	end
	table.sort(flickerNames)
	for _, n in flickerNames do
		local p = atts[n].WorldPosition
		table.insert(anchors, { p.X, p.Y, p.Z })
	end
	if #anchors > 0 then
		local groups: { VeinGroup } = {}
		for i = 1, #anchors do
			table.insert(groups, { parts = {}, colours = {}, flicker = FxMath.newFlicker() })
		end
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") and string.sub(d.Name, 1, 5) == "Veins" then
				local i = FxMath.nearestIndex(d.Position.X, d.Position.Y, d.Position.Z, anchors)
				if i then
					table.insert(groups[i].parts, d)
					table.insert(groups[i].colours, d.Color)
				end
			end
		end
		t.veins = groups
	end
	-- ring: parts named by the "<X>Ring" attachment rotate about its Y axis through their weld C0
	for n, att in atts do
		if string.sub(n, -4) == "Ring" and att.Parent and att.Parent:IsA("BasePart") then
			for _, d in model:GetDescendants() do
				if d:IsA("BasePart") and FxMath.ringPartMatches(n, d.Name) then
					local joint = d:FindFirstChild("FxWeld")
					if joint and joint:IsA("JointInstance") and joint.Part0 == att.Parent then
						table.insert(t.halos, { joint = joint, base = joint.C0, pivot = att.Position })
					end
				end
			end
		end
	end
	-- reveal: eye flash lights on EyeFlash* attachments, driven by RevealAt (set by the server)
	local lights: { PointLight } = {}
	for n, att in atts do
		if string.sub(n, 1, 8) == "EyeFlash" then
			local l = Instance.new("PointLight")
			l.Name = "RevealEyeLight"
			l:SetAttribute(OWNED, true)
			l.Color = t.auraColour or Color3.new(1, 1, 1)
			l.Range = 14
			l.Brightness = 0
			l.Shadows = false
			l.Enabled = false
			l.Parent = att
			table.insert(lights, l)
		end
	end
	t.reveal = { startAt = -1, window = 0, beats = {}, lights = lights }
	t.scanned = true
end

local function readReveal(t: Tracked)
	local r = t.reveal
	if not r then
		return
	end
	local at = t.model:GetAttribute("RevealAt")
	local window = t.model:GetAttribute("RevealSeconds")
	if type(at) == "number" and type(window) == "number" and r.startAt ~= at then
		r.startAt, r.window = at, window
		r.beats = FxMath.revealBeats(t.tier, window)
	end
end

local function animateAccents(t: Tracked, now: number, low: boolean)
	for _, g in t.veins do
		local b, changed = FxMath.flickerStep(g.flicker, now, rand)
		if changed then
			for i, part in g.parts do
				part.Color = g.colours[i]:Lerp(Color3.new(0, 0, 0), 1 - b)
			end
		end
	end
	if #t.halos > 0 then
		local ang = FxMath.haloAngle(now, 4)
		local rot = CFrame.Angles(0, ang, 0)
		for _, h in t.halos do
			local pivot = CFrame.new(h.pivot)
			h.joint.C0 = pivot * rot * pivot:Inverse() * h.base
		end
	end
	local r = t.reveal
	if r and #r.lights > 0 then
		local intensity = 0
		if r.startAt >= 0 then
			intensity = FxMath.flashIntensity(Workspace:GetServerTimeNow() - r.startAt, r.beats)
		end
		for _, l in r.lights do
			l.Enabled = intensity > 0.01
			l.Brightness = intensity * (if low then 3 else 6)
		end
	end
end

local function readQuality(): number?
	local ok, level = pcall(function()
		return (settings() :: any).Rendering.QualityLevel.Value
	end)
	return if ok and type(level) == "number" then level else nil
end

slowPass = function(low: boolean)
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	qualityLevel = readQuality()
	local camPos = cam.CFrame.Position
	local cands: { FxMath.AuraCandidate } = {}
	for model, t in tracked do
		local root = model.PrimaryPart
		if root and model.Parent then
			local dist = (root.Position - camPos).Magnitude
			t.near = dist <= FxMath.MAX_DISTANCE
			local inPen = model:GetAttribute(M.InPen)
			local st = model:GetAttribute(M.AuraStrength)
			t.strength = VfxMath.auraStrength(inPen == true, if type(st) == "number" then st else nil)
			local rid = model:GetAttribute("Rarity")
			if type(rid) == "string" and rid ~= t.rarityId then
				local def = Config.RarityById[rid]
				t.rarityId = rid
				t.rarityAura = if def and def.aura then def.aura else "None"
			end
			readReveal(t)
			if (t.auraColour or t.rarityAura ~= "None") and t.near then
				table.insert(cands, { id = t.id, dist = dist })
			end
		end
	end
	-- baked template effects follow the budget for every tracked model, near or far, so nothing keeps
	-- full rate after Low effects goes on and new streamed-in models start at the right rate
	for _, t in tracked do
		applyBaked(t, low)
	end
	local selected = FxMath.selectAuras(cands, FxMath.MAX_AURAS, FxMath.MAX_DISTANCE, activeAuras)
	for _, t in tracked do
		local want = selected[t.id] == true
		local active = t.aura ~= nil and t.aura.enabled
		-- refresh rates every pass so a quality or lowEffects change applies without a respawn
		if want or active then
			setAura(t, want, low)
		end
		if t.rarityAura ~= "None" and (want or t.rarityActive) then
			RarityAura.set(t.model, t.rarityId, t.rarityAura, want, t.strength, low, qualityLevel)
			t.rarityActive = want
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
	RarityAura.step(now)
	slowAccumulator += dt
	if slowAccumulator >= SLOW_EVERY then
		slowAccumulator = 0
		lowNow = StateView.lowEffects()
		slowPass(lowNow)
	end
	for model, t in tracked do
		if t.near then
			for _, fp in t.parts do
				animate(fp, now)
			end
			-- trails only while moving, and only on creatures that hold an aura slot
			local a = t.aura
			local root = model.PrimaryPart
			if a and a.enabled and #a.trails > 0 and root then
				local p = root.Position
				local moving = (p - t.lastPos).Magnitude > 0.02
				t.lastPos = p
				local on = moving and not lowNow
				for _, tr in a.trails do
					if tr.Enabled ~= on then
						tr.Enabled = on
					end
				end
			end
			if t.scanned then
				animateAccents(t, now, lowNow)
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
	-- a tamed Mythic or Secret leaves the tag at once but stays for its reveal (RevealAt is set by the
	-- server); it is released when the model is destroyed, otherwise shortly after losing the tag
	CollectionService:GetInstanceRemovedSignal(World.Tags.LiveCreature):Connect(function(inst)
		task.delay(0.6, function()
			if inst:GetAttribute("RevealAt") == nil then
				untrack(inst)
			end
		end)
	end)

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
