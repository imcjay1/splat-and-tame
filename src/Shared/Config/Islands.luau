--!strict
-- Islands in travel order. Pure data. Each island is a 5 x 5 grid of 128-stud cells holding 20 stages
-- (Config.Stages); the hub ("Home") holds the 8 plots.
--
-- Since the 80-stage world (world spec 3 and 4.5.6): an island is unlocked when its <id>_01 stage is,
-- and that stage's gate is the island gate. Keep this file for displayName, palette, music, origin,
-- bounds and lightingPreset.
-- unlock: DEPRECATED and EMPTY ({}) for every island. Stage gates (Config.Stages) decide everything now;
--   the UnlockIsland remote answers Invalid. The field stays only so old readers still index it.
-- maxAlive and respawnSeconds: unused once spawning is per stage (Stage.maxAlive, Stage.respawnSeconds).
-- ring12 (22 Dec, owner: "Disperse the maps properly around the main island ... align them all properly ... build bridges
--   over to them with portals central"): the hub is a cross, and one island stands off each arm in travel order, clockwise:
--   Puffmeadow north, Sugar Shelf east, Glassreach south, Thunderhead west. All at the hub's level, all with stage 1's
--   gate on the arm's middle line and 256 studs from the hub's edge. The live place is moved by tools/studio/world/MapRing.
-- origin: north-west corner of the island's square, at stage-1 floor level.
-- turn: quarter turns clockwise (seen from above) the island is laid down with. 0 = stage 1 on the south side. A stage's
--   cell (Config.Stages, columns +x, rows +z) is where it is BEFORE the turn: StageZoneLogic.turnCell gives the world cell.
-- bridge: the way from the hub: the landing's near edge, the far end at stage 1's edge, half its width. Players walk
--   Movement.bridgeMultiplier faster on it (Server/World/BridgeLogic).
-- bounds: world-space box for Ambient lighting crossfades and fall checks. Never use model bounding
--   boxes for this: models stream.
-- opensAt: os.time() when the island becomes playable; nil = open now (Cameron, 11 Dec: all 4 islands
--   at launch, so every island is nil).

export type Vec = { x: number, y: number, z: number }

export type Island = {
	id: string,
	order: number,
	displayName: string,
	unlock: { tames: number?, blasterRangeLevel: number?, coins: number? }, -- DEPRECATED, see above
	maxAlive: number,
	respawnSeconds: number,
	palette: { number }, -- 0xRRGGBB, main to accent, for art and UI
	music: string, -- audio key
	origin: Vec,
	cellSize: number,
	turn: number?, -- quarter turns clockwise, see above; nil = 0
	bridge: { from: { x: number, z: number }, to: { x: number, z: number }, half: number }?,
	bounds: { min: Vec, max: Vec },
	lightingPreset: string, -- "Hub" | "Meadow" | "Candy" | "Crystal" | "Storm"
	opensAt: number?,
}

-- Island bounds: the 640 x 640 grid, from the deepest underside (260 below the floor) to above the
-- landmark tip (420 above).
local function islandBounds(x: number, y: number, z: number): { min: Vec, max: Vec }
	return { min = { x = x, y = y - 260, z = z }, max = { x = x + 640, y = y + 420, z = z + 640 } }
end

local Islands: { Island } = {
	{ id = "Home", order = 0, displayName = "Home", unlock = {}, maxAlive = 0, respawnSeconds = 0,
		palette = { 0x7BC96F, 0xF4E3B5, 0x6B4B3A }, music = "Home",
		-- Skyport: 3 x 3 cells of 96 studs centred on the world origin
		origin = { x = -144, y = 0, z = -144 }, cellSize = 96,
		bounds = { min = { x = -144, y = -120, z = -144 }, max = { x = 144, y = 200, z = 144 } },
		lightingPreset = "Hub" },
	{ id = "Meadow", order = 1, displayName = "Puffmeadow", unlock = {}, maxAlive = 16, respawnSeconds = 3,
		palette = { 0x7BC96F, 0xFFD166, 0xFF9F6B }, music = "Meadow",
		origin = { x = -368, y = 0, z = -1040 }, cellSize = 128, bounds = islandBounds(-368, 0, -1040), turn = 0,
		bridge = { from = { x = 0, z = -136 }, to = { x = 0, z = -400 }, half = 14 },
		lightingPreset = "Meadow" },
	{ id = "Candy", order = 2, displayName = "Sugar Shelf", unlock = {}, maxAlive = 14, respawnSeconds = 4,
		palette = { 0xFF8FC7, 0x8FF0D0, 0xFFF1A8 }, music = "Candy",
		origin = { x = 400, y = 0, z = -298 }, cellSize = 128, bounds = islandBounds(400, 0, -298), turn = 1,
		bridge = { from = { x = 136, z = 22 }, to = { x = 400, z = 22 }, half = 14 },
		lightingPreset = "Candy" },
	{ id = "Crystal", order = 3, displayName = "Glassreach", unlock = {},
		maxAlive = 12, respawnSeconds = 5, palette = { 0x9AD8FF, 0xC9B6FF, 0xFFFFFF }, music = "Crystal",
		origin = { x = -320, y = 0, z = 400 }, cellSize = 128, bounds = islandBounds(-320, 0, 400), turn = 2,
		bridge = { from = { x = 0, z = 136 }, to = { x = 0, z = 400 }, half = 14 },
		lightingPreset = "Crystal" },
	{ id = "Storm", order = 4, displayName = "Thunderhead", unlock = {},
		maxAlive = 10, respawnSeconds = 6, palette = { 0x3C4A5C, 0x3FE0D0, 0xFFE14D }, music = "Storm",
		origin = { x = -1040, y = 0, z = -298 }, cellSize = 128, bounds = islandBounds(-1040, 0, -298), turn = 3,
		bridge = { from = { x = -136, z = 22 }, to = { x = -400, z = 22 }, half = 14 },
		lightingPreset = "Storm" },
}

return Islands
