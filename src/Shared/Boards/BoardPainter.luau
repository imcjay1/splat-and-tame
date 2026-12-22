--!strict
-- Draws the world boards: hub plot signs, portal name plates and stage gate signs. Roblox runtime, works on the server
-- at play time and in Edit mode (from the command bar: require(game.ReplicatedStorage.Shared.Boards.BoardPainter).scan()).
-- The words come from Logic/BoardText (pure, tested). Every plate is an invisible Part tagged "Board" with one SurfaceGui
-- called BoardGui, so painting twice replaces the first drawing instead of stacking.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World")) :: any
local Config = require(Shared:WaitForChild("Config")) :: any
local BoardText = require(Shared:WaitForChild("Logic"):WaitForChild("BoardText"))
local Icons7 = require(Shared:WaitForChild("Ui"):WaitForChild("Icons7")) :: any

local BoardPainter = {}

-- premium12: 60 px a stud drew words 150 px and taller; with dozens of boards about Roblox runs out of room for glyphs
-- and drops letters. 28 px a stud and no text over MAX_TEXT px keeps every board whole at any distance.
local PIXELS_PER_STUD = 28
local MAX_TEXT = 60
-- the brand book's paper and ink (docs/ui_brand.md); the island is the header's colour, never the panel's
local PAPER, INK, INK_SOFT = 0xFFF8EA, 0x1B1D42, 0x4A4F7A
local ISLAND = { Hub = 0x1459C4, Meadow = 0x1C6C24, Candy = 0xB82A72, Crystal = 0x1F64B8, Storm = 0x333B5E }
local GUI_NAME = "BoardGui"
local FONT_HEAVY = Enum.Font.FredokaOne

local ctx: BoardText.Ctx = {
	stageName = function(id: string): string?
		local st = Config.StageById[id]
		return if st then st.displayName else nil
	end,
	islandName = function(id: string): string?
		local isl = Config.IslandById[id]
		return if isl then isl.displayName else nil
	end,
	upgradeName = function(id: string): string?
		local u = Config.UpgradeById[id]
		return if u then u.displayName else nil
	end,
}
BoardPainter.ctx = ctx

local function rgb(hex: number): Color3
	return Color3.fromRGB(bit32.rshift(hex, 16) % 256, bit32.rshift(hex, 8) % 256, hex % 256)
end

local function label(parent: Instance, name: string, text: string, colour: number, font: Enum.Font, pos: UDim2, size: UDim2): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Position = pos
	l.Size = size
	l.Font = font
	l.Text = text
	l.TextColor3 = rgb(colour)
	l.TextScaled = true
	l.TextXAlignment = Enum.TextXAlignment.Center
	local cap = Instance.new("UITextSizeConstraint")
	cap.MaxTextSize = MAX_TEXT
	cap.Parent = l
	l.Parent = parent
	return l
end

-- A fresh BoardGui on `part`: a paper panel with an ink edge, content inset by it.
local function newGui(part: BasePart, face: Enum.NormalId?): Frame
	local old = part:FindFirstChild(GUI_NAME)
	if old then
		old:Destroy()
	end
	local gui = Instance.new("SurfaceGui")
	gui.Name = GUI_NAME
	gui.Face = face or Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = PIXELS_PER_STUD
	gui.LightInfluence = 0
	gui.Brightness = 1
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.AlwaysOnTop = false
	gui.MaxDistance = 260
	gui.ClipsDescendants = true
	gui.Parent = part

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.Size = UDim2.fromScale(1, 1)
	panel.BackgroundColor3 = rgb(PAPER)
	panel.BorderSizePixel = 0
	panel.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = panel
	local stroke = Instance.new("UIStroke")
	stroke.Color = rgb(INK)
	stroke.Thickness = 4
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = panel
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0.04, 0)
	pad.PaddingRight = UDim.new(0.04, 0)
	pad.PaddingTop = UDim.new(0.08, 0)
	pad.PaddingBottom = UDim.new(0.08, 0)
	pad.Parent = panel
	return panel
end

