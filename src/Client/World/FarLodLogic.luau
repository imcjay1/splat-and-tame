--!strict
-- Pure rules for the island far-LOD swap (tools/voxel/README.md "Island far LOD"): show an island's far mesh only
-- while the camera is well outside that island's bounds, and while it shows, hide that island's real detail so the
-- two never draw on top of each other (they share the same top surfaces, so both at once z-fight).
-- Hysteresis stops it flickering at the edge.

local FarLodLogic = {}

-- The swap distances follow the streaming radius (World.Streaming.targetRadius): the far mesh hides a little inside
-- it, where the island's own stages stream in, and shows a little outside it, where they have streamed out. Fixed
-- numbers drifted from the radius before (380/420 against 448); render3 (13 Dec 2026) derives them instead.
FarLodLogic.HIDE_MARGIN = 40 -- hide this far inside the streaming radius (the nearest stages are in by then)
FarLodLogic.SHOW_MARGIN = 10 -- show this far outside it; the 50-stud band between is the hysteresis
FarLodLogic.DEFAULT_RADIUS = 512 -- World.Streaming.targetRadius when the contract is not readable
FarLodLogic.HIDE_INSIDE = FarLodLogic.DEFAULT_RADIUS - FarLodLogic.HIDE_MARGIN -- 408: closer than this, hide the far mesh
FarLodLogic.SHOW_OUTSIDE = FarLodLogic.DEFAULT_RADIUS + FarLodLogic.SHOW_MARGIN -- 458: farther than this, show it

-- (hide, show) distances from the bounds for a streaming target radius: 448 -> 408 / 458, 640 -> 600 / 650.
function FarLodLogic.thresholds(targetRadius: number?): (number, number)
	local r = if type(targetRadius) == "number" and targetRadius > FarLodLogic.HIDE_MARGIN then targetRadius else FarLodLogic.DEFAULT_RADIUS
	return r - FarLodLogic.HIDE_MARGIN, r + FarLodLogic.SHOW_MARGIN
end

-- Children of Workspace.Islands.<Island> whose parts the far mesh stands in for (build.py farlod rasterises the
-- stages, the massif interior and the chunks; the Landmark has its own far mesh, LandmarkFar).
FarLodLogic.DETAIL = { Stages = true, Shell = true, Landmark = true }
-- Under a DETAIL child but not in the far mesh, so it stays drawn: the island's outside, Shell.Rim (rim cliffs, lips,
-- corners, hangs) and Shell.Underside (lobes, core, dressing, fragments), both Persistent. The far mesh stops just
-- inside the rim and its skirt tucks behind the rim's cliff tops (13 Dec 2026: hiding the rim left a band of sky
-- between the far mesh and the underside under H32 and H48 rims). Collision is invisible either way.
FarLodLogic.KEEP = { Shell = { Underside = true, Rim = true, Collision = true } }

export type Vec = { x: number, y: number, z: number }
export type Bounds = { min: Vec, max: Vec }
export type Visibility = { farMesh: boolean, detail: boolean, landmarkFar: boolean }

-- Distance from a point to an axis-aligned box (0 inside).
function FarLodLogic.distanceToBounds(p: Vec, b: Bounds): number
	local dx = math.max(b.min.x - p.x, 0, p.x - b.max.x)
	local dy = math.max(b.min.y - p.y, 0, p.y - b.max.y)
	local dz = math.max(b.min.z - p.z, 0, p.z - b.max.z)
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

-- shown: whether the far mesh is shown now. Returns whether it should be shown next. hide and show default to
-- HIDE_INSIDE and SHOW_OUTSIDE (FarLodLogic.thresholds gives them for another radius).
function FarLodLogic.nextShown(shown: boolean, distance: number, hide: number?, show: number?): boolean
	if shown then
		return distance > (hide or FarLodLogic.HIDE_INSIDE)
	end
	return distance >= (show or FarLodLogic.SHOW_OUTSIDE)
end

-- names: the path from the island Model down to a part ({"Stages", "Meadow_01", "Art", "NW", "T_Ground..", ...}).
-- True when the part is island detail that the far mesh replaces.
function FarLodLogic.hidesDetail(names: { string }): boolean
	local top = names[1]
	if not top or not FarLodLogic.DETAIL[top] then
		return false
	end
	local keep = FarLodLogic.KEEP[top]
	if keep and (names[2] == nil or keep[names[2]]) then
		return false
	end
	return true
end

-- The same rule for a whole subtree, so a swap walks only the detail (pass 9 perf: the old walk built the name path
-- of every descendant of the island, tens of thousands of instances, in one frame). names: the path from the island
-- Model down to an instance. "hide": every part at or under it is detail; "keep": none is; "split": decide per child.
function FarLodLogic.subtreeRule(names: { string }): string
	local top = names[1]
	if top == nil then
		return "split"
	end
	if not FarLodLogic.DETAIL[top] then
		return "keep"
	end
	local keep = FarLodLogic.KEEP[top]
	if keep then
		if names[2] == nil then
			return "split"
		end
		return if keep[names[2]] then "keep" else "hide"
	end
	return "hide"
end

-- What to draw for one island. farShown: the far mesh is shown (FarLodLogic.nextShown). landmarkStreamed: the
-- island's Landmark Model has parts on this client. Exactly one of each pair draws: far mesh or detail, and
-- LandmarkFar or Landmark (World.IslandParts.LandmarkFar: hidden while the Landmark is streamed in).
function FarLodLogic.visibility(farShown: boolean, landmarkStreamed: boolean): Visibility
	if farShown then
		return { farMesh = true, detail = false, landmarkFar = true }
	end
	return { farMesh = false, detail = true, landmarkFar = not landmarkStreamed }
end

return FarLodLogic
