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

local PIXELS_PER_STUD = 60
local BRIGHTNESS = 1.6 -- the panel is dark, so it is lifted; LightInfluence stays low so night does not dim the text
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
	l.TextStrokeColor3 = Color3.new(0, 0, 0)
	l.TextStrokeTransparency = 0.55
	l.TextXAlignment = Enum.TextXAlignment.Center
	l.Parent = parent
	return l
end

-- A fresh BoardGui on `part` with a dark rounded panel, an accent border and a content Frame inset by the border.
local function newGui(part: BasePart, islandId: string?, face: Enum.NormalId?): Frame
	local old = part:FindFirstChild(GUI_NAME)
	if old then
		old:Destroy()
	end
	local pal = BoardText.palette(islandId)
	local gui = Instance.new("SurfaceGui")
	gui.Name = GUI_NAME
	gui.Face = face or Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = PIXELS_PER_STUD
	gui.LightInfluence = 0.05
	gui.Brightness = BRIGHTNESS
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.AlwaysOnTop = false
	gui.MaxDistance = 220
	gui.ClipsDescendants = true
	gui.Parent = part

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.Size = UDim2.fromScale(1, 1)
	panel.BackgroundColor3 = rgb(pal.panel)
	panel.BorderSizePixel = 0
	panel.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = panel
	local stroke = Instance.new("UIStroke")
	stroke.Color = rgb(pal.accent)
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
	if not isl then
		return nil
	end
	local part = plateFor(model, "NamePlate", model:GetPivot(), BoardText.SOCKETS.portal, "portal", islandId)
	local panel = newGui(part, islandId)
	local pal = BoardText.palette(islandId)
	label(panel, "Name", isl.displayName, pal.text, FONT_HEAVY, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1))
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
	local panel = newGui(part, stage.island)
	local pal = BoardText.palette(stage.island)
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
			label(row, "Amount", it.text, pal.accent, FONT_HEAVY, UDim2.fromScale(0.36, 0), UDim2.fromScale(0.64, 1)).TextXAlignment = Enum.TextXAlignment.Left
		end
		return part
	end
	label(panel, "Heading", tostring(stage.index or ""), pal.accent, FONT_HEAVY, UDim2.fromScale(0, 0), UDim2.fromScale(1, 0.3))
	label(panel, "Name", info.name, pal.text, FONT_HEAVY, UDim2.fromScale(0, 0.34), UDim2.fromScale(1, 0.6))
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
	local p = newGui(part, nil)
	label(p, "Name", text, BoardText.palette(nil).text, FONT_HEAVY, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1))
	return part
end


------------------------------------------------------------------------ upgrade stand boards
local function box(parent: Instance, name: string, colour: Color3, pos: UDim2, size: UDim2, round: boolean?): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.BackgroundColor3 = colour
	f.BorderSizePixel = 0
	f.Position = pos
	f.Size = size
	f.Parent = parent
	if round then
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(1, 0)
		c.Parent = f
	end
	return f
end

local function ring(parent: Instance, name: string, colour: Color3, pos: UDim2, size: UDim2, thickness: number): Frame
	local f = box(parent, name, colour, pos, size, true)
	f.BackgroundTransparency = 1
	local st = Instance.new("UIStroke")
	st.Color = colour
	st.Thickness = thickness
	st.Parent = f
	return f
end

-- A big flat glyph for each stat inside a square holder: bars (Fire Rate), target (Range), drop (Paint Power),
-- fence (Pen Space), padlock (locked). Frames only, so there is no asset to go missing.
local function glyph(parent: Instance, upgradeId: string, locked: boolean, c: Color3, dark: Color3)
	local h = Instance.new("Frame")
	h.Name = "Glyph"
	h.BackgroundTransparency = 1
	h.AnchorPoint = Vector2.new(0, 0.5)
	h.Position = UDim2.fromScale(0.02, 0.5)
	h.Size = UDim2.fromScale(0.4, 0.9)
	h.SizeConstraint = Enum.SizeConstraint.RelativeYY
	h.Parent = parent
	if locked then
		ring(h, "Shackle", c, UDim2.fromScale(0.24, 0.06), UDim2.fromScale(0.52, 0.5), 8)
		local body = box(h, "Body", c, UDim2.fromScale(0.12, 0.38), UDim2.fromScale(0.76, 0.54))
		local bc = Instance.new("UICorner")
		bc.CornerRadius = UDim.new(0.12, 0)
		bc.Parent = body
		box(h, "Keyhole", dark, UDim2.fromScale(0.44, 0.54), UDim2.fromScale(0.12, 0.22), true)
	elseif upgradeId == "FireRate" then
		for i = 1, 3 do
			box(h, "Bar" .. i, c, UDim2.fromScale(0.06 + (i - 1) * 0.32, 0.9 - i * 0.26), UDim2.fromScale(0.24, i * 0.26))
		end
	elseif upgradeId == "BlasterRange" then
		ring(h, "Outer", c, UDim2.fromScale(0.04, 0.04), UDim2.fromScale(0.92, 0.92), 7)
		ring(h, "Mid", c, UDim2.fromScale(0.27, 0.27), UDim2.fromScale(0.46, 0.46), 7)
		box(h, "Dot", c, UDim2.fromScale(0.44, 0.44), UDim2.fromScale(0.12, 0.12), true)
	elseif upgradeId == "PaintStrength" then
		box(h, "Drop", c, UDim2.fromScale(0.16, 0.34), UDim2.fromScale(0.68, 0.62), true)
		local tip = box(h, "Tip", c, UDim2.fromScale(0.32, 0.06), UDim2.fromScale(0.36, 0.36))
		tip.Rotation = 45
		box(h, "Shine", dark, UDim2.fromScale(0.3, 0.52), UDim2.fromScale(0.12, 0.18), true)
	else -- PenSpace and anything new: a fence
		for i = 1, 4 do
			box(h, "Post" .. i, c, UDim2.fromScale(0.04 + (i - 1) * 0.3, 0.2), UDim2.fromScale(0.16, 0.7))
		end
		box(h, "Rail1", c, UDim2.fromScale(0.04, 0.34), UDim2.fromScale(0.92, 0.12))
		box(h, "Rail2", c, UDim2.fromScale(0.04, 0.62), UDim2.fromScale(0.92, 0.12))
	end
