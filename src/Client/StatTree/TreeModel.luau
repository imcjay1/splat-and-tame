--!strict
-- The stat tree screen's rules and geometry (pass 4). Pure: no requires and no Roblox globals, so Lune loads it by
-- path. Shared/Logic/Design4 is passed in as `D` wherever the contract maths is needed.
--
-- The screen is a node graph per branch: 6 rows, up to 3 columns, edges from each required node to the node that
-- needs it. All positions are in canvas design px; the view pans and zooms the canvas inside a clipped viewport.

local TreeModel = {}

------------------------------------------------------------------------ geometry
TreeModel.geo = {
	col = 108, -- centre to centre across
	row = 116, -- centre to centre down
	node = 72, -- touch target of a normal node
	cap = 92, -- capstones are bigger
	padX = 58,
	padTop = 54,
	padBottom = 70,
	edge = 10, -- connector thickness
}
TreeModel.zoom = { min = 0.55, max = 1.6, wheel = 0.12 }
TreeModel.DRAG_SLOP = 8 -- screen px a touch may wander and still count as a tap

export type Node = { id: string, branch: string, row: number, col: number, maxRank: number, cost: number, stat: string, perRank: number, requires: { string }, level: number, stage: number }
export type Edge = { from: string, to: string, x1: number, y1: number, x2: number, y2: number, length: number, angle: number }

function TreeModel.isCapstone(node: Node): boolean
	return node.maxRank == 1 and node.cost >= 5
end

function TreeModel.nodeSize(node: Node): number
	return if TreeModel.isCapstone(node) then TreeModel.geo.cap else TreeModel.geo.node
end

-- Centre of a node on the canvas.
function TreeModel.nodePos(node: Node): (number, number)
	local g = TreeModel.geo
	return g.padX + (node.col - 1) * g.col, g.padTop + (node.row - 1) * g.row
end

function TreeModel.branchNodes(tree: any, branch: string): { Node }
	local out: { Node } = {}
	for _, n in tree.nodes do
		if n.branch == branch then
			table.insert(out, n)
		end
	end
	table.sort(out, function(a, b)
		if a.row ~= b.row then
			return a.row < b.row
		end
		return a.col < b.col
	end)
	return out
end

function TreeModel.canvasSize(tree: any, branch: string): (number, number)
	local g = TreeModel.geo
	local rows, cols = 1, 1
	for _, n in tree.nodes do
		if n.branch == branch then
			rows = math.max(rows, n.row)
			cols = math.max(cols, n.col)
		end
	end
	return g.padX * 2 + (cols - 1) * g.col, g.padTop + (rows - 1) * g.row + g.padBottom
end

-- One edge per requirement, drawn from the required node down to the node that needs it.
function TreeModel.edges(tree: any, branch: string): { Edge }
	local byId: { [string]: Node } = {}
	for _, n in tree.nodes do
		byId[n.id] = n
	end
	local out: { Edge } = {}
	for _, n in TreeModel.branchNodes(tree, branch) do
		for _, req in n.requires do
			local r = byId[req]
			if r then
				local x1, y1 = TreeModel.nodePos(r)
				local x2, y2 = TreeModel.nodePos(n)
				local dx, dy = x2 - x1, y2 - y1
				table.insert(out, {
					from = r.id, to = n.id, x1 = x1, y1 = y1, x2 = x2, y2 = y2,
					length = math.sqrt(dx * dx + dy * dy), angle = math.deg(math.atan2(dy, dx)),
				})
			end
		end
	end
	return out
end

------------------------------------------------------------------------ node states
export type Ctx = {
	ranks: { [string]: number },
	level: number,
	highestStage: number,
	pointsLeft: number,
	featureOpen: boolean,
	pending: { [string]: boolean }, -- stats whose nodes are "Coming soon"
}
-- state: "maxed" | "owned" (has ranks, can take more) | "available" (can be learned now) | "noPoints" (everything
-- met but the points) | "locked" | "soon". `reason` says why a locked node is locked.
export type View = {
	id: string,
	rank: number,
	maxRank: number,
	cost: number,
	state: string,
	canBuy: boolean,
	reason: string?, -- "Requires" | "Level" | "Stage" | "Points" | "Feature" | "Soon"
	needs: { string }, -- required node ids still at rank 0
	capstone: boolean,
}

local function rankOf(ranks: { [string]: number }, node: Node): number
	local r = ranks[node.id]
	if type(r) ~= "number" or r ~= r then
		return 0
	end
	return math.clamp(math.floor(r), 0, node.maxRank)
