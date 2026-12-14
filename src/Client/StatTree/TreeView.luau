--!strict
-- The skill tree screen (pass 7 "Paintbox", Roblox runtime; docs/ui_brand.md section 9, mock ui7_mock_skills_*).
-- One branch at a time on a paper workbench that reads left to right: six tiers across, three lanes down, all nine
-- nodes on screen at once. Nothing drags and nothing zooms. Chunky voxel-icon nodes carry rank pips or a lock chip
-- that names the gate; right-angled connectors fill with the branch colour as skills are bought; the detail card
-- shows what the next rank gives, what it costs and one big green Upgrade button. Buying pops the node, runs paint
-- down the connector, throws sparks, punches the points plate in the header and plays the upgrade sound.
--
-- The Skills panel (UI/Panels/Skills) mounts this into the panel host's content area; the branch tabs, the points
-- plate and Reset are drawn here. All motion goes through UI/Motion. Rules and geometry are TreeModel (Lune-tested),
-- words are TreeCopy, colours and sizes are UI/Theme7 through TreeDraw.

local UI = script.Parent.Parent:WaitForChild("UI")
local Audio = require(UI:WaitForChild("Audio"))
local ClientState = require(UI:WaitForChild("ClientState"))
local Format = require(UI:WaitForChild("Format"))
local Motion = require(UI:WaitForChild("Motion"))
local Theme7 = require(UI:WaitForChild("Theme7"))
local Ui: any = require(UI:WaitForChild("UiKit"))

local Draw = require(script.Parent.TreeDraw)
local TreeController = require(script.Parent.TreeController)
local TreeCopy = require(script.Parent.TreeCopy)
local TreeModel = require(script.Parent.TreeModel)

local TreeView = {}

local T7: any = Theme7
local C = T7.colours
local D: any = TreeController.Design4
local TREE: any = TreeController.tree
local T = TreeCopy.ui
local rgb = Draw.rgb

-- Which branch was open and which node was picked in each, kept between renders (a layout change rebuilds the screen).
local memory: { branch: string?, picked: { [string]: string } } = { branch = nil, picked = {} }

local function branchRamp(branch: string): any
	local b = T7.branch[branch]
	return T7.ramp(if b then b.accent else "blue")
end

-- Text on a ramp's face: white with the ink stroke, or plain ink on the light ramps (gold).
local function onColour(ramp: any): boolean
	return ramp.label ~= "ink"
end

local function statCopy(stat: string): { label: string, kind: string }
	return TreeCopy.stats[stat] or { label = stat, kind = "percent" }
end

local function value(stat: string, v: number): string
	return TreeModel.valueText(statCopy(stat).kind, v, T.on, T.off)
end

local function nowValue(stat: string, v: number): string
	return TreeModel.nowText(statCopy(stat).kind, v, T.on, T.off)
end

local function nodeCopy(id: string): { name: string, line: string, icon: string }
	return TreeCopy.nodes[id] or { name = id, line = "", icon = "star" }
end

local function gateText(gate: TreeModel.Gate): string
	if gate.kind == "Stage" then
		return TreeCopy.render(T.gateStage, { n = gate.value })
	elseif gate.kind == "Needs" then
		return "" -- no words: the chip shows an arrow back to the skill it needs, and the detail card names it
	end
	return TreeCopy.render(T.gateLevel, { n = gate.value })
end

type NodeUi = {
	node: TreeModel.Node, place: TreeModel.Place, holder: any, face: Frame, icon: any, art: boolean, ring: Frame, plus: Frame,
	star: any, crown: any, pips: { Frame }, pipRow: Frame?, chip: Frame?, chipText: string?, key: string, breathe: any,
}
type ConnUi = { conn: TreeModel.Connector, fills: { Frame }, live: boolean }

