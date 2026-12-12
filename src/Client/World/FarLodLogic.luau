--!strict
-- Pure rules for the island far-LOD swap (tools/voxel/README.md "Island far LOD"): show an island's FarLod
-- only while the camera is well outside that island's bounds, where its own stages are not streamed in.
-- Hysteresis stops it flickering at the edge.

local FarLodLogic = {}

FarLodLogic.HIDE_INSIDE = 380 -- studs from the bounds: closer than this, hide the far mesh
FarLodLogic.SHOW_OUTSIDE = 420 -- studs from the bounds: farther than this, show it

export type Vec = { x: number, y: number, z: number }
export type Bounds = { min: Vec, max: Vec }

-- Distance from a point to an axis-aligned box (0 inside).
function FarLodLogic.distanceToBounds(p: Vec, b: Bounds): number
	local dx = math.max(b.min.x - p.x, 0, p.x - b.max.x)
	local dy = math.max(b.min.y - p.y, 0, p.y - b.max.y)
	local dz = math.max(b.min.z - p.z, 0, p.z - b.max.z)
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

-- shown: whether the far mesh is shown now. Returns whether it should be shown next.
function FarLodLogic.nextShown(shown: boolean, distance: number): boolean
	if shown then
		return distance > FarLodLogic.HIDE_INSIDE
	end
	return distance >= FarLodLogic.SHOW_OUTSIDE
end

return FarLodLogic
