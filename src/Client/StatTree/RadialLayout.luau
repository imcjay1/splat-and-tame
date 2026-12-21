--!strict
-- Pass 11 one-page skill tree: where every node sits. Pure (no Roblox globals), so Lune pins it.
--
-- One centre node (the player: points to spend) with the main branches radiating out of it, each in its own
-- slice of the circle sized by how many nodes it carries (its sprung branches included). A branch listed in
-- tree.springs grows out of a node of another branch: it takes the outer side of its parent's slice next to that
-- node, and its row 1 sits one ring further out than the node it springs from. Row n of a branch sits on ring n,
-- col 1..3 spreads across the slice. World units are pixels at zoom 1; (0, 0) is the centre node.
--
--   RadialLayout.build(tree, opts?) -> Layout

local RadialLayout = {}

export type Spot = { id: string, x: number, y: number, r: number, branch: string, depth: number, angle: number }
export type Edge = { from: string, to: string, x1: number, y1: number, x2: number, y2: number, length: number, rotation: number, spring: boolean }
export type Label = { branch: string, x: number, y: number, angle: number }
export type Layout = {
	centre: { x: number, y: number, r: number },
	nodes: { [string]: Spot },
	order: { string }, -- node ids, tree order
	edges: { Edge },
	labels: { [string]: Label }, -- one per branch, just inside its first ring
	bounds: { minX: number, minY: number, maxX: number, maxY: number },
	opts: Opts,
}
export type Opts = { centreR: number, nodeR: number, capR: number, ring0: number, ringStep: number, stretchX: number, stretchY: number, startAngle: number }

RadialLayout.DEFAULTS = {
	centreR = 58, -- the centre node
	nodeR = 36, -- a node (72 px across at zoom 1)
	capR = 46, -- a capstone
	ring0 = 250, -- radius of row 1 (room for the branch tags inside it)
	ringStep = 118, -- each further row
	stretchX = 1.18, -- landscape screens: the circle is drawn a little wide and a little short
	stretchY = 0.92,
	startAngle = -math.pi / 2, -- the first branch points straight up
} :: Opts

RadialLayout.TAG_W = 112
RadialLayout.TAG_H = 40

-- Main branches in drawing order round the circle (clockwise from the top). Sprung branches follow their parent.
RadialLayout.ORDER = { "Blaster", "Taming", "Companion", "Fortune" }

local function isCap(n: any): boolean
	return n.maxRank == 1 and n.cost >= 5
end

local function branchNodes(tree: any, branch: string): { any }
	local out = {}
	for _, n in tree.nodes do
		if n.branch == branch then
			table.insert(out, n)
		end
	end
	return out
end

-- Branches that spring off `branch` (tree.springs[child] is a node of `branch`).
local function children(tree: any, branch: string): { string }
	local out = {}
	local springs = tree.springs or {}
	for _, b in tree.branches do
		local from = springs[b]
		if type(from) == "string" then
			for _, n in tree.nodes do
				if n.id == from and n.branch == branch then
					table.insert(out, b)
				end
			end
		end
	end
	return out
end

-- Main branches: the ORDER above first, then any other branch that springs off nothing.
local function mains(tree: any): { string }
	local springs = tree.springs or {}
	local out = {}
	for _, b in RadialLayout.ORDER do
		if table.find(tree.branches, b) and springs[b] == nil then
			table.insert(out, b)
		end
	end
	for _, b in tree.branches do
		if springs[b] == nil and not table.find(out, b) then
			table.insert(out, b)
		end
	end
	return out
end

