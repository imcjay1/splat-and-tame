--!strict
-- When an egg altar's far badge shows, and how big (EggBeacon draws it). Pure: no requires, no Roblox globals.

local M = {}

M.NEAR = 26 -- studs: closer than this the altar's own label (LandmarkLabels, from 30) has taken over
M.FAR = 240 -- further than this there is no badge
M.COLUMN = 70 -- studs of light over the altar

function M.shows(d: number): boolean
	return d == d and d >= M.NEAR and d <= M.FAR
end

-- 1 close by, down to 0.72 at the far end: still readable, never in the way.
function M.scale(d: number): number
	return 1 - 0.28 * math.clamp((d - M.NEAR) / (M.FAR - M.NEAR), 0, 1)
end

return M
