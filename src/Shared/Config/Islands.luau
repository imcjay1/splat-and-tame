--!strict
-- Islands in travel order. Pure data. Each island is a 5 x 5 grid of 128-stud cells holding 20 stages
-- (Config.Stages); the hub ("Home") holds the 8 plots.
--
-- Since the 80-stage world (world spec 3 and 4.5.6): an island is unlocked when its <id>_01 stage is,
-- and that stage's gate is the island gate. Keep this file for displayName, palette, music, origin,
-- bounds and lightingPreset.
-- unlock: DEPRECATED. It is the pre-stage rule the current Data engine still reads (UnlockIsland,
--   autoUnlock). Economy deletes the values (leaving {}) in the same change that moves unlocking to
--   stage gates; until then they stay so the live game does not open every island for free.
-- maxAlive and respawnSeconds: unused once spawning is per stage (Stage.maxAlive, Stage.respawnSeconds).
-- origin: north-west corner at stage-1 floor level; stage cells run +x (columns) and +z (rows).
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
		origin = { x = -320, y = 0, z = -880 }, cellSize = 128, bounds = islandBounds(-320, 0, -880),
		lightingPreset = "Meadow" },
	{ id = "Candy", order = 2, displayName = "Sugar Shelf", unlock = { tames = 3 }, maxAlive = 14, respawnSeconds = 4,
		palette = { 0xFF8FC7, 0x8FF0D0, 0xFFF1A8 }, music = "Candy",
		origin = { x = 480, y = 40, z = -1360 }, cellSize = 128, bounds = islandBounds(480, 40, -1360),
		lightingPreset = "Candy" },
	{ id = "Crystal", order = 3, displayName = "Glassreach", unlock = { blasterRangeLevel = 4, coins = 1500 },
		maxAlive = 12, respawnSeconds = 5, palette = { 0x9AD8FF, 0xC9B6FF, 0xFFFFFF }, music = "Crystal",
		origin = { x = -1120, y = 80, z = -1360 }, cellSize = 128, bounds = islandBounds(-1120, 80, -1360),
		lightingPreset = "Crystal" },
	{ id = "Storm", order = 4, displayName = "Thunderhead", unlock = { blasterRangeLevel = 8, coins = 40000 },
		maxAlive = 10, respawnSeconds = 6, palette = { 0x3C4A5C, 0x3FE0D0, 0xFFE14D }, music = "Storm",
		origin = { x = -320, y = 140, z = -1840 }, cellSize = 128, bounds = islandBounds(-320, 140, -1840),
		lightingPreset = "Storm" },
}

return Islands
