--!strict
-- Pen visual effects: the floating coin, the landing dust ring with a sparkle, and the rare
-- shimmer. Everything is pooled and capped, local to this client and cosmetic. The curves live in
-- PenPose and the caps in PenBudget; this file only owns Instances.

local Workspace = game:GetService("Workspace")

local Blaster = script.Parent.Parent:WaitForChild("Blaster")
local FxAssets = require(Blaster:WaitForChild("FxAssets")) :: any
local FxSettings = require(Blaster:WaitForChild("FxSettings")) :: any
local PenPose = require(script.Parent.PenPose)

local PenFx = {}

local MAX_COINS = 4
local MAX_BURSTS = 3
local GOLD = Color3.fromRGB(255, 201, 60)
local INK = Color3.fromRGB(27, 27, 47)
local DUST = Color3.fromRGB(232, 220, 192)

local function anchorPart(name: string): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Transparency = 1
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	return p
end

------------------------------------------------------------------------ coins
type Coin = { part: Part, label: TextLabel, stroke: UIStroke, gui: BillboardGui, t: number, base: Vector3, busy: boolean }
local coins: { Coin } = {}

local function newCoin(): Coin
	local part = anchorPart("PenCoin")
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(120, 40)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 120
	gui.Enabled = false
	gui.Adornee = part
	gui.Parent = part
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBlack
	label.TextSize = 26
	label.TextColor3 = GOLD
	label.Parent = gui
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Color = INK
	stroke.Parent = label
	return { part = part, label = label, stroke = stroke, gui = gui, t = 0, base = Vector3.zero, busy = false }
end

-- Shows a floating "+N" above worldPos. Returns false when every slot is busy (the cap).
function PenFx.coin(worldPos: Vector3, text: string): boolean
	local c: Coin? = nil
	for _, k in coins do
		if not k.busy then
			c = k
			break
		end
	end
	if not c and #coins < MAX_COINS then
		c = newCoin()
		table.insert(coins, c)
	end
	if not c then
		return false
	end
	c.busy, c.t, c.base = true, 0, worldPos
	c.label.Text = text
	c.part.CFrame = CFrame.new(worldPos)
	c.part.Parent = Workspace
	c.gui.Enabled = true
	return true
end

------------------------------------------------------------------------ bursts (dust ring and sparkle)
type Burst = { part: Part, dust: ParticleEmitter, spark: ParticleEmitter, freeAt: number }
local bursts: { Burst } = {}

local function newBurst(): Burst
	local part = anchorPart("PenBurst")
	local dust = Instance.new("ParticleEmitter")
	FxSettings.texture(dust, FxAssets.vfx_smoke_puff)
	-- a flat disc seen from above: particles leave its rim outwards, which reads as a dust ring
	dust.Shape = Enum.ParticleEmitterShape.Disc
	dust.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	dust.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	dust.EmissionDirection = Enum.NormalId.Top
	dust.Color = ColorSequence.new(DUST)
	dust.Lifetime = NumberRange.new(0.35, 0.55)
	dust.Speed = NumberRange.new(6, 9)
	dust.SpreadAngle = Vector2.new(0, 0)
	dust.Drag = 4
	dust.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 2.2) })
	dust.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
	dust.Rate = 0
	dust.Parent = part
	local spark = Instance.new("ParticleEmitter")
	FxSettings.texture(spark, FxAssets.sparkle_4pt)
	spark.Shape = Enum.ParticleEmitterShape.Sphere
	spark.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	spark.Color = ColorSequence.new(Color3.fromRGB(255, 243, 176))
	spark.LightEmission = 1
	spark.Lifetime = NumberRange.new(0.5, 0.9)
	spark.Speed = NumberRange.new(2, 5)
	spark.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	spark.Rate = 0
	spark.Parent = part
	return { part = part, dust = dust, spark = spark, freeAt = 0 }
end

local function takeBurst(now: number): Burst?
	for _, b in bursts do
		if now >= b.freeAt then
			return b
		end
	end
	if #bursts < MAX_BURSTS then
		local b = newBurst()
		table.insert(bursts, b)
		return b
	end
	return nil
end

-- Landing: a dust ring at the feet (radius scales the speed) and a small sparkle above.
function PenFx.land(feet: Vector3, radius: number, height: number, tint: Color3?, low: boolean)
	local now = os.clock()
	local b = takeBurst(now)
	if not b then
		return
	end
	b.freeAt = now + 1.2
	b.part.CFrame = CFrame.new(feet + Vector3.new(0, 0.2, 0))
	b.part.Parent = Workspace
	b.dust.Speed = NumberRange.new(4 + radius, 6 + radius * 1.4)
	b.dust:Emit(if low then 5 else 14)
	if not low then
		b.spark.Color = ColorSequence.new(tint or Color3.fromRGB(255, 243, 176))
		b.part.CFrame = CFrame.new(feet + Vector3.new(0, 0.2 + height * 0.5, 0))
		b.spark:Emit(6)
	end
end

-- One sparkle at a point (the shimmer sweep calls this a few times up the body).
function PenFx.sparkle(at: Vector3, tint: Color3, count: number)
	local now = os.clock()
	local b = takeBurst(now)
	if not b then
		return
	end
	b.freeAt = now + 1.0
	b.part.CFrame = CFrame.new(at)
	b.part.Parent = Workspace
	b.spark.Color = ColorSequence.new(tint)
	b.spark:Emit(count)
end

------------------------------------------------------------------------ frame step
function PenFx.step(dt: number)
	for _, c in coins do
		if c.busy then
			c.t += dt
			if c.t >= PenPose.COIN_TOTAL then
				c.busy = false
				c.gui.Enabled = false
				c.part.Parent = nil
			else
				local rise, alpha, scale = PenPose.coin(c.t)
				c.part.CFrame = CFrame.new(c.base + Vector3.new(0, rise, 0))
				c.label.TextTransparency = alpha
				c.stroke.Transparency = alpha
				c.gui.Size = UDim2.fromOffset(120 * scale, 40 * scale)
				c.label.TextSize = math.floor(26 * scale)
			end
		end
	end
end

function PenFx.coinBusy(): boolean
	for _, c in coins do
		if not c.busy then
			return false
		end
	end
	return #coins >= MAX_COINS
end

return PenFx
