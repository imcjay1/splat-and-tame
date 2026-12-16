--!strict
-- What a creature shows while it is being tagged (spec 6.1): the paint fill read (Highlight fill and
-- outline following paint), the hit flash and wobble, the drip emitter, and the flee puff and dust trail.
-- Cosmetic and client-local: the server-owned pivot is never moved. Sticker clean-up on tame or flee is
-- triggered from here.

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World")) :: any
local AimAssist = require(script.Parent.AimAssist)
local Effects = require(script.Parent.Effects)
local FxAssets = require(script.Parent.FxAssets)
local FxSettings = require(script.Parent.FxSettings)
local Stickers = require(script.Parent.Stickers)
local VfxMath = require(script.Parent.VfxMath)
local HitStop = require(script.Parent.HitStop)
local JuiceMath = require(script.Parent.JuiceMath)

local FB = (require(Shared:WaitForChild("Config"):WaitForChild("Combat")) :: any).feedback

local CreatureHit = {}

local A = World.CreatureAttributes
local MAX_FLEE_EMITTERS = 6

type State = {
	model: Model,
	highlight: Highlight?,
	drip: ParticleEmitter?,
	dripAtt: Attachment?,
	flee: ParticleEmitter?,
	hitAt: number, -- os.clock of the last confirmed hit, -1 none
	wobbleT: number, -- seconds since the wobble started, -1 idle
	wobbleDir: Vector3,
	wobbleAmp: number, -- studs; a crit shoves harder
	wobbleCrit: boolean, -- pass 9: a crit flinches harder
	wobbleK: number?, -- big1: hit-reaction scale for the body's size (JuiceMath.hitReactScale)
	spinT: number, -- pass 9 tame spin: seconds in, -1 idle
	joint: Motor6D?,
	jointBase: CFrame?,
	lastPos: Vector3?,
}

local states: { [Model]: State } = {}
local active: { [Model]: boolean } = {} -- models needing the per-frame step
local fleeCount = 0
local resolver: (Model) -> Color3 = function(_m)
	return Color3.new(1, 1, 1)
end
local started = false

-- Beam rigs for the flee speed lines (pooled, 4).
type BeamRig = { part: Part, beam: Beam, a0: Attachment, a1: Attachment, offAt: number }
local beamPool: { BeamRig } = {}
local beamLive: { BeamRig } = {}

function CreatureHit.setColourResolver(fn: (Model) -> Color3)
	resolver = fn
end

local function stateOf(model: Model): State
	local s = states[model]
	if not s then
		s = { model = model, hitAt = -1, wobbleT = -1, wobbleDir = Vector3.zero, wobbleAmp = 0.2, wobbleCrit = false, spinT = -1 }
		states[model] = s
	end
	return s :: State
end

local function centreAttachment(model: Model, root: BasePart): Attachment
	local att = Instance.new("Attachment")
	att.Name = "PaintFxPoint"
	local ok, cf = pcall(function()
		local c = model:GetBoundingBox()
		return c
	end)
	att.Position = if ok then root.CFrame:PointToObjectSpace(cf.Position) else Vector3.zero
	att.Parent = root
	return att
end

-------------------------------------------------------------------------------- paint fill read
local function applyFill(s: State)
	local model = s.model
	local h = s.highlight
	if not h then
		return
	end
	local paint = model:GetAttribute(A.Paint)
	local p = if type(paint) == "number" then paint else 0
	local colour = resolver(model)
	local fill = VfxMath.fillTransparency(p)
	local mix = 0
	if s.hitAt >= 0 then
		local dip, white = VfxMath.hitFlash(os.clock() - s.hitAt)
		fill = math.max(0, fill - dip)
		mix = white
	end
	h.FillColor = colour:Lerp(Color3.new(1, 1, 1), mix)
	h.FillTransparency = fill
	h.OutlineColor = Color3.new(1, 1, 1)
	h.OutlineTransparency = VfxMath.outlineTransparency(p)
end

