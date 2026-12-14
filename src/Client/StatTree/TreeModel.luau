--!strict
-- The stat tree screen's rules and geometry (pass 4 rules, pass 7 "Paintbox" layout). Pure: no requires and no
-- Roblox globals, so Lune loads it by path. Shared/Logic/Design4 is passed in as `D` and UI/Theme7 as `T7` wherever
-- the contract maths or the brand tokens are needed.
--
-- Pass 7 (docs/ui_brand.md section 9): a branch reads left to right. Config `row` 1 to 6 is the tier (a column) and
-- `col` 1 to 3 is the lane (a row), so all nine nodes are on the board at once: nothing pans and nothing zooms.
-- Everything here is in design px inside the panel's content area.

local TreeModel = {}

export type Node = { id: string, branch: string, row: number, col: number, maxRank: number, cost: number, stat: string, perRank: number, requires: { string }, level: number, stage: number }
export type Edge = { from: string, to: string }
export type Rect = { x: number, y: number, w: number, h: number }

TreeModel.TIERS = 6
TreeModel.LANES = 3

function TreeModel.isCapstone(node: Node): boolean
	return node.maxRank == 1 and node.cost >= 5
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

------------------------------------------------------------------------ layout of the screen (pass 7)
local function pick(value: any, form: string): number
	if type(value) == "table" then
		return value[if form == "tablet" then 2 elseif form == "desktop" then 3 else 1]
	end
	return value
end

-- mode: "rail" (phone landscape: branch tiles down the left edge, board, detail card on the right),
-- "row" (tablet and PC: branch tabs above the board, detail card on the right with Reset under it) or
-- "stack" (a narrow portrait window: tabs, board, then the detail card as a sheet along the bottom).
export type Screen7 = {
	mode: string,
	gap: number,
	tabs: { Rect }, -- one per branch, in Config.StatTree.branches order
	tabHit: number, -- rail: px above and below each tile that still take the tap, so a tile kept short for its gaps is a full touch target
	tabRow: TabRow7?, -- "row" mode with names given: how each tab is drawn (text size, icon, name width)
	reset: Rect,
	board: Rect,
	detail: Rect,
}
TreeModel.screen7Config = {
	-- The brand book drew a 62 px rail, which cut "Companion" short (QA N10): the rail is as wide as the longest
	-- branch name at the smallest readable text (TreeModel.railWidth), never under railW.
	resetSmall = 44,
	railW = 62, railTile = 48, resetH = 40, railText = 12, railPad = 3,
	detail = { phone = { 168, 206 }, wide = { 200, 256 } }, -- the card gives way before the board does
	stackBelow = 520, -- narrower than this and the card cannot sit beside the board
	stackTabs = 52, stackDetail = { 150, 190 },
}