end

function TreeModel.view(D: any, tree: any, node: Node, ctx: Ctx): View
	local rank = rankOf(ctx.ranks, node)
	local v: View = {
		id = node.id, rank = rank, maxRank = node.maxRank, cost = node.cost, state = "locked", canBuy = false,
		reason = nil, needs = {}, capstone = TreeModel.isCapstone(node),
	}
	for _, req in node.requires do
		local r = ctx.ranks[req]
		if type(r) ~= "number" or r < 1 then
			table.insert(v.needs, req)
		end
	end
	if ctx.pending[node.stat] then
		v.state, v.reason = "soon", "Soon"
		return v
	end
	if rank >= node.maxRank then
		v.state = "maxed"
		return v
	end
	local ok, why = D.canBuyNode(tree, ctx.ranks, node.id, ctx.level, ctx.highestStage, ctx.pointsLeft)
	if not ctx.featureOpen then
		ok, why = false, "Feature"
	end
	if ok then
		v.state, v.canBuy = (if rank > 0 then "owned" else "available"), true
		return v
	end
	v.reason = why
	if why == "Points" then
		v.state = if rank > 0 then "owned" else "noPoints"
	elseif rank > 0 then
		v.state = "owned" -- ranks bought before a gate moved keep showing as owned
	else
		v.state = "locked"
	end
	return v
end

function TreeModel.views(D: any, tree: any, branch: string, ctx: Ctx): { [string]: View }
	local out: { [string]: View } = {}
	for _, n in TreeModel.branchNodes(tree, branch) do
		out[n.id] = TreeModel.view(D, tree, n, ctx)
	end
	return out
end

-- An edge is lit once its upper node has a rank (the lower one can now be reached) and live when both have.
function TreeModel.edgeState(ranks: { [string]: number }, edge: Edge): (boolean, boolean)
	local a, b = ranks[edge.from], ranks[edge.to]
	local lit = type(a) == "number" and a >= 1
	return lit, lit and type(b) == "number" and b >= 1
end

-- The node to centre on when a branch opens: the first one that can be learned, else the first not maxed.
function TreeModel.focusNode(nodes: { Node }, views: { [string]: View }): Node?
	local fallback: Node? = nil
	for _, n in nodes do
		local v = views[n.id]
		if v and v.canBuy then
			return n
		end
		if v and v.state ~= "maxed" and fallback == nil then
			fallback = n
		end
	end
	return fallback or nodes[1]
end

