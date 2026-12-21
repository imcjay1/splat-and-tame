--!strict
-- The More sheet's grid (pass 10, v157; Lune-tested in tests/qa10d_fixes). Pure. On touch phones the utility tiles
-- (Map, Daily, Goals, Rebirth, Settings, Achievements, Players) no longer fan out of More: More opens this sheet, an
-- ordinary panel, with every tile in a grid of 3 or 4 columns, each a 44 pt or bigger target with its label.
-- contentW / contentH: the panel's content band (design px); n: tiles; minTouch: the touch target (design px);
-- gap: the drawn gap between tiles; bleed: what a tile draws outside its box (outline and edge).

local MoreModel = {}

export type Rect = { x: number, y: number, w: number, h: number }

MoreModel.MAX_TILE = 132 -- a tile never grows past this (the sheet stays a small card of buttons)
MoreModel.TOP = 4 -- the panel list's top padding

function MoreModel.grid(contentW: number, contentH: number, n: number, minTouch: number, gap: number, bleed: number): { cols: number, rows: number, tile: number, rects: { Rect } }
	local step = gap + 2 * bleed
	-- onb2: the column count that gives the biggest tiles with every one on screen (3 columns cut the second row off on
	-- a phone), and never a scroll while there is a way without one
	local cols, bestT = 3, -1
	for c = 3, math.max(3, n) do
		local rw = math.ceil(n / c)
		local t = math.min(MoreModel.MAX_TILE, math.floor((contentW - 2 * bleed - (c - 1) * step) / c), math.floor((contentH - MoreModel.TOP - 2 * bleed - (rw - 1) * step) / rw))
		if t > bestT then
			cols, bestT = c, t
		end
	end
	local rows = math.max(1, math.ceil(n / cols))
	local byW = math.floor((contentW - 2 * bleed - (cols - 1) * step) / cols)
	local byH = math.floor((contentH - MoreModel.TOP - 2 * bleed - (rows - 1) * step) / rows)
	local tile = math.max(minTouch, math.min(MoreModel.MAX_TILE, byW, byH))
	local w = cols * tile + (cols - 1) * step
	local x0 = math.floor((contentW - w) / 2)
	local rects: { Rect } = {}
	for i = 1, n do
		local c, r = (i - 1) % cols, (i - 1) // cols
		table.insert(rects, { x = x0 + c * (tile + step), y = MoreModel.TOP + bleed + r * (tile + step), w = tile, h = tile })
	end
	return { cols = cols, rows = rows, tile = tile, rects = rects }
end

return MoreModel
