--!strict
-- The tame moment in the world (pass 9 game feel), before the server's bubble takes the creature:
--   * the creature spins (CreatureHit.spin) and glows in its rarity colour (one pooled Highlight per tame, max 3);
--   * at the end of the spin it pops into a paint burst sized by rarity (JuiceMath.burstCount); Rare and up add a
--     spark shower and a bigger stinger;
--   * a creature tamed for the first time gets a NEW SPECIES stamp (gold Paintbox block on a BillboardGui) that
--     slams in over it, holds and fades (Config.Combat.feedback.newSpeciesSeconds).
-- Client-local and cosmetic. Reduced motion skips the spin and the slam (the glow, burst and stamp still show);
-- low effects halves the burst.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any

local CombatCopy = require(script.Parent.CombatCopy)
local CreatureHit = require(script.Parent.CreatureHit)
local Effects = require(script.Parent.Effects)
local FxSettings = require(script.Parent.FxSettings)
local JuiceMath = require(script.Parent.JuiceMath)
local Sfx = require(script.Parent.Sfx)

local UI = script.Parent.Parent:WaitForChild("UI")
local Theme7 = require(UI:WaitForChild("Theme7")) :: any
local Blocks7 = require(UI:WaitForChild("Blocks7")) :: any

local TameMoment = {}

local FB = Config.Combat.feedback
local SND = Config.Combat.feelSounds
local MAX_GLOWS = 3

local glowPool: { Highlight } = {}
local glowLive = 0
local lastTamed: { model: Model?, pos: Vector3?, at: number } = { model = nil, pos = nil, at = -math.huge }

local function rgb(hex: number): Color3
	return Color3.fromRGB(bit32.rshift(hex, 16) % 256, bit32.rshift(hex, 8) % 256, hex % 256)
end

local function centreOf(model: Model): Vector3?
	local ok, cf, size = pcall(function()
		return model:GetBoundingBox()
	end)
	if ok then
		return (cf :: CFrame).Position + Vector3.new(0, (size :: Vector3).Y * 0.1, 0)
	end
	local root = model.PrimaryPart
	return if root then root.Position else nil
end

local function topOf(model: Model): Vector3?
	local ok, cf, size = pcall(function()
		return model:GetBoundingBox()
	end)
	if ok then
		return (cf :: CFrame).Position + Vector3.new(0, (size :: Vector3).Y * 0.5 + 1.5, 0)
	end
	return nil
end

local function takeGlow(): Highlight?
	if glowLive >= MAX_GLOWS then
		return nil
	end
	glowLive += 1
	local h = table.remove(glowPool)
	if not h then
		h = Instance.new("Highlight")
		h.Name = "TameGlow"
		h.DepthMode = Enum.HighlightDepthMode.Occluded
	end
	return h
end

local function giveGlow(h: Highlight)
	h.Parent = nil
	h.Adornee = nil
	glowLive = math.max(0, glowLive - 1)
	table.insert(glowPool, h)
end

-- The tame shot landed (ShotResult "Tamed"): spin, glow, then the burst. rarityId: the creature's Rarity attribute
-- (the TameResult may later say it rolled rarer; the cinematic covers that).
function TameMoment.play(model: Model, rarityId: string?)
	local rarity = Config.RarityById[rarityId or ""] or Config.RarityById.Common
	local rank = rarity.rank or 1
	local colour = if type(rarity.colour) == "number" then rarity.colour else 0xFFFFFF
	lastTamed = { model = model, pos = topOf(model), at = os.clock() }
	CreatureHit.spin(model)
	Sfx.cue(SND.tameSpin, centreOf(model))
	local glow = takeGlow()
	if glow then
		glow.FillColor = rgb(colour)
		glow.OutlineColor = Color3.new(1, 1, 1)
		glow.FillTransparency = 1
		glow.OutlineTransparency = 0.2
		glow.Adornee = model
		glow.Parent = model
	end
	local t0 = os.clock()
	local conn: RBXScriptConnection? = nil
	conn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - t0
		if glow then
			glow.FillTransparency = 1 - 0.75 * JuiceMath.spinGlow(t, FB.tameSpinSeconds)
		end
		if t >= FB.tameSpinSeconds or not model.Parent then
			if conn then
				conn:Disconnect()
			end
			local at = (if model.Parent then centreOf(model) else nil) or lastTamed.pos
			if at then
				local n = JuiceMath.burstCount(rank, FB, FxSettings.low())
				local big = JuiceMath.bigTame(rank, FB)
				Effects.emit({
					pos = at, colour = rgb(colour), puff = n, splat = math.floor(n / 3), drops = math.floor(n / 2),
					spark = if big then math.floor(n / 2) else nil, sparkColour = if big then Color3.new(1, 0.95, 0.7) else nil,
				})
				Sfx.cue(if big then SND.tameBurstBig else SND.tameBurst, at)
			end
			if glow then
				task.delay(0.12, giveGlow, glow)
			end
		end
	end)
