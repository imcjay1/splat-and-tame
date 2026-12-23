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

-- The card beside a node (23 Dec: "when hovering over an item in the skill tree it should show next upgrade and cost").
-- x, y the node's middle and r its radius on screen; the card stands to the right of it, or to the left near the right
-- edge, or over or under it when neither side has room, and never leaves the screen or covers the node itself.
function RadialModel.cardAt(x: number, y: number, r: number, w: number, h: number, cw: number, ch: number): Rect
	local pad, gap = 10, 14
	local cy = math.clamp(y - ch / 2, pad, math.max(pad, h - pad - ch))
	if x + r + gap + cw <= w - pad then
		return { x = math.floor(x + r + gap), y = math.floor(cy), w = cw, h = ch }
	elseif x - r - gap - cw >= pad then
		return { x = math.floor(x - r - gap - cw), y = math.floor(cy), w = cw, h = ch }
	end
	local cx = math.clamp(x - cw / 2, pad, math.max(pad, w - pad - cw))
	local over = y - r - gap - ch
	return { x = math.floor(cx), y = math.floor(if over >= pad then over else math.min(y + r + 30, h - pad - ch)), w = cw, h = ch }
end

-- The card's last line, from the node's view and gate: what it costs, or what is in the way.
--   kind   "buy" (enough points) | "short" (needs more points) | "locked" | "max" | "soon"
export type Foot = { kind: string, copy: string, params: { [string]: any } }
function RadialModel.foot(view: any, gate: any, points: number, touch: boolean): Foot
	if view.state == "maxed" then
		return { kind = "max", copy = "cardMax", params = {} }
	elseif view.state == "soon" then
		return { kind = "soon", copy = "soon", params = {} }
	elseif view.canBuy then
		return { kind = "buy", copy = if touch then "cardTap" else "cardClick", params = {} }
	elseif gate then
		local copy = if gate.kind == "Stage" then "cardStage" elseif gate.kind == "Needs" then "cardNeeds" else "cardLevel"
		return { kind = "locked", copy = copy, params = { what = gate.value, id = gate.id } }
	end
	local more = math.max(1, view.cost - points)
	return { kind = "short", copy = if more == 1 then "cardShortOne" else "cardShort", params = { n = more } }
end

-- Where the camera starts: a little zoomed out on a phone so a whole branch fits, closer on bigger screens.
function RadialModel.startZoom(w: number, h: number): number
	return if h < 500 then 0.62 elseif h < 800 then 0.78 else 0.9
end

-- Where "home" looks: on a phone the first skill straight above the centre sat behind the points plate, so look higher.
function RadialModel.homeY(h: number): number
	return if h < 500 then -80 else -30
end

-- 22 Dec, the first look: with nothing bought yet the board shows only the starter nodes that can be taken (up to four,
-- one per branch), big, with no zoom buttons. The other ~35 nodes come in after the first buy, when they mean something.
-- Returns nil once any rank is owned, or when no starter is open (then the full board says why).
function RadialModel.firstLook(nodes: { any }, ranks: { [string]: number }, looks: { [string]: string }): { [string]: boolean }?
	for _, r in ranks do
		if type(r) == "number" and r >= 1 then
			return nil
		end
	end
	local out: { [string]: boolean } = {}
	local any = false
	for _, n in nodes do
		local look = looks[n.id]
		if #n.requires == 0 and (look == "buy" or look == "wait") then
			out[n.id] = true
			any = true
		end
	end
	return if any then out else nil
end

-- The camera that fits those starters and the centre between the points plate and the info chip.
function RadialModel.firstCam(layout: any, shown: { [string]: boolean }, w: number, h: number): { x: number, y: number, zoom: number }
	local x1, y1, x2, y2 = -layout.centre.r, -layout.centre.r, layout.centre.r, layout.centre.r
	for id in shown do
		local s = layout.nodes[id]
		x1, x2 = math.min(x1, s.x - s.r), math.max(x2, s.x + s.r)
		y1, y2 = math.min(y1, s.y - s.r), math.max(y2, s.y + s.r)
	end
	local c = RadialModel.chrome(w, h, 0)
	local top, bottom = c.points.y + c.points.h + 18, c.chip.y - 14
	local side = c.touch + 40
	local zoom = math.min((bottom - top) / (y2 - y1), (w - side * 2) / (x2 - x1), 1.25)
	-- the box centre lands midway between the two bars, not mid-screen
	return { x = (x1 + x2) / 2, y = (y1 + y2) / 2 - ((top + bottom) / 2 - h / 2) / zoom, zoom = zoom }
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
