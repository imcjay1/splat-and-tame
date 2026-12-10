--!strict
-- Client side of the Secret tame announcement (Announcement kind SkyTakeover:
-- { userId, displayName, creatureId, palette: {number}, duration }).
-- For `duration` seconds the sky shifts to the creature's palette (Lighting.Atmosphere plus a
-- ColorCorrection), then everything is restored; a tall Beam pillar marks the owner's plot and is
-- visible from anywhere. Camera cinematics stay with the Interface role.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Contracts = Shared:WaitForChild("Contracts")
local Net = require(Contracts:WaitForChild("Net")) :: any
local Events = require(Contracts:WaitForChild("Events")) :: any
local World = require(Contracts:WaitForChild("World")) :: any
local FxMath = require(script.Parent.FxMath)
local FxAssets = require(script.Parent.FxAssets)
local FxSettings = require(script.Parent.FxSettings)
local VfxMath = require(script.Parent.VfxMath)
local RunService = game:GetService("RunService")

local SkyTakeover = {}

local PILLAR_HEIGHT = 1200
local PILLAR_WIDTH = 8

type Session = {
	token: number,
	atmosphere: Atmosphere,
	createdAtmosphere: boolean,
	original: { Color: Color3, Decay: Color3, Density: number, Haze: number, Glare: number },
	cc: ColorCorrectionEffect,
	pillarRoot: Part?,
	ribbonRoots: { Part },
	ribbonBeams: { Beam },
	ribbonColours: { Color3 },
	step: RBXScriptConnection?,
	t0: number,
	phases: { number },
}

local session: Session? = nil
local tokenCounter = 0
local started = false

local function colour(hex: number): Color3
	local r, g, b = FxMath.hexToRGB(hex)
	return Color3.fromRGB(r, g, b)
end

local function tween(instance: Instance, seconds: number, props: { [string]: any }, style: Enum.EasingStyle?)
	TweenService:Create(instance, TweenInfo.new(math.max(0.05, seconds), style or Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), props):Play()
end

-- The owner's plot Pen if we can find it, else the owner's character, else nothing.
local function pillarPosition(userId: number): Vector3?
	local owner = Players:GetPlayerByUserId(userId)
	if not owner then
		return nil
	end
	local idx = owner:GetAttribute(World.PlayerAttributes.PlotIndex)
	local plots = Workspace:FindFirstChild(World.Folders.Plots)
	local plot = if type(idx) == "number" and plots then plots:FindFirstChild("Plot" .. idx) else nil
	if plot then
		local pen = plot:FindFirstChild(World.PlotParts.Pen, true)
		if pen and pen:IsA("BasePart") then
			return pen.Position
		end
		if plot:IsA("Model") then
			return plot:GetPivot().Position
		end
	end
	local char = owner.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") then
		return hrp.Position
	end
	return nil
end

local function buildPillar(position: Vector3, main: Color3, accent: Color3): Part
	local root = Instance.new("Part")
	root.Name = "SkyTakeoverPillar"
	root.Anchored = true
	root.CanCollide = false
	root.CanTouch = false
	root.CanQuery = false
	root.Transparency = 1
	root.Size = Vector3.one
	root.Position = position
	local bottom = Instance.new("Attachment")
	bottom.Position = Vector3.new(0, -2, 0)
	bottom.Parent = root
	local top = Instance.new("Attachment")
	top.Position = Vector3.new(0, PILLAR_HEIGHT, 0)
	top.Parent = root
	-- two crossed beams so the pillar reads from every side
	for i = 1, 2 do
		local beam = Instance.new("Beam")
		beam.Attachment0 = bottom
		beam.Attachment1 = top
		beam.Width0 = PILLAR_WIDTH
		beam.Width1 = PILLAR_WIDTH * 0.6
		beam.FaceCamera = i == 1
		beam.LightEmission = 1
		beam.LightInfluence = 0
		beam.Segments = 1
		beam.Color = ColorSequence.new(main, accent)
		beam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 0.85) })
		beam.Parent = root
	end
	-- sparkles rising up the pillar
	local sparks = Instance.new("ParticleEmitter")
	sparks.Name = "PillarSparks"
	FxSettings.texture(sparks, FxAssets.sparkle_4pt)
	sparks.Color = ColorSequence.new(accent:Lerp(Color3.new(1, 1, 1), 0.4))
	sparks.LightEmission = 1
	sparks.Lifetime = NumberRange.new(1.5, 2.5)
	sparks.Speed = NumberRange.new(30)
	sparks.EmissionDirection = Enum.NormalId.Top
	sparks.SpreadAngle = Vector2.new(6, 6)
	sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2.5), NumberSequenceKeypoint.new(1, 0) })
	sparks.Rate = if FxSettings.low() then 8 else 20
	sparks.Parent = bottom
	root.Parent = Workspace
	return root