function RadialLayout.build(tree: any, optsIn: { [string]: number }?): Layout
	local o: any = table.clone(RadialLayout.DEFAULTS)
	if optsIn then
		for k, v in optsIn do
			o[k] = v
		end
	end
	local opts = o :: Opts
	local nodes: { [string]: Spot } = {}
	local labels: { [string]: Label } = {}
	local byId: { [string]: any } = {}
	for _, n in tree.nodes do
		byId[n.id] = n
	end

	local function place(n: any, depth: number, angle: number)
		local rad = opts.ring0 + (depth - 1) * opts.ringStep
		nodes[n.id] = {
			id = n.id, branch = n.branch, depth = depth, angle = angle,
			r = if isCap(n) then opts.capR else opts.nodeR,
			x = math.cos(angle) * rad * opts.stretchX, y = math.sin(angle) * rad * opts.stretchY,
		}
	end

	-- weights: a main branch counts its own nodes plus every node of the branches sprung off it
	local mainList = mains(tree)
	local weight: { [string]: number } = {}
	local total = 0
	for _, b in mainList do
		local w = #branchNodes(tree, b)
		for _, c in children(tree, b) do
			w += #branchNodes(tree, c)
		end
		weight[b] = w
		total += w
	end
	if total <= 0 then
		total = 1
	end

	local a0 = opts.startAngle - (2 * math.pi * weight[mainList[1]] / total) / 2
	for _, b in mainList do
		local own = branchNodes(tree, b)
		local kids = children(tree, b)
		local slice = 2 * math.pi * weight[b] / total
		local ownSlice = slice * #own / weight[b]
		-- own nodes: col 1..3 across the slice (col 1 on the side the sprung branches sit)
		local lane = ownSlice / 3
		for _, n in own do
			local col = math.clamp(n.col, 1, 3)
			place(n, n.row, a0 + slice - ownSlice + lane * (col - 0.5))
		end
		labels[b] = { branch = b, angle = a0 + slice - ownSlice / 2, x = 0, y = 0 }
		-- sprung branches take the rest of the slice, on the col 1 side, rings continuing past their parent node
		local kidA = a0
		for _, c in kids do
			local cn = branchNodes(tree, c)
			local cSlice = slice * #cn / weight[b]
			local cLane = cSlice / 3
			local parent = nodes[tree.springs[c]]
			local base = if parent then parent.depth else 1
			for _, n in cn do
				local col = math.clamp(n.col, 1, 3)
				-- col 3 sits nearest the parent branch, col 1 furthest round
				place(n, base + n.row, kidA + cLane * (3 - col + 0.5))
			end
			labels[c] = { branch = c, angle = kidA + cSlice / 2, x = 0, y = 0 }
			kidA += cSlice
		end
		a0 += slice
	end

	-- a branch tag sits just inside its first ring, pulled in by its own half width along the ray so the wide tag
	-- never touches the row 1 node (tags are 112 x 40, RadialView draws them)
	for _, l in labels do
		local springs = tree.springs or {}
		local depth = 1
		if springs[l.branch] then
			local p = nodes[springs[l.branch]]
			depth = (if p then p.depth else 0) + 1
		end
		local rad = opts.ring0 + (depth - 1) * opts.ringStep
		local cx, cy = math.cos(l.angle), math.sin(l.angle)
		local px, py = cx * rad * opts.stretchX, cy * rad * opts.stretchY
		local len = math.sqrt(px * px + py * py)
		local ux, uy = px / len, py / len
		local half = RadialLayout.TAG_W / 2 * math.abs(ux) + RadialLayout.TAG_H / 2 * math.abs(uy)
		local back = opts.nodeR + 12 + half
		l.x, l.y = px - ux * back, py - uy * back
	end

	-- edges: centre to every main row 1, then every requirement (a spring link is flagged)
	local edges: { Edge } = {}
	local function edge(fromId: string, x1: number, y1: number, toId: string, spring: boolean)
		local b = nodes[toId]
		local dx, dy = b.x - x1, b.y - y1
		table.insert(edges, {
			from = fromId, to = toId, x1 = x1, y1 = y1, x2 = b.x, y2 = b.y,
			length = math.sqrt(dx * dx + dy * dy), rotation = math.deg(math.atan2(dy, dx)), spring = spring,
		})
	end
	local order: { string } = {}
	for _, n in tree.nodes do
		table.insert(order, n.id)
		if #n.requires == 0 then
			edge("", 0, 0, n.id, false)
		end
		for _, req in n.requires do
			local a = nodes[req]
			if a then
				edge(req, a.x, a.y, n.id, byId[req].branch ~= n.branch)
			end
		end
	end

	local minX, minY, maxX, maxY = -opts.centreR, -opts.centreR, opts.centreR, opts.centreR
	for _, s in nodes do
		minX, maxX = math.min(minX, s.x - s.r), math.max(maxX, s.x + s.r)
		minY, maxY = math.min(minY, s.y - s.r), math.max(maxY, s.y + s.r)
	end
	return {
		centre = { x = 0, y = 0, r = opts.centreR }, nodes = nodes, order = order, edges = edges, labels = labels,
		bounds = { minX = minX, minY = minY, maxX = maxX, maxY = maxY }, opts = opts,
	}
end

-- Smallest gap between the drawn edges of any two nodes (the centre included), and the pair.
function RadialLayout.minGap(layout: Layout): (number, string, string)
	local list: { Spot } = {}
	for _, s in layout.nodes do
		table.insert(list, s)
	end
	table.insert(list, { id = "centre", x = 0, y = 0, r = layout.centre.r, branch = "", depth = 0, angle = 0 })
	local best, a, b = math.huge, "", ""
	for i = 1, #list do
		for j = i + 1, #list do
			local p, q = list[i], list[j]
			local d = math.sqrt((p.x - q.x) ^ 2 + (p.y - q.y) ^ 2) - p.r - q.r
			if d < best then
				best, a, b = d, p.id, q.id
			end
		end
	end
	return best, a, b
end

-- Distance from point (px, py) to segment (x1, y1)-(x2, y2).
function RadialLayout.segmentDistance(px: number, py: number, x1: number, y1: number, x2: number, y2: number): number
	local dx, dy = x2 - x1, y2 - y1
	local len2 = dx * dx + dy * dy
	local u = if len2 > 0 then math.clamp(((px - x1) * dx + (py - y1) * dy) / len2, 0, 1) else 0
	local cx, cy = x1 + u * dx, y1 + u * dy
	return math.sqrt((px - cx) ^ 2 + (py - cy) ^ 2)
end

return RadialLayout
