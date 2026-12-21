--!strict
-- Finding altars and stands again (pass 11, W5). Roblox runtime, client only; the rules are Shared/Logic/FindLogic.
--   * a world sign over every egg altar (egg picture, name, price with the coin picture, green when I can pay), drawn
--     from my coins and unlocks, so it is readable from far away and never goes stale;
--   * FindThings.pointNearest("altar" | "stand"): the gold guide arrow and path (GuidePath, which draws WorldArrow) to
--     the nearest altar or stand I have unlocked, for the Map's two buttons;
--   * FindThings.enabled(state): the Map pins sit behind FeatureGate "map_pins" (W1's gate; open if it is absent).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Blocks7 = require(script.Parent.Blocks7)
local ClientState = require(script.Parent.ClientState)
local Deps = require(script.Parent.Deps)
local Format = require(script.Parent.Format)
local Theme7 = require(script.Parent.Theme7)

local FindLogic = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Logic"):WaitForChild("FindLogic"))

local FindThings = {}

local T = Theme7
local World = Deps.World
local altars: { [Instance]: { gui: BillboardGui, stageId: string, price: number?, label: TextLabel, coin: ImageLabel, plate: Frame } } = {}
local started = false

local function posOf(inst: Instance): Vector3?
	if inst:IsA("Model") then
		return inst:GetPivot().Position
	elseif inst:IsA("BasePart") then
		return inst.Position
	end
	return nil
end

local function stageIdOf(inst: Instance): string?
	local cur: Instance? = inst
	while cur do
		local v = cur:GetAttribute(World.StageAttributes.StageId)
		if type(v) == "string" then
			return v
		end
		cur = cur.Parent
	end
	return nil
end

local function rgb(hex: number): Color3
	local r, g, b = T.toRgb(hex)
	return Color3.fromRGB(r, g, b)
end

-- FeatureGate "map_pins" (W1 owns the gate): open when the module or the id is missing, so nothing hides by mistake.
function FindThings.enabled(state: any): boolean
	local ok, res = pcall(function()
		local logic = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Logic")
		local m = logic:FindFirstChild("FeatureGate")
		if not m then
			return true
		end
		local gate: any = (require :: any)(m)
		return gate.isUnlocked(state, FindLogic.FEATURE) ~= false
	end)
	return if ok then res == true else true
end

------------------------------------------------------------------------ the sign over each altar
local function altarLook(stageId: string): (string, number?)
	local stage = Deps.stages.byId[stageId]
	local C = Deps.Config
	local price = if stage and stage.eggId then FindLogic.altarPrice(stage, C.StageEggById, C.EggById, C.Eggs.StageShop.priceGateFraction) else nil
	local st = ClientState.get()
	local open = st ~= nil and Deps.StageModel.isUnlocked(st, stageId)
	return FindLogic.altarLook(price, ClientState.coinsNow(), open), price
end

local function paintAltar(a: any)
	local look, price = altarLook(a.stageId)
	a.price = price
	local locked = look == "locked"
	a.coin.Visible = not locked and price ~= nil
	a.label.Text = if locked then "Locked" elseif price then Format.coins(price) else ""
	a.label.TextColor3 = rgb(if look == "open" then 0x8EF07A else T.colours.white)
	a.plate.BackgroundColor3 = rgb(if look == "open" then 0x2E6B2E else 0x2A2118)
end

local function addAltar(inst: Instance)
	if altars[inst] then
		return
	end
	local stageId = stageIdOf(inst)
	local at = posOf(inst)
	if not stageId or not at then
		return
	end
	local stage = Deps.stages.byId[stageId]
	local part = Instance.new("Part")
	part.Name = "AltarSignAnchor"
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = true, false, false, false
	part.Transparency = 1
	part.Size = Vector3.one
	part.Position = at + Vector3.new(0, 11, 0)
	part.Parent = inst
	local gui = Instance.new("BillboardGui")
	gui.Name = "AltarSign"
	gui.Size = UDim2.fromOffset(190, 96)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 260
	gui.LightInfluence = 0
	gui.ResetOnSpawn = false
	gui.Adornee = part
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local egg = Blocks7.icon("egg", 56, gui)
	egg.AnchorPoint, egg.Position = Vector2.new(0.5, 0), UDim2.fromScale(0.5, 0)
	local plate = Instance.new("Frame")
	plate.Name = "Plate"
	plate.AnchorPoint, plate.Position, plate.Size = Vector2.new(0.5, 1), UDim2.fromScale(0.5, 1), UDim2.fromOffset(170, 36)
	plate.BorderSizePixel = 0
	plate.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 18)
	corner.Parent = plate
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Color = rgb(T.colours.ink)
	stroke.Parent = plate
	local coin = Blocks7.icon("coin", 26, plate)
	coin.AnchorPoint, coin.Position = Vector2.new(0, 0.5), UDim2.new(0, 10, 0.5, 0)
	local label = Instance.new("TextLabel")
	label.Name = "Price"
	label.BackgroundTransparency = 1
	label.Position, label.Size = UDim2.fromOffset(42, 0), UDim2.new(1, -52, 1, 0)
	label.FontFace = Blocks7.font(T.typeFont("heading"))
	label.TextSize = 22
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Parent = plate
	local a = { gui = gui, stageId = stageId, price = nil, label = label, coin = coin :: any, plate = plate }
	altars[inst] = a
	inst.Destroying:Once(function()
		altars[inst] = nil
		gui:Destroy()
	end)
	local _ = stage
	paintAltar(a)