-- How many nodes of the branch can be learned right now (the tab's dot).
function TreeModel.buyable(views: { [string]: View }): number
	local n = 0
	for _, v in views do
		if v.canBuy then
			n += 1
		end
	end
	return n
end

function TreeModel.branchSpent(tree: any, branch: string, ranks: { [string]: number }): (number, number)
	local spent, total = 0, 0
	for _, n in tree.nodes do
		if n.branch == branch then
			spent += rankOf(ranks, n) * n.cost
			total += n.maxRank * n.cost
		end
	end
	return spent, total
end

------------------------------------------------------------------------ values and tooltips
-- kind: "percent" | "hours" | "flag" (TreeCopy.stats[stat].kind). Whole percents drop the decimal.
function TreeModel.valueText(kind: string, value: number, onText: string?, offText: string?): string
	if kind == "flag" then
		return if value >= 1 then (onText or "On") else (offText or "Off")
	elseif kind == "hours" then
		local h = math.floor(value * 10 + 0.5) / 10
		return "+" .. (if h == math.floor(h) then string.format("%d", h) else string.format("%.1f", h)) .. "h"
	end
	local p = math.floor(value * 1000 + 0.5) / 10
	return "+" .. (if p == math.floor(p) then string.format("%d", p) else string.format("%.1f", p)) .. "%"
end

export type Tip = {
	stat: string,
	nodeNow: number, -- what this node gives at its current rank
	nodeNext: number?, -- at the next rank; nil when maxed
	totalNow: number, -- the whole tree's total for the stat
	totalNext: number?,
}
function TreeModel.tip(tree: any, ranks: { [string]: number }, node: Node): Tip
	local total = 0
	for _, n in tree.nodes do
		if n.stat == node.stat then
			total += n.perRank * rankOf(ranks, n)
		end
	end
	local rank = rankOf(ranks, node)
	local maxed = rank >= node.maxRank
	return {
		stat = node.stat,
		nodeNow = node.perRank * rank,
		nodeNext = if maxed then nil else node.perRank * (rank + 1),
		totalNow = total,
		totalNext = if maxed then nil else total + node.perRank,
	}
end

------------------------------------------------------------------------ pan and zoom
-- The zoom a branch opens at: the whole width in view, never tiny and never blown up.
function TreeModel.fitZoom(viewW: number, canvasW: number): number
	local z = TreeModel.zoom
	return math.clamp(viewW / math.max(1, canvasW), math.max(z.min, 0.7), 1.15)
end

-- Keeps the canvas on screen: centred on an axis where it is smaller than the view, else no gap at either end
-- (plus `slack` px of give so a drag has something to push against).
function TreeModel.clampPan(panX: number, panY: number, zoom: number, viewW: number, viewH: number, canvasW: number, canvasH: number, slack: number?): (number, number)
	local s = slack or 0
	local function axis(p: number, view: number, size: number): number
		if size <= view then
			return (view - size) / 2
		end
		return math.clamp(p, view - size - s, s)
	end
	return axis(panX, viewW, canvasW * zoom), axis(panY, viewH, canvasH * zoom)
end

-- Zoom about a point of the viewport (a pinch midpoint, the mouse): that point of the canvas stays under it.
function TreeModel.zoomAt(panX: number, panY: number, zoom: number, newZoom: number, focusX: number, focusY: number): (number, number, number)
	local z = TreeModel.zoom
	local nz = math.clamp(newZoom, z.min, z.max)
	local k = nz / math.max(zoom, 1e-6)
	return focusX - (focusX - panX) * k, focusY - (focusY - panY) * k, nz
end

-- Pan that puts a canvas point at the middle of the view (clamp it afterwards).
function TreeModel.centreOn(x: number, y: number, zoom: number, viewW: number, viewH: number): (number, number)
	return viewW / 2 - x * zoom, viewH / 2 - y * zoom
end

-- Where a flick ends: the release velocity (px per second) carried for a short glide.
function TreeModel.glide(panX: number, panY: number, vx: number, vy: number): (number, number)
	local k = 0.22
	local cap = 900
	return panX + math.clamp(vx, -cap, cap) * k, panY + math.clamp(vy, -cap, cap) * k
end

------------------------------------------------------------------------ respec
export type Respec = { cost: number, readyIn: number, can: boolean, reason: string? } -- reason: "Nothing" | "Wait" | "Coins"
function TreeModel.respec(tree: any, respecs: number, lastRespecAt: number, now: number, nextGateCoins: number, spent: number, coins: number): Respec
	local r = tree.respec
	local cost = 0
	if respecs >= r.freeCount then
		cost = math.max(r.minCoins, math.floor(r.gateFraction * math.max(0, nextGateCoins) + 0.5))
	end
	local readyIn = if lastRespecAt > 0 then math.max(0, lastRespecAt + r.cooldownSeconds - now) else 0
	if spent <= 0 then
		return { cost = cost, readyIn = readyIn, can = false, reason = "Nothing" }
	elseif readyIn > 0 then
		return { cost = cost, readyIn = readyIn, can = false, reason = "Wait" }
	elseif coins < cost then
		return { cost = cost, readyIn = 0, can = false, reason = "Coins" }
	end
	return { cost = cost, readyIn = 0, can = true, reason = nil }
end

------------------------------------------------------------------------ layout of the screen
export type Screen = {
	side: boolean, -- detail card beside the graph (wide windows) or as a sheet over its lower edge (narrow)
	stripH: number,
	graph: { x: number, y: number, w: number, h: number },
	detail: { x: number, y: number, w: number, h: number },
}
function TreeModel.screen(w: number, h: number, minTouch: number): Screen
	local stripH = math.max(44, math.min(56, minTouch))
	local top = stripH + 8
	local bodyH = math.max(120, h - top)
	if w >= 500 then
		local detailW = math.clamp(math.floor(w * 0.42), 220, 280)
		return {
			side = true, stripH = stripH,
			graph = { x = 0, y = top, w = w - detailW - 10, h = bodyH },
			detail = { x = w - detailW, y = top, w = detailW, h = bodyH },
		}
	end
	local sheetH = math.clamp(math.floor(bodyH * 0.44), 150, 190)
	return {
		side = false, stripH = stripH,
		graph = { x = 0, y = top, w = w, h = bodyH },
		detail = { x = 6, y = top + bodyH - sheetH - 6, w = w - 12, h = sheetH },
	}
end

return TreeModel
