--!strict
-- The sign over every pen and the coin stream from it (pass 9 hub). Reads the plot attributes the server's
-- World.PlotDecor keeps (World.PlotAttributes: owner, income, decoration tier) and draws, client-side:
--   * a Paintbox card floating over the pen: "<Name>'s Pen" (or "Your Pen") and "+<rate> / sec" with the coin;
--     "Free Plot" on an empty plot; it scales with distance and hides beyond SIGN_RANGE;
--   * a gentle stream of coins rising off the pen floor, more with more income (HubSignLogic.coinRate), halved on
--     low effects and off for reduced motion;
--   * on other players' pens, a coin pop every TICK_SECONDS through the shared Fx.play("incomeTick") (your own pen
--     already pops coins through Pen/PenFx, so it is skipped there and nothing doubles);
--   * a short "Plot upgraded!" line and a sparkle when your own plot's decoration tier goes up (the first-time cue
--     for the tiers; it fades by itself).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World")) :: any
local Logic = require(script.Parent.HubSignLogic)
local Copy = require(script.Parent.WorldCopy) :: any

local Rules = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("BillboardRules"))

local PlotSigns = {}

local SIGN_RANGE = 45 -- clean11: BillboardRules "sign" (was 120: every plot's sign over the spawn view)
local SIGN_HEIGHT = 8 -- studs over the pen floor, on the side fence (HubSignLogic.signSpot), inside the first view from the pad
local SIGN_SIZE = Vector2.new(6, 2) -- studs (clean11: small and tidy; was 8 x 2.6, and 10 x 3.2 before QA pass 9 m2)
local PAPER = Color3.fromRGB(255, 248, 234)
local INK = Color3.fromRGB(27, 29, 66)
local GOLD = Color3.fromRGB(184, 110, 0) -- Paintbox gold, dark step: readable on paper
local DISPLAY = Font.new("rbxasset://fonts/families/FredokaOne.json", Enum.FontWeight.Regular)
local HERO = Font.new("rbxasset://fonts/families/LuckiestGuy.json", Enum.FontWeight.Regular)

local PA = World.PlotAttributes or {}
local A_OWNER = PA.OwnerUserId or "PlotOwnerUserId"
local A_NAME = PA.OwnerName or "PlotOwnerName"
local A_INCOME = PA.Income or "PlotIncome"
local A_TIER = PA.DecorTier or "PlotDecorTier"

local player = Players.LocalPlayer

-- Optional modules from other roles; a missing one only loses polish.
local function optional(path: { string }): any
	local node: Instance? = script.Parent.Parent
	for _, n in path do
		node = node and node:FindFirstChild(n)
	end
	if node and node:IsA("ModuleScript") then
		local ok, m = pcall(require, node)
		if ok then
			return m
		end
	end
	return nil
end
local Format = optional({ "UI", "Format" })
local Assets = optional({ "UI", "Assets" })
local FxSettings = optional({ "Blaster", "FxSettings" })
local FxAssets = optional({ "Blaster", "FxAssets" })
local Fx = optional({ "Fx", "Fx" })
local TICK_SECONDS = 4 -- a visitor's coin pop over each earning pen (Fx incomeTick also spaces them by its minGap)

local function rateText(n: number): string
	if Format and type(Format.rate) == "function" then
		local ok, s = pcall(Format.rate, n)
		if ok and type(s) == "string" then
			return s
		end
	end
	return tostring(math.floor(n * 10 + 0.5) / 10)
end

local function coinId(): string?
	if Assets and type(Assets.get) == "function" then
		local ok, e = pcall(Assets.get, "coin")
		if ok and e and type(e.id) == "string" and e.id ~= "" and e.id ~= "rbxassetid://0" then
			return e.id
		end
	end
	return nil
end

type Sign = {
	plot: Model,
	anchor: Part,
	title: TextLabel,
	rate: TextLabel,
	coin: Instance?,
	stream: ParticleEmitter,
	burst: ParticleEmitter,
	lastTier: number?,
	flashUntil: number,
	gui: BillboardGui,
	spots: { Vector3 },
	spot: number,
	card: CanvasGroup,
	fade: number,
}
local signs: { [Model]: Sign } = {}

local function lowFx(): boolean
	return FxSettings ~= nil and type(FxSettings.low) == "function" and FxSettings.low() == true
end
local function reduced(): boolean
	return FxSettings ~= nil and type(FxSettings.reduced) == "function" and FxSettings.reduced() == true
end

-- The pen sign's spot (an offset from the pen's centre, where the coin stream stays): on the side fence away from
-- the Paint Nest, off the line from the pad through the pen.
local function signOffset(plot: Model, pen: BasePart): Vector3
	local sp = plot:FindFirstChild((World.PlotParts and World.PlotParts.SpawnLocation) or "Spawn", true)
	if not (sp and sp:IsA("BasePart")) then
		return Vector3.zero
	end
	local nest: { number }? = nil
	local best = 30
	local tag = (World.Tags and World.Tags.PaintNest) or "PaintNest"
	for _, inst in CollectionService:GetTagged(tag) do
		local p: Vector3? = if inst:IsA("BasePart") then inst.Position elseif inst:IsA("Model") then inst:GetPivot().Position else nil
		if p then
			local d = (Vector3.new(p.X, 0, p.Z) - Vector3.new(sp.Position.X, 0, sp.Position.Z)).Magnitude
			if d < best then
				best = d
				nest = { p.X, p.Z }
			end
		end
	end
	local off = Logic.signSpot({ sp.Position.X, sp.Position.Z }, { pen.Position.X, pen.Position.Z }, math.min(pen.Size.X, pen.Size.Z) / 2, nest)
	return Vector3.new(off[1], 0, off[2])
