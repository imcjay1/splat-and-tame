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

local BoardService = {}

local plotSigns: { [Model]: number } = {} -- fence piece -> plot index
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

function BoardService.start()
	if started then
		return
	end
	started = true
	CollectionService:GetInstanceAddedSignal(World.Tags.KitPiece):Connect(onPiece)
	CollectionService:GetInstanceAddedSignal(World.Tags.StageGate):Connect(onGate)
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