end

local function repaintAltars()
	for _, a in altars do
		paintAltar(a)
	end
end

------------------------------------------------------------------------ candidates and the arrow
local function myPlotName(): string?
	local v = Players.LocalPlayer:GetAttribute(World.PlayerAttributes.PlotIndex)
	return if type(v) == "number" then "Plot" .. v else nil
end

-- Unlocked altars (kind "altar") or stands I could buy from (kind "stand": outpost stands of an unlocked stage, and
-- my own plot's), as instances with their position.
function FindThings.candidates(kind: string): { FindLogic.Pos }
	local st = ClientState.get()
	local out: { FindLogic.Pos } = {}
	if not st then
		return out
	end
	local tag = if kind == "altar" then World.Tags.EggAltar else World.Tags.UpgradeStand
	local mine = myPlotName()
	for _, inst in CollectionService:GetTagged(tag) do
		local at = if inst:IsDescendantOf(Workspace) then posOf(inst) else nil
		if at then
			local ok = false
			local plot = inst:FindFirstAncestor(World.Folders.Plots)
			if kind == "stand" and plot ~= nil then
				local owner: Instance = inst
				while owner.Parent ~= nil and owner.Parent ~= plot do
					owner = owner.Parent :: Instance
				end
				ok = mine ~= nil and owner.Name == mine
			else
				local sid = stageIdOf(inst)
				ok = sid ~= nil and Deps.StageModel.isUnlocked(st, sid)
			end
			if ok then
				table.insert(out, { x = at.X, z = at.Z, key = inst })
			end
		end
	end
	return out
end

-- Show the guide arrow and path to the nearest altar or stand; false when there is none to point at.
function FindThings.pointNearest(kind: string, seconds: number?): boolean
	local root = if Players.LocalPlayer.Character then Players.LocalPlayer.Character:FindFirstChild("HumanoidRootPart") else nil
	if not root or not root:IsA("BasePart") then
		return false
	end
	local best = FindLogic.nearest(root.Position.X, root.Position.Z, FindThings.candidates(kind))
	if not best then
		return false
	end
	local ok, GuidePath = pcall(function()
		return require(script.Parent.Parent:WaitForChild("Onboarding"):WaitForChild("GuidePath"))
	end)
	if not ok then
		return false
	end
	local gp: any = GuidePath
	local target = best.key :: Instance
	gp.point(target, { hideWithin = 12 })
	task.delay(seconds or 20, function()
		if gp.current() == target then
			gp.clear()
		end
	end)
	return true
end

function FindThings.init()
	if started then
		return
	end
	started = true
	local tag = World.Tags.EggAltar
	for _, inst in CollectionService:GetTagged(tag) do
		task.defer(addAltar, inst)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(function(inst)
		task.defer(addAltar, inst)
	end)
	-- unlocks and coins change what a sign says; coins tick often, so one repaint a quarter second
	local pending = false
	local function later()
		if pending then
			return
		end
		pending = true
		task.delay(0.25, function()
			pending = false
			repaintAltars()
		end)
	end
	ClientState.onChanged("coins", later)
	ClientState.onChanged("stages", later)
	ClientState.onChanged("stageVisited", later)
	task.spawn(function()
		ClientState.waitForReady()
		repaintAltars()
	end)
end

return FindThings
