--!strict
-- Pass 11 QA2: the first minutes stay at home (Config.FirstSession.home). A Studio retest of main 620bd5eb found that
-- after the first tame nothing respawned near the plot and the guide sent the player ~212 studs to the Clover Steps
-- gate. Since 22 Dec only the first few animals (untilTames) come to the pad; the rest are on the islands. The first gate can be opened
-- from beside the spawn pad. Pure (no requires, no Roblox globals): the server runs it, Lune tests it.

local HomeStart = {}

export type Cfg = { enabled: boolean, creatures: number, untilStage: number, untilTames: number, nearStuds: number, minStuds: number, maxStuds: number, gateStuds: number }

local function num(v: any, d: number): number
	return if type(v) == "number" then v else d
end

-- True while the home phase runs for this save: the first tame is made, fewer than untilTames are, and the gate is shut.
function HomeStart.active(cfg: Cfg?, highestStage: number?, tames: number?): boolean
	if not cfg or not cfg.enabled then
		return false
	end
	local n = num(tames, 0)
	return num(highestStage, 1) < cfg.untilStage and n >= 1 and n < num(cfg.untilTames, 2)
end

-- How many starters to add now: the target count less the live ones, and none when the player has walked away from
-- home (they are then on the island, where its own spawners work).
function HomeStart.toSpawn(cfg: Cfg?, highestStage: number?, tames: number?, liveStarters: number, distToSpawn: number): number
	if not HomeStart.active(cfg, highestStage, tames) then
		return 0
	end
	local c = cfg :: Cfg
	if distToSpawn > c.nearStuds then
		return 0
	end
	return math.max(0, c.creatures - liveStarters)
end

-- How far from the spawn pad the k-th starter appears (spread across minStuds..maxStuds).
function HomeStart.ringStuds(cfg: Cfg, k: number, roll: number): number
	local span = cfg.maxStuds - cfg.minStuds
	local base = cfg.minStuds + span * ((k - 1) % 3) / 2
	return math.clamp(base + (roll - 0.5) * span * 0.3, cfg.minStuds, cfg.maxStuds)
end

-- The tutorial gate (the stage whose order is untilStage) may open from within gateStuds of the player's own spawn
-- pad while the tutorial runs. Any other gate, or after the tutorial, still needs the player at the gate.
function HomeStart.gateFromHome(cfg: Cfg?, stageOrder: number, tutorialDone: boolean, distToSpawn: number?): boolean
	if not cfg or not cfg.enabled or tutorialDone then
		return false
	end
	if stageOrder ~= cfg.untilStage or distToSpawn == nil then
		return false
	end
	return distToSpawn <= cfg.gateStuds
end

return HomeStart