function TreeView.mount(content: Instance, api: any, args: any?)
	local form: string = api.form or "desktop"
	Draw.setForm(form)
	local phone = form == "phone"
	local W: number = api.contentW
	local H: number = math.max(200, api.contentH - 14) -- the host's list padding (4 above, 10 below): the screen never scrolls
	local branches: { string } = TREE.branches
	local tabNames: { string } = {}
	for i, id in branches do
		local bc = TreeCopy.branches[id]
		tabNames[i] = if bc then bc.name else id
	end
	-- points spent per branch decide which tabs carry a count chip (none on an untouched branch)
	local function spentNow(ranks: { [string]: number }): { number }
		local out: { number } = {}
		for i, id in branches do
			out[i] = TreeModel.branchSpent(TREE, id, ranks)
		end
		return out
	end
	local tabSpent = spentNow(TreeController.ctx().ranks)
	local scr = TreeModel.screen7(T7, W, H, form, #branches, tabNames, tabSpent)
	local small = scr.mode ~= "row" -- rail and stack: icon tiles for branches, a small Reset tile

	local branch: string = memory.branch or branches[1]
	if api.firstRender and type(args) == "table" and type(args.tab) == "number" and branches[args.tab] then
		branch = branches[args.tab] -- opened on a named branch (the HUD, a goal, the shrine)
	end
	if not table.find(branches, branch) then
		branch = branches[1]
	end
	memory.branch = branch

	local holder: Frame = Ui.make("Frame", { Name = "SkillTree", BackgroundTransparency = 1, Size = UDim2.fromOffset(W, H), LayoutOrder = 1 }, content)
	-- This screen fits its window and never scrolls, so the host's scroll area must not draw a track beside the
	-- detail card or take a drag (QA N24). Put back when the screen goes, for whichever panel renders next.
	local scroller: ScrollingFrame? = if content:IsA("ScrollingFrame") then content else nil
	local scrollWas = if scroller then { thickness = scroller.ScrollBarThickness, enabled = scroller.ScrollingEnabled } else nil
	if scroller then
		scroller.ScrollBarThickness = 0
		scroller.ScrollingEnabled = false
		scroller.CanvasPosition = Vector2.zero
	end

	local ctx = TreeController.ctx()
	local views = TreeModel.views(D, TREE, branch, ctx)
	local nodes = TreeModel.branchNodes(TREE, branch)
	local selected: string? = nil
	local alive = true
	local buying = false
	local respecArmedAt = 0
	local shownPoints = ctx.pointsLeft
	local entranceDone = false
	local nodeUi: { [string]: NodeUi } = {}
	local connUi: { ConnUi } = {}
	local disconnects: { () -> () } = {}
	local costChip: any = nil
	local nowValueLabel: TextLabel? = nil
	local buttonHolder: any = nil

	local refresh: (boolean) -> ()
	local renderDetail: () -> ()
	local buy: (TreeModel.Node) -> ()

	---------------------------------------------------------------- header: the skill point plate
	-- The pass 7 shell keeps a slot at the right of the header, left of the close button, for one context plate.
	local pointsHolder: any = nil
	local pointsIcon: any = nil
	local pointsLabel: TextLabel? = nil
	local pointsWord: TextLabel? = nil
	do
		local slot: Instance? = api.headerRight
		if slot and slot.Parent then
			local old = slot:FindFirstChild("SkillPoints")
			if old then
				old:Destroy()
			end
			local headerH: number = if type(api.shell) == "table" and type(api.shell.header) == "number" then api.shell.header else Draw.pick(T7.component.panel.header.height)
			local ph = math.min(headerH - 12, Draw.pick(T7.component.button.height.medium))
			local pw = if phone then 124 else 150
			local plate = T7.ramp("plate")
			local h, f = Draw.block(slot, {
				Name = "SkillPoints", Size = UDim2.fromOffset(pw, ph), ZIndex = 5,
				ramp = { top = plate.top, bottom = plate.base, edge = plate.edge }, radius = T7.component.hudPlate.radius,
				outline = T7.component.hudPlate.outline, edge = T7.edge.chip + 1, bevel = false,
			})
			pointsHolder = h
			local iconSize = ph - 14
			local ic = Draw.icon(f, Draw.id(TreeCopy.pointIcon.key), TreeCopy.pointIcon.fallback, iconSize, T7.accent.violet.top)
			ic.AnchorPoint, ic.Position, ic.ZIndex = Vector2.new(0, 0.5), UDim2.new(0, 8, 0.5, 0), 3
			pointsIcon = ic
			pointsLabel = Draw.text(f, {
				Name = "Count", text = tostring(ctx.pointsLeft), token = "title", onColour = true, align = Enum.TextXAlignment.Left, fit = 14,
				Size = UDim2.new(0, 34, 1, 0), Position = UDim2.fromOffset(iconSize + 14, 0),
			})
			pointsWord = Draw.text(f, {
				Name = "Word", text = "", token = "label", colour = C.paperWell, align = Enum.TextXAlignment.Left, fit = 11,
				Size = UDim2.new(1, -(iconSize + 56), 1, 0), Position = UDim2.fromOffset(iconSize + 50, 1),
			})
		end
	end

	---------------------------------------------------------------- branch tabs (a row on PC, an icon rail on phones)
	type TabUi = { id: string, holder: any, label: TextLabel, count: TextLabel? }
	local tabUi: { TabUi } = {}
	local setBranch: (string) -> ()
	local tabRects, tabRow = scr.tabs, scr.tabRow
	local function buildTabs()
		for _, old in tabUi do
			Motion.cancelAll(old.holder)
			old.holder:Destroy()
		end
		table.clear(tabUi)
		for i, id in branches do
			local r = tabRects[i]
			local bc = TreeCopy.branches[id]
			local name = if bc then bc.name else id
			local edge = T7.edge.card
			local h, f = Draw.block(holder, {
				Name = "Tab_" .. id, Size = UDim2.fromOffset(r.w, r.h), Position = UDim2.fromOffset(r.x, r.y), ZIndex = 4,
				ramp = Draw.wellRamp, radius = T7.radius.button, outline = T7.outline.normal, edge = edge, button = true,
			})
			local faceH = r.h - edge
			local label: TextLabel
			local count: TextLabel? = nil
			if small then
				-- icon over the whole name: the rail was made wide enough for it (TreeModel.railWidth), so the label is a
				-- fixed readable size with no shrink-to-fit and nothing to truncate
				local cfg = TreeModel.screen7Config
				local labelH = if faceH >= 32 then cfg.railText + 2 else 0 -- the icon shrinks before the name goes
				local iconSize = math.floor(math.min(r.w - 16, faceH - labelH - 3))
				local ic = Draw.icon(f, Draw.id("branch", id), TreeCopy.branchFallback[id] or "star", iconSize, C.inkSoft)
				ic.AnchorPoint, ic.Position, ic.ZIndex = Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 2), 3
				label = Draw.text(f, {
					Name = "Name", text = name, size = cfg.railText, font = "display", colour = C.inkSoft,
					Size = UDim2.new(1, -2 * cfg.railPad, 0, math.max(labelH, 1)), Position = UDim2.new(0, cfg.railPad, 1, -labelH - 1),
				})
				label.Visible = labelH > 0
			else
				-- sized by TreeModel.tabRow7: icon, the whole name at a size that fits, then a small count chip.
				-- No shrink-to-fit and no truncation here: the width was made for the name.
				local row: any = tabRow
				local iconSize: number = if row then row.icon else faceH - 14
				local pad: number = if row then row.pad else 8
				local inner: number = if row then row.inner else 5
				local countW: number = if row then row.chips[i] else 22
				local nameW: number = if row then row.nameW[i] else math.max(20, r.w - iconSize - countW - 2 * pad - 2 * inner)
				local ic = Draw.icon(f, Draw.id("branch", id), TreeCopy.branchFallback[id] or "star", iconSize, C.inkSoft)
				ic.AnchorPoint, ic.Position, ic.ZIndex = Vector2.new(0, 0.5), UDim2.new(0, pad, 0.5, 0), 3
				label = Draw.text(f, {
					Name = "Name", text = name, size = if row then row.text else Draw.size("label"), font = "display", colour = C.inkSoft,
					align = Enum.TextXAlignment.Left, Size = UDim2.new(0, nameW, 1, 0), Position = UDim2.fromOffset(pad + iconSize + inner, 0),
				})
				if countW > 0 then
					-- points spent in this branch: a small chip, only once there are some
					local pill = Draw.well(f, {
						Name = "Spent", fill = C.card, radius = T7.radius.chip - 2, outline = T7.outline.thin, AnchorPoint = Vector2.new(1, 0.5),
						Position = UDim2.new(1, -pad, 0.5, 0), Size = UDim2.fromOffset(countW, math.min(faceH - 18, 20)), ZIndex = 3,
					})
					count = Draw.text(pill, { Name = "Count", text = "0", size = Draw.size("micro"), font = "display", fit = 9, Size = UDim2.new(1, -2, 1, 0), Position = UDim2.fromOffset(1, 0) })
				end
			end
			local function pickTab()
				if id ~= branch then
					Audio.play("uiClick", 0.5)
					setBranch(id)
				end
			end
			h.Activated:Connect(pickTab)
			if scr.tabHit > 0 then
				-- a rail tile kept short for its gaps still takes a thumb: a clear pad a few px into the gap each way
				local pad: TextButton = Ui.make("TextButton", {
					Name = "Tap", BackgroundTransparency = 1, Text = "", AutoButtonColor = false, ZIndex = 0,
					Position = UDim2.fromOffset(0, -scr.tabHit), Size = UDim2.new(1, 0, 1, 2 * scr.tabHit),
				}, h)
				pad.Activated:Connect(pickTab)
			end
			tabUi[i] = { id = id, holder = h, label = label, count = count }
		end
	end
	buildTabs()

	local function paintTabs()
		-- a branch's first point adds its count chip (and its last refund removes it): the row is laid out again
		local spent = spentNow(ctx.ranks)
		local changed = false
		for i in branches do
			if (spent[i] > 0) ~= (tabSpent[i] > 0) then
				changed = true
			end
		end
		tabSpent = spent
		if changed and not small then
			local again = TreeModel.screen7(T7, W, H, form, #branches, tabNames, spent)
			tabRects, tabRow = again.tabs, again.tabRow
			buildTabs()
		end
		for _, tu in tabUi do
			local on = tu.id == branch
			local ramp = branchRamp(tu.id)
			Draw.setRamp(tu.holder, if on then ramp else Draw.wellRamp)
			Draw.setOnColour(tu.label, on and onColour(ramp), if on then C.ink else C.inkSoft)
			if tu.count then
				tu.count.Text = tostring((TreeModel.branchSpent(TREE, tu.id, ctx.ranks)))
			end
		end
	end

	---------------------------------------------------------------- the board (static parts)
	local br = scr.board
	local boardFrame = Draw.well(holder, { Name = "Board", Size = UDim2.fromOffset(br.w, br.h), Position = UDim2.fromOffset(br.x, br.y), ZIndex = 2 })
	boardFrame.ClipsDescendants = true
	local recipe = T7.recipes.treeBoard
	local dotId = Draw.id("tiles", "dot_grid")
	if dotId ~= "" then
		Ui.make("ImageLabel", {
			Name = "Dots", BackgroundTransparency = 1, Image = dotId, ScaleType = Enum.ScaleType.Tile, TileSize = UDim2.fromOffset(recipe.grid / 2, recipe.grid / 2),
			Size = UDim2.fromScale(1, 1), ZIndex = 1, Active = false,
		}, boardFrame)
	end
	local wash: Frame = Ui.make("Frame", { Name = "Wash", Size = UDim2.fromScale(0.7, 1), BorderSizePixel = 0, ZIndex = 1, Active = false }, boardFrame)
	Ui.make("UICorner", { CornerRadius = UDim.new(0, T7.component.well.radius) }, wash)
	Ui.make("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1 - recipe.wash * 2), NumberSequenceKeypoint.new(1, 1) }) }, wash)
	local board = TreeModel.board7(T7, TREE, branch, br.w, br.h, form)
	-- the tier ruler along the top, with a quiet line between tiers
	local tierLabels: { TextLabel } = {}
	for tier = 1, TreeModel.TIERS do
		local text = if tier == TreeModel.TIERS then T.capstone else TreeCopy.render(T.tier, { n = tier })
		tierLabels[tier] = Draw.text(boardFrame, {
			Name = "Tier" .. tier, text = string.upper(text), size = math.min(Draw.size("label"), math.floor(board.pitch / 5.2)), font = "bodyBold", colour = C.inkSoft, AnchorPoint = Vector2.new(0.5, 0),
			Size = UDim2.fromOffset(math.floor(board.pitch) - 2, board.ruler - 2), Position = UDim2.fromOffset(board.columns[tier], 2), ZIndex = 2,
		})
		if tier > 1 then
			Ui.make("Frame", {
				Name = "TierLine", BorderSizePixel = 0, BackgroundColor3 = rgb(C.paperEdge), BackgroundTransparency = 0.35, Active = false,
				Position = UDim2.fromOffset(math.floor(board.padX + (tier - 1) * board.pitch), board.ruler), Size = UDim2.new(0, 2, 1, -board.ruler - 4), ZIndex = 1,
			}, boardFrame)
		end
	end
	local boardLayer: Frame = Ui.make("Frame", { Name = "Layer", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 3 }, boardFrame)
	local watermark: any = nil

	---------------------------------------------------------------- detail card and reset (shells)
	local dr = scr.detail
	local detailHolder, detailFace = Draw.block(holder, {
		Name = "Detail", Size = UDim2.fromOffset(dr.w, dr.h), Position = UDim2.fromOffset(dr.x, dr.y), ZIndex = 4,
		ramp = Draw.cardRamp, radius = T7.component.card.radius, outline = T7.component.card.outline, edge = T7.component.card.edge, bevel = false,
	})
	local detailBody: Frame = Ui.make("Frame", { Name = "Body", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 2 }, detailFace)
	local rr = scr.reset
	local resetSlot: Frame = Ui.make("Frame", { Name = "Reset", BackgroundTransparency = 1, Size = UDim2.fromOffset(rr.w, rr.h), Position = UDim2.fromOffset(rr.x, rr.y), ZIndex = 4 }, holder)

	---------------------------------------------------------------- connectors
	local unbought = T7.lerpHex(C.paperEdge, T7.accent.grey.base, 0.3) -- the brand book's quiet path colour

	local function setConnector(cu: ConnUi, live: boolean, animate: boolean)
		if live == cu.live then
			return
		end
		cu.live = live
		local times = TreeModel.legTimes(cu.conn.points, Motion.dur.base) -- polish pass 8: parent to child over dur.base
		for i, fill in cu.fills do
			Motion.cancelAll(fill)
			local horizontal = cu.conn.points[i][2] == cu.conn.points[i + 1][2]
			local full = UDim2.fromScale(1, 1)
			local empty = if horizontal then UDim2.fromScale(0, 1) else UDim2.fromScale(1, 0)
			if not live then
				fill.Visible = false
			elseif animate and not Motion.isReduced() then
				-- paint runs from the skill before to the one just bought, one leg after another
				fill.Size = empty
				fill.Visible = true
				Motion.tween(fill, math.max(0.03, times[i].dur), "linear", { Size = full }, 0.04 + times[i].delay)
			else
				fill.Size = full
				fill.Visible = true
			end
		end
	end

	local function buildConnectors(ramp: any)
		local cw, co = board.connector.width, board.connector.outline
		for _, conn in TreeModel.connectors7(TREE, branch, board) do
			local fills: { Frame } = {}
			for i = 1, #conn.points - 1 do
				local a, b = conn.points[i], conn.points[i + 1]
				local x0, x1 = math.min(a[1], b[1]) - cw / 2, math.max(a[1], b[1]) + cw / 2
				local y0, y1 = math.min(a[2], b[2]) - cw / 2, math.max(a[2], b[2]) + cw / 2
				-- ink first, on its own layer, so the legs of one path join without a line across the corner
				Ui.make("Frame", {
					Name = "PathInk", BorderSizePixel = 0, BackgroundColor3 = rgb(C.ink), Active = false, ZIndex = 1,
					Position = UDim2.fromOffset(x0 - co, y0 - co), Size = UDim2.fromOffset(x1 - x0 + 2 * co, y1 - y0 + 2 * co),
				}, boardLayer)
				local track: Frame = Ui.make("Frame", {
					Name = "Path", BorderSizePixel = 0, BackgroundColor3 = rgb(unbought), Active = false, ZIndex = 2,
					Position = UDim2.fromOffset(x0, y0), Size = UDim2.fromOffset(x1 - x0, y1 - y0),
				}, boardLayer)
				local horizontal = a[2] == b[2]
				local forward = if horizontal then b[1] >= a[1] else b[2] >= a[2]
				local anchor = if forward then Vector2.zero elseif horizontal then Vector2.new(1, 0) else Vector2.new(0, 1)
				local fill: Frame = Ui.make("Frame", {
					Name = "Paint", BorderSizePixel = 0, BackgroundColor3 = rgb(ramp.base), Active = false, ZIndex = 1, Visible = false,
					AnchorPoint = anchor, Position = UDim2.fromScale(anchor.X, anchor.Y), Size = UDim2.fromScale(1, 1), ClipsDescendants = true,
				}, track)
				Ui.make("Frame", {
					Name = "Shine", BorderSizePixel = 0, BackgroundColor3 = rgb(ramp.top), Active = false, ZIndex = 2,
					Position = UDim2.fromOffset(1, 1), Size = if horizontal then UDim2.new(1, -2, 0, 2) else UDim2.new(0, 2, 1, -2),
				}, fill)
				fills[i] = fill
			end
			local cu: ConnUi = { conn = conn, fills = fills, live = false }
			local _, live = TreeModel.edgeState(ctx.ranks, conn)
			setConnector(cu, live, false)
			table.insert(connUi, cu)
		end
	end

	---------------------------------------------------------------- nodes
	-- One thing breathes on the board (polish pass 8 A8): the picked node if it can be bought, else the first node
	-- that can. 1.6 s, to 1.04.
	local breatheTarget: (() -> string?)? = nil
	local function startBreathe(nu: NodeUi, key: string)
		local want = if breatheTarget then breatheTarget() else nil
		if alive and nu.key == key and not nu.breathe and nu.holder.Parent and want == nu.node.id then
			nu.breathe = Motion.breathe(nu.holder, { peak = 1.04, period = 1.6 })
		end
	end
	local function syncBreathe()
		local want = if breatheTarget then breatheTarget() else nil
		for id, nu in nodeUi do
			if nu.breathe and id ~= want then
				nu.breathe:cancel(false)
				nu.breathe = nil
				Motion.scaleOf(nu.holder).Scale = 1
			end
		end
		local nu = if want then nodeUi[want] else nil
		if nu and entranceDone then
			startBreathe(nu, nu.key)
		end
	end

	local function dressNode(nu: NodeUi, v: TreeModel.View, animate: boolean)
		local look = TreeModel.look(v)
		local gate = if look == "locked" then TreeModel.gate(TREE, nu.node, ctx.ranks, ctx.level, ctx.highestStage, ctx.featureOpen, ctx.unlockLevel) else nil
		local chipText = if v.state == "soon" then T.soon elseif gate then gateText(gate) else nil
		local key = look .. "|" .. tostring(v.rank) .. "|" .. tostring(chipText)
		if key == nu.key then
			return
		end
		local was = nu.key
		nu.key = key
		local ramp = branchRamp(branch)
		local gold = T7.ramp("gold")
		local face = if look == "maxed" then gold elseif look == "owned" then ramp elseif look == "locked" then T7.ramp("grey") else Draw.blankRamp
		Draw.setRamp(nu.holder, face)
		nu.ring.Visible = look == "available" or look == "ready"
		nu.plus.Visible = look == "available"
		if nu.star then
			nu.star.Visible = look == "maxed"
		end
		Draw.dimIcon(nu.icon, nu.art, look == "locked", if look == "locked" then C.paperWell elseif look == "available" or look == "ready" then ramp.edge else C.white)
		if nu.crown then
			Ui.tintIcon(nu.crown, if look == "locked" then T7.accent.grey.edge else gold.base)
		end
		-- rank pips, or the lock chip in their place
		if nu.pipRow then
			nu.pipRow.Visible = chipText == nil
			for i, pip in nu.pips do
				local filled = i <= v.rank
				pip.BackgroundColor3 = rgb(if not filled then C.card elseif look == "maxed" then gold.base else ramp.base)
				if animate and filled and i == v.rank and was ~= "" then
					Motion.punch(pip, 0.6)
				end
			end
		end
		if chipText ~= nu.chipText then
			if nu.chip then
				nu.chip:Destroy()
				nu.chip = nil
			end
			nu.chipText = chipText
			if chipText then
				local p = nu.place
				local textSize = Draw.size("micro")
				local arrowOnly = chipText == ""
				local cw = if arrowOnly then 2 * board.chipH + 4 else math.min(math.max(board.cell.w - 2, p.size), math.floor(#chipText * textSize * 0.6) + board.chipH + 12)
				local chip = Draw.well(boardLayer, {
					Name = "Gate_" .. nu.node.id, fill = C.paper, radius = T7.radius.chip - 2, outline = T7.outline.thin, AnchorPoint = Vector2.new(0.5, 0),
					Position = UDim2.fromOffset(p.x, p.y + p.size / 2 - math.floor(board.chipH / 2)), Size = UDim2.fromOffset(cw, board.chipH), ZIndex = 7,
				})
				local lock = Draw.icon(chip, Draw.id("lock"), "lock", board.chipH - 4, T7.accent.gold.onLight)
				lock.AnchorPoint, lock.Position = Vector2.new(0, 0.5), UDim2.new(0, 3, 0.5, 0)
				if arrowOnly then
					-- needs the skill before it: an arrow back along the path
					local arrow = Ui.icon("arrow_right", board.chipH - 6, C.inkSoft, chip)
					arrow.AnchorPoint, arrow.Position, arrow.Rotation = Vector2.new(1, 0.5), UDim2.new(1, -4, 0.5, 0), 180
				else
					Draw.text(chip, {
						text = chipText, size = textSize, font = "display", fit = 9, Size = UDim2.new(1, -(board.chipH + 4), 1, 0),
						Position = UDim2.fromOffset(board.chipH, 0),
					})
				end
				nu.chip = chip
			end
		end
		-- what can be bought right now breathes; a pop or a hop drives the same scale, so it starts after them
		if nu.breathe then
			nu.breathe:cancel(false)
			nu.breathe = nil
			Motion.scaleOf(nu.holder).Scale = 1
		end
		if look == "available" then
			local fresh = animate and was ~= "" and string.sub(was, 1, 9) ~= "available"
			if fresh then
				-- it has just become learnable: a hop, so the eye follows the paint down the line to it
				task.delay(0.5, function()
					if alive and nu.key == key and nu.holder.Parent then
						Motion.punch(nu.holder, 0.18)
						Audio.play("toast", 0.35)
					end
				end)
				task.delay(0.9, function()
					startBreathe(nu, key)
				end)
			elseif entranceDone then
				startBreathe(nu, key)
			end
		end
	end

	-- the picked node's ring: blue, with a white gap between it and the block
	local selRing: Frame? = nil
	local function placeSelection(animate: boolean)
		local nu = if selected then nodeUi[selected] else nil
		local ring = selRing
		if not ring or not ring.Parent then
			ring = Ui.make("Frame", { Name = "Selected", AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = rgb(C.white), BorderSizePixel = 0, ZIndex = 4, Active = false }, boardLayer)
			Ui.make("UICorner", { CornerRadius = UDim.new(0, T7.component.treeNode.radius + 4) }, ring)
			Ui.make("UIStroke", { Thickness = T7.outline.thick, Color = rgb(T7.accent.blue.base) }, ring)
			Ui.make("UIScale", { Name = "Scale", Scale = 1 }, ring)
			selRing = ring
		end
		local r: Frame = ring :: Frame
		if not nu then
			r.Visible = false
			return
		end
		r.Visible = true
		r.Position = UDim2.fromOffset(nu.place.x, nu.place.y)
		r.Size = UDim2.fromOffset(nu.place.size + 8, nu.place.size + 8)
		local sc = r:FindFirstChild("Scale") :: UIScale
		if animate and not Motion.isReduced() then
			sc.Scale = 1.3
			Motion.spring(sc, "Scale", 1, "bouncy")
		else
			sc.Scale = 1
		end
	end

	breatheTarget = function(): string?
		local pick = if selected then views[selected] else nil
		if pick and pick.canBuy and pick.rank == 0 then
			return selected
		end
		for _, n in nodes do
			local v = views[n.id]
			if v and v.canBuy and v.rank == 0 then
				return n.id
			end
		end
		return nil
	end

	local function select(id: string, animate: boolean)
		selected = id
		memory.picked[branch] = id
		placeSelection(animate)
		renderDetail()
		syncBreathe()
	end

	local function buildNodes(ramp: any)
		local tn = T7.component.treeNode
		for _, n in nodes do
			local p = board.nodes[n.id]
			local nc = nodeCopy(n.id)
			local edge = if p.size >= 60 then tn.edge else tn.edge - 1
			local radius = math.min(tn.radius, math.floor(p.size * 0.3))
			local h, f = Draw.block(boardLayer, {
				Name = "Node_" .. n.id, Size = UDim2.fromOffset(p.size, p.size), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(p.x, p.y), ZIndex = 5,
				ramp = T7.ramp("grey"), radius = radius, outline = if p.capstone then T7.outline.panel elseif p.size >= 60 then tn.outline else T7.outline.normal,
				edge = edge, button = true,
			})
			local faceH = p.size - edge
			local ring: Frame = Ui.make("Frame", {
				Name = "Ring", BackgroundTransparency = 1, Position = UDim2.fromOffset(4, 4), Size = UDim2.new(1, -8, 1, -8), ZIndex = 2, Visible = false, Active = false,
			}, f)
			Ui.make("UICorner", { CornerRadius = UDim.new(0, math.max(2, radius - 4)) }, ring)
			Ui.make("UIStroke", { Thickness = T7.outline.normal, Color = rgb(ramp.top) }, ring)
			local icon, art = Draw.icon(f, Draw.id("node", n.id), nc.icon, math.floor(faceH * 0.8), C.white)
			icon.AnchorPoint, icon.Position, icon.ZIndex = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5), 3
			-- the green "+" on a node that can be bought now
			local plusSize = math.max(16, math.floor(p.size * 0.3))
			local plus: Frame = Ui.make("Frame", {
				Name = "Plus", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -3, 0, 3), Size = UDim2.fromOffset(plusSize, plusSize),
				BackgroundColor3 = rgb(T7.accent.green.base), BorderSizePixel = 0, ZIndex = 6, Visible = false, Active = false,
			}, h)
			Ui.make("UICorner", { CornerRadius = UDim.new(1, 0) }, plus)
			Ui.make("UIStroke", { Thickness = T7.outline.thin, Color = rgb(C.ink) }, plus)
			local bar = math.max(2, math.floor(plusSize * 0.16))
			for _, size in { UDim2.new(0.56, 0, 0, bar), UDim2.new(0, bar, 0.56, 0) } do
				Ui.make("Frame", { Name = "Bar", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = size, BackgroundColor3 = rgb(C.white), BorderSizePixel = 0, Active = false }, plus)
			end
			-- the gold star on a maxed node
			local starSize = math.max(18, math.floor(p.size * 0.42))
			local star = Draw.icon(h, Draw.id("star"), "star", starSize, T7.accent.gold.base)
			star.AnchorPoint, star.Position, star.ZIndex, star.Visible = Vector2.new(0.5, 0.5), UDim2.new(1, -2, 0, 2), 6, false
			local crown: any = nil
			if p.capstone then
				local crownSize = math.floor(p.size * 0.5)
				crown = Ui.icon("crown", crownSize, T7.accent.gold.base, h)
				crown.AnchorPoint, crown.Position, crown.ZIndex = Vector2.new(0.5, 1), UDim2.new(0.5, 0, 0, math.floor(crownSize * 0.28)), 6
			end
			-- rank pips under the block (a capstone has one rank and shows none)
			local pips: { Frame } = {}
			local pipRow: Frame? = nil
			if n.maxRank > 1 then
				local s, step = board.pip.size, board.pip.size + board.pip.gap + 2
				local row: Frame = Ui.make("Frame", {
					Name = "Pips_" .. n.id, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Active = false, ZIndex = 6,
					Position = UDim2.fromOffset(p.x, p.y + p.size / 2 + 5), Size = UDim2.fromOffset((n.maxRank - 1) * step + s, s),
				}, boardLayer)
				for i = 1, n.maxRank do
					local pip: Frame = Ui.make("Frame", {
						Name = "Pip", BorderSizePixel = 0, BackgroundColor3 = rgb(C.card), Position = UDim2.fromOffset((i - 1) * step, 0), Size = UDim2.fromOffset(s, s), Active = false,
					}, row)
					Ui.make("UICorner", { CornerRadius = UDim.new(0, 2) }, pip)
					Ui.make("UIStroke", { Thickness = T7.outline.thin, Color = rgb(C.ink) }, pip)
					pips[i] = pip
				end
				pipRow = row
			end
			-- a thumb-sized tap area around small nodes; the block itself sits above it and takes its own taps
			local function tap()
				if selected == n.id and views[n.id].canBuy then
					buy(n) -- a second tap on the picked node buys it
				else
					Audio.play("uiClick", 0.5)
					select(n.id, true)
				end
			end
			local reach = math.max(p.size, math.min(board.cell.w, board.cell.h, Theme7.touchSize(1, "min")))
			if reach > p.size then
				local pad: TextButton = Ui.make("TextButton", {
					Name = "Tap_" .. n.id, BackgroundTransparency = 1, Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromOffset(p.x, p.y), Size = UDim2.fromOffset(reach, reach), ZIndex = 4,
				}, boardLayer)
				pad.Activated:Connect(tap)
			end
			h.Activated:Connect(tap)
			nodeUi[n.id] = {
				node = n, place = p, holder = h, face = f, icon = icon, art = art, ring = ring, plus = plus, star = star, crown = crown,
				pips = pips, pipRow = pipRow, chip = nil, chipText = nil, key = "", breathe = nil,
			}
		end
	end

	local function paintRuler()
		local reached: { [number]: boolean } = {}
		for _, n in nodes do
			local v = views[n.id]
			if v and (v.rank > 0 or v.canBuy) then
				reached[n.row] = true
			end
		end
		local ramp = branchRamp(branch)
		for tier, label in tierLabels do
			label.TextColor3 = rgb(if reached[tier] then ramp.onLight else C.inkFaint)
		end
	end

	-- Everything on the board that belongs to one branch. `animate` pops the nodes in (first open, a tab change).
	local function buildBranch(animate: boolean)
		Motion.cancelAll(boardLayer)
		boardLayer:ClearAllChildren()
		selRing = nil
		table.clear(nodeUi)
		table.clear(connUi)
		ctx = TreeController.ctx()
		nodes = TreeModel.branchNodes(TREE, branch)
		views = TreeModel.views(D, TREE, branch, ctx)
		board = TreeModel.board7(T7, TREE, branch, br.w, br.h, form)
		local ramp = branchRamp(branch)
		wash.BackgroundColor3 = rgb(ramp.base)
		if watermark then
			watermark:Destroy()
			watermark = nil
		end
		local markId = Draw.id("branch", branch)
		if markId ~= "" then
			-- the branch emblem, faint and tilted in the lower right of the workbench
			local size = math.floor(br.h * 0.62)
			watermark = Ui.make("ImageLabel", {
				Name = "Emblem", BackgroundTransparency = 1, Image = markId, ImageTransparency = 0.9, ScaleType = Enum.ScaleType.Fit, Rotation = -12,
				AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.6, 0, 0.6, 0), Size = UDim2.fromOffset(size, size), ZIndex = 1, Active = false,
			}, boardFrame)
		end
		buildConnectors(ramp)
		buildNodes(ramp)
		entranceDone = not animate
		for _, n in nodes do
			dressNode(nodeUi[n.id], views[n.id], false)
		end
		paintRuler()
		local pick = memory.picked[branch]
		if not pick or not nodeUi[pick] then
			local focus = TreeModel.focusNode(nodes, views)
			pick = if focus then focus.id else nodes[1].id
		end
		selected = pick
		memory.picked[branch] = pick
		placeSelection(false)
		if animate then
			local order: { GuiObject } = {}
			for _, n in nodes do
				table.insert(order, nodeUi[n.id].holder)
			end
			Motion.entrance(order, { step = 0.03, from = 0.5 })
			local built = boardLayer
			task.delay(0.7, function()
				if not alive or entranceDone or not built.Parent then
					return
				end
				entranceDone = true
				for _, n in nodes do
					local nu = nodeUi[n.id]
					if nu and string.sub(nu.key, 1, 9) == "available" then
						startBreathe(nu, nu.key)
					end
				end
			end)
		end
	end

	---------------------------------------------------------------- detail card
	local function lockLabel(n: TreeModel.Node, v: TreeModel.View): string
		if v.state == "soon" then
			return T.soon
		end
		local gate = TreeModel.gate(TREE, n, ctx.ranks, ctx.level, ctx.highestStage, ctx.featureOpen, ctx.unlockLevel)
		if not gate then
			return TreeCopy.locks.Requires
		elseif gate.kind == "Stage" then
			return TreeCopy.render(T.lockStage, { n = gate.value })
		elseif gate.kind == "Level" then
			return TreeCopy.render(T.lockLevel, { n = gate.value })
		elseif gate.kind == "Feature" then
			return TreeCopy.render(T.lockLevel, { n = gate.value })
		elseif #v.needs >= 2 then
			return TreeCopy.render(T.needsBoth, { what = nodeCopy(v.needs[1]).name, other = nodeCopy(v.needs[2]).name })
		end
		return TreeCopy.render(T.needs, { what = nodeCopy(gate.id or v.needs[1] or n.requires[1] or "").name })
	end

	renderDetail = function()
		Motion.cancelAll(detailBody)
		detailBody:ClearAllChildren()
		costChip, nowValueLabel, buttonHolder = nil, nil, nil
		local node: TreeModel.Node? = nil
		for _, n in nodes do
			if n.id == selected then
				node = n
			end
		end
		if not node then
			return
		end
		local n: TreeModel.Node = node
		local v = views[n.id]
		local nc = nodeCopy(n.id)
		local tip = TreeModel.tip(TREE, ctx.ranks, n)
		local sc = statCopy(n.stat)
		local ramp = branchRamp(branch)
		local look = TreeModel.look(v)
		local dw, dh = dr.w, dr.h - T7.component.card.edge
		local pad: number = Draw.pick(T7.component.card.padding)
		-- a sheet along the bottom (portrait) splits in two: what it is on the left, what it gives and costs on the right
		local sheet = scr.mode == "stack"
		local colW = if sheet then math.floor((dw - 3 * pad) / 2) else dw - 2 * pad
		local x2 = if sheet then pad * 2 + colW else pad
		local y = pad
		-- a phone's card is short: everything tightens a little so the cost chip never meets the button
		local tight = not sheet and dh < 236

		-- The stat row is sized first: the stat's whole name must show, so a long one takes two lines and the icon
		-- tile gives up the height on a phone (QA round 3: "Paint damage" was clipped to "Paint").
		local rowH = if tight then 24 elseif phone or sheet then 26 else 32
		-- three text sizes on the card (A2): heading (name, button), label (words) and value (every number)
		local labelSize = Draw.size("label")
		local nowSize, nextSize = Draw.size("value"), Draw.size("value")
		local fromText: string? = if tip.nodeNext ~= nil then nowValue(n.stat, tip.nodeNow) else nil
		local toText = if tip.nodeNext ~= nil then value(n.stat, tip.nodeNext) else value(n.stat, tip.nodeNow)
		local statRow = TreeModel.statRow7(sc.label, fromText, toText, colW, nowSize, nextSize, labelSize)
		local statH = math.max(rowH, statRow.label.height + 2)

		-- the icon tile, the name and the rank
		local tile = if tight then math.max(36, 44 - (statH - rowH)) elseif sheet then 48 else Draw.pick({ 48, 56, 64 }) -- A7 card icon tile
		local tileRamp = if look == "maxed" then T7.ramp("gold") elseif look == "locked" then T7.ramp("grey") else ramp
		local _, tileFace = Draw.block(detailBody, {
			Name = "Icon", Size = UDim2.fromOffset(tile, tile), Position = UDim2.fromOffset(pad, y), ramp = tileRamp,
			radius = T7.radius.button, outline = T7.outline.thin, edge = T7.edge.chip + 1, -- nested in a card: a 2 px outline (A3)
		})
		local ic, art = Draw.icon(tileFace, Draw.id("node", n.id), nc.icon, math.floor(tile * 0.75), C.white)
		ic.AnchorPoint, ic.Position, ic.ZIndex = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5), 3
		Draw.dimIcon(ic, art, look == "locked", if look == "locked" then C.paperWell else C.white)
		local nameX = pad + tile + 8
		local nameW = colW - tile - 8
		local nameH = math.floor(tile * 0.52)
		Draw.text(detailBody, {
			Name = "Name", text = nc.name, token = "heading", fit = 12, align = Enum.TextXAlignment.Left,
			Size = UDim2.fromOffset(nameW, nameH), Position = UDim2.fromOffset(nameX, y + 2),
		})
		-- the rank, as a small violet chip under the name (gold when maxed, grey when locked)
		local rankText = if v.state == "soon" then T.soon else TreeCopy.render(T.rankChip, { rank = v.rank, max = v.maxRank })
		local rankRamp = if look == "maxed" then T7.ramp("gold") elseif look == "locked" then T7.ramp("grey") else T7.ramp(T7.role.skill)
		local rankH = math.min(tile - nameH - 4, 22)
		local rankSize = math.min(labelSize, rankH - 6)
		local rankW = math.min(nameW, math.ceil(#rankText * rankSize * 0.6) + 16)
		local _, rankFace = Draw.block(detailBody, {
			Name = "Rank", Size = UDim2.fromOffset(rankW, rankH), Position = UDim2.fromOffset(nameX, y + nameH + 3), ramp = rankRamp,
			radius = T7.radius.chip - 2, outline = T7.outline.thin, edge = 2, bevel = false,
		})
		Draw.text(rankFace, { text = rankText, size = rankSize, font = "display", onColour = onColour(rankRamp), colour = if onColour(rankRamp) then nil else C.ink })
		y += tile + (if tight then 4 else 6)

		-- the button is pinned to the foot of the card; the rows above it share what is left
		local btnH: number = if tight then Theme7.touchSize(1, "min") else Draw.pick(T7.component.button.height.large)
		local btnY = dh - pad - btnH
		local afterLine = if tight then 2 else 4
		local afterRows = if tight then 6 else 8
		local afterChip = if tight then 6 else 10
		local chipH: number = Draw.pick(T7.component.chip.height)
		local maxed = look == "maxed"
		local room = if sheet then btnY - pad - statH - rowH - chipH - 22 else btnY - y - 40 - statH - rowH - chipH - 22
		local showMax = not maxed and n.maxRank > 1 and sc.kind ~= "flag" and room >= 0
		local lower = statH + (if showMax then rowH else 0) + 4 + afterRows + (if maxed then 0 else chipH + afterChip)
		local lineH = if sheet then math.max(24, dh - pad - y) else math.max(24, btnY - y - lower - afterLine)
		Draw.text(detailBody, {
			-- one short line of copy (40 characters at most; it may fold once in the narrow card), in the card's label size
			Name = "Line", text = nc.line, size = labelSize, font = "bodyBold", wrapped = true, colour = C.inkSoft, align = Enum.TextXAlignment.Left, alignY = Enum.TextYAlignment.Top,
			Size = UDim2.fromOffset(colW, lineH), Position = UDim2.fromOffset(pad, y),
		})
		local y2 = if sheet then pad else y + lineH + afterLine

		local function rule(at: number)
			Ui.make("Frame", { Name = "Rule", BorderSizePixel = 0, BackgroundColor3 = rgb(C.paperEdge), Position = UDim2.fromOffset(x2, at), Size = UDim2.fromOffset(colW, 2), Active = false, ZIndex = 2 }, detailBody)
		end
		-- "Crit chance   0% -> +3%": what this skill gives now and at the next rank (green)
		local function valueRow(at: number, height: number, label: string, from: string?, to: string, toColour: number): TextLabel
			local row = if label == sc.label then statRow else TreeModel.statRow7(label, from, to, colW, nowSize, nextSize, labelSize)
			local valuesW, fit = row.valuesW, row.label
			-- the name is broken into lines by the model and never wrapped or cut by the engine
			Draw.text(detailBody, {
				Name = "Stat", text = table.concat(fit.lines, "\n"), size = fit.size, font = "bodyBold", colour = C.inkSoft,
				align = Enum.TextXAlignment.Left, Size = UDim2.fromOffset(colW - valuesW - 4, height), Position = UDim2.fromOffset(x2, at),
			})
			local box: Frame = Ui.make("Frame", { Name = "Values", BackgroundTransparency = 1, Position = UDim2.fromOffset(x2 + colW - valuesW, at), Size = UDim2.fromOffset(valuesW, height), ZIndex = 2 }, detailBody)
			Ui.make("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Right, VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder,
			}, box)
			if from then
				local fl = Draw.text(box, { Name = "Now", text = from, size = row.nowSize, font = Theme7.typeFont("value"), colour = C.inkSoft, Size = UDim2.new(0, 0, 1, 0) })
				fl.AutomaticSize, fl.LayoutOrder = Enum.AutomaticSize.X, 1
			end
			local arrow = Ui.icon("arrow_right", 12, C.inkFaint, box)
			arrow.LayoutOrder = 2
			local tl = Draw.text(box, { Name = "Next", text = to, size = row.nextSize, font = Theme7.typeFont("value"), colour = toColour, Size = UDim2.new(0, 0, 1, 0) })
			tl.AutomaticSize, tl.LayoutOrder = Enum.AutomaticSize.X, 3
			return tl
		end
		rule(y2)
		y2 += 4
		local green = T7.accent.green.onLight
		if tip.nodeNext ~= nil then
			nowValueLabel = valueRow(y2, statH, sc.label, fromText, toText, green)
		else
			nowValueLabel = valueRow(y2, statH, sc.label, nil, toText, T7.accent.gold.onLight)
		end
		y2 += statH
		if showMax then
			valueRow(y2, rowH, T.atMax, nil, value(n.stat, tip.nodeMax), green)
			y2 += rowH
		end
		rule(y2 + 1)
		y2 += afterRows

		-- the cost, as a violet chip with the skill point token
		if not maxed then
			Draw.text(detailBody, {
				Name = "CostWord", text = T.cost, token = "label", colour = C.inkSoft, align = Enum.TextXAlignment.Left,
				Size = UDim2.fromOffset(math.floor(colW * 0.3), chipH), Position = UDim2.fromOffset(x2, y2),
			})
			-- a cost is an icon and a number (A2): the skill point token and how many
			local costText = tostring(n.cost)
			local valueSize = math.min(Draw.size("value"), chipH - 8)
			local chipW = chipH + math.ceil(#costText * valueSize * 0.62) + 14
			local violet = T7.ramp(T7.role.skill)
			local ch, cf = Draw.block(detailBody, {
				Name = "Cost", Size = UDim2.fromOffset(chipW, chipH), AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(x2 + colW, y2),
				ramp = violet, radius = T7.component.chip.radius, outline = T7.component.chip.outline, edge = T7.component.chip.edge, bevel = false,
			})
			local token = Draw.icon(cf, Draw.id(TreeCopy.pointIcon.key), TreeCopy.pointIcon.fallback, chipH - 9, C.white)
			token.AnchorPoint, token.Position, token.ZIndex = Vector2.new(0, 0.5), UDim2.new(0, 5, 0.5, 0), 3
			Draw.text(cf, {
				text = costText, size = valueSize, font = Theme7.typeFont("value"), onColour = true,
				Size = UDim2.new(1, -(chipH + 2), 1, 0), Position = UDim2.fromOffset(chipH - 2, 0),
			})
			costChip = ch
		end

		-- the one action
		local btnX, btnW = x2, colW
		if maxed then
			local done = Draw.well(detailBody, { Name = "Maxed", radius = T7.radius.button, outline = 0, Size = UDim2.fromOffset(btnW, btnH - 8), Position = UDim2.fromOffset(btnX, btnY + 4), ZIndex = 2 })
			Draw.text(done, { text = T.maxed, token = "button", colour = T7.accent.gold.onLight })
			return
		end
		local locked = look == "locked"
		local variant = T7.component.button.variants[if locked then "locked" else "primary"]
		local bh, bf = Draw.block(detailBody, {
			Name = "Upgrade", Size = UDim2.fromOffset(btnW, btnH), Position = UDim2.fromOffset(btnX, btnY), ramp = T7.ramp(variant.accent),
			radius = T7.component.button.radius, outline = T7.component.button.outline, edge = T7.component.button.edge, button = true, ZIndex = 3,
		})
		buttonHolder = bh
		if locked then
			local lockSize = math.floor((btnH - T7.component.button.edge) * 0.5)
			local lk = Draw.icon(bf, Draw.id("lock"), "lock", lockSize, C.white)
			lk.AnchorPoint, lk.Position, lk.ZIndex = Vector2.new(0, 0.5), UDim2.new(0, 10, 0.5, 0), 3
			Draw.text(bf, {
				text = lockLabel(n, v), token = "button", onColour = true, fit = 11,
				Size = UDim2.new(1, -(lockSize + 24), 1, 0), Position = UDim2.fromOffset(lockSize + 16, 0),
			})
		else
			Draw.text(bf, { text = if buying then T.upgrading else T.upgrade, token = "heading", onColour = true, fit = 12, Size = UDim2.new(1, -16, 1, 0), Position = UDim2.fromOffset(8, 0) })
		end
		bh.Activated:Connect(function()
			buy(n)
		end)
	end

	---------------------------------------------------------------- reset skills
	local function renderReset()
		Motion.cancelAll(resetSlot)
		resetSlot:ClearAllChildren()
		local r = TreeModel.respec(TREE, ctx.respecs, ctx.lastRespecAt, ClientState.serverNow(), TreeController.nextGateCoins(), ctx.pointsSpent, ctx.coins)
		local armed = os.clock() - respecArmedAt < 3
		local text: string
		if armed then
			text = if small then T.respecSure else T.respecHold
		elseif r.reason == "Wait" then
			text = if small then TreeCopy.render(T.respecWaitShort, { time = Format.clock(r.readyIn) }) else TreeCopy.render(T.respecWait, { time = Format.clock(r.readyIn) })
		elseif small then
			text = T.respecShort
		elseif r.cost <= 0 then
			text = T.respecFree
		else
			text = TreeCopy.render(T.respecCost, { coins = Format.coins(r.cost) })
		end
		local variant = T7.component.button.variants[if armed then "danger" else "quiet"]
		-- A4 small button: as wide as its label plus 16 px each side (never the whole card), 2 px outline, 4 px edge
		local textSize = Draw.size("label")
		local wide = math.min(rr.w, math.ceil(#text * textSize * 0.6) + 32)
		local h, f = Draw.block(resetSlot, {
			Name = "Button", Size = if small then UDim2.fromScale(1, 1) else UDim2.new(0, wide, 1, 0), AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0), ramp = T7.ramp(variant.accent), radius = T7.radius.button - 2,
			outline = if small then T7.outline.normal else T7.outline.thin, edge = 4, button = true,
		})
		local label = Draw.text(f, {
			text = text, size = textSize, font = "display", onColour = armed, fit = 9,
			colour = if armed then nil else C.ink, Size = UDim2.new(1, -8, 1, 0), Position = UDim2.fromOffset(4, 0),
		})
		if not r.can and not armed then
			label.TextTransparency = 0.45 -- nothing to reset, on cooldown, or short of coins
		end
		h.Activated:Connect(function()
			if not r.can then
				Audio.play("denied", 0.5)
				Motion.shake(h, { flash = false })
				local why = if r.reason == "Coins" then TreeCopy.errors.NotEnoughCoins elseif r.reason == "Nothing" then T.respecNothing else nil
				if why then
					Motion.floatText(Draw.centre(h) - Vector2.new(0, 18), why, T7.accent.red.base, { size = 16 })
				end
			elseif os.clock() - respecArmedAt < 3 then
				respecArmedAt = 0
				task.spawn(function()
					local before = TreeController.ctx().pointsLeft
					local res = TreeController.respec()
					if not alive then
						return
					end
					if type(res) == "table" and res.ok then
						Audio.play("chestOpen", 0.6)
						local at = if pointsHolder then Draw.centre(pointsHolder) else Draw.centre(h)
						local ramp = branchRamp(branch)
						Motion.confetti(at, 18, { T7.accent.violet.base, ramp.base, C.white })
						Motion.floatText(at + Vector2.new(0, 30), TreeCopy.render(T.respecDone, { points = (res.data and res.data.pointsLeft or before) }), T7.accent.violet.top, { size = 18, down = true })
					else
						Audio.play("denied", 0.5)
						Motion.shake(h, { flash = false })
						local code = if type(res) == "table" then res.code else "Busy"
						Motion.floatText(Draw.centre(h) - Vector2.new(0, 18), TreeCopy.errors[code] or TreeCopy.errors.Invalid, T7.accent.red.base, { size = 16 })
						renderReset()
					end
				end)
			else
				-- the first tap arms it: resetting a build should never be one stray tap
				respecArmedAt = os.clock()
				Audio.play("uiClick", 0.5)
				renderReset()
				task.delay(3.05, function()
					if alive and resetSlot.Parent then
						renderReset()
					end
				end)
			end
		end)
	end

	---------------------------------------------------------------- refresh on any change
	local function paintPoints(animate: boolean)
		local label, word = pointsLabel, pointsWord
		if not label then
			return
		end
		if ctx.pointsLeft ~= shownPoints and animate then
			local from = shownPoints
			Motion.countTo(label, from, ctx.pointsLeft, 0.28, function(n: number): string
				return tostring(math.floor(n + 0.5))
			end)
			if pointsHolder then
				Motion.punch(pointsHolder, if ctx.pointsLeft > from then 0.2 else 0.14)
			end
			if pointsIcon then
				Motion.punch(pointsIcon, 0.3)
			end
		else
			label.Text = tostring(ctx.pointsLeft)
		end
		shownPoints = ctx.pointsLeft
		if word then
			word.Text = if ctx.pointsLeft == 1 then T.pointsOne else T.pointsMany
		end
	end

	refresh = function(animate: boolean)
		ctx = TreeController.ctx()
		views = TreeModel.views(D, TREE, branch, ctx)
		for _, n in nodes do
			local nu = nodeUi[n.id]
			if nu then
				dressNode(nu, views[n.id], animate)
			end
		end
		for _, cu in connUi do
			local _, live = TreeModel.edgeState(ctx.ranks, cu.conn)
			setConnector(cu, live, animate)
		end
		paintRuler()
		paintTabs()
		paintPoints(animate)
		renderDetail()
		renderReset()
		syncBreathe()
	end

	setBranch = function(id: string)
		branch = id
		memory.branch = id
		buildBranch(true)
		paintTabs()
		renderDetail()
		renderReset()
	end

	---------------------------------------------------------------- buying a rank
	local function sparks(nu: NodeUi, big: boolean, ramp: any)
		if Motion.isReduced() then
			return
		end
		local p = nu.place
		local count = math.floor((if big then 16 else 10) * math.clamp(Motion.effects().particles, 0, 1) + 0.5)
		-- a square ring bursts out of the block
		local ring: Frame = Ui.make("Frame", { Name = "Burst", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(p.x, p.y), Size = UDim2.fromOffset(p.size, p.size), BackgroundTransparency = 1, ZIndex = 9, Active = false }, boardLayer)
		Ui.make("UICorner", { CornerRadius = UDim.new(0, T7.component.treeNode.radius) }, ring)
		local st: UIStroke = Ui.make("UIStroke", { Thickness = 5, Color = rgb(ramp.top), Transparency = 0.1 }, ring)
		Motion.tween(ring, 0.45, "decel", { Size = UDim2.fromOffset(p.size * 2, p.size * 2) })
		Motion.tween(st, 0.45, "standard", { Transparency = 1 }):onDone(function()
			ring:Destroy()
		end)
		-- voxel sparks: little squares of paint thrown outwards
		local palette = { ramp.top, C.white, T7.accent.gold.base, ramp.base }
		for i = 1, count do
			local a = (i / count) * math.pi * 2 + math.random() * 0.5
			local reach = p.size * (0.8 + math.random() * 0.7)
			local s = 6 + math.random(0, 5)
			local dot: Frame = Ui.make("Frame", {
				Name = "Spark", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(p.x, p.y), Size = UDim2.fromOffset(s, s),
				BackgroundColor3 = rgb(palette[(i % #palette) + 1]), BorderSizePixel = 0, ZIndex = 10, Active = false,
			}, boardLayer)
			Ui.make("UIStroke", { Thickness = 1, Color = rgb(C.ink) }, dot)
			Motion.tween(dot, 0.5 + math.random() * 0.2, "decel", {
				Position = UDim2.fromOffset(p.x + math.cos(a) * reach, p.y + math.sin(a) * reach), Size = UDim2.fromOffset(2, 2), BackgroundTransparency = 1, Rotation = 90,
			}):onDone(function()
				dot:Destroy()
			end)
		end
	end

	local function celebrate(n: TreeModel.Node, rank: number)
		local nu = nodeUi[n.id]
		if not nu then
			return
		end
		local ramp = branchRamp(branch)
		local maxed = rank >= n.maxRank
		local cap = TreeModel.isCapstone(n)
		Audio.play("upgradeBuy", 0.75)
		-- the pop: the block is knocked small and springs back past full size
		if not Motion.isReduced() then
			local sc = Motion.scaleOf(nu.holder)
			sc.Scale = 0.8
			Motion.spring(sc, "Scale", 1, "bouncy", 7)
		end
		sparks(nu, maxed or cap, ramp)
		local at = nu.holder.AbsolutePosition + Vector2.new(nu.holder.AbsoluteSize.X / 2, -8)
		Motion.floatText(at, value(n.stat, n.perRank) .. " " .. statCopy(n.stat).label, ramp.top, { size = 18 })
		if maxed or cap then
			Audio.play("goalDone", 0.6)
			Motion.confetti(Draw.centre(nu.holder), if cap then 36 else 20, { ramp.base, T7.accent.gold.base, C.white })
			Motion.shine(nu.face, { once = true })
			if cap then
				Motion.flash(ramp.top, 0.22, 0.4)
			end
		end
		task.delay(0.05, function()
			local fresh = nowValueLabel
			if alive and fresh and fresh.Parent then
				Motion.punch(fresh, 0.25)
			end
		end)
	end

	-- Could not buy: say why where the player is looking. Short of points shakes the cost chip and flashes it red.
	local function refuse(n: TreeModel.Node, v: TreeModel.View, serverCode: string?)
		Audio.play("denied", 0.5)
		local nu = nodeUi[n.id]
		local chip = costChip
		local short = serverCode == "NotEnoughPoints" or (serverCode == nil and v.reason == "Points")
		if short and chip and chip.Parent then
			Draw.setRamp(chip, T7.ramp(T7.role.danger))
			Motion.shake(chip, { flash = false }) -- the chip itself turns red
			task.delay(0.5, function()
				if alive and chip.Parent then
					Draw.setRamp(chip, T7.ramp(T7.role.skill))
				end
			end)
		elseif nu then
			Motion.shake(nu.holder, { flash = false })
		end
		local text: string
		if serverCode then
			text = TreeCopy.errors[serverCode] or TreeCopy.errors.Invalid
		elseif short then
			text = if n.cost == 1 then TreeCopy.locks.PointsOne else TreeCopy.render(TreeCopy.locks.Points, { what = n.cost })
		else
			text = lockLabel(n, v)
		end
		local from = buttonHolder
		if from and from.Parent then
			Motion.floatText(Draw.centre(from) - Vector2.new(0, from.AbsoluteSize.Y / 2 + 10), text, T7.accent.red.base, { size = 16 })
		end
	end

	buy = function(n: TreeModel.Node)
		if buying then
			return
		end
		local v = views[n.id]
		if not v.canBuy then
			refuse(n, v, nil)
			return
		end
		buying = true
		renderDetail()
		task.spawn(function()
			local res = TreeController.buy(n.id)
			buying = false
			if not alive then
				return
			end
			if type(res) == "table" and res.ok then
				refresh(true)
				celebrate(n, if type(res.data) == "table" and type(res.data.rank) == "number" then res.data.rank else v.rank + 1)
			else
				renderDetail()
				refuse(n, v, if type(res) == "table" and type(res.code) == "string" then res.code else "Busy")
			end
		end)
	end

	---------------------------------------------------------------- first paint
	buildBranch(api.firstRender == true)
	paintTabs()
	paintPoints(false)
	renderDetail()
	renderReset()
	if api.firstRender then
		if pointsHolder then
			Motion.popIn(pointsHolder, { delay = 0.05 })
		end
		Motion.popIn(detailHolder, { delay = 0.08, from = 0.9 })
	end

	table.insert(disconnects, TreeController.onChanged(function()
		if alive then
			refresh(true)
		end
	end))
	holder.Destroying:Once(function()
		alive = false
		if scroller and scrollWas then
			scroller.ScrollBarThickness = scrollWas.thickness
			scroller.ScrollingEnabled = scrollWas.enabled
		end
		for _, d in disconnects do
			d()
		end
		if pointsHolder then
			Motion.cancelAll(pointsHolder)
			pointsHolder:Destroy()
		end
	end)
end

return TreeView
