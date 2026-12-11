--!strict
-- Pure geometry and rules for the stage hooks BuildStages places: AlphaSpot (where a stage Alpha lives),
-- FlockNest and FlockRing (where the Golden Flock gathers). No requires, no Roblox globals.

local StageHooks = {}

StageHooks.ALPHA_DEFAULT_RADIUS = 12
StageHooks.ALPHA_MIN_RADIUS = 4
StageHooks.ALPHA_MAX_RADIUS = 60
StageHooks.NEST_DEFAULT_RADIUS = 12 -- FlockNest carries no Radius attribute in the contract
StageHooks.RING_DEFAULT_RADIUS = 20

-- A bad or missing Radius attribute falls back instead of producing a zero or giant zone.
function StageHooks.radius(attr: any, default: number, minR: number, maxR: number): number
	if type(attr) ~= "number" or attr ~= attr or attr == math.huge or attr == -math.huge then
		return default
	end
	return math.clamp(attr, minR, maxR)
end

function StageHooks.alphaRadius(attr: any): number
	return StageHooks.radius(attr, StageHooks.ALPHA_DEFAULT_RADIUS, StageHooks.ALPHA_MIN_RADIUS, StageHooks.ALPHA_MAX_RADIUS)
end

-- Zones are boxes, so the Alpha's roaming box is the square inscribed in the circle: every corner is still
-- within `radius` of the spot, which makes "roams within the radius" true for the whole box.
function StageHooks.alphaBoxSide(radius: number): number
	return radius * math.sqrt(2)
end

-- Bounds of a gathering area (nest or ring) as minX, maxX, minZ, maxZ.
function StageHooks.gatherBounds(cx: number, cz: number, radius: number): (number, number, number, number)
	return cx - radius, cx + radius, cz - radius, cz + radius
end

-- First part by StageId order; the nearest to a reference point when several are tagged on one stage.
function StageHooks.pickNearest(points: { { x: number, z: number } }, rx: number, rz: number): number?
	local best: number?, bestD = nil, math.huge
	for i, p in points do
		local dx, dz = p.x - rx, p.z - rz
		local d = dx * dx + dz * dz
		if d < bestD then
			best, bestD = i, d
		end
	end
	return best
end

-- Alpha eligibility with the DataService contract: markAlphaTamed/isAlphaTamed hold the truth, so an
-- untamed Alpha is offered on first entry and again on every later entry until it is tamed once.
function StageHooks.alphaOffered(first: boolean, tamed: boolean): boolean
	return first or not tamed
end

-- Legacy island-level SpawnZone lookup: should it still look for (and complain about) island zones?
-- Never once the island has a Stages folder, since stage spawning owns it. Without one, only complain
-- after a grace period so late streaming does not trigger a false warning.
function StageHooks.legacyZoneWarning(hasStagesFolder: boolean, foundZones: boolean, sinceStart: number, graceSeconds: number): boolean
	return not hasStagesFolder and not foundZones and sinceStart >= graceSeconds
end

return StageHooks
