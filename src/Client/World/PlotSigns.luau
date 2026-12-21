--!strict
-- isle5: the words on every plot's pet stage (Server/World/PlotStage builds the steps). Reads the plot attributes the
-- server's World.PlotDecor keeps (World.PlotAttributes: owner, income, steps, tier) and draws, client-side:
--   * the name plate across the front step: "<NAME>'S PETS" and "+8K / sec", in letters read from across the street;
--     "FREE PLOT" on an empty one. It is part of the stage, so nothing floats over the view (the old pen card did);
--   * the faint ghost of the next step, on your own plot only;
--   * on other players' stages, a coin pop every TICK_SECONDS through Fx.play("incomeTick") (your own pets pop theirs
--     one by one, Pen/PenFx);
--   * a sparkle and a short line when your own stage grows a step or gains a tier.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World")) :: any
local PetStage = require(Shared:WaitForChild("Logic"):WaitForChild("PetStage"))
local Logic = require(script.Parent.HubSignLogic)
local Copy = require(script.Parent.WorldCopy) :: any
local HubSigns = require(script.Parent.HubSigns)

local PlotSigns = {}

local PA = World.PlotAttributes
local WATCHED = { PA.OwnerUserId, PA.OwnerName, PA.Income, PA.StageRows, PA.DecorTier }
local TICK_SECONDS = 4
local startedAt = os.clock()
local FLASH_SECONDS = 4
local GOLD = Color3.fromRGB(255, 226, 92)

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
local FxSettings = optional({ "Blaster", "FxSettings" })
local FxAssets = optional({ "Blaster", "FxAssets" })
local Fx = optional({ "Fx", "Fx" })

local function rateText(n: number): string
	return if Format then Format.rate(n) else tostring(math.floor(n * 10 + 0.5) / 10)
end
local function reduced(): boolean
	return FxSettings ~= nil and FxSettings.reduced() == true
end

type Sign = {
	plot: Model,
	pen: BasePart,
	title: TextLabel?,
	rate: TextLabel?,
	lastRows: number?,
	lastTier: number?,
	flashUntil: number,
}
local signs: { [Model]: Sign } = {}

local function numberAttr(plot: Model, name: string, default: number): number
	local v = plot:GetAttribute(name)
	return if type(v) == "number" then v else default
end
local function ownerOf(plot: Model): number
	return numberAttr(plot, PA.OwnerUserId, 0)
end

local function stageTop(s: Sign): Vector3
	local rows = numberAttr(s.plot, PA.StageRows, PetStage.MIN_ROWS)
	return s.pen.Position + Vector3.new(0, s.pen.Size.Y / 2 + PetStage.rowTop(rows), 0)
end

local function sparkle(s: Sign)
	if reduced() then
		return
	end
	local a = Instance.new("Part")
	a.Name = "StageSparkle"
	a.Anchored, a.CanCollide, a.CanQuery, a.CanTouch, a.Transparency = true, false, false, false, 1
	a.Size = Vector3.new(40, 1, 40)
	a.Position = stageTop(s)
	local e = Instance.new("ParticleEmitter")
	local spark = FxAssets and FxAssets.sparkle_4pt
	if type(spark) == "string" and spark ~= "" then
		e.Texture = spark
	end
	e.Shape = Enum.ParticleEmitterShape.Box
	e.EmissionDirection = Enum.NormalId.Top
	e.Color = ColorSequence.new(GOLD)
	e.LightEmission = 1
	e.Speed = NumberRange.new(8, 16)
	e.Lifetime = NumberRange.new(0.8, 1.6)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2), NumberSequenceKeypoint.new(1, 0) })
	e.Rate = 0
	e.Parent = a
	a.Parent = Workspace
	e:Emit(if FxSettings and FxSettings.low() then 14 else 45)
	task.delay(2, function()
		a:Destroy()
	end)
end

