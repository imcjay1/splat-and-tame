--!strict
-- Look and motion of the server's tame bubbles (Workspace.CreatureBubbles, part "TameBubble"), client-local:
-- glass look, swirl and rim sparkles, a spawn pop with a gentle 2 Hz wobble, the suck-in (sparkles drawn
-- inward as the creature is captured), a launch trail, and a pop burst plus ring where it lands.
-- The server owns the bubble's position, size and lifetime; only local appearance changes here.

local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")

local Effects = require(script.Parent.Effects)
local FxAssets = require(script.Parent.FxAssets)
local FxSettings = require(script.Parent.FxSettings)
local Sfx = require(script.Parent.Sfx)

local BubbleFx = {}

local LAUNCH_FX = false -- pass 4: Client/Fx draws the launch trail and sparkle stream

type Bubble = { part: Part, born: number, baseSize: Vector3, colour: Color3, trail: Trail?, ringRoot: Instance? }

local live: { [Part]: Bubble } = {}
local started = false

local function seq(a: number, b: number): NumberSequence
	return NumberSequence.new({ NumberSequenceKeypoint.new(0, a), NumberSequenceKeypoint.new(1, b) })
end

local function scaleFactor(age: number): number
	-- 0.2 to 1.15 to 1 over 0.25 s
	if age >= 0.25 then
		return 1
	elseif age < 0.15 then
		return 0.2 + (1.15 - 0.2) * (age / 0.15)
	end
	return 1.15 - 0.15 * ((age - 0.15) / 0.10)
end

local function build(part: Part)
	if live[part] then
		return
	end
	local rawColour = part:GetAttribute("Colour")
	local colour = if type(rawColour) == "number" then Effects.colour3(rawColour) else Color3.new(1, 1, 1)
	local low = FxSettings.low()
	local b: Bubble = { part = part, born = os.clock(), baseSize = part.Size, colour = colour }
	live[part] = b

	-- glass look
	part.Material = Enum.Material.Glass
	part.Transparency = 0.5
	part.Color = colour:Lerp(Color3.new(1, 1, 1), 0.4)

	local h = Instance.new("Highlight")
	h.Name = "BubbleRim"
	h.FillTransparency = 1
	h.OutlineColor = Color3.new(1, 1, 1)
	h.OutlineTransparency = 0.3
	h.Adornee = part
	h.Parent = part

	local size = math.max(part.Size.X, 1)
	-- slow swirl locked to the bubble
	local swirl = Instance.new("ParticleEmitter")
	swirl:SetAttribute("FxOwned", true) -- not a baked template effect: CreatureFx leaves it alone
	swirl.Name = "BubbleSwirl"
	FxSettings.texture(swirl, FxAssets.vfx_bubble_swirl)
	swirl.Rate = 3
	swirl.LockedToPart = true
	swirl.Lifetime = NumberRange.new(1.2)
	swirl.Speed = NumberRange.new(0)
	swirl.RotSpeed = NumberRange.new(90)
	swirl.Size = NumberSequence.new(size * 1.2)
	swirl.Transparency = seq(0.6, 1)
	swirl.Parent = part

	-- rim sparkle
	local rim = Instance.new("ParticleEmitter")
	rim:SetAttribute("FxOwned", true) -- not a baked template effect: CreatureFx leaves it alone
	rim.Name = "BubbleRimSparkle"
	FxSettings.texture(rim, FxAssets.sparkle_4pt)
	rim.Rate = if low then 8 else 20
	rim.Lifetime = NumberRange.new(0.4, 0.7)
	rim.Speed = NumberRange.new(0.5, 2)
	rim.SpreadAngle = Vector2.new(180, 180)
	rim.Shape = Enum.ParticleEmitterShape.Sphere
	rim.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	rim.Size = seq(0.7, 0)
	rim.LightEmission = 1
	rim.Parent = part

	-- suck-in: a one-off ring of sparkles on the bubble surface drawn inward to the creature
	local suck = Instance.new("ParticleEmitter")
	suck:SetAttribute("FxOwned", true) -- not a baked template effect: CreatureFx leaves it alone
	suck.Name = "BubbleSuckIn"
	FxSettings.texture(suck, FxAssets.sparkle_4pt)
	suck.Rate = 0
	suck.Lifetime = NumberRange.new(0.3)
	suck.Speed = NumberRange.new(size * 3)
	suck.Shape = Enum.ParticleEmitterShape.Sphere
	suck.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	suck.ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward
	suck.Size = seq(0.9, 0.1)
	suck.LightEmission = 1
	suck.Color = ColorSequence.new(colour:Lerp(Color3.new(1, 1, 1), 0.5))
	suck.Parent = part
	suck:Emit(if low then 8 else 18)

	-- launch: trail plus a rising sparkle stream. Pass 4: Client/Fx (FxTame) owns both, scaled by rarity,
	-- so these stay off (LAUNCH_FX) to avoid two trails and two streams on every bubble.
	if LAUNCH_FX and not low then
		local a0 = Instance.new("Attachment")
		a0.Position = Vector3.new(0, size * 0.3, 0)
		a0.Parent = part
		local a1 = Instance.new("Attachment")
		a1.Position = Vector3.new(0, -size * 0.3, 0)
		a1.Parent = part
		local tr = Instance.new("Trail")
		tr:SetAttribute("FxOwned", true) -- not a baked template effect: CreatureFx leaves it alone
		tr.Name = "BubbleTrail"
		tr.Attachment0 = a0
		tr.Attachment1 = a1
		tr.Lifetime = 0.4
		tr.FaceCamera = true
		tr.LightEmission = 0.6
		tr.Color = ColorSequence.new(Color3.new(1, 1, 1), colour)
		tr.Transparency = seq(0.2, 1)
		tr.WidthScale = seq(1.2, 0)
		tr.Parent = part
		b.trail = tr
	end
	local stream = Instance.new("ParticleEmitter")
	stream:SetAttribute("FxOwned", true) -- not a baked template effect: CreatureFx leaves it alone
	stream.Enabled = LAUNCH_FX
	stream.Name = "BubbleStream"
	FxSettings.texture(stream, FxAssets.sparkle_4pt)
	stream.Rate = if low then 12 else 30
	stream.Lifetime = NumberRange.new(0.5, 0.8)
	stream.Speed = NumberRange.new(1, 3)
	stream.Acceleration = Vector3.new(0, 4, 0)
	stream.SpreadAngle = Vector2.new(40, 40)
	stream.Size = seq(0.6, 0)
	stream.LightEmission = 1
	stream.Parent = part

	Sfx.play("bubbleLaunch", part.Position, 0.8, 0)

	part.Destroying:Connect(function()
		local bub = live[part]
		live[part] = nil
		if not bub then
			return
		end
		-- removed after a real flight means it reached the pen: pop, ring, chime
		if os.clock() - bub.born > 0.5 then
			local pos = part.Position
			Effects.emit({ pos = pos, colour = bub.colour, drops = 20, dropSpeed = NumberRange.new(8, 16), dropSpread = 180, dropAccel = -30, spark = 8, sparkColour = Color3.new(1, 1, 1), light = true })
			BubbleFx.ring(pos, bub.colour)
			Sfx.play("bubblePop", pos, 0.8, 0.05)
		end
	end)
