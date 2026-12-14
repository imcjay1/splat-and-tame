--!strict
-- Travel map geometry and node looks (polish pass 8 #13, mock ui8_mock_map). Pure: Theme7 is passed in as `T`, so
-- Lune tests it. All 20 stages of an island sit on one board with no scroll, as a snake: row 1 runs left to right,
-- row 2 right to left, so consecutive stages are always neighbours and the path between them is one straight leg.
-- All design px.

local MapModel7 = {}

export type Rect = { x: number, y: number, w: number, h: number }

local function pick(v: any, form: string): number
	return v[if form == "tablet" then 2 elseif form == "desktop" then 3 else 1]
end

------------------------------------------------------------------------ screen split
-- mode "side": the board with the detail card on its right (it never scrolls). "stack": a narrow portrait window,
-- the card along the bottom.
export type Screen = { mode: string, gap: number, board: Rect, detail: Rect }
MapModel7.detailW = { 206, 256, 256 }
function MapModel7.screen(w: number, h: number, form: string): Screen
	local gap = pick({ 8, 12, 12 }, form)
	if w < 520 then
		local dh = math.clamp(math.floor(h * 0.34), 150, 200)
		return { mode = "stack", gap = gap, board = { x = 0, y = 0, w = w, h = h - dh - gap }, detail = { x = 0, y = h - dh, w = w, h = dh } }
	end
	local dw = math.clamp(w - gap - 300, 180, pick(MapModel7.detailW, form))
	return { mode = "side", gap = gap, board = { x = 0, y = 0, w = w - dw - gap, h = h }, detail = { x = w - dw, y = 0, w = dw, h = h } }
end

------------------------------------------------------------------------ the board
export type Node = { index: number, x: number, y: number, size: number, row: number, col: number }
export type Leg = { from: number, to: number, x1: number, y1: number, x2: number, y2: number }
export type Board = {
	w: number, h: number, cols: number, rows: number, pitchX: number, pitchY: number, pad: number, top: number,
	node: number, big: number, -- big: the YOU node and the summit
	connector: { width: number, outline: number },
	nodes: { Node }, legs: { Leg },
}
MapModel7.nodeCap = { 48, 52, 56 }
MapModel7.COLUMNS = { 5, 7, 10, 4 } -- tried in this order; the mock's 5 wins a tie

-- The snake for `count` stages on a board of w by h. Columns are chosen for the biggest node; `top` keeps room
-- above the first row for the "YOU" plate.
function MapModel7.board(w: number, h: number, count: number, form: string): Board
	local pad = pick({ 8, 12, 12 }, form)
	local top = pick({ 14, 16, 18 }, form)
	local cap = pick(MapModel7.nodeCap, form)
	local best: { cols: number, rows: number, node: number, px: number, py: number }? = nil
	for _, cols in MapModel7.COLUMNS do
		local rows = math.ceil(count / cols)
		local px, py = (w - 2 * pad) / cols, (h - 2 * pad - top) / rows
		local node = math.min(cap, math.floor(math.min(px, py) - 16)) -- 16: the path must show between two nodes
		-- a later candidate must be clearly better (over 4 px) to beat an earlier one: the mock's 5 across wins a near tie
		if best == nil or node > best.node + 4 then
			best = { cols = cols, rows = rows, node = node, px = px, py = py }
		end
	end
	local b = best :: { cols: number, rows: number, node: number, px: number, py: number }
	local node = math.max(24, b.node)
	local big = math.max(node, math.min(node + 8, math.floor(math.min(b.px, b.py) - 8)))
	local nodes: { Node } = {}
	for i = 1, count do
		local row = (i - 1) // b.cols
		local c = (i - 1) % b.cols
		local col = if row % 2 == 0 then c else b.cols - 1 - c
		nodes[i] = {
			index = i, row = row + 1, col = col + 1, size = node,
			x = math.floor(pad + (col + 0.5) * b.px + 0.5), y = math.floor(pad + top + (row + 0.5) * b.py + 0.5),
		}
	end
	local legs: { Leg } = {}
	for i = 2, count do
		local a, z = nodes[i - 1], nodes[i]
		legs[i - 1] = { from = i - 1, to = i, x1 = a.x, y1 = a.y, x2 = z.x, y2 = z.y }
	end
	local thin = node < 44
	return {
		w = w, h = h, cols = b.cols, rows = b.rows, pitchX = b.px, pitchY = b.py, pad = pad, top = top, node = node, big = big,
		connector = { width = if thin then 6 else 8, outline = if thin then 2 else 3 },
		nodes = nodes, legs = legs,
	}
end

------------------------------------------------------------------------ node looks
-- action is StageModel.nodeAction: "here" | "travel" (visited) | "walk" (unlocked, never visited) | "locked".
-- look: "you" (gold, bigger, the YOU plate) | "reached" (island colours) | "next" (white, the gate icon: the one
-- gate to open now) | "locked" (grey, corner padlock). The last stage is the summit: a crown instead of a number.
export type Look = { look: string, summit: boolean, big: boolean, number: boolean, padlock: boolean }
function MapModel7.look(action: string, isNext: boolean, index: number, count: number): Look
	local summit = index == count
	local look = if action == "here" then "you" elseif action == "travel" or action == "walk" then "reached" elseif isNext then "next" else "locked"
	return {
		look = look, summit = summit, big = look == "you" or summit,
		number = not summit and look ~= "next",
		padlock = look == "locked" and not summit,
	}
end

-- What the detail card's one action is for a node: "travel" (green Travel here), "here" (no button: you are there),
-- "continue" (green: go to the furthest stage reached and walk on) or "locked" (grey, names what opens it).
function MapModel7.action(action: string, isNext: boolean): string
	if action == "travel" then
		return "travel"
	elseif action == "here" then
		return "here"
	elseif action == "walk" or isNext then
		return "continue"
	end
	return "locked"
end

-- The node the card shows when an island's tab opens: where the player stands, else the furthest stage open on the
-- island, else its first stage.
function MapModel7.defaultPick(currentIndex: number?, openCount: number, count: number): number
	if currentIndex and currentIndex >= 1 and currentIndex <= count then
		return currentIndex
	end
	return math.clamp(openCount, 1, count)
end

-- Heights inside the detail card, top to bottom, for a card of h (its face). The art tile takes what is left; the
-- state chips are dropped before the art drops under `minArt` (a phone card is short).
export type Card = { pad: number, art: number, nameH: number, subH: number, chips: boolean, chipH: number, gateH: number, barH: number, btnH: number, btnY: number, ys: { name: number, sub: number, chips: number, gate: number, bar: number } }
function MapModel7.card(h: number, form: string): Card
	local pad = pick({ 10, 12, 12 }, form)
	local nameH, subH = pick({ 22, 26, 28 }, form), pick({ 16, 18, 20 }, form)
	local chipH = pick({ 28, 30, 32 }, form) + 3
	local gateH, barH = pick({ 16, 18, 20 }, form), pick({ 16, 22, 24 }, form)
	local btnH = pick({ 48, 56, 60 }, form)
	local btnY = h - pad - btnH
	local g = pick({ 4, 6, 8 }, form)
	local fixed = g + nameH + subH + g + gateH + 2 + barH + g
	local minArt = pick({ 48, 64, 64 }, form)
	local chips = btnY - pad - fixed - (chipH + g) >= minArt
	-- the art takes the slack, up to a tile that still looks like a tile (a tall tablet card leaves air above the button)
	local art = math.clamp(btnY - pad - fixed - (if chips then chipH + g else 0), 32, pick({ 96, 140, 140 }, form))
	local y = pad + art + g
	local ys = { name = y, sub = y + nameH, chips = 0, gate = 0, bar = 0 }
	y += nameH + subH + g
	if chips then
		ys.chips = y
		y += chipH + g
	end
	ys.gate = y
	ys.bar = y + gateH + 2
	return { pad = pad, art = art, nameH = nameH, subH = subH, chips = chips, chipH = chipH, gateH = gateH, barH = barH, btnH = btnH, btnY = btnY, ys = ys }
end

return MapModel7