local function updateDrip(s: State, paint: number)
	local model = s.model
	local rate = VfxMath.dripRate(paint)
	if rate <= 0 then
		if s.drip then
			s.drip.Rate = 0
		end
		return
	end
	local root = model.PrimaryPart
	if not root then
		return
	end
	if not s.drip then
		local att = centreAttachment(model, root)
		s.dripAtt = att
		local e = Instance.new("ParticleEmitter")
		e:SetAttribute("FxOwned", true) -- not a baked template effect: CreatureFx leaves it alone
		e.Name = "PaintDrip"
		FxSettings.texture(e, FxAssets.vfx_paint_droplet)
		e.Lifetime = NumberRange.new(0.6)
		e.Speed = NumberRange.new(0.5, 1.5)
		e.SpreadAngle = Vector2.new(120, 120)
		e.Acceleration = Vector3.new(0, -35, 0)
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 0.1) })
		e.LightEmission = 0.3
		e.Parent = att
		s.drip = e
	end
	local d = s.drip :: ParticleEmitter
	d.Color = ColorSequence.new(resolver(model))
	d.Rate = rate * (if FxSettings.low() then 0.4 else 1)
end

-- Called when Paint, PaintedBy or Revealed change, and once when the creature is first seen.
function CreatureHit.refresh(model: Model)
	local paint = model:GetAttribute(A.Paint)
	local tier = model:GetAttribute("FxTier")
	local tint = AimAssist.shouldTint(if type(paint) == "number" then paint else nil, if type(tier) == "string" then tier else nil, model:GetAttribute("Revealed") == true)
	local s = states[model]
	if not tint or not model.Parent then
		if s then
			if s.highlight then
				s.highlight:Destroy()
				s.highlight = nil
			end
			if s.drip then
				s.drip.Rate = 0
			end
		end
		return
	end
	s = stateOf(model)
	if not s.highlight then
		local h = Instance.new("Highlight")
		h.Name = "PaintFill"
		h.Adornee = model
		h.DepthMode = Enum.HighlightDepthMode.Occluded
		h.Parent = model
		s.highlight = h
	end
	applyFill(s)
	updateDrip(s, if type(paint) == "number" then paint else 0)
end

-------------------------------------------------------------------------------- hit flash and wobble
local function findJoint(model: Model, root: BasePart): (Motor6D?, CFrame?)
	for _, d in model:GetDescendants() do
		if d:IsA("Motor6D") and d.Part0 == root then
			return d, d.C0
		end
	end
	return nil, nil
end

-- A confirmed hit: the fill flashes and the body wobbles along the shot direction and squashes down
-- (not in reduced motion). crit: a bigger shove.
function CreatureHit.onHit(model: Model, shotDir: Vector3?, crit: boolean?)
	local s = stateOf(model)
	s.hitAt = os.clock()
	applyFill(s)
	active[model] = true
	if FxSettings.reduced() or not shotDir then
		return
	end
	local root = model.PrimaryPart
	if not root then
		return
	end
	if not s.joint then
		s.joint, s.jointBase = findJoint(model, root)
	end
	if s.joint then
		-- big1: scaled down on big bodies, and never restarted mid-swing (both read as glitching on Alphas)
		local size = model:GetAttribute(A.HitSize)
		local k = JuiceMath.hitReactScale(if typeof(size) == "Vector3" then math.max(size.X, size.Z) * 0.5 else 0)
		local amp = (if crit then 0.42 else 0.22) * k
		if JuiceMath.restartWobble(s.wobbleT) then
			s.wobbleT = 0
			s.wobbleAmp = amp
			s.wobbleDir = root.CFrame:VectorToObjectSpace(shotDir.Unit)
			s.wobbleCrit = crit == true
		else
			s.wobbleAmp = math.max(s.wobbleAmp, amp)
			s.wobbleCrit = s.wobbleCrit or crit == true
		end
		s.wobbleK = k
	end
end