end

local function build(plot: Model, pen: BasePart): Sign
	local anchor = Instance.new("Part")
	anchor.Name = "PenSignAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.CastShadow = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(16, 0.2, 16)
	anchor.CFrame = CFrame.new(pen.Position + Vector3.new(0, pen.Size.Y / 2 + 0.2, 0))

	local gui = Instance.new("BillboardGui")
	gui.Name = "PenSign"
	gui.Size = UDim2.fromScale(SIGN_SIZE.X, SIGN_SIZE.Y) -- studs: shrinks with distance like the world
	local side = signOffset(plot, pen)
	local spots: { Vector3 } = {}
	for _, o in Logic.spots({ side.X, side.Z }, SIGN_HEIGHT) do
		table.insert(spots, Vector3.new(o[1], o[2], o[3]))
	end
	gui.StudsOffsetWorldSpace = spots[1]
	gui.MaxDistance = SIGN_RANGE
	gui.LightInfluence = 0
	gui.ResetOnSpawn = false
	gui.Adornee = anchor
	-- clean11: a CanvasGroup so the whole sign fades with distance (BillboardRules)
	local card = Instance.new("CanvasGroup")
	card.Name = "Card"
	card.BackgroundColor3 = PAPER
	card.BackgroundTransparency = 0.08
	card.Size = UDim2.fromScale(1, 1)
	card.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.22, 0)
	corner.Parent = card
	local stroke = Instance.new("UIStroke")
	stroke.Color = INK
	stroke.Thickness = 2.5
	stroke.Parent = card
	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.BackgroundTransparency = 1
	title.Size = UDim2.fromScale(0.9, 0.5)
	title.Position = UDim2.fromScale(0.05, 0.06)
	title.FontFace = DISPLAY
	title.TextColor3 = INK
	title.TextScaled = true
	title.Parent = card
	local rate = Instance.new("TextLabel")
	rate.Name = "Rate"
	rate.BackgroundTransparency = 1
	rate.Size = UDim2.fromScale(0.68, 0.36)
	rate.Position = UDim2.fromScale(0.27, 0.58)
	rate.FontFace = HERO
	rate.TextColor3 = GOLD
	rate.TextScaled = true
	rate.TextXAlignment = Enum.TextXAlignment.Left
	rate.Parent = card
	local id = coinId()
	local coin: Instance? = nil
	if id then
		local img = Instance.new("ImageLabel")
		img.Name = "Coin"
		img.BackgroundTransparency = 1
		img.Image = id
		img.ScaleType = Enum.ScaleType.Fit
		img.Size = UDim2.fromScale(0.14, 0.36)
		img.Position = UDim2.fromScale(0.12, 0.58)
		img.Parent = card
		coin = img
	end
	gui.Parent = anchor

	local stream = Instance.new("ParticleEmitter")
	stream.Name = "CoinStream"
	if id then
		stream.Texture = id
	end
	stream.Shape = Enum.ParticleEmitterShape.Box
	stream.EmissionDirection = Enum.NormalId.Top
	stream.Speed = NumberRange.new(2.5, 4)
	stream.Lifetime = NumberRange.new(1.2, 1.8)
	stream.Acceleration = Vector3.new(0, -1.2, 0)
	stream.Rotation = NumberRange.new(-20, 20)
	stream.RotSpeed = NumberRange.new(-90, 90)
	stream.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.15, 0.9),
		NumberSequenceKeypoint.new(1, 0.5) })
	stream.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.75, 0),
		NumberSequenceKeypoint.new(1, 1) })
	stream.LightInfluence = 0.3
	stream.Rate = 0
	stream.Parent = anchor

	local burst = Instance.new("ParticleEmitter")
	burst.Name = "UpgradeSparkle"
	local spark = FxAssets and FxAssets.sparkle_4pt
	if type(spark) == "string" and spark ~= "" then
		burst.Texture = spark
	end
	burst.Shape = Enum.ParticleEmitterShape.Box
	burst.EmissionDirection = Enum.NormalId.Top
	burst.Color = ColorSequence.new(Color3.fromRGB(255, 231, 106))
	burst.LightEmission = 1
	burst.Speed = NumberRange.new(6, 12)
	burst.Lifetime = NumberRange.new(0.8, 1.4)
	burst.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 0) })
	burst.Rate = 0
	burst.Parent = anchor

	anchor.Parent = plot
	return { plot = plot, anchor = anchor, title = title, rate = rate, coin = coin, stream = stream, burst = burst,
		lastTier = nil, flashUntil = 0, gui = gui, spots = spots, spot = 1, card = card, fade = -1 }
