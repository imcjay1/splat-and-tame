--!strict
-- Pure sizing and focus rules for the upgrade stand boards. Boards are world-scaled (BillboardGui Size in studs),
-- so a board never grows into its neighbour: stands are 9 studs apart and even the full board is narrower.
-- Only the stand the player is nearest to shows the full board; the others show a compact name and level.

local StandBoard = {}

StandBoard.SPACING = 9 -- studs between neighbouring stands (World layout)
StandBoard.FULL = { w = 6.8, h = 3.9 } -- studs
StandBoard.COMPACT = { w = 4.4, h = 1.15 } -- studs; QA round 3: smaller, so the pair seen from the spawn pad no longer crowd the screen edges
StandBoard.MAX_DISTANCE = 30 -- studs from the camera; further stands show nothing
StandBoard.FOCUS_RANGE = 16 -- studs from the player; beyond this no stand is "the nearest"
StandBoard.COMPACT_RANGE = 22 -- studs from the player; a compact (not nearest) board hides beyond this
StandBoard.EDGE = 0.1 -- a compact board whose centre is within this fraction of a side edge is hidden instead of clipped

StandBoard.GAP = 3.3 -- studs of clear air between the grey-box stand top and the card: the stand art (WorldArt) rises about 2.3 studs above it
-- Rows of the full card as { y, h } fractions of the card, top to bottom. They never overlap and leave a margin
-- at the bottom, so the price row is the last thing on the card and always sits fully inside it.
StandBoard.ROWS = {
	name = { 0.05, 0.25 },
	level = { 0.31, 0.14 },
	stat = { 0.46, 0.18 },
	price = { 0.67, 0.28 },
}

-- Studs from the stand's bounding-box centre up to the card centre. QA test 2 issue 5: with no offset the 8-stud sign
-- frame cut through the card and hid the price. The card now sits wholly above the top of the stand, in either mode.
function StandBoard.centreOffset(standHeight: number, full: boolean): number
	local h = if full then StandBoard.FULL.h else StandBoard.COMPACT.h
	return standHeight / 2 + StandBoard.GAP + h / 2
end

-- dists: key -> distance from the player. Returns the nearest key within FOCUS_RANGE, or nil.
function StandBoard.pickFocus<K>(dists: { [K]: number }): K?
	local best: K? = nil
	local bestD = StandBoard.FOCUS_RANGE
	for k, d in dists do
		if d <= bestD then
			best, bestD = k, d
		end
	end
	return best
end

-- Whether a stand's board shows. The nearest stand (full board) shows out to MAX_DISTANCE from the player; the compact
-- ones only close in and only while their centre is clear of the side edges (nx is the centre's x as 0..1 across the
-- viewport, nil when it is off screen). From the spawn pad this keeps the first view to the nearest stand or none.
function StandBoard.shown(distance: number, full: boolean, nx: number?): boolean
	if distance > StandBoard.MAX_DISTANCE then
		return false
	end
	if full then
		return true
	end
	if distance > StandBoard.COMPACT_RANGE or nx == nil then
		return false
	end
	return nx >= StandBoard.EDGE and nx <= 1 - StandBoard.EDGE
end

-- Whether the board's on-screen rect stays clear of every HUD rect by `gap` px (Cameron, iPad 16 Dec: standing at a
-- stand, its full board projected up into the top centre and sat behind the coin plate, "310 coins" half hidden).
-- Rects are viewport px { x, y, w, h }. A board that would touch the coin plate is hidden: the prompt card under it
-- already carries the level and the price.
export type Rect = { x: number, y: number, w: number, h: number }
function StandBoard.clearOfHud(board: Rect, avoid: { Rect }, gap: number): boolean
	for _, a in avoid do
		local apart = board.x >= a.x + a.w + gap or a.x >= board.x + board.w + gap
			or board.y >= a.y + a.h + gap or a.y >= board.y + board.h + gap
		if not apart then
			return false
		end
	end
	return true
end
StandBoard.HUD_GAP = 12

-- Pass 11 QA3 (Studio p11d_01: the Fire Rate board "...Rate 40" was cut off at the left edge of the spawn view):
-- a board whose on-screen rect crosses a screen edge hides, full or compact. The walk-up card carries the same.
function StandBoard.inView(board: Rect, viewW: number, viewH: number): boolean
	return board.x >= 0 and board.y >= 0 and board.x + board.w <= viewW and board.y + board.h <= viewH
end

function StandBoard.size(full: boolean): { w: number, h: number }
	return if full then StandBoard.FULL else StandBoard.COMPACT
end

return StandBoard