end

-------------------------------------------------------------------------------- NEW SPECIES stamp
local stampGui: BillboardGui? = nil
local stampScale: UIScale? = nil
local stampFrame: Frame? = nil
local stampLabel: TextLabel? = nil
local stampConn: RBXScriptConnection? = nil
local stampAnchor: Part? = nil

local function buildStamp()
	if stampGui then
		return
	end
	local anchor = Instance.new("Part")
	anchor.Name = "NewSpeciesAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one * 0.2
	stampAnchor = anchor
	local gui = Instance.new("BillboardGui")
	gui.Name = "NewSpeciesStamp"
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Size = UDim2.fromOffset(220, 64)
	gui.Adornee = anchor
	gui.ResetOnSpawn = false
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromOffset(190, 46)
	frame.Rotation = -6 -- a stamp, set at an angle like the brand's corner tags
	local gold = Theme7.ramp("gold")
	frame.BackgroundColor3 = rgb(gold.base)
	frame.BorderSizePixel = 0
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, Theme7.radius.button)
	corner.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = Theme7.outline.thick
	stroke.Color = rgb(Theme7.colours.ink)
	stroke.Parent = frame
	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Color = ColorSequence.new(rgb(gold.top), rgb(gold.bottom))
	grad.Parent = frame
	local scale = Instance.new("UIScale")
	scale.Parent = frame
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Text = string.upper(CombatCopy.newSpecies)
	label.TextColor3 = rgb(Theme7.colours.ink)
	label.TextScaled = true
	label.FontFace = Blocks7.font(Theme7.typeFont("micro")) -- the brand's caption face (upper case)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)
	pad.PaddingTop = UDim.new(0, 6)
	pad.PaddingBottom = UDim.new(0, 6)
	pad.Parent = label
	label.Parent = frame
	frame.Parent = gui
	stampGui, stampScale, stampFrame, stampLabel = gui, scale, frame, label
end

-- A creature tamed for the first time (TameResult.isNewToIndex): the stamp over the creature just tamed (or over
-- the player when it is gone or this was not a blaster tame).
function TameMoment.newSpecies()
	buildStamp()
	local gui, scale, frame, label, anchor = stampGui, stampScale, stampFrame, stampLabel, stampAnchor
	if not gui or not scale or not frame or not label or not anchor then
		return
	end
	local pos: Vector3? = nil
	if os.clock() - lastTamed.at < 2 then
		pos = (if lastTamed.model and lastTamed.model.Parent then topOf(lastTamed.model) else nil) or lastTamed.pos
	end
	if not pos then
		local char = Players.LocalPlayer.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		pos = if root and root:IsA("BasePart") then root.Position + Vector3.new(0, 5, 0) else nil
	end
	if not pos then
		return
	end
	anchor.Position = pos
	anchor.Parent = Workspace
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	Sfx.cue(SND.newSpecies, pos)
	if stampConn then
		stampConn:Disconnect()
	end
	local t0 = os.clock()
	local life = FB.newSpeciesSeconds
	local still = FxSettings.reduced()
	stampConn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - t0
		scale.Scale = if still then 1 else JuiceMath.stampScale(t)
		local a = JuiceMath.stampFade(t, life)
		frame.BackgroundTransparency = a
		label.TextTransparency = a
		local s = frame:FindFirstChildOfClass("UIStroke")
		if s then
			s.Transparency = a
		end
		if t >= life then
			if stampConn then
				stampConn:Disconnect()
				stampConn = nil
			end
			gui.Parent = nil
			anchor.Parent = nil
		end
	end)
end

return TameMoment
