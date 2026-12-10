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

return SpawnLogic