local function update(s: Sign)
	local plot = s.plot
	local uid = ownerOf(plot)
	local mine = uid == player.UserId
	local rows, tier = numberAttr(plot, PA.StageRows, PetStage.MIN_ROWS), numberAttr(plot, PA.DecorTier, 0)
	-- onb2: not while the plot is still being handed over at the start of a session ("Plot upgraded!" greeted new players)
	if mine and os.clock() - startedAt > 15 and s.lastRows ~= nil and (rows > s.lastRows or tier > (s.lastTier or 0)) then
		s.flashUntil = os.clock() + FLASH_SECONDS
		task.delay(0.6, sparkle, s) -- as the new step arrives
	end
	s.lastRows, s.lastTier = if mine then rows else nil, if mine then tier else nil
	local inc = numberAttr(plot, PA.Income, 0)
	local name = plot:GetAttribute(PA.OwnerName)
	local title, rate = Logic.penLines(Copy, if uid ~= 0 and type(name) == "string" then name else nil, mine,
		if inc > 0 then rateText(inc) else nil)
	if os.clock() < s.flashUntil then
		rate = Copy.plotUpgraded
	end
	if s.title and s.rate then
		s.title.Text = string.upper(title)
		s.rate.Text = rate
		-- a plate with no rate gives the whole width to the name
		s.title.Size = UDim2.new(if rate == "" then 0.94 else 0.6, 0, 0.8, 0)
	end
end

-- Writes on the stage whenever the server has (re)built it.
local function dress(s: Sign)
	local stage = s.plot:FindFirstChild("PetStage")
	local step1 = stage and stage:FindFirstChild("Step1")
	local plate = step1 and step1:FindFirstChild("NamePlate")
	if plate and plate:IsA("BasePart") and not plate:FindFirstChild("Name") then
		local title = HubSigns.board(plate, Enum.NormalId.Back, "Name", nil, "")
		title.AnchorPoint = Vector2.new(0, 0.5)
		title.Position = UDim2.fromScale(0.03, 0.5)
		local rate = title:Clone()
		rate.Name = "Rate"
		rate.AnchorPoint = Vector2.new(1, 0.5)
		rate.Position = UDim2.fromScale(0.97, 0.5)
		rate.Size = UDim2.fromScale(0.32, 0.72)
		rate.TextColor3 = GOLD
		rate.Parent = title.Parent
		s.title, s.rate = title, rate
		update(s)
	end
	local ghost = stage and stage:FindFirstChild("Ghost")
	if ghost and ghost:IsA("BasePart") then
		local mine = ownerOf(s.plot) == player.UserId
		ghost.LocalTransparencyModifier = if mine then 0 else 1
	end
end

local function watch(plot: Instance)
	if not plot:IsA("Model") or signs[plot] then
		return
	end
	local pen = plot:WaitForChild(World.PlotParts.Pen, 60)
	if not (pen and pen:IsA("BasePart")) or signs[plot] then
		return
	end
	local s: Sign = { plot = plot, pen = pen, title = nil, rate = nil, lastRows = nil, lastTier = nil, flashUntil = 0 }
	signs[plot] = s
	dress(s)
	update(s)
	for _, a in WATCHED do
		plot:GetAttributeChangedSignal(a):Connect(function()
			update(s)
		end)
	end
	plot.Destroying:Once(function()
		signs[plot] = nil
	end)
end

function PlotSigns.start()
	local folder = Workspace:WaitForChild(World.Folders.Plots, 60)
	if not folder then
		return
	end
	folder.ChildAdded:Connect(watch)
	for _, p in folder:GetChildren() do
		task.spawn(watch, p)
	end
	local since = 0
	while true do
		task.wait(1)
		since += 1
		local tick = since >= TICK_SECONDS
		if tick then
			since = 0
		end
		for _, s in signs do
			dress(s) -- a stage that grew, streamed in or changed owner
			if s.flashUntil > 0 and os.clock() >= s.flashUntil then
				s.flashUntil = 0
				update(s)
			end
			local uid, inc = ownerOf(s.plot), numberAttr(s.plot, PA.Income, 0)
			if tick and Fx and not reduced() and uid ~= 0 and uid ~= player.UserId and inc > 0 then
				Fx.play("incomeTick", { pos = stageTop(s) + Vector3.new(0, 6, 0), coins = math.floor(inc * TICK_SECONDS) })
			end
		end
	end
end

return PlotSigns
