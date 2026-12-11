--!strict
-- Where the cinematic Skip button sits so it never covers the tier card (QA 11 Dec issue 4: Skip, centred at the
-- bottom, covered the last 25 px of the Mythic and Secret card). Pure: rects are { x, y, w, h } in design px with
-- the origin at the top-left of the screen; nothing here requires another module.

local SkipPlace = {}

export type Rect = { x: number, y: number, w: number, h: number }
export type Spot = "bottomRight" | "bottomLeft" | "topRight" | "topLeft"

local ORDER: { Spot } = { "bottomRight", "bottomLeft", "topRight", "topLeft" }
SkipPlace.GAP = 10 -- clear space kept between Skip and the card

local function overlap(a: Rect, b: Rect): number
	local w = math.min(a.x + a.w, b.x + b.w) - math.max(a.x, b.x)
	local h = math.min(a.y + a.h, b.y + b.h) - math.max(a.y, b.y)
	if w <= 0 or h <= 0 then
		return 0
	end
	return w * h
end

local function rectFor(spot: Spot, view: { w: number, h: number }, skip: { w: number, h: number }, safe: { top: number, bottom: number, left: number, right: number }): Rect
	local right = spot == "bottomRight" or spot == "topRight"
	local bottom = spot == "bottomRight" or spot == "bottomLeft"
	local x = if right then view.w - safe.right - skip.w else safe.left
	local y = if bottom then view.h - safe.bottom - skip.h else safe.top
	return { x = x, y = y, w = skip.w, h = skip.h }
end

-- view: design-px screen size. safe: the inner edges Skip must stay inside (letterbox bars and margins already
-- included). card: the card's rect, or nil while it is not on screen. prev: the spot used last frame; it is kept
-- while it stays clear so the button never jumps between corners. Returns the spot and its top-left rect.
function SkipPlace.pick(view: { w: number, h: number }, skip: { w: number, h: number }, safe: { top: number, bottom: number, left: number, right: number }, card: Rect?, prev: Spot?): (Spot, Rect)
	local keep: Rect? = nil
	if card then
		keep = { x = card.x - SkipPlace.GAP, y = card.y - SkipPlace.GAP, w = card.w + 2 * SkipPlace.GAP, h = card.h + 2 * SkipPlace.GAP }
	end
	local function clear(r: Rect): boolean
		return keep == nil or overlap(r, keep) == 0
	end
	if prev then
		local r = rectFor(prev, view, skip, safe)
		if clear(r) then
			return prev, r
		end
	end
	local best: Spot = ORDER[1]
	local bestRect = rectFor(best, view, skip, safe)
	local bestOverlap = math.huge
	for _, spot in ORDER do
		local r = rectFor(spot, view, skip, safe)
		if clear(r) then
			return spot, r
		end
		local o = overlap(r, keep :: Rect)
		if o < bestOverlap then
			best, bestRect, bestOverlap = spot, r, o
		end
	end
	return best, bestRect
end

return SkipPlace