end

-- A flat ring on the floor under `pos`: a thin neon disc that grows and fades (ImageLabel ring once uploaded).
local ringParams = RaycastParams.new()
ringParams.FilterType = Enum.RaycastFilterType.Exclude

function BubbleFx.ring(pos: Vector3, colour: Color3)
	local fx = Workspace:FindFirstChild("BlasterEffects")
	ringParams.FilterDescendantsInstances = if fx then { fx } else {}
	local r = Workspace:Raycast(pos, Vector3.new(0, -40, 0), ringParams)
	local at = if r then r.Position + Vector3.new(0, 0.1, 0) else pos
	local disc = Instance.new("Part")
	disc.Name = "BubbleRing"
	disc.Anchored = true
	disc.CanCollide = false
	disc.CanTouch = false
	disc.CanQuery = false
	disc.CastShadow = false
	disc.Material = Enum.Material.Neon
	disc.Color = colour
	disc.Shape = Enum.PartType.Cylinder
	disc.Size = Vector3.new(0.1, 2, 2)
	disc.CFrame = CFrame.new(at) * CFrame.Angles(0, 0, math.rad(90))
	disc.Transparency = 0.3
	disc.Parent = fx or Workspace
	local t0 = os.clock()
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local a = (os.clock() - t0) / 0.6
		if a >= 1 or not disc.Parent then
			conn:Disconnect()
			disc:Destroy()
			return
		end
		local e = a * a
		local d = 2 + 10 * e
		disc.Size = Vector3.new(0.1, d, d)
		disc.Transparency = 0.3 + 0.7 * e
	end)
end

local function step()
	local now = os.clock()
	local reduced = FxSettings.reduced()
	for part, b in live do
		if not part.Parent then
			live[part] = nil
		else
			local age = now - b.born
			local k = scaleFactor(age)
			if age > 0.25 and not reduced then
				-- 2 Hz, plus or minus 6 percent, alternating X and Y
				local w = 0.06 * math.sin((age - 0.25) * 2 * 2 * math.pi)
				part.Size = Vector3.new(b.baseSize.X * (1 + w), b.baseSize.Y * (1 - w), b.baseSize.Z)
			elseif age <= 0.25 then
				part.Size = b.baseSize * k
			else
				part.Size = b.baseSize
			end
		end
	end
end

function BubbleFx.start()
	if started then
		return
	end
	started = true
	RunService.RenderStepped:Connect(step)
	task.spawn(function()
		local bubbles = Workspace:WaitForChild("CreatureBubbles", 60)
		if not bubbles then
			return
		end
		local function check(d: Instance)
			if d:IsA("Part") and d.Name == "TameBubble" then
				build(d)
			end
		end
		for _, d in bubbles:GetDescendants() do
			check(d)
		end
		bubbles.DescendantAdded:Connect(check)
	end)
end

return BubbleFx
