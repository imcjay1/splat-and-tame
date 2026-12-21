--!strict
-- Pass 11 one-page skill tree: the pure decisions behind RadialView (how a node looks, what a locked node's badge
-- says, where the screen chrome sits, which lines light up after a buy). No Roblox globals, so Lune pins it.

local RadialModel = {}

export type Rect = { x: number, y: number, w: number, h: number }
export type Chrome = { points: Rect, close: Rect, zoomIn: Rect, zoomOut: Rect, home: Rect, chip: Rect, touch: number }

-- TreeModel.view state -> look: "full" (owned or maxed: branch colour), "buy" (can buy now: bright ring, breathing,
-- cost badge), "wait" (everything met but the points: ring, no breathing), "locked" (grey, lock badge), "soon".
function RadialModel.look(state: string): string
	if state == "maxed" or state == "owned" then
		return "full"
	elseif state == "available" then
		return "buy"
	elseif state == "noPoints" then
		return "wait"
	elseif state == "soon" then
		return "soon"
	end
	return "locked"
end

-- A locked node's badge: an icon and at most a number (a 7-year-old reads "lock 8" as "level 8"). gate is
-- TreeModel.gate's result; Needs draws nothing extra because the dark line already points at what is missing.
function RadialModel.badge(gate: any, cost: number, look: string): { icon: string, text: string }?
	if look == "buy" or look == "wait" then
		return { icon = "skillpoint", text = tostring(cost) }
	elseif look ~= "locked" or gate == nil then
		return nil
	elseif gate.kind == "Level" or gate.kind == "Feature" then
		return { icon = "level_up", text = tostring(gate.value) }
	elseif gate.kind == "Stage" then
		return { icon = "island", text = tostring(gate.value) }
	end
	return { icon = "lock", text = "" }
end

-- The screen around the tree: points top middle, close top right, zoom out / home / zoom in down the right edge,
-- the info chip bottom middle. `safe` is the device's side inset (a notch). Touch targets never under 44.
function RadialModel.chrome(w: number, h: number, safe: number?): Chrome
	local s = safe or 0
	local phone = h < 500
	local touch = if phone then 48 else 52
	local pad = if phone then 10 else 16
	local pointsW = if phone then 132 else 160
	local close = { x = w - s - pad - touch, y = pad, w = touch, h = touch }
	local points = { x = math.floor((w - pointsW) / 2), y = pad, w = pointsW, h = touch }
	local colX = w - s - pad - touch
	local bottom = h - pad
	local zoomIn = { x = colX, y = bottom - touch * 3 - 8 * 2, w = touch, h = touch }
	local home = { x = colX, y = bottom - touch * 2 - 8, w = touch, h = touch }
	local zoomOut = { x = colX, y = bottom - touch, w = touch, h = touch }
	local chipH = if phone then 64 else 76
	local chipW = math.min(if phone then 430 else 520, w - 2 * (s + pad + touch + 12))
	local chip = { x = math.floor((w - chipW) / 2), y = bottom - chipH, w = chipW, h = chipH }
	return { points = points, close = close, zoomIn = zoomIn, zoomOut = zoomOut, home = home, chip = chip, touch = touch }
end

-- Where the camera starts: a little zoomed out on a phone so a whole branch fits, closer on bigger screens.
function RadialModel.startZoom(w: number, h: number): number
	return if h < 500 then 0.62 elseif h < 800 then 0.78 else 0.9
end

-- Edges that went from dark to lit between two rank tables (a buy lights the lines out of the node bought).
-- An edge is lit when the node it starts at has a rank; centre edges ("" start) are always lit.
function RadialModel.lit(ranks: { [string]: number }, fromId: string): boolean
	if fromId == "" then
		return true
	end
	local r = ranks[fromId]
	return type(r) == "number" and r >= 1
end

function RadialModel.newlyLit(before: { [string]: number }, after: { [string]: number }, edges: { any }): { number }
	local out: { number } = {}
	for i, e in edges do
		if not RadialModel.lit(before, e.from) and RadialModel.lit(after, e.from) then
			table.insert(out, i)
		end
	end
	return out
end

-- A buy that put the first rank into a branch (or a sprung branch) plays the bigger branch sound.
function RadialModel.firstInBranch(tree: any, before: { [string]: number }, nodeId: string): boolean
	local branch: string? = nil
	for _, n in tree.nodes do
		if n.id == nodeId then
			branch = n.branch
		end
	end
	for _, n in tree.nodes do
		if n.branch == branch and type(before[n.id]) == "number" and before[n.id] >= 1 then
			return false
		end
	end
	return branch ~= nil
end

-- The node the camera opens on: the first one that can be bought (in tree order), else the centre.
function RadialModel.focus(order: { string }, views: { [string]: any }): string?
	for _, id in order do
		local v = views[id]
		if v and v.canBuy then
			return id
		end
	end
	return nil
end

return RadialModel