end

-- Three aurora ribbons high in the sky: Beams between two attachments on anchored invisible parts,
-- 500 to 700 studs up, spanning 1,200 studs, in the creature's palette.
local function buildRibbons(s: Session, palette: { Color3 })
	local cam = Workspace.CurrentCamera
	local centre = if cam then cam.CFrame.Position else Vector3.zero
	local rng = Random.new()
	for i = 1, 3 do
		local part = Instance.new("Part")
		part.Name = "SkyRibbon" .. i
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.Transparency = 1
		part.Size = Vector3.one
		local ang = (i - 1) / 3 * math.pi * 2 + rng:NextNumber() * 0.5
		local dist = 200 + rng:NextNumber() * 250
		part.Position = Vector3.new(centre.X + math.cos(ang) * dist, centre.Y + 500 + rng:NextNumber() * 200, centre.Z + math.sin(ang) * dist)
		local along = Vector3.new(-math.sin(ang), 0.05 * (i - 2), math.cos(ang)).Unit
		local a0 = Instance.new("Attachment")
		a0.Position = -along * 600
		a0.Parent = part
		local a1 = Instance.new("Attachment")
		a1.Position = along * 600
		a1.Parent = part
		local beam = Instance.new("Beam")
		beam.Attachment0 = a0
		beam.Attachment1 = a1
		beam.Width0 = 90
		beam.Width1 = 90
		beam.CurveSize0 = 120
		beam.CurveSize1 = -120
		beam.Segments = 20
		beam.FaceCamera = true
		beam.LightEmission = 1
		beam.LightInfluence = 0
		beam.TextureSpeed = if FxSettings.reduced() then 0 else 0.15
		beam.TextureMode = Enum.TextureMode.Stretch
		if FxAssets.vfx_aurora_ribbon ~= "" then
			beam.Texture = FxAssets.vfx_aurora_ribbon
		end
		local c1 = palette[(i - 1) % #palette + 1]
		local c2 = palette[i % #palette + 1]
		beam.Color = ColorSequence.new(c1, c2)
		beam.Transparency = NumberSequence.new(1)
		beam.Parent = part
		part.Parent = Workspace
		table.insert(s.ribbonRoots, part)
		table.insert(s.ribbonBeams, beam)
	end
end

local function stepRibbons(s: Session)
	local t = os.clock() - s.t0
	local w = VfxMath.phaseWeight(t, s.phases[1], s.phases[2], s.phases[3])
	for i, beam in s.ribbonBeams do
		local wave = 0.5 + 0.5 * math.sin(t * 0.8 + i * 2.1)
		local tr = VfxMath.ribbonTransparency(w, wave)
		beam.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.5, tr),
			NumberSequenceKeypoint.new(1, 1),
		})
	end
end