end

-- Upgrade stand board (pass 11): a clear stat picture on the left; on the right the name, the level BIG, five progress
-- pips and the price with the coin picture. Locked: padlock and "Unlocks at X". Maxed: gold MAX and full pips. The price
-- goes green when the viewer's coins cover it. `view` comes from BoardText.standSign. Safe to call again on every
-- change (it rebuilds the gui).
local function picture(parent: Instance, key: string?): ImageLabel?
	local id = if key then Icons7.get(key) else ""
	if id == "" then
		return nil
	end
	local img = Instance.new("ImageLabel")
	img.Name = "Picture"
	img.BackgroundTransparency = 1
	img.Image = id
	img.AnchorPoint = Vector2.new(0, 0.5)
	img.Position = UDim2.fromScale(0.02, 0.5)
	img.Size = UDim2.fromScale(0.4, 0.9)
	img.SizeConstraint = Enum.SizeConstraint.RelativeYY
	img.ScaleType = Enum.ScaleType.Fit
	img.Parent = parent
	return img
end

function BoardPainter.paintStand(model: Model, upgradeId: string, view: BoardText.StandSign): Part
	local part = plateFor(model, "StandSign", model:GetPivot(), BoardText.SOCKETS.stand, "stand", upgradeId)
	local pal = BoardText.palette(nil)
	local panel = newGui(part, nil, Enum.NormalId.Back)
	local text = rgb(pal.text)
	local gold, green = 0xFFD84A, 0x8EF07A
	local accent = rgb(if view.locked then 0xC9C2B4 else pal.accent)
	if view.locked then
		glyph(panel, upgradeId, true, accent, rgb(pal.panel))
	elseif not picture(panel, BoardText.STAND_ICON[upgradeId]) then
		glyph(panel, upgradeId, false, accent, rgb(pal.panel))
	end
	local name = label(panel, "Name", view.name, pal.accent, Enum.Font.GothamBold, UDim2.fromScale(0.46, 0.0), UDim2.fromScale(0.54, 0.2))
	name.TextXAlignment = Enum.TextXAlignment.Left
	if view.locked then
		local l = label(panel, "Lock", view.lockLine or "Locked", pal.text, Enum.Font.GothamBold, UDim2.fromScale(0.46, 0.3), UDim2.fromScale(0.54, 0.6))
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.TextColor3 = text
		return part
	end
	local maxed = view.state == "max"
	local lvl = label(panel, "Level", view.levelNum, if maxed then gold else pal.text, FONT_HEAVY, UDim2.fromScale(0.46, 0.2), UDim2.fromScale(0.54, 0.4))
	lvl.TextXAlignment = Enum.TextXAlignment.Left
	-- progress pips
	local pipRow = Instance.new("Frame")
	pipRow.Name = "Pips"
	pipRow.BackgroundTransparency = 1
	pipRow.Position = UDim2.fromScale(0.46, 0.62)
	pipRow.Size = UDim2.fromScale(0.54, 0.08)
	pipRow.Parent = panel
	local gap = 0.03
	local w = (1 - gap * (view.pips - 1)) / view.pips
	for i = 1, view.pips do
		local on = i <= view.pipsOn
		local pip = box(pipRow, "Pip" .. i, rgb(if on then (if maxed then gold else pal.accent) else 0x4A4034), UDim2.fromScale((i - 1) * (w + gap), 0), UDim2.fromScale(w, 1), true)
		pip.BackgroundTransparency = if on then 0 else 0.15
	end
	-- price row: the coin picture and the number, or a gold full stop at max
	local row = Instance.new("Frame")
	row.Name = "PriceRow"
	row.BackgroundTransparency = 1
	row.Position = UDim2.fromScale(0.46, 0.74)
	row.Size = UDim2.fromScale(0.54, 0.24)
	row.Parent = panel
	if view.price then
		local coin = Instance.new("ImageLabel")
		coin.Name = "Coin"
		coin.BackgroundTransparency = 1
		coin.Image = Icons7.get("coin")
		coin.Size = UDim2.fromScale(1, 1)
		coin.SizeConstraint = Enum.SizeConstraint.RelativeYY
		coin.Parent = row
		local pr = label(row, "Price", view.price, if view.state == "buy" then green else pal.text, FONT_HEAVY, UDim2.new(0, 0, 0, 0), UDim2.fromScale(0.8, 1))
		pr.Position = UDim2.new(0.3, 4, 0, 0)
		pr.Size = UDim2.new(0.7, -4, 1, 0)
		pr.TextXAlignment = Enum.TextXAlignment.Left
		if view.state == "save" then
			pr.TextTransparency = 0.25
		end
	else
		local pr = label(row, "Price", "MAX", gold, FONT_HEAVY, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1))
		pr.TextXAlignment = Enum.TextXAlignment.Left
	end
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