-- The plate Part for a socket on `pivot` (CFrame of the piece), made once and reused. A hair proud of the art.
local function plateFor(parent: Instance, name: string, pivot: CFrame, socket: { size: { number }, centre: { number }, back: boolean? }, kind: string, key: string): Part
	local part = parent:FindFirstChild(name)
	if not part or not part:IsA("Part") then
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Transparency = 1
		p.Size = Vector3.new(socket.size[1], socket.size[2], 0.2)
		p.CFrame = pivot * CFrame.new(socket.centre[1], socket.centre[2], socket.centre[3] + (if socket.back then -0.05 else 0.05))
		p.Parent = parent
		CollectionService:AddTag(p, World.Tags.Board)
		part = p
	end
	part:SetAttribute("BoardKind", kind)
	part:SetAttribute("Key", key)
	return part :: Part
end

-- A centred Icons7 picture, `h` of its parent's height, square (pass 11 QA2: wordless gate signs).
local function signIcon(parent: Instance, key: string, pos: UDim2, h: number): ImageLabel
	local img = Instance.new("ImageLabel")
	img.BackgroundTransparency = 1
	img.Image = Icons7.get(key)
	img.AnchorPoint = Vector2.new(0.5, 0.5)
	img.Position = pos
	img.Size = UDim2.fromScale(h, h)
	img.SizeConstraint = Enum.SizeConstraint.RelativeYY
	img.ScaleType = Enum.ScaleType.Fit
	img.Parent = parent
	return img
end

-- Portal: the island's display name, big, with the island accent under it.
function BoardPainter.paintPortal(model: Model, islandId: string): Part?
	local isl = Config.IslandById[islandId]
	if not isl or model:GetAttribute("NoPlate") == true then -- hub13: its name stands over it, once
		return nil
	end
	local part = plateFor(model, "NamePlate", model:GetPivot(), BoardText.SOCKETS.portal, "portal", islandId)
	local panel = newGui(part)
	label(panel, "Name", isl.displayName, ISLAND[islandId] or INK, FONT_HEAVY, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1))
	return part
end

-- Stage sign: "Stage N", the stage name, and what it needs if gated. `sign` is the Gate's existing Sign part (or nil,
-- then a plate is made on the gate model's pivot).
function BoardPainter.paintStage(gate: Model, stageId: string, sign: BasePart?): BasePart?
	local stage = nil
	for _, s in Config.Stages do
		if s.id == stageId then
			stage = s
			break
		end
	end
	if not stage then
		return nil
	end
	local part = sign or plateFor(gate, "Sign", gate:GetPivot(), BoardText.SOCKETS.stage, "stage", stageId)
	part:SetAttribute("BoardKind", "stage")
	part:SetAttribute("Key", stageId)
	if not CollectionService:HasTag(part, World.Tags.Board) then
		CollectionService:AddTag(part, World.Tags.Board)
	end
	local info = BoardText.stageSign(stage, ctx)
	local panel = newGui(part)
	local paint = ISLAND[stage.island] or INK
	local icons = BoardText.stageIcons(stage)
	if info.gated and #icons > 0 then
		-- pass 11 QA2 (wordless): a padlock, then one picture + number per requirement (coin 640). No sentences.
		local lock = signIcon(panel, "lock", UDim2.fromScale(0.5, 0.3), 0.5)
		lock.Name = "Lock"
		local n = #icons
		for i, it in icons do
			local row = Instance.new("Frame")
			row.Name = "Need" .. i
			row.BackgroundTransparency = 1
			row.AnchorPoint = Vector2.new(0.5, 0)
			row.Position = UDim2.fromScale(0.5, 0.58 + (i - 1) * (0.4 / n))
			row.Size = UDim2.fromScale(0.9, 0.4 / n)
			row.Parent = panel
			local ic = signIcon(row, it.icon, UDim2.fromScale(0.2, 0.5), 0.95)
			ic.Name = "Icon"
			label(row, "Amount", it.text, INK, FONT_HEAVY, UDim2.fromScale(0.36, 0), UDim2.fromScale(0.64, 1)).TextXAlignment = Enum.TextXAlignment.Left
		end
		return part
	end
	label(panel, "Heading", tostring(stage.index or ""), paint, FONT_HEAVY, UDim2.fromScale(0, 0), UDim2.fromScale(1, 0.3))
	label(panel, "Name", info.name, INK, FONT_HEAVY, UDim2.fromScale(0, 0.34), UDim2.fromScale(1, 0.6))
	return part
