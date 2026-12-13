--!strict
-- Spawn bookkeeping maths. Pure.

local SpawnLogic = {}

-- Weighted pick over { [id]: weight }. Keys are sorted so a seeded rng is deterministic.
function SpawnLogic.weightedPick(weights: { [string]: number }, rng: () -> number): string?
	local keys: { string } = {}
	local total = 0
	for k, w in weights do
		if w > 0 then
			table.insert(keys, k)
			total += w
		end
	end
	if #keys == 0 then
		return nil
	end
	table.sort(keys)
	local pick = rng() * total
	for _, k in keys do
		pick -= weights[k]
		if pick <= 0 then
			return k
		end
	end
	return keys[#keys]
end

function SpawnLogic.filterWeights(weights: { [string]: number }, allowed: { [string]: boolean }): { [string]: number }
	local out: { [string]: number } = {}
	for k, w in weights do
		if allowed[k] then
			out[k] = w
		end
	end
	return out
end

-- One spawn per respawn interval, and only while below the cap.
function SpawnLogic.shouldSpawn(now: number, nextSpawnAt: number, alive: number, maxAlive: number): boolean
	return alive < maxAlive and now >= nextSpawnAt
end

function SpawnLogic.flockCount(players: number, perPlayer: number, minCount: number, maxCount: number): number
	return math.clamp(players * perPlayer, minCount, maxCount)
end

-- Which spawn path an island uses. Per-stage spawning is on for an island once any of its stages has
-- SpawnZone parts with a StageId; until then the legacy whole-island path keeps running so today's place
-- is untouched. Workspace attribute CreatureStageSpawning ("On" | "Off") forces it for play-testing.
function SpawnLogic.useStageSpawning(islandHasStageZones: boolean, override: any): boolean
	if override == "Off" then
		return false
	end
	return islandHasStageZones -- "On" cannot conjure geometry: it still needs zones to spawn into
end

-- Rarity ceiling (pass 4): keeps only the weights whose rarity `allowed` accepts (the runtime passes
-- Rolls.allowedAt for the island band that applies). Used for lure, pity, flock and Golden Flock weights.
function SpawnLogic.capWeights(weights: { [string]: number }, allowed: (string) -> boolean): { [string]: number }
	local out: { [string]: number } = {}
	for r, w in weights do
		if w > 0 and allowed(r) then
			out[r] = w
		end
	end
	return out
end

-- The stage order whose ceiling applies to a tame: the creature's own stage, but never above the tamer's
-- highest stage (a hub flock member drawn for a veteran must not hand a newcomer a rarity above their band).
function SpawnLogic.tameStageOrder(creatureOrder: number?, tamerHighest: number): number
	local h = math.max(1, math.floor(tamerHighest))
	if creatureOrder == nil then
		return h
	end
	return math.min(creatureOrder, h)
end

return SpawnLogic