end

local function update(s: Sign)
	local plot = s.plot
	local uid = plot:GetAttribute(A_OWNER)
	local name = plot:GetAttribute(A_NAME)
	local income = plot:GetAttribute(A_INCOME)
	local tier = plot:GetAttribute(A_TIER)
	local owned = type(uid) == "number" and uid ~= 0
	local mine = owned and uid == player.UserId
	local inc = if type(income) == "number" then income else 0
	local now = os.clock()
	-- your own plot's decoration tier went up while you watched: the one-line cue and a sparkle
	if type(tier) == "number" then
		if mine and s.lastTier ~= nil and tier > s.lastTier then
			s.flashUntil = now + 4
			if not reduced() then
				s.burst:Emit(if lowFx() then 12 else 36)
			end
		end
		s.lastTier = if mine then tier else nil
	end
	local title, rate = Logic.penLines(Copy, if owned and type(name) == "string" then name else nil, mine,
		if inc > 0 then rateText(inc) else nil)
	if now < s.flashUntil then
		rate = Copy.plotUpgraded or rate
	end
	s.title.Text = title
	s.rate.Text = rate
	if s.coin then
		(s.coin :: any).Visible = rate ~= "" and now >= s.flashUntil
	end
	local r = if owned and not reduced() then Logic.coinRate(inc) else 0
	if lowFx() then
		r *= 0.5
	end
	s.stream.Rate = r
end