local function restore(s: Session, fadeOut: number)
	tween(s.atmosphere, fadeOut, {
		Color = s.original.Color, Decay = s.original.Decay, Density = s.original.Density,
		Haze = s.original.Haze, Glare = s.original.Glare,
	})
	tween(s.cc, fadeOut, { TintColor = Color3.new(1, 1, 1), Saturation = 0, Brightness = 0, Contrast = 0 })
end

local function finish(s: Session)
	if s.pillarRoot then
		s.pillarRoot:Destroy()
	end
	if s.step then
		s.step:Disconnect()
	end
	for _, r in s.ribbonRoots do
		r:Destroy()
	end
	s.cc:Destroy()
	if s.createdAtmosphere then
		s.atmosphere:Destroy()
	end
	if session == s then
		session = nil
	end
end

local function play(data: any)
	if type(data) ~= "table" or type(data.palette) ~= "table" then
		return
	end
	local duration = if type(data.duration) == "number" then data.duration else 10
	local main = colour(data.palette[1] or 0x3C4A5C)
	local accent = colour(data.palette[2] or data.palette[1] or 0x3FE0D0)

	-- a new takeover replaces a running one: restore its sky first so originals are never lost
	local previous = session
	if previous then
		previous.token = -1
		finish(previous)
	end

	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	local created = false
	if not atmosphere then
		atmosphere = Instance.new("Atmosphere")
		atmosphere.Density = 0.25
		atmosphere.Haze = 0
		atmosphere.Parent = Lighting
		created = true
	end
	tokenCounter += 1
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "SkyTakeoverCC"
	cc.Parent = Lighting
	local s: Session = {
		token = tokenCounter,
		atmosphere = atmosphere :: Atmosphere,
		createdAtmosphere = created,
		original = {
			Color = (atmosphere :: Atmosphere).Color,
			Decay = (atmosphere :: Atmosphere).Decay,
			Density = (atmosphere :: Atmosphere).Density,
			Haze = (atmosphere :: Atmosphere).Haze,
			Glare = (atmosphere :: Atmosphere).Glare,
		},
		cc = cc,
		pillarRoot = nil,
		ribbonRoots = {},
		ribbonBeams = {},
		ribbonColours = {},
		step = nil,
		t0 = os.clock(),
		phases = { 0, 0, 0 },
	}
	session = s

	local fadeIn, hold, fadeOut = FxMath.takeoverPhases(duration)
	s.phases = { fadeIn, hold, fadeOut }
	local palette: { Color3 } = {}
	for _, hex in data.palette do
		if type(hex) == "number" then
			table.insert(palette, colour(hex))
		end
	end
	if #palette == 0 then
		palette = { main, accent }
	end
	buildRibbons(s, palette)
	s.step = RunService.RenderStepped:Connect(function()
		stepRibbons(s)
	end)
	tween(s.atmosphere, fadeIn, {
		Color = main, Decay = accent, Density = math.max(s.original.Density, 0.45), Haze = 2.2, Glare = 0.6,
	})
	tween(cc, fadeIn, { TintColor = main:Lerp(Color3.new(1, 1, 1), 0.6), Saturation = 0.25, Brightness = -0.04, Contrast = 0.08 })

	local pos = pillarPosition(if type(data.userId) == "number" then data.userId else 0)
	if pos then
		s.pillarRoot = buildPillar(pos, main, accent)
	end

	task.delay(fadeIn + hold, function()
		if session == s then
			restore(s, fadeOut)
		end
	end)
	task.delay(duration, function()
		if session == s then
			finish(s)
		end
	end)
end

-- True while a takeover is running (the Golden Flock tint stands aside for it).
function SkyTakeover.isActive(): boolean
	return session ~= nil
end

function SkyTakeover.start()
	if started then
		return
	end
	started = true
	Net.onEvent("Announcement", function(kind: string, data: any)
		if kind == Events.Announcements.SkyTakeover then
			local ok, err = pcall(play, data)
			if not ok then
				warn("SkyTakeover failed: " .. tostring(err))
			end
		end
	end)
end

return SkyTakeover