-- Pass 9 tame moment: the body spins (eased out, Config.Combat.feedback.tameSpinTurns over tameSpinSeconds) and
-- rises a touch, on the same root joint the wobble uses; it holds the last pose until the model goes. Not in
-- reduced motion. Returns false when the model has no joint to turn (the caller still glows and bursts).
function CreatureHit.spin(model: Model): boolean
	if FxSettings.reduced() then
		return false
	end
	local root = model.PrimaryPart
	if not root then
		return false
	end
	local s = stateOf(model)
	if not s.joint then
		s.joint, s.jointBase = findJoint(model, root)
	end
	if not s.joint then
		return false
	end
	s.wobbleT = -1
	s.spinT = 0
	active[model] = true
	return true
end

local function restoreJoint(s: State)
	if s.joint and s.jointBase and s.joint.Parent then
		s.joint.C0 = s.jointBase
	end
	s.wobbleT = -1
end

-------------------------------------------------------------------------------- flee
local function takeBeam(): BeamRig
	local rig = table.remove(beamPool)
	if rig then
		return rig
	end
	local p = Instance.new("Part")
	p.Transparency = 1
	p.Size = Vector3.one * 0.2
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	local a0 = Instance.new("Attachment")
	a0.Parent = p
	local a1 = Instance.new("Attachment")
	a1.Parent = p
	local b = Instance.new("Beam")
	b.Attachment0 = a0
	b.Attachment1 = a1
	b.Width0 = 1.2
	b.Width1 = 0.2
	b.FaceCamera = true
	b.LightEmission = 0.6
	b.Texture = FxAssets.vfx_speed_lines
	b.TextureMode = Enum.TextureMode.Stretch
	b.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	b.Parent = p
	return { part = p, beam = b, a0 = a0, a1 = a1, offAt = 0 }
end

local function topPoint(model: Model): Vector3?
	local ok, cf, size = pcall(function()
		local c, sz = model:GetBoundingBox()
		return c, sz
	end)
	if ok then
		return cf.Position + Vector3.new(0, size.Y * 0.5, 0)
	end
	local root = model.PrimaryPart
	return if root then root.Position + Vector3.new(0, 2, 0) else nil
end

-- The one-off flee puff: smoke at the feet, sweat above the head, speed lines behind. The caller applies the
-- 3 s per-creature cooldown.
function CreatureHit.fleePuff(model: Model)
	local root = model.PrimaryPart
	if not root then
		return
	end
	local low = FxSettings.low()
	local smokeN, sweatN = VfxMath.fleeCounts(low)
	local head = topPoint(model) or root.Position
	Effects.emit({ pos = root.Position, colour = Color3.new(1, 1, 1), smoke = smokeN })
	Effects.emit({ pos = head, colour = Color3.new(1, 1, 1), dir = Vector3.yAxis, sweat = sweatN })
	local s = stateOf(model)
	local behind = Vector3.zero
	if s.lastPos then
		local d = root.Position - s.lastPos
		if d.Magnitude > 0.01 then
			behind = -d.Unit
		end
	end
	if FxAssets.vfx_speed_lines ~= "" and not low and behind.Magnitude > 0 and #beamLive < 4 then
		local rig = takeBeam()
		local mid = root.Position
		rig.part.Position = mid
		rig.a0.WorldPosition = mid
		rig.a1.WorldPosition = mid + behind * 4
		rig.offAt = os.clock() + 0.3
		rig.part.Parent = Workspace
		table.insert(beamLive, rig)
	end
	Stickers.clearCreature(model)
end

-- Fleeing true: a pale dust trail on the creature while it runs; false: it stops. At most 6 at once.
function CreatureHit.setFleeing(model: Model, on: boolean)
	local s = stateOf(model)
	if on then
		active[model] = true
		if not s.flee and fleeCount < MAX_FLEE_EMITTERS and model.PrimaryPart then
			local e = Instance.new("ParticleEmitter")
			e:SetAttribute("FxOwned", true) -- not a baked template effect: CreatureFx leaves it alone
			e.Name = "FleeDust"
			FxSettings.texture(e, FxAssets.vfx_smoke_puff)
			e.Color = ColorSequence.new(Color3.fromRGB(0xF4, 0xF1, 0xFF))
			e.Lifetime = NumberRange.new(0.4, 0.6)
			e.Speed = NumberRange.new(1, 3)
			e.SpreadAngle = Vector2.new(40, 40)
			e.Drag = 4
			e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(1, 1.8) })
			e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1) })
			e.Rate = if FxSettings.low() then 4 else 9
			e.Parent = model.PrimaryPart
			s.flee = e
			fleeCount += 1
		end
	elseif s.flee then
		s.flee:Destroy()
		s.flee = nil
		fleeCount = math.max(0, fleeCount - 1)
	end
