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
	root.Parent = Workspace
	return root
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
	}
	session = s

	local fadeIn, hold, fadeOut = FxMath.takeoverPhases(duration)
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
