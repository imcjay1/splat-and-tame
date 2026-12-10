--!strict
-- Pure sizing and focus rules for the upgrade stand boards. Boards are world-scaled (BillboardGui Size in studs),
-- so a board never grows into its neighbour: stands are 9 studs apart and even the full board is narrower.
-- Only the stand the player is nearest to shows the full board; the others show a compact name and level.

local StandBoard = {}

StandBoard.SPACING = 9 -- studs between neighbouring stands (World layout)
StandBoard.FULL = { w = 6.8, h = 3.9 } -- studs
StandBoard.COMPACT = { w = 4.6, h = 1.7 } -- studs
StandBoard.MAX_DISTANCE = 32 -- studs from the camera; further stands show nothing
StandBoard.FOCUS_RANGE = 16 -- studs from the player; beyond this no stand is "the nearest"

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
