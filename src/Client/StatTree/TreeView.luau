--!strict
-- The stat tree screen (pass 4, Roblox runtime). One branch at a time, drawn as a node graph on a canvas the player
-- drags and pinches inside a clipped viewport. Connector lines fill and glow as the node above them is learned, a
-- learned node pops and throws sparks, the point counter ticks down with a punch, and the detail card shows what
-- the next rank gives before it is bought. The Skills panel (UI/Panels/Skills) mounts this into the panel host,
-- which supplies the four branch tabs and the connected swap between them.
--
-- All motion goes through UI/Motion. Rules and geometry are TreeModel (Lune-tested); words are TreeCopy.

local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")

local UI = script.Parent.Parent:WaitForChild("UI")
local Audio = require(UI:WaitForChild("Audio"))
local ClientState = require(UI:WaitForChild("ClientState"))
local Format = require(UI:WaitForChild("Format"))
local Motion = require(UI:WaitForChild("Motion"))
local Theme = require(UI:WaitForChild("Theme"))
local Ui: any = require(UI:WaitForChild("UiKit"))
local Kit = require(UI:WaitForChild("Panels"):WaitForChild("Kit"))

local TreeController = require(script.Parent.TreeController)
local TreeCopy = require(script.Parent.TreeCopy)
local TreeModel = require(script.Parent.TreeModel)

local TreeView = {}

local C = Theme.colours :: any
local D: any = TreeController.Design4
local TREE: any = TreeController.tree
local T = TreeCopy.ui

-- Branch accents: a UiKit gradient key each, so nodes, connectors and the Learn button share one colour.
local BRANCH_VARIANT: { [string]: string } = { Blaster = "bad", Taming = "good", Fortune = "warn", Companion = "buttonAlt" }

-- Which branch was open and which node was picked, kept between renders (a layout change rebuilds the screen).
local memory: { [string]: string } = {}

local function variantOf(branch: string): string
	return BRANCH_VARIANT[branch] or "button"
end

local function pointsText(n: number): string
	return tostring(math.floor(n + 0.5))
end

local function statCopy(stat: string): { label: string, kind: string }
	return TreeCopy.stats[stat] or { label = stat, kind = "percent" }
end

local function value(stat: string, v: number): string
	return TreeModel.valueText(statCopy(stat).kind, v, T.on, T.off)
end

local function nodeCopy(id: string): { name: string, line: string, icon: string }
	return TreeCopy.nodes[id] or { name = id, line = "", icon = "star" }
end

-- Why a node cannot be learned, as one line.
local function lockLine(node: TreeModel.Node, v: TreeModel.View, ctx: TreeController.Ctx): string?
	if v.reason == "Soon" then
		return T.soonLine
	elseif v.reason == "Feature" then
		return TreeCopy.render(TreeCopy.locks.Feature, { what = ctx.unlockLevel })
	elseif v.reason == "Requires" then
		if #v.needs >= 2 then
			return TreeCopy.render(TreeCopy.locks.RequiresBoth, { what = nodeCopy(v.needs[1]).name, other = nodeCopy(v.needs[2]).name })
		end
		return TreeCopy.render(TreeCopy.locks.Requires, { what = nodeCopy(v.needs[1] or node.requires[1] or "").name })
	elseif v.reason == "Level" then
		return TreeCopy.render(TreeCopy.locks.Level, { what = node.level })
	elseif v.reason == "Stage" then
		return TreeCopy.render(TreeCopy.locks.Stage, { what = TreeController.stageName(node.stage) })
	elseif v.reason == "Points" then
		return if node.cost == 1 then TreeCopy.locks.PointsOne else TreeCopy.render(TreeCopy.locks.Points, { what = node.cost })
	end
	return nil
end

-- The short requirement under a locked node on the graph: the island stage for capstones, the level otherwise.
local function gateChip(node: TreeModel.Node, v: TreeModel.View, ctx: TreeController.Ctx): string?
	if v.state == "maxed" or v.rank > 0 or v.state == "soon" then
		return nil
	end
	if node.stage > 0 and ctx.highestStage < node.stage then
		return TreeController.stageName(node.stage)
	elseif node.level > 0 and ctx.level < node.level then
		return TreeCopy.ui.level .. " " .. tostring(node.level)
	end
	return nil
end

type NodeUi = {
	node: TreeModel.Node, face: any, holder: any, icon: any, label: any, size: number, key: string, breathe: any,
	chip: any, ribbon: any, ring: any, x: number, y: number,
}
type EdgeUi = { edge: TreeModel.Edge, fill: Frame, glow: Frame, pulse: Frame?, pulseLoop: any, lit: boolean, live: boolean }