end

-- Plot sign: the owner's name, or "Plot N - Free". Cheap to call again when ownership changes.
function BoardPainter.paintPlot(piece: Model, plotIndex: number, owner: string?): Part
	local part = plateFor(piece, "PlotSign", piece:GetPivot(), BoardText.SOCKETS.plot, "plot", tostring(plotIndex))
	local panel = part:FindFirstChild(GUI_NAME) and (part :: any)[GUI_NAME]:FindFirstChild("Panel")
	local text = BoardText.plotLabel(plotIndex, owner)
	if panel then
		local l = panel:FindFirstChild("Name")
		if l and l:IsA("TextLabel") then
			l.Text = text
			return part
		end
	end
	local p = newGui(part)
	label(p, "Name", text, INK, FONT_HEAVY, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1))
	return part
end


------------------------------------------------------------------------ upgrade stand boards
-- One colour an upgrade, the same as the machine that performs above the board (docs/machines12.md), so the six are told
-- apart from the path before a word is read. { band, edge of the band's text }
local STAND_PAINT = {
	FireRate = { 0xFF8A1F, 0xA84300 }, BlasterRange = { 0x2F9BFF, 0x1450A8 }, PaintStrength = { 0xFF4FA3, 0xA81660 },
	PenSpace = { 0x4FD136, 0x1E7A22 }, PetRange = { 0xFF4D5E, 0x9C1730 }, PetPower = { 0x8B5CF6, 0x4322A0 },
} :: { [string]: { number } }
local LOCKED = { 0xA3A8C2, 0x555A7A }
BoardPainter.STAND_PAINT = STAND_PAINT

-- Five pips in ONE frame: a gradient with hard steps, filled pips in `on`, the rest in `off`, the gaps in paper.
local function pipColours(count: number, filled: number, on: Color3, off: Color3): ColorSequence
	local gap = 0.03
	local w = (1 - gap * (count - 1)) / count
	local paper = rgb(PAPER)
	local e = 0.0015
	local keys: { ColorSequenceKeypoint } = {}
	for i = 1, count do
		local a = (i - 1) * (w + gap)
		local c = if i <= filled then on else off
		table.insert(keys, ColorSequenceKeypoint.new(if i == 1 then 0 else a + e, c))
		table.insert(keys, ColorSequenceKeypoint.new(if i == count then 1 else a + w - e, c))
		if i < count then
			table.insert(keys, ColorSequenceKeypoint.new(a + w + e, paper))
			table.insert(keys, ColorSequenceKeypoint.new(a + w + gap - e, paper))
		end
	end
	return ColorSequence.new(keys)
end

-- Upgrade stand board (premium12): a band in the upgrade's colour with its name, the level very big, five pips and the
-- price with the coin. Green price: you can pay it. Locked: grey band, padlock and what opens it. At most five things
-- on the plate, straight on the machine's own pale board. `view` comes from BoardText.standSign; safe to call again.
function BoardPainter.paintStand(model: Model, upgradeId: string, view: BoardText.StandSign): Part
	local part = plateFor(model, "StandSign", model:GetPivot(), BoardText.SOCKETS.stand, "stand", upgradeId)
	local old = part:FindFirstChild(GUI_NAME)
	if old then
		old:Destroy()
	end
	local gui = Instance.new("SurfaceGui")
	gui.Name = GUI_NAME
	gui.Face = Enum.NormalId.Back
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 34
	gui.LightInfluence = 0
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.MaxDistance = 130
	gui.ClipsDescendants = true
	local paint = if view.locked then LOCKED else (STAND_PAINT[upgradeId] or STAND_PAINT.BlasterRange)

	-- the name on its band
	local name = label(gui, "Name", " " .. view.name .. " ", 0xFFFFFF, FONT_HEAVY, UDim2.fromScale(0, 0), UDim2.fromScale(1, 0.27))
	name.BackgroundTransparency = 0
	name.BackgroundColor3 = rgb(paint[1])
	name.BorderSizePixel = 0
	local edge = Instance.new("UIStroke")
	edge.Color = rgb(INK)
	edge.Thickness = 2
	edge.Parent = name
	if view.locked then
		signIcon(gui, "lock", UDim2.fromScale(0.17, 0.64), 0.56)
		local l = label(gui, "Lock", view.lockLine or "Locked", INK_SOFT, FONT_HEAVY, UDim2.fromScale(0.33, 0.36), UDim2.fromScale(0.63, 0.56))
		l.TextWrapped = true
		gui.Parent = part
		return part
	end
	local maxed = view.state == "max"
	local full = 0xFFC928
	-- the level, as large as the plate allows, on the left; what the next one costs on the right
	label(gui, "Level", view.levelNum, paint[2], FONT_HEAVY, UDim2.fromScale(0.03, 0.29), UDim2.fromScale(if maxed then 0.94 else 0.4, 0.5))
	local pips = Instance.new("Frame")
	pips.Name = "Pips"
	pips.BorderSizePixel = 0
	pips.BackgroundColor3 = Color3.new(1, 1, 1)
	pips.Position = UDim2.fromScale(0.04, 0.83)
	pips.Size = UDim2.fromScale(0.92, 0.12)
	local grad = Instance.new("UIGradient")
	grad.Color = pipColours(view.pips, view.pipsOn, rgb(if maxed then full else paint[1]), rgb(0xD9C7A3))
	grad.Parent = pips
	pips.Parent = gui
	if view.price then
		local coin = signIcon(gui, "coin", UDim2.fromScale(0.51, 0.55), 0.36)
		coin.Name = "Coin"
		-- green: you can pay it. Soft ink: keep saving
		local price = label(gui, "Price", view.price, if view.state == "buy" then 0x17701B else INK_SOFT, FONT_HEAVY, UDim2.fromScale(0.61, 0.34), UDim2.fromScale(0.36, 0.42))
		price.TextXAlignment = Enum.TextXAlignment.Left
	end
	gui.Parent = part
	return part
end

-- The plot a piece stands on: a PlotIndex attribute on it or an ancestor, else the Plots.PlotN model's own name
-- (Cameron, iPad 16 Dec: a plot without the attribute left its stands reading "Level 1, 60 coins" for good while
-- the owner kept buying; World.PlotDecor already read the name the same way).
local function plotIndexOf(inst: Instance): number?
	return BoardText.plotIndexOfChain(inst, World.Folders.Plots, World.PlayerAttributes.PlotIndex)
end
BoardPainter.plotIndexOf = plotIndexOf

-- Paint every board under `root` once (default Workspace). For Edit mode and for tests of the whole map: plots read
-- as free. At play time BoardService does this and keeps the plot owners live.
function BoardPainter.scan(root: Instance?): number
	local n = 0
	for _, inst in (root or workspace):GetDescendants() do
		if inst:IsA("Model") then
			local kitId = inst:GetAttribute("KitId")
			local kind = BoardText.kindOf(if type(kitId) == "string" then kitId else nil)
			if kind == "portal" then
				local island = BoardText.portalIsland(kitId :: string)
				local holder = inst.Parent
				if island and holder and holder:IsA("Model") then
					BoardPainter.paintPortal(holder, island)
					n += 1
				end
			elseif kind == "plot" then
				local idx = plotIndexOf(inst)
				if idx then
					BoardPainter.paintPlot(inst, idx, nil)
					n += 1
				end
			end
		end
	end
	for _, gate in CollectionService:GetTagged(World.Tags.StageGate) do
		local stageId = gate:GetAttribute(World.StageAttributes.StageId)
		if gate:IsA("Model") and type(stageId) == "string" and (not root or gate:IsDescendantOf(root)) then
			local sign = gate:FindFirstChild(World.StageParts.GateSign)
			BoardPainter.paintStage(gate, stageId, if sign and sign:IsA("BasePart") then sign else nil)
			n += 1
		end
	end
	return n
end

return BoardPainter
