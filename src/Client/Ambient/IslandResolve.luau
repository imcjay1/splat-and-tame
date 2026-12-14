--!strict
-- Pure: where the local player is, for lighting, music and the particle ambience. Driven by the server's
-- CurrentStage player attribute (World.PlayerAttributes.CurrentStage: a StageId or "Home"), with
-- Config.Islands bounds as the fallback. Never model bounding boxes: models stream (world spec 2.6).
--
-- Rules:
--  1. CurrentStage is a known stage -> that stage (its island, palette area and Stage.lighting), unless the
--     camera is inside a DIFFERENT island's bounds (gliding or flying between islands: the server keeps the
--     last stage until the root lands in a new zone), where that island's base look wins.
--  2. CurrentStage is "Home" -> the hub, unless the camera is inside another island's bounds.
--  3. No attribute yet (or an unknown id) -> the island whose bounds hold the camera, else the hub.

local IslandResolve = {}

export type Vec = { x: number, y: number, z: number }
export type IslandInfo = { id: string, lightingPreset: string, bounds: { min: Vec, max: Vec } }
export type StageInfo = { id: string, island: string, index: number, lighting: any? }

export type Place = {
	island: string, -- IslandId ("Home" for the hub)
	preset: string, -- Config.Lighting presets key
	stageId: string?, -- nil at the hub or when only bounds placed us
	area: number, -- palette area 1..5
	lighting: any?, -- Stage.lighting tweak, if any
	key: string, -- changes exactly when the look should change
}

IslandResolve.HOME = "Home"

local function inside(b: { min: Vec, max: Vec }, x: number, y: number, z: number): boolean
	return x >= b.min.x and x <= b.max.x and y >= b.min.y and y <= b.max.y and z >= b.min.z and z <= b.max.z
end

-- The island (not Home) whose bounds contain the point, or nil.
function IslandResolve.islandAt(islands: { IslandInfo }, x: number, y: number, z: number): IslandInfo?
	for _, isl in islands do
		if isl.id ~= IslandResolve.HOME and inside(isl.bounds, x, y, z) then
			return isl
		end
	end
	return nil
end

local function presetOf(islands: { IslandInfo }, id: string): string
	for _, isl in islands do
		if isl.id == id then
			return isl.lightingPreset
		end
	end
	return if id == IslandResolve.HOME then "Hub" else id
end

local function areaOf(index: number?): number
	if type(index) ~= "number" or index < 1 then
		return 1
	end
	return math.clamp(math.floor((index - 1) / 4) + 1, 1, 5)
end

local function islandPlace(islands: { IslandInfo }, id: string): Place
	local preset = presetOf(islands, id)
	return { island = id, preset = preset, stageId = nil, area = 1, lighting = nil, key = id }
end

function IslandResolve.resolve(
	attr: any,
	camX: number,
	camY: number,
	camZ: number,
	islands: { IslandInfo },
	stagesById: { [string]: StageInfo }
): Place
	local under = IslandResolve.islandAt(islands, camX, camY, camZ)
	if type(attr) == "string" then
		local stage = stagesById[attr]
		if stage then
			if under and under.id ~= stage.island then
				return islandPlace(islands, under.id)
			end
			local area = areaOf(stage.index)
			return {
				island = stage.island,
				preset = presetOf(islands, stage.island),
				stageId = stage.id,
				area = area,
				lighting = stage.lighting,
				-- stages without a tweak share their area's look, so walking between them does not refade
				key = if stage.lighting then stage.island .. ":" .. stage.id else stage.island .. ":" .. tostring(area),
			}
		end
		if attr == IslandResolve.HOME and not under then
			return islandPlace(islands, IslandResolve.HOME)
		end
	end
	if under then
		return islandPlace(islands, under.id)
	end
	return islandPlace(islands, IslandResolve.HOME)
end

-- Squared distance from a point to a box (0 inside).
local function dist2(b: { min: Vec, max: Vec }, x: number, y: number, z: number): number
	local dx = math.max(b.min.x - x, 0, x - b.max.x)
	local dy = math.max(b.min.y - y, 0, y - b.max.y)
	local dz = math.max(b.min.z - z, 0, z - b.max.z)
	return dx * dx + dy * dy + dz * dz
end

IslandResolve.PARTICLE_PAD = 60 -- studs round an island's bounds that still count as "on" it

-- Which island's PARTICLE ambience plays, decided by where the CAMERA is, never by a possibly stale
-- CurrentStage (Studio review 3: Meadow petals in Storm, snow in Meadow, Candy sprinkles in Crystal):
--  1. the camera is inside an island's bounds -> that island;
--  2. inside the hub's bounds (plus pad) -> "Home" (hub ambience only);
--  3. within `pad` of an island's bounds -> the nearest such island;
--  4. otherwise (open sky between islands) -> nil: no island ambience at all.
-- CurrentStage only breaks a tie when the camera is within pad of two islands at once.
function IslandResolve.particleIsland(attr: any, camX: number, camY: number, camZ: number, islands: { IslandInfo },
	stagesById: { [string]: StageInfo }, pad: number?): string?
	local under = IslandResolve.islandAt(islands, camX, camY, camZ)
	if under then
		return under.id
	end
	local p = pad or IslandResolve.PARTICLE_PAD
	local p2 = p * p
	for _, isl in islands do
		if isl.id == IslandResolve.HOME and dist2(isl.bounds, camX, camY, camZ) <= p2 then
			return IslandResolve.HOME
		end
	end
	local preferred = if type(attr) == "string" and stagesById[attr] then stagesById[attr].island else nil
	local best: string? = nil
	local bestD = math.huge
	for _, isl in islands do
		if isl.id ~= IslandResolve.HOME then
			local d = dist2(isl.bounds, camX, camY, camZ)
			if d <= p2 then
				if isl.id == preferred then
					return isl.id
				end
				if d < bestD then
					best, bestD = isl.id, d
				end
			end
		end
	end
	return best
end

return IslandResolve
