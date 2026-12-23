--!strict
-- Finding altars and stands again (pass 11, W5). Roblox runtime, client only; the rules are Shared/Logic/FindLogic.
--   * the price on every egg altar's label (LandmarkLabels: egg + price, green when I can pay), drawn from my coins and
--     unlocks so it never goes stale;
--   * FindThings.pointNearest("altar" | "stand"): the gold guide arrow and path (GuidePath, which draws WorldArrow) to
--     the nearest altar or stand I have unlocked, for the Map's two buttons;
--   * FindThings.enabled(state): the Map pins sit behind FeatureGate "map_pins" (W1's gate; open if it is absent).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local ClientState = require(script.Parent.ClientState)
local Deps = require(script.Parent.Deps)
local Format = require(script.Parent.Format)
local LandmarkLabels = require(script.Parent.LandmarkLabels)

local FindLogic = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Logic"):WaitForChild("FindLogic"))

local FindThings = {}

local World = Deps.World
local altars: { [Instance]: { inst: Instance, stageId: string, price: number? } } = {}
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
	-- approach11: the altar's label is the shared compact LandmarkLabels pill (egg + price), green when I can pay. A
	-- locked altar has no label at all (it was a 260-stud "Locked" sign).
	local locked = look == "locked"
	LandmarkLabels.set(a.inst, if price then Format.coins(price) else "", if look == "open" then 0x2E6B2E else nil, locked)
end

-- The price on an altar's label (nil until it has been drawn once).
function FindThings.priceOf(inst: Instance): number?
	local a = altars[inst]
	return if a then a.price else nil
end

local function addAltar(inst: Instance)
	if altars[inst] then
		return
	end
	local stageId = stageIdOf(inst)
	if not stageId or not posOf(inst) then
		return
	end
	local a = { inst = inst, stageId = stageId, price = nil }
	altars[inst] = a
	inst.Destroying:Once(function()
		altars[inst] = nil
	end)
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
				-- hub13: a stand with no stage is one of the shared set in the hub's UPGRADES area
				ok = if sid ~= nil then Deps.StageModel.isUnlocked(st, sid) else kind == "stand"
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
	LandmarkLabels.setPainter("altar", function(inst: Instance)
		local a = altars[inst]
		if a then
			paintAltar(a)
		else
			addAltar(inst)
		end
	end)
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
