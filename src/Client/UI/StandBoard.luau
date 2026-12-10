--!strict
-- Pure sizing and focus rules for the upgrade stand boards. Boards are world-scaled (BillboardGui Size in studs),
-- so a board never grows into its neighbour: stands are 9 studs apart and even the full board is narrower.
-- Only the stand the player is nearest to shows the full board; the others show a compact name and level.

local StandBoard = {}

StandBoard.SPACING = 9 -- studs between neighbouring stands (World layout)
StandBoard.FULL = { w = 6.8, h = 3.9 } -- studs
StandBoard.COMPACT = { w = 5.4, h = 1.4 } -- studs
StandBoard.MAX_DISTANCE = 32 -- studs from the camera; further stands show nothing
StandBoard.FOCUS_RANGE = 16 -- studs from the player; beyond this no stand is "the nearest"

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

function StandBoard.size(full: boolean): { w: number, h: number }
	return if full then StandBoard.FULL else StandBoard.COMPACT
end

return StandBoard