local function watch(plot: Instance)
	if not plot:IsA("Model") or signs[plot] then
		return
	end
	local function try(): boolean
		local pen = plot:FindFirstChild(World.PlotParts.Pen)
		if pen and pen:IsA("BasePart") and not signs[plot] then
			local s = build(plot, pen)
			signs[plot] = s
			update(s)
			for _, a in { A_OWNER, A_NAME, A_INCOME, A_TIER } do
				plot:GetAttributeChangedSignal(a):Connect(function()
					update(s)
				end)
			end
			plot.Destroying:Once(function()
				signs[plot] = nil
			end)
			return true
		end
		return false
	end
	if not try() then
		local conn: RBXScriptConnection? = nil
		conn = plot.ChildAdded:Connect(function(ch)
			if ch.Name == World.PlotParts.Pen and try() and conn then
				conn:Disconnect()
			end
		end)
	end
end

-- Pass 11 QA1: keep each sign off the HUD cards. Twice a second (not per frame), project every candidate spot of each
-- sign in range and move the sign to the first one clear of the HUD blocks (HubSignLogic.pickSpot).
local Hud: any = nil
local HUD_GAP = 8
local function placeSigns()
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	-- clean11: fade by distance first (every sign, with or without a HUD to dodge)
	local camAt = cam.CFrame.Position
	for _, s in signs do
		local a = Rules.step("sign", (s.anchor.Position + s.gui.StudsOffsetWorldSpace - camAt).Magnitude)
		if a ~= s.fade then
			s.fade = a
			s.card.GroupTransparency = 1 - a
			s.gui.Enabled = a > 0
		end
	end
	if Hud == nil then
		Hud = optional({ "UI", "Hud" }) or false
	end
	if not Hud or type(Hud.blockRects) ~= "function" then
		return
	end
	local okA, avoid = pcall(Hud.blockRects)
	if not okA or type(avoid) ~= "table" or #avoid == 0 then
		return
	end
	local camPos = cam.CFrame.Position
	local right, up = cam.CFrame.RightVector, cam.CFrame.UpVector
	for _, s in signs do
		local base = s.anchor.Position
		if (base - camPos).Magnitude <= SIGN_RANGE then
			local rects: { Logic.Rect? } = {}
			for i, o in s.spots do
				local c = base + o
				local half = right * (SIGN_SIZE.X / 2) + up * (SIGN_SIZE.Y / 2)
				local a, onA = cam:WorldToViewportPoint(c - half)
				local b, onB = cam:WorldToViewportPoint(c + half)
				if onA or onB then
					rects[i] = { x = math.min(a.X, b.X), y = math.min(a.Y, b.Y), w = math.abs(b.X - a.X), h = math.abs(b.Y - a.Y) }
				end
			end
			local pick = Logic.pickSpot(rects, avoid, HUD_GAP, s.spot)
			if pick ~= s.spot then
				s.spot = pick
				s.gui.StudsOffsetWorldSpace = s.spots[pick]
			end
		end
	end
end

function PlotSigns.start()
	task.spawn(function()
		while true do
			task.wait(0.5)
			local ok, err = pcall(placeSigns)
			if not ok then
				warn("PlotSigns: " .. tostring(err))
				task.wait(5)
			end
		end
	end)
	task.spawn(function()
		local folder = Workspace:WaitForChild(World.Folders.Plots, 60)
		if not folder then
			return
		end
		folder.ChildAdded:Connect(watch)
		for _, p in folder:GetChildren() do
			watch(p)
		end
		-- the "Plot upgraded!" line clears on a timer, not on an attribute change; coin pops over other players' pens
		local since = 0
		while true do
			task.wait(1)
			since += 1
			local tick = since >= TICK_SECONDS
			if tick then
				since = 0
			end
			for _, s in signs do
				if s.flashUntil > 0 and os.clock() >= s.flashUntil then
					s.flashUntil = 0
					update(s)
				end
				if tick and Fx and type(Fx.play) == "function" and not reduced() then
					local uid = s.plot:GetAttribute(A_OWNER)
					local inc = s.plot:GetAttribute(A_INCOME)
					if type(uid) == "number" and uid ~= 0 and uid ~= player.UserId and type(inc) == "number" and inc > 0 then
						Fx.play("incomeTick", { pos = s.anchor.Position + Vector3.new(0, 3, 0), coins = math.floor(inc * TICK_SECONDS) })
					end
				end
			end
		end
	end)
end

return PlotSigns
