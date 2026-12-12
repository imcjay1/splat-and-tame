--!strict
-- Wild spawn caps per stage, scaled by the players present (Economy, 12 Dec). Pure.
--
-- Stage.maxAlive (8..12) and Stage.respawnSeconds are tuned for ONE player. They are shared per stage, so
-- with several players in one stage each got a fraction of the creatures and early pacing ran 2 to 4 times
-- slower than the model. With n players in or near the stage (n >= 1):
--   maxAlive = min(maxAliveCap, base + ceil(base x extraAlivePerPlayer x (n - 1)))
--   respawn  = max(minRespawnSeconds, base / (1 + respawnSpeedupPerPlayer x (n - 1)))
-- The server-wide cap (World.MaxLiveCreatures) still applies on top. Config: Economy.spawn.
-- Creatures wires this into its per-stage spawner (request in the econ1 hand-back).

export type SpawnConfig = {
	extraAlivePerPlayer: number,
	maxAliveCap: number,
	respawnSpeedupPerPlayer: number,
	minRespawnSeconds: number,
}

local Spawning = {}

local function players(n: number?): number
	if type(n) ~= "number" or n ~= n or n < 1 then
		return 1
	end
	return math.floor(n)
end

function Spawning.maxAlive(base: number, playersPresent: number?, cfg: SpawnConfig): number
	local n = players(playersPresent)
	local extra = math.ceil(base * cfg.extraAlivePerPlayer * (n - 1))
	return math.max(base, math.min(cfg.maxAliveCap, base + extra))
end

function Spawning.respawnSeconds(base: number, playersPresent: number?, cfg: SpawnConfig): number
	local n = players(playersPresent)
	return math.max(math.min(base, cfg.minRespawnSeconds), base / (1 + cfg.respawnSpeedupPerPlayer * (n - 1)))
end

-- Both at once, for a Config.Stages row.
function Spawning.forStage(stage: { maxAlive: number, respawnSeconds: number }, playersPresent: number?, cfg: SpawnConfig): (number, number)
	return Spawning.maxAlive(stage.maxAlive, playersPresent, cfg), Spawning.respawnSeconds(stage.respawnSeconds, playersPresent, cfg)
end

return Spawning