function TreeView.mount(content: Instance, api: any)
	local branch: string = TREE.branches[math.clamp(api.tab or 1, 1, #TREE.branches)]
	local accent = variantOf(branch)
	local grad = Kit.grad(accent)
	local W: number = api.contentW
	local H: number = math.max(200, api.contentH - 16)
	local scr = TreeModel.screen(W, H, api.minTouch)
	local nodes = TreeModel.branchNodes(TREE, branch)
	local edges = TreeModel.edges(TREE, branch)
	local canvasW, canvasH = TreeModel.canvasSize(TREE, branch)

	local holder: Frame = Ui.make("Frame", { Name = "SkillTree", BackgroundTransparency = 1, Size = UDim2.fromOffset(W, H), LayoutOrder = 1 }, content)

	local ctx = TreeController.ctx()
	local views = TreeModel.views(D, TREE, branch, ctx)
	local selected: string? = memory[branch]
	local alive = true
	local buying = false
	local respecArmedAt = 0
	local shownPoints = ctx.pointsLeft
	local errorText: string? = nil
	local nodeUi: { [string]: NodeUi } = {}
	local edgeUi: { EdgeUi } = {}
	local conns: { RBXScriptConnection } = {}
	local disconnects: { () -> () } = {}

	---------------------------------------------------------------- top strip: points and reset
	local strip = Ui.make("Frame", { Name = "Strip", BackgroundTransparency = 1, Size = UDim2.fromOffset(W, scr.stripH) }, holder)
	local pillW = math.min(168, math.floor(W * 0.46))
	local pillHolder, pill = Ui.surface({
		Name = "Points", Size = UDim2.fromOffset(pillW, scr.stripH - 4), fill = "coinsPill", radius = Theme.radius.pill, elevation = 1,
		stroke = Theme.stroke.normal,
	}, strip)
	local star = Ui.icon("star", 26, C.gold, pill)
	star.AnchorPoint = Vector2.new(0, 0.5)
	star.Position = UDim2.new(0, 12, 0.5, 0)
	star.ZIndex = 5
	local pointsLabel: TextLabel = Kit.fit(pill, pointsText(ctx.pointsLeft), Kit.type("title"), C.gold, Enum.TextXAlignment.Left, UDim2.new(0, 46, 1, -6), UDim2.fromOffset(44, 3))
	pointsLabel.ZIndex = 5
	local pointsWord = Kit.fit(pill, T.points, Kit.type("micro"), C.muted, Enum.TextXAlignment.Left, UDim2.new(1, -100, 1, -8), UDim2.fromOffset(92, 4))
	pointsWord.ZIndex = 5
	local spentLabel: TextLabel? = nil
	if W >= 470 then
		spentLabel = Kit.fit(strip, "", Kit.type("label"), C.muted, Enum.TextXAlignment.Center, UDim2.fromOffset(W - pillW - 190, scr.stripH), UDim2.fromOffset(pillW + 8, 0))
	end
	local respecSlot = Ui.make("Frame", { Name = "Respec", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromOffset(math.min(170, W - pillW - 10), scr.stripH) }, strip)

	---------------------------------------------------------------- graph viewport and canvas
	local _, viewport = Ui.surface({
		Name = "Graph", Size = UDim2.fromOffset(scr.graph.w, scr.graph.h), Position = UDim2.fromOffset(scr.graph.x, scr.graph.y),
		fill = "sunk", radius = Theme.radius.large, elevation = 0, stroke = Theme.stroke.normal, gloss = false,
	}, holder)
	viewport.ClipsDescendants = true
	-- a soft wash of the branch colour from the top, so each tab has its own mood
	local wash = Ui.make("Frame", { Name = "Wash", Size = UDim2.fromScale(1, 0.7), BackgroundColor3 = Ui.rgb(grad.bottom), BorderSizePixel = 0, ZIndex = 1, Active = false }, viewport)
	Ui.corner(wash, Theme.radius.large)
	Ui.make("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.78), NumberSequenceKeypoint.new(1, 1) }) }, wash)

	local canvas: Frame = Ui.make("Frame", { Name = "Canvas", BackgroundTransparency = 1, Size = UDim2.fromOffset(canvasW, canvasH), ZIndex = 2 }, viewport)
	local canvasScale: UIScale = Ui.make("UIScale", { Scale = 1 }, canvas)
	local viewW, viewH = scr.graph.w, scr.graph.h
	local zoom = TreeModel.fitZoom(viewW, canvasW)
	local panX, panY = 0, 0

	-- Only the pan's own tween is ever cancelled here: Motion.cancelAll(canvas) would also stop every node and
	-- connector animation on it.
	local panHandle: any = nil
	local function applyPan(animate: boolean?)
		local goal = UDim2.fromOffset(math.floor(panX + 0.5), math.floor(panY + 0.5))
		if panHandle and not panHandle.done then
			panHandle:cancel(false)
		end
		panHandle = nil
		if animate then
			panHandle = Motion.tween(canvas, 0.32, "decel", { Position = goal })
		else
			canvas.Position = goal
		end
	end
	local function setView(x: number, y: number, z: number, animate: boolean?, slack: number?)
		zoom = z
		canvasScale.Scale = z
		panX, panY = TreeModel.clampPan(x, y, z, viewW, viewH, canvasW, canvasH, slack)
		applyPan(animate)
	end
	-- the part of the viewport a node should sit in: above the sheet when the card overlays the graph
	local function visibleH(): number
		return if not scr.side and selected ~= nil then math.max(80, scr.graph.h - scr.detail.h - 12) else viewH
	end
	local function focusOn(node: TreeModel.Node, animate: boolean)
		local x, y = TreeModel.nodePos(node)
		local px, py = TreeModel.centreOn(x, y, zoom, viewW, visibleH())
		setView(px, py, zoom, animate)
	end

	---------------------------------------------------------------- connectors
	local g = TreeModel.geo
	for _, e in edges do
		local track = Ui.make("Frame", {
			Name = "Edge_" .. e.from .. "_" .. e.to, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset((e.x1 + e.x2) / 2, (e.y1 + e.y2) / 2),
			Size = UDim2.fromOffset(e.length, g.edge), Rotation = e.angle, BackgroundColor3 = Ui.rgb(C.sunkDeep), BorderSizePixel = 0, ZIndex = 2, Active = false,
		}, canvas)
		Ui.pill(track)
		Ui.stroke(track, 2, C.ink)
		local glow = Ui.make("Frame", {
			Name = "Glow", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.fromScale(0, 2.6),
			BackgroundColor3 = Ui.rgb(grad.top), BackgroundTransparency = 0.78, BorderSizePixel = 0, ZIndex = 2, Visible = false, Active = false,
		}, track)
		Ui.pill(glow)
		local fill = Ui.make("Frame", {
			Name = "Fill", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.fromScale(0, 1),
			BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 3, Visible = false, Active = false,
		}, track)
		Ui.pill(fill)
		Ui.gradient(fill, grad.top, grad.bottom, 0)
		table.insert(edgeUi, { edge = e, fill = fill, glow = glow, pulse = nil, pulseLoop = nil, lit = false, live = false })
	end

	local function setEdge(eu: EdgeUi, lit: boolean, live: boolean, animate: boolean)
		local changedLit = lit ~= eu.lit
		eu.lit, eu.live = lit, live
		if changedLit then
			Motion.cancelAll(eu.fill)
			Motion.cancelAll(eu.glow)
			if lit then
				eu.fill.Visible, eu.glow.Visible = true, true
				if animate then
					eu.fill.Size, eu.glow.Size = UDim2.fromScale(0, 1), UDim2.fromScale(0, 2.6)
					Motion.tween(eu.fill, 0.42, "decel", { Size = UDim2.fromScale(1, 1) }, 0.1)
					Motion.tween(eu.glow, 0.42, "decel", { Size = UDim2.fromScale(1, 2.6) }, 0.1)
					-- a bright flare as the paint runs down the line, settling to the resting glow
					eu.glow.BackgroundTransparency = 0.3
					Motion.tween(eu.glow, 0.7, "standard", { BackgroundTransparency = 0.78 }, 0.4)
				else
					eu.fill.Size, eu.glow.Size = UDim2.fromScale(1, 1), UDim2.fromScale(1, 2.6)
				end
			else
				eu.fill.Visible, eu.glow.Visible = false, false
			end
		end
		-- a spark runs down a line that leads somewhere new: lit, but the node below has no rank yet
		local wantPulse = lit and not live and Motion.effects().loops
		if wantPulse and not eu.pulse then
			local dot = Ui.make("Frame", {
				Name = "Pulse", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.fromOffset(g.edge + 4, g.edge + 4),
				BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.15, BorderSizePixel = 0, ZIndex = 4, Active = false,
			}, eu.fill.Parent)
			Ui.pill(dot)
			eu.pulse = dot
			eu.pulseLoop = Motion.loop(dot, 1.3, "sine", { Position = UDim2.fromScale(1, 0.5) }, false)
		elseif not wantPulse and eu.pulse then
			if eu.pulseLoop then
				eu.pulseLoop:cancel(false)
			end
			eu.pulse:Destroy()
			eu.pulse, eu.pulseLoop = nil, nil
		end
	end

	---------------------------------------------------------------- detail card
	local detailHolder, detail = Ui.surface({
		Name = "Detail", Size = UDim2.fromOffset(scr.detail.w, scr.detail.h), Position = UDim2.fromOffset(scr.detail.x, scr.detail.y),
		fill = "card", radius = Theme.radius.large, elevation = 2, stroke = Theme.stroke.normal, ZIndex = 20,
	}, holder)
	-- taps on the card must not reach the graph under it
	local sink = Ui.make("TextButton", { Name = "Sink", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, ZIndex = 1 }, detail)
	sink.Active = true
	local detailBody: Frame = Ui.make("Frame", { Name = "Body", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 4 }, detail)
	local detailShown = scr.side
	detailHolder.Visible = scr.side
	local nowValueLabel: TextLabel? = nil

	local buy: (TreeModel.Node) -> ()
	local select: (string?, boolean?) -> ()

	local function renderDetail()
		Motion.cancelAll(detailBody)
		detailBody:ClearAllChildren()
		nowValueLabel = nil
		local dw, dh = scr.detail.w, scr.detail.h
		local pad = 12
		local node: TreeModel.Node? = nil
		for _, n in nodes do
			if n.id == selected then
				node = n
			end
		end
		if not node then
			-- nothing picked: the branch, what it is for and how to move around
			local bc = TreeCopy.branches[branch]
			local spent, total = TreeModel.branchSpent(TREE, branch, ctx.ranks)
			Kit.fit(detailBody, bc.name, Kit.type("heading"), grad.top, Enum.TextXAlignment.Left, UDim2.new(1, -2 * pad, 0, 28), UDim2.fromOffset(pad, pad))
			local line = Kit.label(detailBody, bc.line, Kit.type("body"), C.text, Enum.TextXAlignment.Left, true)
			line.Size, line.Position, line.TextYAlignment = UDim2.new(1, -2 * pad, 0, 44), UDim2.fromOffset(pad, pad + 32), Enum.TextYAlignment.Top
			local barRow = Ui.make("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(pad, pad + 84), Size = UDim2.new(1, -2 * pad, 0, 16) }, detailBody)
			Kit.bar(barRow, if total > 0 then spent / total else 0, accent, 14)
			Kit.fit(detailBody, TreeCopy.render(T.spent, { spent = spent, branch = bc.name }), Kit.type("micro"), C.muted, Enum.TextXAlignment.Left, UDim2.new(1, -2 * pad, 0, 16), UDim2.fromOffset(pad, pad + 104))
			local hint = Kit.label(detailBody, T.pick .. ". " .. T.pickLine, Kit.type("micro"), C.faint, Enum.TextXAlignment.Left, true)
			hint.Size, hint.Position, hint.TextYAlignment = UDim2.new(1, -2 * pad, 0, 46), UDim2.new(0, pad, 1, -pad - 46), Enum.TextYAlignment.Bottom
			return
		end
		local n: TreeModel.Node = node
		local v = views[n.id]
		local nc = nodeCopy(n.id)
		local tip = TreeModel.tip(TREE, ctx.ranks, n)
		local compact = dh < 200
		local y = pad - 2

		-- header: icon, name, rank
		local chipSize = if compact then 34 else 40
		local _, chipFace = Ui.surface({ Name = "Icon", Size = UDim2.fromOffset(chipSize, chipSize), Position = UDim2.fromOffset(pad, y), fill = if v.state == "locked" or v.state == "soon" then "disabled" else accent, radius = chipSize / 2, elevation = 1, stroke = Theme.stroke.thin }, detailBody)
		local ic = Ui.icon(nc.icon, math.floor(chipSize * 0.6), C.white, chipFace)
		ic.AnchorPoint, ic.Position, ic.ZIndex = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5), 5
		local nameW = dw - pad * 2 - chipSize - 8
		Kit.fit(detailBody, nc.name, Kit.type("heading"), C.white, Enum.TextXAlignment.Left, UDim2.fromOffset(nameW, 24), UDim2.fromOffset(pad + chipSize + 8, y - 2))
		local rankText = if v.state == "soon" then T.soon elseif v.state == "maxed" then T.maxed .. "  " .. TreeCopy.render(T.rankShort, { rank = v.rank, max = v.maxRank }) else TreeCopy.render(T.rank, { rank = v.rank, max = v.maxRank })
		if v.capstone then
			rankText = T.capstone .. "  " .. rankText
		end
		Kit.fit(detailBody, rankText, Kit.type("micro"), if v.state == "maxed" then C.gold elseif v.state == "soon" then C.warn else grad.top, Enum.TextXAlignment.Left, UDim2.fromOffset(nameW, 16), UDim2.fromOffset(pad + chipSize + 8, y + 22))
		y += chipSize + 6

		-- what it does
		local lineH = if compact then 30 else 40
		local line = Kit.label(detailBody, nc.line, Kit.type(if compact then "micro" else "body"), C.muted, Enum.TextXAlignment.Left, true)
		line.Size, line.Position, line.TextYAlignment = UDim2.new(1, -2 * pad, 0, lineH), UDim2.fromOffset(pad, y), Enum.TextYAlignment.Top
		y += lineH + 4

		-- before and after: this skill now, and at the next rank
		local sc = statCopy(n.stat)
		local rowH = if compact then 30 else 36
		local _, well = Ui.surface({ Name = "Values", Size = UDim2.fromOffset(dw - 2 * pad, rowH), Position = UDim2.fromOffset(pad, y), fill = "sunk", radius = Theme.radius.small, elevation = 0, stroke = Theme.stroke.thin, gloss = false }, detailBody)
		Kit.fit(well, sc.label, Kit.type("micro"), C.muted, Enum.TextXAlignment.Left, UDim2.new(0.5, -8, 1, 0), UDim2.fromOffset(8, 0)).ZIndex = 4
		local half = (dw - 2 * pad) / 2
		if tip.nodeNext ~= nil then
			local nowL = Kit.fit(well, value(n.stat, tip.nodeNow), Kit.type("label"), C.text, Enum.TextXAlignment.Right, UDim2.fromOffset(half * 0.42, rowH), UDim2.fromOffset(half, 0))
			nowL.ZIndex = 4
			nowValueLabel = nowL
			local arrow = Ui.icon("arrowRight", 16, grad.top, well)
			arrow.AnchorPoint, arrow.Position, arrow.ZIndex = Vector2.new(0.5, 0.5), UDim2.new(0, half + half * 0.42 + 12, 0.5, 0), 4
			local nextL = Kit.fit(well, value(n.stat, tip.nodeNext), Kit.type("bodyL"), Kit.grad("good").top, Enum.TextXAlignment.Right, UDim2.fromOffset(half * 0.58 - 30, rowH), UDim2.fromOffset(half + half * 0.42 + 22, 0))
			nextL.ZIndex = 4
		else
			local nowL = Kit.fit(well, value(n.stat, tip.nodeNow), Kit.type("bodyL"), C.gold, Enum.TextXAlignment.Right, UDim2.fromOffset(half - 8, rowH), UDim2.fromOffset(half, 0))
			nowL.ZIndex = 4
			nowValueLabel = nowL
		end
		y += rowH + 3
		if sc.kind ~= "flag" then
			local totalText = T.total .. ": " .. value(n.stat, tip.totalNow)
			if tip.totalNext ~= nil then
				totalText ..= "  >  " .. value(n.stat, tip.totalNext)
			end
			Kit.fit(detailBody, totalText, Kit.type("micro"), C.faint, Enum.TextXAlignment.Left, UDim2.new(1, -2 * pad, 0, 14), UDim2.fromOffset(pad, y))
		end

		-- the action, pinned to the bottom of the card
		local btnH = math.max(api.minTouch, 44)
		local note = errorText or lockLine(n, v, ctx)
		local btnY = dh - pad - btnH
		if v.state == "maxed" then
			local done = Kit.fit(detailBody, T.maxed, Kit.type("heading"), C.gold, Enum.TextXAlignment.Center, UDim2.new(1, -2 * pad, 0, btnH), UDim2.fromOffset(pad, btnY))
			done.ZIndex = 5
			return
		end
		local noteW = if scr.side then dw - 2 * pad else math.floor((dw - 2 * pad) * 0.5)
		local btnW = if scr.side then dw - 2 * pad else dw - 2 * pad - noteW - 8
		if note then
			local nl = Kit.label(detailBody, note, Kit.type("micro"), if errorText then C.bad else C.warn, if scr.side then Enum.TextXAlignment.Center else Enum.TextXAlignment.Left, true)
			nl.TextYAlignment = if scr.side then Enum.TextYAlignment.Bottom else Enum.TextYAlignment.Center
			if scr.side then
				nl.Size, nl.Position = UDim2.fromOffset(noteW, 30), UDim2.fromOffset(pad, btnY - 34)
			else
				nl.Size, nl.Position = UDim2.fromOffset(noteW, btnH), UDim2.fromOffset(pad, btnY)
			end
		else
			btnW = dw - 2 * pad
		end
		local text = if v.state == "soon" then T.soon elseif buying then T.buying else TreeCopy.render(if n.cost == 1 then T.buyCost else T.buyCostMany, { cost = n.cost })
		Kit.action(detailBody, api, text, v.canBuy and not buying, function()
			buy(n)
		end, {
			variant = "good", width = btnW, height = btnH, Position = UDim2.fromOffset(dw - pad - btnW, btnY), ZIndex = 6,
			breathe = v.canBuy and not buying, quiet = true, size = Kit.type("label") + 2,
		})
	end

	local function showDetail(show: boolean)
		if scr.side or show == detailShown then
			return
		end
		detailShown = show
		-- a slide measures from where the card is, so it always starts from rest
		Motion.cancelAll(detailHolder)
		detailHolder.Position = UDim2.fromOffset(scr.detail.x, scr.detail.y)
		if show then
			detailHolder.Visible = true
			Motion.slideIn(detailHolder, "bottom", { distance = 40 })
		else
			Motion.slideOut(detailHolder, "bottom", function()
				if not detailShown then
					detailHolder.Visible = false
				end
			end, { distance = 40 })
		end
	end

	---------------------------------------------------------------- nodes
	local entranceDone = not api.firstRender -- nodes pop in on the first render; glows wait for that
	local function visualKey(v: TreeModel.View, chip: string?): string
		return v.state .. "|" .. tostring(v.rank) .. "|" .. tostring(v.reason) .. "|" .. tostring(chip)
	end

	local function nodeVariant(v: TreeModel.View): string
		if v.state == "locked" or v.state == "soon" then
			return "disabled"
		elseif v.state == "noPoints" then
			return "card"
		end
		return accent
	end

	local function dressNode(nu: NodeUi, v: TreeModel.View, animate: boolean)
		local chipText = gateChip(nu.node, v, ctx)
		local key = visualKey(v, chipText)
		if key == nu.key then
			return
		end
		local was = nu.key
		nu.key = key
		Ui.setVariant(nu.face, nodeVariant(v), if animate then 0.18 else nil)
		local dim = v.state == "locked" or v.state == "soon"
		if nu.icon then
			if nu.icon:IsA("ImageLabel") then
				nu.icon.ImageTransparency = if dim then 0.45 else 0
			end
			Ui.tintIcon(nu.icon, if dim then C.faint else C.white)
		end
		nu.label.Text = if v.state == "soon" then "" elseif v.state == "maxed" then (if v.capstone then "" else "MAX") elseif v.capstone then "" else TreeCopy.render(T.rankShort, { rank = v.rank, max = v.maxRank })
		-- Ui.setVariant recolours the label when its cross-fade lands, so the colour is set now and again after it
		local labelColour = Ui.rgb(if v.state == "maxed" then C.gold elseif dim then C.faint else C.white)
		nu.label.TextColor3 = labelColour
		if animate then
			task.delay(0.24, function()
				if alive and nu.key == key then
					nu.label.TextColor3 = labelColour
				end
			end)
		end
		-- gold rim on a maxed node, a quiet ink rim otherwise
		local rim = nu.ring
		rim.Visible = v.state == "maxed"
		-- breathing glow on what can be learned right now
		if nu.breathe then
			nu.breathe:cancel(false)
			nu.breathe = nil
			Motion.scaleOf(nu.holder).Scale = 1
		end
		-- (a pop or a hop drives the same scale, so the glow starts once those have finished)
		local fresh = animate and v.canBuy and v.rank == 0 and was ~= "" and string.sub(was, 1, 9) ~= "available"
		local function startBreathe()
			if alive and nu.key == key and not nu.breathe and v.canBuy and v.rank == 0 then
				nu.breathe = Motion.breathe(nu.holder, { peak = 1.05, period = 1.1, glow = grad.top, glowScale = 1.5 })
			end
		end
		if entranceDone and not fresh then
			startBreathe()
		elseif entranceDone then
			task.delay(0.8, startBreathe)
		end
		-- requirement chip under a locked node (the island stage for a capstone)
		if nu.chip then
			nu.chip:Destroy()
			nu.chip = nil
		end
		if chipText then
			local cw = math.max(64, math.min(g.col - 6, #chipText * 7 + 30))
			local chipHolder, chipFace = Ui.surface({
				Name = "Gate", Size = UDim2.fromOffset(cw, 22), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(nu.x, nu.y + nu.size / 2 + 5),
				fill = "sunk", radius = 11, elevation = 0, stroke = Theme.stroke.thin, gloss = false, ZIndex = 6,
			}, canvas)
			local lk = Ui.icon("lock", 13, C.warn, chipFace)
			lk.AnchorPoint, lk.Position, lk.ZIndex = Vector2.new(0, 0.5), UDim2.new(0, 6, 0.5, 0), 7
			Kit.fit(chipFace, chipText, 12, C.warn, Enum.TextXAlignment.Center, UDim2.new(1, -26, 1, 0), UDim2.fromOffset(22, 0)).ZIndex = 7
			nu.chip = chipHolder
		end
		-- "Coming soon" ribbon across a node that cannot be learned yet
		if nu.ribbon then
			nu.ribbon:Destroy()
			nu.ribbon = nil
		end
		if v.state == "soon" then
			local rh, rf = Ui.surface({
				Name = "Soon", Size = UDim2.fromOffset(nu.size + 14, 20), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(nu.x, nu.y + nu.size * 0.26),
				fill = "warn", radius = 6, elevation = 0, stroke = Theme.stroke.thin, gloss = false, ZIndex = 7,
			}, canvas)
			rh.Rotation = -6
			Kit.fit(rf, T.soon, 11, C.inkText, Enum.TextXAlignment.Center, UDim2.new(1, -6, 1, 0), UDim2.fromOffset(3, 0)).ZIndex = 8
			nu.ribbon = rh
		end
		-- a node that has just become learnable hops, so the eye follows the line down to it
		if fresh then
			task.delay(0.45, function()
				if alive and nu.key == key then
					Motion.punch(nu.holder, 0.18)
					Audio.play("toast", 0.35)
				end
			end)
		end
	end

	local dragMoved = false
	local nodeTapAt = 0

	for _, n in nodes do
		local size = TreeModel.nodeSize(n)
		local x, y = TreeModel.nodePos(n)
		local nc = nodeCopy(n.id)
		local cap = TreeModel.isCapstone(n)
		-- A node is a plain surface with a clear hit button over it, NOT Ui.button: that helper forwards any Size
		-- written to its face on to the holder, and a press squash (scale 1.06 x 0.943) could land on the holder and
		-- blow the node up to the size of the canvas (QA pass 4, B2). Here nothing can write the holder's Size.
		local nodeHolder, face = Ui.surface({
			Name = "Node_" .. n.id, Size = UDim2.fromOffset(size, size), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(x, y),
			fill = "disabled", radius = if cap then Theme.radius.large else size / 2, elevation = 2, stroke = Theme.stroke.thick, ZIndex = 5,
		}, canvas)
		local icon = Ui.icon(nc.icon, math.floor(size * (if cap then 0.5 else 0.42)), C.white, face)
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = if cap then UDim2.fromScale(0.5, 0.5) else UDim2.fromScale(0.5, 0.4)
		icon.ZIndex = 5
		local label = Ui.text({
			Name = "Label", text = "", font = "heavy", size = 13, Size = UDim2.new(1, -8, 0.3, 0), Position = UDim2.fromScale(0.5, 0.8),
			AnchorPoint = Vector2.new(0.5, 0.5), fit = true, ZIndex = 5,
		}, face)
		local hit: TextButton = Ui.make("TextButton", { Name = "Hit", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, ZIndex = 9 }, face)
		Motion.press(hit, { face = face, sound = "" })
		hit.Activated:Connect(function()
			if dragMoved then
				return -- that was a drag that happened to end on a node
			end
			nodeTapAt = os.clock()
			-- the canvas may slide the node out from under the finger before the release reaches it, which would
			-- leave the press squash held: one small squash of our own always ends back at rest
			Motion.squash(face, 0.04)
			if selected == n.id and views[n.id].canBuy then
				buy(n) -- a second tap on the picked node learns it
			else
				Audio.play("uiClick", 0.5)
				select(n.id, true)
			end
		end)
		-- gold rim for a maxed node
		local ring = Ui.make("Frame", { Name = "MaxRing", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 8, 1, 8), BackgroundTransparency = 1, ZIndex = 1, Visible = false, Active = false }, nodeHolder)
		Ui.corner(ring, if cap then Theme.radius.large + 4 else (size + 8) / 2)
		Ui.make("UIStroke", { Thickness = 3, Color = Ui.rgb(C.gold) }, ring)
		nodeUi[n.id] = { node = n, face = face, holder = nodeHolder, icon = icon, label = label, size = size, key = "", breathe = nil, chip = nil, ribbon = nil, ring = ring, x = x, y = y }
	end

	-- the picked node's white selection ring, one frame moved between nodes
	local selRing: Frame = Ui.make("Frame", { Name = "Selected", AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, ZIndex = 4, Visible = false, Active = false }, canvas)
	local selCorner = Ui.corner(selRing, 999)
	Ui.make("UIStroke", { Thickness = 4, Color = Color3.new(1, 1, 1) }, selRing)
	local selScale: UIScale = Ui.make("UIScale", { Scale = 1 }, selRing)

	local function placeSelection(animate: boolean)
		local nu = if selected then nodeUi[selected] else nil
		if not nu then
			selRing.Visible = false
			return
		end
		selRing.Visible = true
		selRing.Position = UDim2.fromOffset(nu.x, nu.y)
		selRing.Size = UDim2.fromOffset(nu.size + 18, nu.size + 18)
		selCorner.CornerRadius = if TreeModel.isCapstone(nu.node) then UDim.new(0, Theme.radius.large + 9) else UDim.new(0.5, 0)
		if animate then
			selScale.Scale = 1.35
			Motion.spring(selScale, "Scale", 1, "bouncy")
		else
			selScale.Scale = 1
		end
	end

	select = function(id: string?, animate: boolean?)
		selected = id
		memory[branch] = id :: any
		errorText = nil
		placeSelection(animate == true)
		showDetail(id ~= nil)
		renderDetail()
		if id and animate and not scr.side then
			focusOn(nodeUi[id].node, true)
		end
	end

	---------------------------------------------------------------- respec button
	local function renderRespec()
		Motion.cancelAll(respecSlot)
		respecSlot:ClearAllChildren()
		local r = TreeModel.respec(TREE, ctx.respecs, ctx.lastRespecAt, ClientState.serverNow(), TreeController.nextGateCoins(), ctx.pointsSpent, ctx.coins)
		local armed = os.clock() - respecArmedAt < 3
		local text: string
		if armed then
			text = T.respecHold
		elseif r.reason == "Wait" then
			text = TreeCopy.render(T.respecWait, { time = Format.clock(r.readyIn) })
		elseif r.cost <= 0 then
			text = T.respecFree
		else
			text = TreeCopy.render(T.respecCost, { coins = Format.coins(r.cost) })
		end
		Kit.action(respecSlot, api, text, r.can, function()
			if os.clock() - respecArmedAt < 3 then
				respecArmedAt = 0
				task.spawn(function()
					local before = TreeController.ctx().pointsLeft
					local res = TreeController.respec()
					if not alive then
						return
					end
					if res.ok then
						Audio.play("chestOpen", 0.6)
						local at = Kit.centre(pillHolder)
						Motion.confetti(at, 18, { C.gold, grad.top, C.white })
						Motion.floatText(at + Vector2.new(0, 30), TreeCopy.render(T.respecDone, { points = (res.data and res.data.pointsLeft or before) }), C.gold, { size = 18, down = true })
					else
						Audio.play("denied", 0.5)
						Motion.shake(respecSlot)
						errorText = TreeCopy.errors[res.code] or TreeCopy.errors.Invalid
						renderDetail()
					end
				end)
			else
				-- first tap arms it: resetting a build should never be one stray tap
				respecArmedAt = os.clock()
				Audio.play("uiClick", 0.5)
				renderRespec()
				task.delay(3.05, function()
					if alive and respecSlot.Parent then
						renderRespec()
					end
				end)
			end
		end, {
			variant = if armed then "bad" else "neutral", width = math.max(110, respecSlot.Size.X.Offset),
			height = scr.stripH - 4, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), size = Kit.type("micro") + 1, quiet = true,
		})
	end

	---------------------------------------------------------------- refresh on any change
	local function refresh(animate: boolean)
		ctx = TreeController.ctx()
		views = TreeModel.views(D, TREE, branch, ctx)
		for _, n in nodes do
			dressNode(nodeUi[n.id], views[n.id], animate)
		end
		for _, eu in edgeUi do
			local lit, live = TreeModel.edgeState(ctx.ranks, eu.edge)
			setEdge(eu, lit, live, animate)
		end
		if ctx.pointsLeft ~= shownPoints then
			local from = shownPoints
			shownPoints = ctx.pointsLeft
			if animate then
				Motion.countTo(pointsLabel, from, ctx.pointsLeft, 0.28, pointsText)
				Motion.punch(pillHolder, if ctx.pointsLeft > from then 0.2 else 0.12)
				Motion.punch(star, 0.3)
			else
				pointsLabel.Text = pointsText(ctx.pointsLeft)
			end
		end
		pointsLabel.TextColor3 = Ui.rgb(if ctx.pointsLeft > 0 then C.gold else C.faint)
		if spentLabel then
			local spent = TreeModel.branchSpent(TREE, branch, ctx.ranks)
			spentLabel.Text = if ctx.pointsTotal <= 0 then T.noPoints else TreeCopy.render(T.spent, { spent = spent, branch = TreeCopy.branches[branch].name })
		end
		renderDetail()
		renderRespec()
	end

	---------------------------------------------------------------- learning a skill
	local function sparks(nu: NodeUi, big: boolean)
		local fx = Motion.effects()
		local count = math.floor((if big then 16 else 10) * math.clamp(fx.particles, 0, 1) + 0.5)
		if Motion.isReduced() then
			count = 0
		end
		-- a ring that bursts out of the node
		local ring = Ui.make("Frame", { Name = "Burst", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(nu.x, nu.y), Size = UDim2.fromOffset(nu.size, nu.size), BackgroundTransparency = 1, ZIndex = 9, Active = false }, canvas)
		Ui.corner(ring, 999)
		local st = Ui.make("UIStroke", { Thickness = 5, Color = Ui.rgb(grad.top), Transparency = 0.1 }, ring)
		Motion.tween(ring, 0.45, "decel", { Size = UDim2.fromOffset(nu.size * 2.1, nu.size * 2.1) })
		Motion.tween(st, 0.45, "standard", { Transparency = 1 }):onDone(function()
			ring:Destroy()
		end)
		local palette = { grad.top, 0xFFFFFF, C.gold }
		for i = 1, count do
			local a = (i / count) * math.pi * 2 + math.random() * 0.5
			local r = nu.size * (0.75 + math.random() * 0.65)
			local s = 7 + math.random(0, 5)
			local dot = Ui.make("Frame", {
				Name = "Spark", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(nu.x, nu.y), Size = UDim2.fromOffset(s, s), Rotation = 45,
				BackgroundColor3 = Ui.rgb(palette[(i % #palette) + 1]), BorderSizePixel = 0, ZIndex = 10, Active = false,
			}, canvas)
			Ui.corner(dot, 2)
			Motion.tween(dot, 0.5 + math.random() * 0.2, "decel", {
				Position = UDim2.fromOffset(nu.x + math.cos(a) * r, nu.y + math.sin(a) * r), Size = UDim2.fromOffset(2, 2), BackgroundTransparency = 1, Rotation = 225,
			}):onDone(function()
				dot:Destroy()
			end)
		end
	end

	local function celebrate(n: TreeModel.Node, rank: number)
		local nu = nodeUi[n.id]
		local maxed = rank >= n.maxRank
		local cap = TreeModel.isCapstone(n)
		Audio.play("upgradeBuy", 0.75)
		-- the pop: the node kicks outward on a bouncy spring
		local sc = Motion.scaleOf(nu.holder)
		sc.Scale = 0.82
		Motion.spring(sc, "Scale", 1, "bouncy", 7)
		sparks(nu, maxed or cap)
		local at = nu.face.AbsolutePosition + Vector2.new(nu.face.AbsoluteSize.X / 2, -8)
		Motion.floatText(at, value(n.stat, n.perRank) .. " " .. statCopy(n.stat).label, grad.top, { size = 18 })
		if maxed or cap then
			Audio.play("goalDone", 0.6)
			Motion.confetti(nu.face.AbsolutePosition + nu.face.AbsoluteSize / 2, if cap then 36 else 20, { grad.top, C.gold, C.white })
			Motion.shine(nu.face, { once = true })
			if cap then
				Motion.flash(grad.top, 0.22, 0.4)
			end
		end
		local nl = nowValueLabel
		if nl then
			task.delay(0.05, function()
				local fresh = nowValueLabel
				if alive and fresh and fresh.Parent then
					Motion.punch(fresh, 0.25)
				end
			end)
		end
	end

	buy = function(n: TreeModel.Node)
		if buying then
			return
		end
		local v = views[n.id]
		if not v.canBuy then
			Audio.play("denied", 0.5)
			Motion.shake(nodeUi[n.id].holder)
			return
		end
		buying = true
		errorText = nil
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
				Audio.play("denied", 0.5)
				Motion.shake(nodeUi[n.id].holder, { flash = true })
				errorText = TreeCopy.errors[if type(res) == "table" then res.code else "Busy"] or TreeCopy.errors.Invalid
				renderDetail()
			end
		end)
	end

	---------------------------------------------------------------- drag, pinch and wheel
	-- Input arrives in screen px; the panel is drawn at its own scale, so deltas are divided by it.
	local function hostScale(): number
		return math.max(0.01, viewport.AbsoluteSize.X / math.max(1, scr.graph.w))
	end
	local function inside(obj: GuiObject, p: Vector3): boolean
		local inset = GuiService:GetGuiInset()
		local a, s = obj.AbsolutePosition, obj.AbsoluteSize
		for _, dy in { 0, inset.Y } do
			local x, y = p.X, p.Y + dy
			if x >= a.X and x <= a.X + s.X and y >= a.Y and y <= a.Y + s.Y then
				return true
			end
		end
		return false
	end
	local function local2(p: Vector3): (number, number)
		local a = viewport.AbsolutePosition
		local k = hostScale()
		return (p.X - a.X) / k, (p.Y + GuiService:GetGuiInset().Y - a.Y) / k
	end

	type Touch = { input: InputObject, last: Vector3, start: Vector3 }
	local touches: { Touch } = {}
	local pinchDist = 0
	local velX, velY, lastMove = 0, 0, 0

	local function findTouch(input: InputObject): number?
		for i, t in touches do
			if t.input == input then
				return i
			end
		end
		return nil
	end

	table.insert(conns, UserInputService.InputBegan:Connect(function(input: InputObject)
		local kind = input.UserInputType
		if kind ~= Enum.UserInputType.Touch and kind ~= Enum.UserInputType.MouseButton1 then
			return
		end
		if not viewport.Parent or not inside(viewport, input.Position) then
			return
		end
		if not scr.side and detailShown and inside(detail, input.Position) then
			return -- the sheet is on top of the graph there
		end
		if #touches == 0 then
			dragMoved = false
			velX, velY = 0, 0
		end
		if #touches < 2 then
			table.insert(touches, { input = input, last = input.Position, start = input.Position })
			if panHandle and not panHandle.done then
				panHandle:cancel(false) -- a finger down stops a glide where it is
				local p = canvas.Position
				panX, panY = p.X.Offset, p.Y.Offset
			end
			if #touches == 2 then
				pinchDist = (touches[1].last - touches[2].last).Magnitude
				dragMoved = true
			end
		end
	end))

	table.insert(conns, UserInputService.InputChanged:Connect(function(input: InputObject)
		local kind = input.UserInputType
		if kind == Enum.UserInputType.MouseWheel then
			if viewport.Parent and inside(viewport, input.Position) then
				local fx, fy = local2(input.Position)
				local nx, ny, nz = TreeModel.zoomAt(panX, panY, zoom, zoom * (1 + TreeModel.zoom.wheel * math.sign(input.Position.Z)), fx, fy)
				setView(nx, ny, nz, false)
			end
			return
		end
		-- a mouse drag reports movement on a separate input object
		local idx = findTouch(input)
		if not idx and kind == Enum.UserInputType.MouseMovement and #touches == 1 and touches[1].input.UserInputType == Enum.UserInputType.MouseButton1 then
			idx = 1
		end
		if not idx then
			return
		end
		local t = touches[idx]
		local pos = input.Position
		local k = hostScale()
		if #touches == 1 then
			local dx, dy = (pos.X - t.last.X) / k, (pos.Y - t.last.Y) / k
			if not dragMoved and (Vector2.new(pos.X - t.start.X, pos.Y - t.start.Y)).Magnitude > TreeModel.DRAG_SLOP then
				dragMoved = true
			end
			if dragMoved then
				local now = os.clock()
				local dt = math.max(1 / 240, now - lastMove)
				lastMove = now
				velX, velY = velX * 0.5 + (dx / dt) * 0.5, velY * 0.5 + (dy / dt) * 0.5
				setView(panX + dx, panY + dy, zoom, false, 40)
			end
		elseif #touches == 2 then
			t.last = pos
			local a, b = touches[1].last, touches[2].last
			local dist = (a - b).Magnitude
			if pinchDist > 1 and dist > 1 then
				local mid = (a + b) / 2
				local fx, fy = local2(mid)
				local nx, ny, nz = TreeModel.zoomAt(panX, panY, zoom, zoom * dist / pinchDist, fx, fy)
				setView(nx, ny, nz, false, 40)
			end
			pinchDist = dist
			return
		end
		t.last = pos
	end))

	table.insert(conns, UserInputService.InputEnded:Connect(function(input: InputObject)
		local idx = findTouch(input)
		if not idx and input.UserInputType == Enum.UserInputType.MouseButton1 then
			-- a mouse release is not always the object the press was
			for i, t in touches do
				if t.input.UserInputType == Enum.UserInputType.MouseButton1 then
					idx = i
				end
			end
		end
		if not idx then
			return
		end
		local was = #touches
		table.remove(touches, idx)
		if was == 2 then
			-- one finger left: carry on as a drag from where it is
			touches[1].start = touches[1].last
			return
		end
		if dragMoved then
			local stale = os.clock() - lastMove > 0.08
			local gx, gy = TreeModel.glide(panX, panY, if stale then 0 else velX, if stale then 0 else velY)
			setView(gx, gy, zoom, true)
		elseif not scr.side and selected ~= nil then
			-- a tap on empty canvas puts the sheet away
			task.delay(0.06, function()
				if alive and os.clock() - nodeTapAt > 0.2 then
					select(nil, true)
				end
			end)
		end
	end))

	---------------------------------------------------------------- first paint
	refresh(false)
	if selected and not nodeUi[selected] then
		selected = nil
	end
	placeSelection(false)
	if not scr.side then
		detailShown = selected ~= nil
		detailHolder.Visible = detailShown
	end
	local focus = if selected then nodeUi[selected].node else TreeModel.focusNode(nodes, views)
	if focus then
		focusOn(focus, false)
	else
		setView(0, 0, zoom, false)
	end
	if api.firstRender then
		local order: { GuiObject } = {}
		for _, n in nodes do
			table.insert(order, nodeUi[n.id].holder)
		end
		Motion.entrance(order, { step = 0.03, from = 0.5 })
		task.delay(0.75, function()
			if not alive then
				return
			end
			entranceDone = true
			for _, n in nodes do
				local nu = nodeUi[n.id]
				local v = views[n.id]
				if v.canBuy and v.rank == 0 and not nu.breathe then
					nu.breathe = Motion.breathe(nu.holder, { peak = 1.05, period = 1.1, glow = grad.top, glowScale = 1.5 })
				end
			end
		end)
		-- the canvas drifts up into place while the nodes pop in
		local rest = canvas.Position
		canvas.Position = rest + UDim2.fromOffset(0, 26)
		Motion.tween(canvas, 0.4, "decel", { Position = rest })
		Motion.popIn(pillHolder, { delay = 0.05 })
	end

	table.insert(disconnects, TreeController.onChanged(function()
		if alive then
			refresh(true)
		end
	end))
	holder.Destroying:Once(function()
		alive = false
		for _, c in conns do
			c:Disconnect()
		end
		for _, d in disconnects do
			d()
		end
	end)
end

return TreeView
