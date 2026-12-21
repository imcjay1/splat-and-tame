--!strict
-- ServerScriptService.Server.World.PlotDecor (pass 9 hub). Keeps each plot in step with its owner:
--   * plot Model attributes for the pen sign and the coin stream (client PlotSigns reads them; they replicate):
--     PlotOwnerUserId (0 when free), PlotOwnerName, PlotIncome (coins/s, every Config.PlotDecor.incomeRefreshSeconds),
--     PlotDecorTier;
--   * the decoration tiers: plot art pieces with Role decor<n> (n >= 1, hub.json PLOT_DECOR) show only when the owner's
--     tier (PlotDecorLogic.tierFor: Pen Space level or rebirths) reaches n. Hidden pieces wait in
--     ServerStorage.PlotDecorStore, so they cost nothing to render or stream;
--   * analytics PlotDecorTier when an owner's tier goes up during a session.
-- Server-side only reads data (DataService.get and engine.incomePerSecond); it never writes the save.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World")) :: any
local Config = require(Shared:WaitForChild("Config")) :: any
local PetStage = require(Shared:WaitForChild("Logic"):WaitForChild("PetStage"))
local Logic = require(script.Parent.PlotDecorLogic)
local PlotStage = require(script.Parent.PlotStage)
local DataService = require(script.Parent.Parent:WaitForChild("Data"):WaitForChild("DataService")) :: any

local PlotDecor = {}

local PA = World.PlotAttributes or {}
local ATTR = {
	owner = PA.OwnerUserId or "PlotOwnerUserId",
	name = PA.OwnerName or "PlotOwnerName",
	income = PA.Income or "PlotIncome",
	tier = PA.DecorTier or "PlotDecorTier",
	rows = PA.StageRows or "PlotStageRows",
}
PlotDecor.Attributes = ATTR

type Piece = { model: Instance, home: Instance, tier: number }
local pieces: { [Model]: { Piece } } = {} -- plot -> its decor pieces (tier >= 1)
local lastTier: { [number]: number } = {} -- userId -> tier seen this session (for the analytics event)
local store: Folder? = nil
local started = false

local function cfg(): any
	return Config.PlotDecor or { penLevel = { 3, 6, 9, 12 }, rebirths = { 1, 2, 3, 5 }, incomeRefreshSeconds = 2 }
end

local function storeFolder(): Folder
	if store and store.Parent then
		return store
	end
	local f = ServerStorage:FindFirstChild("PlotDecorStore")
	if not (f and f:IsA("Folder")) then
		local nf = Instance.new("Folder")
		nf.Name = "PlotDecorStore"
		nf.Parent = ServerStorage
		f = nf
	end
	store = f :: Folder
	return f :: Folder
end

-- Collect a plot's decor pieces once (and again if the plot was rebuilt: the list empties when its pieces go).
local function index(plot: Model): { Piece }
	local list = pieces[plot]
	if list and #list > 0 and list[1].model.Parent ~= nil then
		return list
	end
	list = {}
	for _, d in plot:GetDescendants() do
		local t = Logic.roleTier(d:GetAttribute("Role"))
		if t and t >= 1 and d.Parent then
			table.insert(list, { model = d, home = d.Parent :: Instance, tier = t })
		end
	end
	pieces[plot] = list
	return list
end

local function apply(plot: Model, tier: number)
	local hold = storeFolder()
	for _, pc in index(plot) do
		local want = if Logic.shows(pc.tier, tier) then pc.home else hold
		if pc.home.Parent == nil then
			continue -- the plot was rebuilt under us; index() picks up the new pieces next pass
		end
		if pc.model.Parent ~= want then
			pc.model.Parent = want
		end
	end
end

local function ownerOf(i: number): Player?
	for _, p in Players:GetPlayers() do
		if p:GetAttribute(World.PlayerAttributes.PlotIndex) == i and p:GetAttribute(World.PlayerAttributes.DataReady) == true then
			return p
		end
	end
	return nil
end

local function incomeOf(p: Player): number
	local ok, v = pcall(function()
		return DataService.act(p, function(s: any, ctx: any)
			return DataService.engine.incomePerSecond(s, ctx.now)
		end)
	end)
	return Logic.cleanIncome(if ok then v else 0)
end

local function capacityOf(p: Player): number
	local ok, v = pcall(function()
		return DataService.act(p, function(s: any)
			return DataService.engine.penCapacity(s)
		end)
	end)
	return if ok and type(v) == "number" then v else 0
end

local function analytics(p: Player, tier: number, source: string)
	pcall(function()
		local server = script.Parent.Parent
		local mod = server:FindFirstChild("Analytics") and server.Analytics:FindFirstChild("AnalyticsService")
		if mod then
			(require(mod) :: any).custom(p, "PlotDecorTier", tier, { source })
		end
	end)
end

local function refresh()
	local folder = Workspace:FindFirstChild(World.Folders.Plots)
	if not folder then
		return
	end
	local c = cfg()
	for _, plot in folder:GetChildren() do
		if not plot:IsA("Model") then
			continue
		end
		local i = plot:GetAttribute("PlotIndex")
		if type(i) ~= "number" then
			i = tonumber(string.match(plot.Name, "%d+"))
		end
		if type(i) ~= "number" then
			continue
		end
		local owner = ownerOf(i)
		local tier, income, uid, name = 0, 0, 0, ""
		local rows = PetStage.MIN_ROWS
		if owner then
			local d = DataService.get(owner)
			local pen = d and d.upgrades and d.upgrades.PenSpace
			tier = Logic.tierFor(pen, d and d.rebirths, c)
			income = incomeOf(owner)
			rows = PetStage.rowsFor(capacityOf(owner), d and d.rebirths)
			uid, name = owner.UserId, owner.DisplayName
			local before = lastTier[uid]
			if before ~= nil and tier > before then
				analytics(owner, tier, Logic.source(pen, tier, c))
			end
			lastTier[uid] = tier
		end
		if plot:GetAttribute(ATTR.owner) ~= uid then
			plot:SetAttribute(ATTR.owner, uid)
		end
		if plot:GetAttribute(ATTR.name) ~= name then
			plot:SetAttribute(ATTR.name, name)
		end
		-- the sign shows a rounded figure: only send a change worth showing (1 percent), not every coin
		local old = plot:GetAttribute(ATTR.income)
		if type(old) ~= "number" or math.abs(old - income) > math.max(0.05, old * 0.01) or (income == 0) ~= (old == 0) then
			plot:SetAttribute(ATTR.income, income)
		end
		if plot:GetAttribute(ATTR.tier) ~= tier then
			plot:SetAttribute(ATTR.tier, tier)
		end
		if plot:GetAttribute(ATTR.rows) ~= rows then
			plot:SetAttribute(ATTR.rows, rows)
		end
		PlotStage.update(plot, rows, tier)
		apply(plot, tier)
	end
end

function PlotDecor.start()
	if started then
		return
	end
	started = true
	Players.PlayerRemoving:Connect(function(p)
		lastTier[p.UserId] = nil
		task.defer(refresh)
	end)
	task.spawn(function()
		while true do
			local ok, err = pcall(refresh)
			if not ok then
				warn("PlotDecor: " .. tostring(err))
			end
			task.wait(math.max(0.5, cfg().incomeRefreshSeconds or 2))
		end
	end)
end

return PlotDecor
