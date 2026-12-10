--!strict
-- Pure: which island is the player standing on, and which music key plays there.
-- grounds: one entry per island Ground part (top surface y, centre x/z, half extents). The island is the one
-- whose Ground the player is above (inside its x/z footprint) with the highest top surface at or below the feet.

local IslandPick = {}

export type Ground = { id: string, x: number, z: number, hx: number, hz: number, topY: number }

IslandPick.BELOW_TOLERANCE = 6 -- studs the character may be below a surface and still count as on it (jumps, slopes)

function IslandPick.pick(px: number, py: number, pz: number, grounds: { Ground }): string?
	local best: string? = nil
	local bestY = -math.huge
	for _, g in grounds do
		if math.abs(px - g.x) <= g.hx and math.abs(pz - g.z) <= g.hz and g.topY <= py + IslandPick.BELOW_TOLERANCE then
			if g.topY > bestY then
				best, bestY = g.id, g.topY
			end
		end
	end
	return best
end

local TRACKS: { [string]: string } = {
	Home = "musicMeadow", -- the home plot has no track of its own: it shares the meadow's
	Meadow = "musicMeadow",
	Candy = "musicCandy",
	Crystal = "musicCrystal",
	Storm = "musicStorm",
}

function IslandPick.trackKey(islandId: string?): string
	return TRACKS[islandId or "Home"] or "musicMeadow"
end

return IslandPick