end

-------------------------------------------------------------------------------- lifecycle
function CreatureHit.remove(model: Model)
	local s = states[model]
	if not s then
		return
	end
	states[model] = nil
	active[model] = nil
	restoreJoint(s)
	if s.highlight then
		s.highlight:Destroy()
	end
	if s.drip then
		s.drip:Destroy()
	end
	if s.dripAtt then
		s.dripAtt:Destroy()
	end
	if s.flee then
		s.flee:Destroy()
		fleeCount = math.max(0, fleeCount - 1)
	end
	Stickers.clearCreature(model)
end

local function step(dt: number)
	local now = os.clock()
	for model in active do
		local s = states[model]
		if not s or not model.Parent then
			active[model] = nil
		else
			local busy = false
			if s.hitAt >= 0 then
				if now - s.hitAt < 0.1 then
					busy = true
				else
					s.hitAt = -1
				end
				applyFill(s) -- also writes the settled values once the flash is over
			end
			if s.spinT >= 0 then
				local joint, base = s.joint, s.jointBase
				if joint and base and joint.Parent then
					s.spinT += dt
					local t = math.min(s.spinT, FB.tameSpinSeconds)
					local a = JuiceMath.spinAngle(t, FB.tameSpinSeconds, FB.tameSpinTurns)
					joint.C0 = CFrame.new(0, 0.6 * JuiceMath.spinGlow(t, FB.tameSpinSeconds), 0) * CFrame.Angles(0, a, 0) * base
					busy = s.spinT < FB.tameSpinSeconds + 1.5 -- hold the last pose; the model is usually gone by then
				else
					s.spinT = -1
				end
			elseif s.wobbleT >= 0 then
				local ts = model:GetAttribute("CineTimeScale")
				-- pass 9: a crit's hit-stop holds the wobble (HitStop.scale is 0 for 30 to 50 ms)
				s.wobbleT += dt * (if type(ts) == "number" then ts else 1) * HitStop.scale(model)
				local joint, base = s.joint, s.jointBase
				if s.wobbleT > 0.8 or not joint or not base or not joint.Parent then
					restoreJoint(s)
				else
					local w = VfxMath.wobble(s.wobbleT, s.wobbleAmp)
					-- along the shot, plus a little dip so the body reads as squashed by the splat, and (pass 9) a flinch:
					-- a tilt away from the shot about the horizontal axis across it
					local flinch = CFrame.identity
					local axis = Vector3.yAxis:Cross(s.wobbleDir)
					if axis.Magnitude > 1e-3 then
						flinch = CFrame.fromAxisAngle(axis.Unit, math.rad(JuiceMath.flinchDeg(w, s.wobbleAmp, FB.flinchDeg * (s.wobbleK or 1), s.wobbleCrit)))
					end
					joint.C0 = CFrame.new(s.wobbleDir * w - Vector3.new(0, math.abs(w) * 0.45, 0)) * flinch * base
					busy = true
				end
			end
			local root = model.PrimaryPart
			if s.flee and root then
				busy = true
				s.lastPos = root.Position
			end
			if not busy then
				active[model] = nil
			end
		end
	end
	for i = #beamLive, 1, -1 do
		local rig = beamLive[i]
		if now >= rig.offAt then
			rig.part.Parent = nil
			table.remove(beamLive, i)
			table.insert(beamPool, rig)
		end
	end
end

function CreatureHit.start()
	if started then
		return
	end
	started = true
	RunService.RenderStepped:Connect(step)
	CollectionService:GetInstanceRemovedSignal(World.Tags.LiveCreature):Connect(function(inst)
		if inst:IsA("Model") then
			CreatureHit.remove(inst)
		end
	end)
end

return CreatureHit
