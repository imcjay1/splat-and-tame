--!strict
-- Client side of the Secret tame announcement (Announcement kind SkyTakeover:
-- { userId, displayName, creatureId, palette: {number}, duration }).
-- Cameron, 21 Dec: "much less effect to the sky, it's a bit over the top". It used to recolour the atmosphere, the
-- ground and the light for ten seconds with aurora ribbons and an eight-stud pillar. Now a Secret is marked by one slim,
-- soft beam over the owner's plot for a few seconds, which others can notice or not; only the owner's own screen
-- takes a tint, of a few percent. The Atmosphere, the sky and the ground are never touched. The name stays because the
-- contract's does. Camera and card belong to the Interface role.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Contracts = Shared:WaitForChild("Contracts")
local Net = require(Contracts:WaitForChild("Net")) :: any
local Events = require(Contracts:WaitForChild("Events")) :: any
local World = require(Contracts:WaitForChild("World")) :: any
local FxMath = require(script.Parent.FxMath)
local FxAssets = require(script.Parent.FxAssets)
local FxSettings = require(script.Parent.FxSettings)

local SkyTakeover = {}

SkyTakeover.SECONDS = 5 -- the longest it lasts, whatever the announcement asks for
SkyTakeover.BEAM = { height = 70, width = 2.2, transparency = 0.55 }
SkyTakeover.TINT = 0.04 -- owner only

type Session = { instances: { Instance } }
local session: Session? = nil
local started = false

local function colour(hex: number): Color3
	local r, g, b = FxMath.hexToRGB(hex)
	return Color3.fromRGB(r, g, b)
end

local function tween(instance: Instance, seconds: number, props: { [string]: any })
	TweenService:Create(instance, TweenInfo.new(math.max(0.05, seconds), Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), props):Play()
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

local function finish(s: Session)
	for _, i in s.instances do
		i:Destroy()
	end
	if session == s then
		session = nil
	end
end

-- One thin camera-facing beam that fades out long before the clouds, with a few sparkles at its foot. It opens and
-- closes by width (Beam.Transparency cannot be tweened).
local function buildBeam(s: Session, position: Vector3, main: Color3, accent: Color3, fadeIn: number, hold: number, fadeOut: number)
	local look = SkyTakeover.BEAM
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
	bottom.Parent = root
	local top = Instance.new("Attachment")
	top.Position = Vector3.new(0, look.height, 0)
	top.Parent = root
	local beam = Instance.new("Beam")
	beam.Attachment0 = bottom
	beam.Attachment1 = top
	beam.Width0 = 0
	beam.Width1 = 0
	beam.FaceCamera = true
	beam.LightEmission = 0.6
	beam.LightInfluence = 0
	beam.Segments = 1
	beam.Color = ColorSequence.new(main:Lerp(Color3.new(1, 1, 1), 0.35), accent:Lerp(Color3.new(1, 1, 1), 0.35))
	beam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, look.transparency), NumberSequenceKeypoint.new(0.4, 0.75), NumberSequenceKeypoint.new(1, 1) })
	beam.Parent = root
	if not FxSettings.low() then
		local sparks = Instance.new("ParticleEmitter")
		sparks.Name = "BeamSparkles"
		FxSettings.texture(sparks, FxAssets.sparkle_4pt or "")
		sparks.Color = ColorSequence.new(accent)
		sparks.LightEmission = 0.6
		sparks.Lifetime = NumberRange.new(1, 1.8)
		sparks.Speed = NumberRange.new(4, 8)
		sparks.EmissionDirection = Enum.NormalId.Top
		sparks.SpreadAngle = Vector2.new(8, 8)
		sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 0) })
		sparks.Rate = 5
		sparks.Parent = bottom
		task.delay(fadeIn + hold, function()
			sparks.Enabled = false
		end)
	end
	root.Parent = Workspace
	table.insert(s.instances, root)
	tween(beam, fadeIn, { Width0 = look.width, Width1 = look.width * 0.5 })
	task.delay(fadeIn + hold, function()
		if beam.Parent then
			tween(beam, fadeOut, { Width0 = 0, Width1 = 0 })
		end
	end)
end

local function play(data: any)
	if type(data) ~= "table" or type(data.palette) ~= "table" then
		return
	end
	local asked = if type(data.duration) == "number" then data.duration else SkyTakeover.SECONDS
	local duration = math.clamp(asked, 1, SkyTakeover.SECONDS)
	local main = colour(data.palette[1] or 0xC9B6FF)
	local accent = colour(data.palette[2] or data.palette[1] or 0x3FE0D0)
	if session then
		finish(session)
	end
	local s: Session = { instances = {} }
	session = s
	local fadeIn, hold, fadeOut = FxMath.takeoverPhases(duration)
	local userId = if type(data.userId) == "number" then data.userId else 0
	local pos = pillarPosition(userId)
	if pos then
		buildBeam(s, pos, main, accent, fadeIn, hold, fadeOut)
	end
	local me = Players.LocalPlayer
	if me and me.UserId == userId and not FxSettings.reduced() then
		local cc = Instance.new("ColorCorrectionEffect")
		cc.Name = "SkyTakeoverCC"
		cc.Parent = Lighting
		table.insert(s.instances, cc)
		tween(cc, fadeIn, { TintColor = Color3.new(1, 1, 1):Lerp(accent, SkyTakeover.TINT) })
		task.delay(fadeIn + hold, function()
			if cc.Parent then
				tween(cc, fadeOut, { TintColor = Color3.new(1, 1, 1) })
			end
		end)
	end
	task.delay(duration, function()
		if session == s then
			finish(s)
		end
	end)
end

-- True while a Secret's beam is up (the Golden Flock tint stands aside for it).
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
