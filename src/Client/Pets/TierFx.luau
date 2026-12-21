--!strict
-- look12: what a luck tier looks like ON the animal (Cameron 21 Dec: "each model should upgrade as it upgrades, to gold,
-- or glowing"). Gold: the body turns gold (PetDress) with a warm rim, halo and sparkles. Rainbow: the whole body cycles
-- through the colours. Cosmic: a deep violet body with a pulsing starlight rim and a swirl of stars. Used on our pen
-- copies, our followers and the caught animal while its tier lands (UI/PetPopup), so the upgrade is seen happening.
-- One attachment, three emitters, one light and one Highlight each; the colour cycle is one 12 Hz task that runs only
-- while a Rainbow or Cosmic animal is up. Highlights are capped (HIGHLIGHTS), the rest of the look is not.

local Blaster = script.Parent.Parent:WaitForChild("Blaster")
local FxAssets = require(Blaster:WaitForChild("FxAssets")) :: any
local FxSettings = require(Blaster:WaitForChild("FxSettings")) :: any
local VariantSpec = require(script.Parent.VariantSpec)

local TierFx = {}

TierFx.HIGHLIGHTS = 16
local FX, HL = "LuckAura", "LuckTierGlow"
local PRISM = { 0xFF4D4D, 0xFFB23D, 0xFFE84D, 0x4DE07A, 0x4DB8FF, 0x9A6BFF, 0xFF5FD2 }

type Live = { tier: string, spec: any, att: Attachment, hl: Highlight?, light: PointLight, halo: ParticleEmitter }
local live: { [Model]: Live } = {}
local highlights = 0
local running = false

local function c3(hex: number): Color3
	return Color3.fromHex(string.format("%06x", hex))
end

local function seq(list: { [number]: number }): ColorSequence
	local pts = {}
	for i, h in list do
		table.insert(pts, ColorSequenceKeypoint.new((i - 1) / (#list - 1), c3(h)))
	end
	return ColorSequence.new(pts)
end

local function cycle()
	if running then
		return
	end
	running = true
	task.spawn(function()
		while true do
			local any = false
			local now = os.clock()
			for model, l in live do
				if not model.Parent then
					TierFx.clear(model)
				elseif l.spec.cycle then
					any = true
					local c = Color3.fromHSV((now / l.spec.cycle) % 1, 0.75, 1)
					if l.hl then
						l.hl.FillColor = c
						l.hl.OutlineColor = Color3.fromHSV((now / l.spec.cycle + 0.35) % 1, 0.35, 1)
					end
					l.light.Color = c
					l.halo.Color = ColorSequence.new(c)
				elseif l.spec.pulse then
					any = true
					local k = 0.5 + 0.5 * math.sin(now * math.pi * 2 / l.spec.pulse)
					if l.hl then
						l.hl.FillColor = c3(0x24085E):Lerp(c3(0x7A2BFF), k)
						l.hl.OutlineColor = c3(0x8E6BFF):Lerp(c3(0xFFFFFF), k)
					end
					l.light.Brightness = l.spec.light * (0.7 + 0.5 * k)
				end
			end
			if not any then
				running = false
				return
			end
			task.wait(1 / 12)
		end
	end)
end

function TierFx.clear(model: Model)
	local l = live[model]
	if not l then
		return
	end
	live[model] = nil
	if l.hl then
		highlights -= 1
		l.hl:Destroy()
	end
	l.att:Destroy()
end

local function emitter(parent: Attachment, tex: string, props: { [string]: any }): ParticleEmitter
	local p = Instance.new("ParticleEmitter")
	FxSettings.texture(p, tex)
	p.LightEmission = 1
	p.LightInfluence = 0
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = parent
	return p
end

-- Puts the tier's look on the model, or takes it off (nil, "Normal"). Safe to call again with the same tier.
function TierFx.set(model: Model, tier: string?)
	local spec = if tier then VariantSpec.luck[tier] else nil
	local have = live[model]
	if have and have.tier == tier and have.att.Parent then
		return
	end
	TierFx.clear(model)
	local root = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
	if not spec or not tier or not root then
		return
	end
	local cf, size = model:GetBoundingBox()
	local big = math.clamp(math.max(size.X, size.Y, size.Z), 2, 16)
	local low = FxSettings.low()
	local att = Instance.new("Attachment")
	att.Name = FX
	att:SetAttribute("Tier", tier)
	att.Parent = root
	att.WorldPosition = cf.Position
	-- the halo: one soft disc behind the animal, always there
	local halo = emitter(att, FxAssets.glow_soft, {
		Color = ColorSequence.new(c3(spec.ring)), Rate = 1.2, Lifetime = NumberRange.new(2), Speed = NumberRange.new(0), LockedToPart = true,
		ZOffset = -big * 0.6, Size = NumberSequence.new(big * 1.15), Rotation = NumberRange.new(0, 360),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, spec.halo), NumberSequenceKeypoint.new(1, 1) }),
	})
	halo:Emit(1)
	-- sparkles off the body, in the tier's colours
	local colours = if tier == "Rainbow" then seq(PRISM) elseif tier == "Cosmic" then seq({ 0xFFFFFF, 0xB79BFF, 0x59D8FF }) else seq({ 0xFFFFFF, 0xFFE27A, 0xFFB800 })
	emitter(att, FxAssets.sparkle_4pt, {
		Color = colours, Rate = if low then spec.sparks * 0.35 else spec.sparks, Lifetime = NumberRange.new(0.7, 1.3), Speed = NumberRange.new(big * 0.25, big * 0.5),
		SpreadAngle = Vector2.new(180, 180), Rotation = NumberRange.new(0, 90), RotSpeed = NumberRange.new(-90, 90), Drag = 1.5,
		Acceleration = Vector3.new(0, big * 0.25, 0),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.2, big * 0.13), NumberSequenceKeypoint.new(1, 0) }),
	})
	-- rings that open out round its feet
	if tier ~= "Gold" and not low then
		local feet = Instance.new("Attachment")
		feet.Name = "Feet"
		feet.Parent = att.Parent
		feet.WorldPosition = cf.Position - Vector3.new(0, size.Y / 2 - 0.15, 0)
		att.Destroying:Once(function()
			feet:Destroy()
		end)
		emitter(feet, FxAssets.vfx_ring, {
			Color = colours, Rate = 0.9, Lifetime = NumberRange.new(1.4), Speed = NumberRange.new(0.02), LockedToPart = true,
			Orientation = Enum.ParticleOrientation.VelocityPerpendicular, EmissionDirection = Enum.NormalId.Top,
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, big * 0.4), NumberSequenceKeypoint.new(1, big * 1.6) }),
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.25), NumberSequenceKeypoint.new(1, 1) }),
		})
	end
	local light = Instance.new("PointLight")
	light.Color = c3(spec.ring)
	light.Range = spec.range
	light.Brightness = spec.light
	light.Shadows = false
	light.Parent = att
	local hl: Highlight? = nil
	if highlights < TierFx.HIGHLIGHTS then
		highlights += 1
		local h = Instance.new("Highlight")
		h.Name = HL
		h.DepthMode = Enum.HighlightDepthMode.Occluded
		h.FillColor = c3(spec.fill)
		h.FillTransparency = spec.fillT
		h.OutlineColor = c3(spec.outline)
		h.OutlineTransparency = spec.outlineT
		h.Adornee = model
		h.Parent = model
		hl = h
	end
	live[model] = { tier = tier, spec = spec, att = att, hl = hl, light = light, halo = halo }
	model.Destroying:Once(function()
		TierFx.clear(model)
	end)
	if spec.cycle or spec.pulse then
		cycle()
	end
end

-- The moment it lands: one bright burst from the body.
function TierFx.burst(model: Model, tier: string)
	local l = live[model]
	if not l then
		return
	end
	local n = if tier == "Cosmic" then 60 elseif tier == "Rainbow" then 40 else 26
	for _, e in l.att:GetChildren() do
		if e:IsA("ParticleEmitter") and e ~= l.halo then
			e:Emit(if FxSettings.low() then n // 3 else n)
		end
	end
end

return TierFx