-- The branch tab row on tablet and PC: every tab is as wide as its own icon, full name and count chip, laid left to
-- right from the board's left edge. The name is never cut short: the text steps down a size until the whole row
-- fits the board with `clear` px to spare, so a hovered or pressed tab cannot reach the detail card beside it.
-- Widths come from an average glyph width (the row is laid out before any text exists to measure), kept generous.
-- `spent` (points spent per branch) decides who gets a chip: only a branch with points in it (polish pass 8: an
-- untouched branch's tab is its icon and name and nothing else). Without `spent` every tab keeps room for one.
export type TabRow7 = { text: number, icon: number, count: number, -- count 0: no chip, the row is too tight for one
	chips: { number }, -- the chip's width on each tab: `count`, or 0 for a branch with nothing spent
	 pad: number, inner: number, nameW: { number }, widths: { number }, total: number }
TreeModel.tabRow7Config = { glyph = 0.62, maxText = 18, minText = 11, count = 22, pad = 8, inner = 5, clear = 8 }
function TreeModel.tabRow7(names: { string }, available: number, tabsH: number, gap: number, spent: { number }?): TabRow7
	local cfg = TreeModel.tabRow7Config
	local n = math.max(1, #names)
	local room = available - cfg.clear - (n - 1) * gap
	local icon = math.max(16, tabsH - 22)
	local out: TabRow7 = { text = cfg.minText, icon = icon, count = cfg.count, chips = {}, pad = cfg.pad, inner = cfg.inner, nameW = {}, widths = {}, total = 0 }
	local function build(text: number, ic: number, pad: number, count: number): number
		local sum = 0
		for i, name in names do
			local nameW = math.ceil(#name * text * cfg.glyph) + 2
			out.nameW[i] = nameW
			local chip = if spent and (spent[i] or 0) <= 0 then 0 else count
			out.chips[i] = chip
			out.widths[i] = pad + ic + cfg.inner + nameW + (if chip > 0 then cfg.inner + chip else 0) + pad
			sum += out.widths[i]
		end
		out.text, out.icon, out.pad, out.count = text, ic, pad, count
		return sum
	end
	local sum = 0
	for text = cfg.maxText, cfg.minText, -1 do
		-- a readable name matters more than a big icon: the icon and padding step down before the text does
		sum = build(text, icon, cfg.pad, cfg.count)
		if sum > room then
			sum = build(text, math.min(icon, 22), 6, cfg.count)
		end
		if sum <= room then
			break
		end
	end
	if sum > room then
		-- a narrow board (a tablet held upright): the count chip goes, then the icon and padding shrink; the name
		-- is the last thing to give
		for text = cfg.maxText - 4, cfg.minText, -1 do
			sum = build(text, 16, 5, 0)
			if sum > room then
				sum = build(text, 14, 4, 0) -- the gaps between tabs are fixed, so the icon gives a little more
			end
			if sum <= room then
				break
			end
		end
	end
	out.total = sum + (n - 1) * gap
	return out
end

-- Width of the phone rail: room for the longest name on one line at railText px, with the same generous glyph
-- width the tab row uses.
function TreeModel.railWidth(names: { string }?): number
	local cfg = TreeModel.screen7Config
	local longest = 0
	for _, name in names or {} do
		longest = math.max(longest, #name)
	end
	local need = math.ceil(longest * cfg.railText * TreeModel.tabRow7Config.glyph) + 2 * cfg.railPad + 2
	return math.max(cfg.railW, math.ceil(need / 2) * 2)
end

function TreeModel.screen7(T7: any, w: number, h: number, form: string, branchCount: number, tabNames: { string }?, tabSpent: { number }?): Screen7
	local cfg = TreeModel.screen7Config
	local node: number = pick(T7.component.treeNode.size, form)
	local n = math.max(1, branchCount)
	local tabs: { Rect } = {}
	-- Gaps are between DRAWN edges (Theme7.spacing.panel): every block here draws a 3 px ink outline outside its
	-- rect, so 8 px between two tabs or two rail tiles is 14 px between their rects. When space is short the tiles,
	-- icons and labels give way; the gaps never do.
	local sibling: number = T7.spacing.panel.sibling + 2 * T7.outline.normal
	if w < cfg.stackBelow then
		local gap = sibling
		local resetW = cfg.railTile
		local tw = math.floor((w - resetW - n * gap) / n)
		for i = 1, n do
			tabs[i] = { x = (i - 1) * (tw + gap), y = 0, w = tw, h = cfg.stackTabs }
		end
		local detailH = math.clamp(math.floor(h * 0.36), cfg.stackDetail[1], cfg.stackDetail[2])
		local top = cfg.stackTabs + gap
		return {
			mode = "stack", gap = gap, tabs = tabs, tabHit = 0,
			reset = { x = w - resetW, y = 0, w = resetW, h = cfg.stackTabs },
			board = { x = 0, y = top, w = w, h = math.max(120, h - top - gap - detailH) },
			detail = { x = 0, y = h - detailH, w = w, h = detailH },
		}
	elseif form == "phone" then
		local gap = sibling
		local railW = TreeModel.railWidth(tabNames)
		-- four tiles fill the rail, 8 px apart on their drawn edges; Reset is a small button in the board's lower
		-- left corner, a cell no branch uses (tier 1 holds one skill, in the middle lane). On a 390 px screen that
		-- leaves a tile a little under a touch target, so each takes taps a few px into the gap above and below it.
		local tileH = math.floor((h - (n - 1) * sibling) / n)
		for i = 1, n do
			tabs[i] = { x = 0, y = (i - 1) * (tileH + sibling), w = railW, h = tileH }
		end
		local tabHit = math.clamp(math.ceil((cfg.railTile - tileH) / 2), 0, math.floor(sibling / 2) - 1)
		local boardMin = TreeModel.TIERS * (node + 8) + 16
		local detailW = math.clamp(w - railW - 2 * gap - boardMin, cfg.detail.phone[1], cfg.detail.phone[2])
		local boardX, boardW = railW + gap, w - railW - 2 * gap - detailW
		local resetW = math.floor(math.min(60, boardW / TreeModel.TIERS - 12))
		return {
			mode = "rail", gap = gap, tabs = tabs, tabHit = tabHit,
			reset = { x = boardX + 6, y = h - cfg.resetH - 6, w = resetW, h = cfg.resetH },
			board = { x = boardX, y = 0, w = boardW, h = h },
			detail = { x = w - detailW, y = 0, w = detailW, h = h },
		}
	end
	local gap = T7.spacing.panel.card + 2 * T7.outline.normal -- 12 px between drawn blocks
	local tabsH: number = pick(T7.component.panel.tabs.height, form)
	-- Reset is a quiet small button under the card (polish pass 8 A4: 44 px with its edge), not a full slab
	local btnH: number = math.max(TreeModel.screen7Config.resetSmall, pick(T7.component.button.height.small, form))
	local boardMin = TreeModel.TIERS * (node + 12) + 24
	local detailW = math.clamp(w - gap - boardMin, cfg.detail.wide[1], cfg.detail.wide[2])
	local boardW = w - gap - detailW
	local tabGap = sibling
	local row: TabRow7? = nil
	if tabNames and #tabNames == n then
		-- sized to their content, inside the board's width, never under the detail card
		local r = TreeModel.tabRow7(tabNames, boardW, tabsH, tabGap, tabSpent)
		local x = 0
		for i = 1, n do
			tabs[i] = { x = x, y = 0, w = r.widths[i], h = tabsH }
			x += r.widths[i] + tabGap
		end
		row = r
	else
		local tw = math.floor((boardW - (n - 1) * tabGap) / n)
		for i = 1, n do
			tabs[i] = { x = (i - 1) * (tw + tabGap), y = 0, w = tw, h = tabsH }
		end
	end
	return {
		mode = "row", gap = gap, tabs = tabs, tabRow = row, tabHit = 0,
		reset = { x = w - detailW, y = h - btnH, w = detailW, h = btnH },
		board = { x = 0, y = tabsH + gap, w = boardW, h = h - tabsH - gap },
		detail = { x = w - detailW, y = 0, w = detailW, h = h - btnH - gap },
	}
end

------------------------------------------------------------------------ the board: tiers across, lanes down
-- x and y are the centre of the node's block on the board; size is its square (face plus block edge).
export type Place = { x: number, y: number, size: number, tier: number, lane: number, capstone: boolean }
export type Board7 = {
	w: number, h: number,
	ruler: number, -- height of the tier ruler along the top
	padX: number,
	pitch: number, -- tier to tier, centre to centre
	lanePitch: number,
	under: number, -- room kept under every node for its rank pips or the lower half of its lock chip
	chipH: number,
	node: number, cap: number,
	cell: { w: number, h: number }, -- the tap area around a node: never smaller than the node itself
	connector: { width: number, outline: number },
	pip: { size: number, gap: number },
	columns: { number }, -- centre x of each tier
	nodes: { [string]: Place },
}

function TreeModel.board7(T7: any, tree: any, branch: string, w: number, h: number, form: string): Board7
	local tn = T7.component.treeNode
	local phone = form == "phone"
	local ruler = if phone then 16 else 24
	local padX = if phone then 8 else 12
	local chipH = if phone then 18 elseif form == "tablet" then 22 else 24
	-- under a block: its rank pips, or the lock chip, which sits half over the block's lower edge (as in the mock)
	local under = math.max(tn.pips.size + 8, chipH / 2 + 4)
	local bottomPad = if phone then 2 else 8
	local areaH = math.max(60, h - ruler - bottomPad)
	local lanePitch = areaH / TreeModel.LANES
	local pitch = (w - 2 * padX) / TreeModel.TIERS
	local node = math.floor(math.min(pick(tn.size, form), pitch - 8, lanePitch - under - 2))
	node = math.max(24, node)
	-- the capstone may spill out of its own column (its only neighbour in the lane is the tier 5 node) but never
	-- off the board and never into that neighbour
	local cap = math.floor(math.min(pick(tn.capstone, form), 2 * pitch - node - 16, pitch + 2 * padX - 4, areaH - under - 24))
	cap = math.max(node, cap)
	local columns: { number } = {}
	for tier = 1, TreeModel.TIERS do
		columns[tier] = math.floor(padX + (tier - 0.5) * pitch + 0.5)
	end
	local places: { [string]: Place } = {}
	for _, n in tree.nodes do
		if n.branch == branch then
			local capstone = TreeModel.isCapstone(n)
			local tier = math.clamp(n.row, 1, TreeModel.TIERS)
			local lane = math.clamp(n.col, 1, TreeModel.LANES)
			places[n.id] = {
				x = columns[tier], y = math.floor(ruler + (lane - 0.5) * lanePitch - under / 2 + 0.5),
				size = if capstone then cap else node, tier = tier, lane = lane, capstone = capstone,
			}
		end
	end
	local thin = phone or node < 56
	return {
		w = w, h = h, ruler = ruler, padX = padX, pitch = pitch, lanePitch = lanePitch, under = under, chipH = chipH,
		node = node, cap = cap,
		cell = { w = math.floor(pitch), h = math.floor(lanePitch) },
		connector = { width = if thin then 6 else tn.connector.width, outline = if thin then 2 else tn.connector.outline },
		pip = { size = tn.pips.size, gap = tn.pips.gap },
		columns = columns, nodes = places,
	}
end

-- One connector per requirement, as a right-angled polyline from the required node's centre to the centre of the
-- node that needs it (the blocks are drawn over the ends). Never diagonal: the world is voxels.
--   same lane                  straight across
--   the next tier, other lane  across to halfway, along the gap between the columns, across again
--   two tiers on, other lane   along its own lane, then straight up or down into the node (how lane 1 and lane 3
--                              reach the capstone: from above or below, never through the tier 5 node)
export type Connector = { from: string, to: string, points: { { number } }, length: number }
function TreeModel.connectors7(tree: any, branch: string, board: Board7): { Connector }
	local out: { Connector } = {}
	for _, n in TreeModel.branchNodes(tree, branch) do
		local b = board.nodes[n.id]
		for _, req in n.requires do
			local a = board.nodes[req]
			if a and b then
				local points: { { number } }
				if a.y == b.y then
					points = { { a.x, a.y }, { b.x, b.y } }
				elseif math.abs(b.tier - a.tier) >= 2 then
					points = { { a.x, a.y }, { b.x, a.y }, { b.x, b.y } }
				else
					local mx = math.floor((a.x + b.x) / 2 + 0.5)
					points = { { a.x, a.y }, { mx, a.y }, { mx, b.y }, { b.x, b.y } }
				end
				local length = 0
				for i = 2, #points do
					length += math.abs(points[i][1] - points[i - 1][1]) + math.abs(points[i][2] - points[i - 1][2])
				end
				table.insert(out, { from = req, to = n.id, points = points, length = length })
			end
		end
	end
	return out
end

-- When each leg of a polyline starts and how long it takes when the whole line is painted in `seconds` at a steady
-- pace: the fill runs from the required node to the node just bought, one leg after another.
function TreeModel.legTimes(points: { { number } }, seconds: number): { { delay: number, dur: number } }
	local lens: { number } = {}
	local total = 0
	for i = 2, #points do
		local l = math.abs(points[i][1] - points[i - 1][1]) + math.abs(points[i][2] - points[i - 1][2])
		lens[i - 1] = l
		total += l
	end
	local out: { { delay: number, dur: number } } = {}
	local at = 0
	for i, l in lens do
		local dur = if total > 0 then seconds * l / total else 0
		out[i] = { delay = at, dur = dur }
		at += dur
	end
	return out
end

-- The short gate under a locked node. Stage gates (capstones) win over level gates; a node whose only missing
-- piece is the skill before it names that skill's tier. nil when nothing is missing but points.
-- "Needs": the skill before it has no rank yet; `id` names that skill and `value` is its tier. The chip shows an
-- arrow back along the path (never "Tier N": polish pass 8) and the detail card says "Needs Heavy Paint".
export type Gate = { kind: string, value: number, id: string? } -- kind: "Stage" | "Level" | "Needs" | "Feature"
function TreeModel.gate(tree: any, node: Node, ranks: { [string]: number }, level: number, highestStage: number, featureOpen: boolean, unlockLevel: number?): Gate?
	if not featureOpen then
		return { kind = "Feature", value = unlockLevel or 0 }
	elseif node.stage > 0 and highestStage < node.stage then
		return { kind = "Stage", value = node.stage }
	elseif node.level > 0 and level < node.level then
		return { kind = "Level", value = node.level }
	end
	for _, req in node.requires do
		local r = ranks[req]
		if type(r) ~= "number" or r < 1 then
			for _, other in tree.nodes do
				if other.id == req then
					return { kind = "Needs", value = other.row, id = req }
				end
			end
		end
	end
	return nil
end

-- How a node is drawn (brand book section 9): "maxed" | "owned" | "available" (can buy now) | "ready" (everything
-- met but the points) | "locked".
function TreeModel.look(v: any): string
	if v.state == "maxed" then
		return "maxed"
	elseif v.rank > 0 then
		return "owned"
	elseif v.canBuy then
		return "available"
	elseif v.state == "noPoints" then
		return "ready"
	end
	return "locked"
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
	nodeMax: number, -- what this node gives at its top rank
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
		nodeMax = node.perRank * node.maxRank,
	}
end

-- The detail card's stat row: "Paint damage   0% -> +4%". The values take the width they need and the stat's name
-- gets the rest, whole: on one line at the biggest size that fits, else on two lines at a smaller size, broken
-- between words here (never by the engine, which clipped "Paint damage" to "Paint" on phones: QA round 3).
-- Widths use an average glyph width, kept generous, because the card is laid out before any text can be measured.
TreeModel.statRow7Config = { glyph = 0.58, valueGlyph = 0.62, line = 1.2, minSize = 11, twoLineMax = 12, arrow = 12, gap = 4 }

function TreeModel.valuesWidth7(from: string?, to: string, nowSize: number, nextSize: number, colW: number): number
	local cfg = TreeModel.statRow7Config
	local w = #to * nextSize * cfg.valueGlyph + cfg.arrow + cfg.gap
	if from then
		w += #from * nowSize * cfg.valueGlyph + cfg.gap
	end
	return math.min(math.ceil(w) + 4, math.floor(colW * 0.6))
end

export type StatLabel7 = { size: number, lines: { string }, height: number, fits: boolean }
function TreeModel.statLabel7(label: string, boxW: number, maxSize: number): StatLabel7
	local cfg = TreeModel.statRow7Config
	local function width(text: string, size: number): number
		return #text * size * cfg.glyph
	end
	for size = maxSize, cfg.minSize, -1 do
		if width(label, size) <= boxW then
			return { size = size, lines = { label }, height = math.ceil(size * cfg.line), fits = true }
		end
	end
	local words: { string } = string.split(label, " ")
	local best: StatLabel7? = nil
	for size = math.min(maxSize, cfg.twoLineMax), cfg.minSize, -1 do
		-- the most even break between two words
		local pick: { string }? = nil
		local pickW = math.huge
		for cut = 1, #words - 1 do
			local a = table.concat(words, " ", 1, cut)
			local b = table.concat(words, " ", cut + 1, #words)
			local widest = math.max(width(a, size), width(b, size))
			if widest < pickW then
				pick, pickW = { a, b }, widest
			end
		end
		if pick then
			best = { size = size, lines = pick, height = math.ceil(2 * size * cfg.line), fits = pickW <= boxW }
			if pickW <= boxW then
				return best :: StatLabel7
			end
		end
	end
	-- one long word, or still too wide at the smallest size: smallest text, shown whole rather than cut
	return best or { size = cfg.minSize, lines = { label }, height = math.ceil(cfg.minSize * cfg.line), fits = false }
end

-- The whole stat row for a column of colW: the values at their usual sizes if the name then fits beside them;
-- otherwise the values step down (never under 12 and 14 px) to give the name room. The name always wins.
export type StatRow7 = { valuesW: number, nowSize: number, nextSize: number, label: StatLabel7 }
function TreeModel.statRow7(label: string, from: string?, to: string, colW: number, nowSize: number, nextSize: number, labelSize: number?): StatRow7
	local out: StatRow7? = nil
	for _, step in { { 0, 0 }, { 1, 2 }, { 2, 2 }, { 2, 4 } } do
		local ns, xs = math.max(12, nowSize - step[1]), math.max(14, nextSize - step[2])
		local valuesW = TreeModel.valuesWidth7(from, to, ns, xs, colW)
		local fit = TreeModel.statLabel7(label, colW - valuesW - 4, labelSize or nowSize)
		out = { valuesW = valuesW, nowSize = ns, nextSize = xs, label = fit }
		if fit.fits then
			break
		end
	end
	return out :: StatRow7
end

-- A stat's value with no gain yet reads "0%", not "+0%" (the detail card's "now" column).
function TreeModel.nowText(kind: string, value: number, onText: string?, offText: string?): string
	if kind ~= "flag" and value == 0 then
		return if kind == "hours" then "0h" else "0%"
	end
	return TreeModel.valueText(kind, value, onText, offText)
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

return TreeModel
