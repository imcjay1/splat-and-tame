--!strict
-- ServerScriptService.Server.World.BoardService. Fills the hub and stage boards with real text so no plate renders blank:
--   * portal name plates (island display names from Config),
--   * stage G_Sign boards (stage number, name, requirement when gated),
--   * hub plot signs (owner's display name, or "Plot N - Free"), kept live as players join, leave and get plots.
-- The text is the same for everyone, so it lives on server instances (SurfaceGuis replicate). Boards are found through
-- CollectionService tags (KitPiece for the art, StageGate for gates) with instance-added handling, because the map can
-- be built or streamed after this script starts. Drawing is Shared/Boards/BoardPainter; the words are Logic/BoardText.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World")) :: any
local BoardText = require(Shared:WaitForChild("Logic"):WaitForChild("BoardText"))
local BoardPainter = require(Shared:WaitForChild("Boards"):WaitForChild("BoardPainter"))
local Config = require(Shared:WaitForChild("Config")) :: any
local Costs = require(Shared:WaitForChild("Logic"):WaitForChild("Costs")) :: any
local DataService = require(script.Parent.Parent:WaitForChild("Data"):WaitForChild("DataService"))

local BoardService = {}

local plotSigns: { [Model]: number } = {} -- fence piece -> plot index
local stands: { [Model]: { upgradeId: string, key: string } } = {} -- upgrade stand -> what it last drew
local started = false

local function ownerOf(index: number): string?
	for _, p in Players:GetPlayers() do
		if p:GetAttribute(World.PlayerAttributes.PlotIndex) == index then
			return p.DisplayName
		end
	end
	return nil
end

local function repaintPlot(piece: Model, index: number)
	if piece.Parent then
		BoardPainter.paintPlot(piece, index, ownerOf(index))
	end
end

-- One upgrade stand board from its plot owner's data: level, next price and the owner's Unlock_<feature> attribute.
local function paintStand(m: Model, rec: { upgradeId: string, key: string })
	local u = Config.UpgradeById[rec.upgradeId]
	if not u or not m.Parent then
		return
	end
	local index = BoardPainter.plotIndexOf(m)
	local owner: Player? = nil
	for _, p in Players:GetPlayers() do
		if index and p:GetAttribute(World.PlayerAttributes.PlotIndex) == index then
			owner = p
		end
	end
	local level = 1
	local attr: any = nil
	if owner then
		local d = DataService.get(owner)
		local lv = d and d.upgrades and d.upgrades[rec.upgradeId]
		level = if type(lv) == "number" then math.max(1, lv) else 1
		local feature = BoardText.STAND_FEATURE[rec.upgradeId]
		attr = if feature then owner:GetAttribute(World.UnlockAttributePrefix .. feature) else nil
	end
	local nextCost = if level < u.maxLevel then Costs.upgradeCost(u, level + 1) else nil
	local view = BoardText.standSign(u.displayName, level, u.maxLevel, nextCost, attr, BoardPainter.ctx)
	local key = table.concat({ view.name, view.level, view.price or "-", tostring(view.lockLine) }, "|")
	if key ~= rec.key or not m:FindFirstChild("StandSign") then
		rec.key = key
		BoardPainter.paintStand(m, rec.upgradeId, view)
	end
end

local function onStand(m: Instance)
	if not m:IsA("Model") or stands[m] then
		return
	end
	local id = m:GetAttribute("UpgradeId")
	if type(id) ~= "string" then
		m:GetAttributeChangedSignal("UpgradeId"):Once(function()
			onStand(m)
		end)
		return
	end
	local rec = { upgradeId = id, key = "" }
	stands[m] = rec
	m.Destroying:Once(function()
		stands[m] = nil
	end)
	paintStand(m, rec)
end

local function repaintPlots()
	for piece, index in plotSigns do
		repaintPlot(piece, index)
	end
end

local function onPiece(piece: Instance)
	if not piece:IsA("Model") then
		return
	end
	local kitId = piece:GetAttribute("KitId")
	local kind = BoardText.kindOf(if type(kitId) == "string" then kitId else nil)
	if kind == "portal" then
		local island = BoardText.portalIsland(kitId :: string)
		local holder = piece.Parent
		if island and holder and holder:IsA("Model") then
			BoardPainter.paintPortal(holder, island)
		end
	elseif kind == "plot" then
		local function try()
			local index = BoardPainter.plotIndexOf(piece)
			if index then
				plotSigns[piece] = index
				piece.Destroying:Once(function()
					plotSigns[piece] = nil
				end)
				repaintPlot(piece, index)
			end
		end
		if piece.Parent then
			try()
		end
		-- the piece can be parented under its plot after the tag lands (BuildStages parents last)
		piece.AncestryChanged:Once(function()
			if not plotSigns[piece] then
				try()
			end
		end)
	end
end

local function onGate(gate: Instance)
	if not gate:IsA("Model") then
		return
	end
	local function go()
		local stageId = gate:GetAttribute(World.StageAttributes.StageId)
		if type(stageId) ~= "string" then
			return
		end
		local sign = gate:FindFirstChild(World.StageParts.GateSign)
		BoardPainter.paintStage(gate, stageId, if sign and sign:IsA("BasePart") then sign else nil)
	end
	go()
	-- the Sign part can arrive after the gate tag: paint again when it does
	gate.ChildAdded:Connect(function(ch)
		if ch.Name == World.StageParts.GateSign then
			go()
		end
	end)
end

-- Repaint every upgrade stand sign now (it redraws only the ones whose text changed). Handlers calls this straight
-- after a BuyUpgrade so the sign moves with the purchase, not up to a second later.
function BoardService.repaintStands()
	for m, rec in stands do
		local ok, err = pcall(paintStand, m, rec)
		if not ok then
			warn("BoardService: stand sign failed: " .. tostring(err))
		end
	end
end

function BoardService.start()
	if started then
		return
	end
	started = true
	CollectionService:GetInstanceAddedSignal(World.Tags.KitPiece):Connect(onPiece)
	CollectionService:GetInstanceAddedSignal(World.Tags.StageGate):Connect(onGate)
	CollectionService:GetInstanceAddedSignal(World.Tags.UpgradeStand):Connect(onStand)
	for _, m in CollectionService:GetTagged(World.Tags.UpgradeStand) do
		task.spawn(onStand, m)
	end
	-- stands show their owner's levels: a purchase, a join, a plot change or an unlock only needs the next poll
	-- (it redraws only when the text changes)
	-- each stand paints under pcall: one bad stand must not end the loop and freeze every sign at its first paint
	task.spawn(function()
		while true do
			task.wait(1)
			BoardService.repaintStands()
		end
	end)
	for _, gate in CollectionService:GetTagged(World.Tags.StageGate) do
		task.spawn(onGate, gate)
	end
	-- the KitPiece set is large: walk it once, in a spawn, and only look at the three board kinds
	task.spawn(function()
		for i, piece in CollectionService:GetTagged(World.Tags.KitPiece) do
			onPiece(piece)
			if i % 200 == 0 then
				task.wait()
			end
		end
	end)

	local function watch(p: Player)
		p:GetAttributeChangedSignal(World.PlayerAttributes.PlotIndex):Connect(repaintPlots)
		p:GetPropertyChangedSignal("DisplayName"):Connect(repaintPlots)
		repaintPlots()
	end
	Players.PlayerAdded:Connect(watch)
	for _, p in Players:GetPlayers() do
		watch(p)
	end
	Players.PlayerRemoving:Connect(function()
		-- the leaving player is still listed during this event: repaint once they have gone
		task.defer(repaintPlots)
		task.delay(0.5, repaintPlots)
	end)
end

return BoardService
