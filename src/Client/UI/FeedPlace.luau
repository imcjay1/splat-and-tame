--!strict
-- Pure: where the bottom feed pill ("Pheebs tamed a Bloomtrunk...") rests. A compact pill above the XP bar, inside the
-- safe margins, so it never covers the bottom-right buttons or runs off the bottom (live2, Cameron on a tablet).

local FeedPlace = {}

FeedPlace.HEIGHT = 52
FeedPlace.XP_CLEAR = 48 -- the XP bar (up to 34 high) plus a gap
FeedPlace.MAX_W = 420

export type Rect = { x: number, y: number, w: number, h: number }

-- viewW/viewH and the margins are the layout's design px (Layout.compute info).
function FeedPlace.rect(viewW: number, viewH: number, margin: { left: number, right: number, bottom: number }): Rect
	local w = math.min(FeedPlace.MAX_W, viewW - margin.left - margin.right - 16)
	local bottom = viewH - (margin.bottom + 4 + FeedPlace.XP_CLEAR)
	return { x = (viewW - w) / 2, y = bottom - FeedPlace.HEIGHT, w = w, h = FeedPlace.HEIGHT }
end

return FeedPlace
