--!strict
-- Per-stage spawn roll tables (world spec 4.1). Pure: Config rows and the ready set are passed in.
--
-- A stage lists its species and a weight per rarity (Config.Stages). A spawn picks a rarity by those
-- weights, then a species of that rarity; `spotlight` triples one species within its rarity. Species
-- whose art is not ready (ArtReady) are left out BEFORE the table is built, so a rarity with no
-- spawnable species drops out and the rest renormalise (the same rule as "weights for rarities with
-- no species are dropped").

local StageRolls = {}

export type SpeciesWeight = { id: string, weight: number }
export type RarityBucket = { id: string, rank: number, weight: number, species: { SpeciesWeight }, speciesTotal: number }
export type RollTable = { buckets: { RarityBucket }, total: number }

StageRolls.SPOTLIGHT_MULTIPLIER = 3

-- Species of the stage that exist in Config and are ready, in the stage's own order.
function StageRolls.spawnableSpecies(stage: { species: { string } }, creatureById: { [string]: any }, ready: { [string]: boolean }): { string }
	local out: { string } = {}
	for _, id in stage.species do
		if creatureById[id] ~= nil and ready[id] then
			table.insert(out, id)
		end
	end
	return out
end

-- weightsOverride (the Golden Flock's rarity weights) replaces stage.rarityWeights; rarities it does not
-- list, or that have no spawnable species, are dropped. Returns an empty table when nothing can spawn.
function StageRolls.build(
	stage: { species: { string }, rarityWeights: { [string]: number }, spotlight: string? },
	creatureById: { [string]: any },
	ready: { [string]: boolean },
	rarityRank: { [string]: number },
	weightsOverride: { [string]: number }?
): RollTable
	local weights = weightsOverride or stage.rarityWeights
	local byRarity: { [string]: { SpeciesWeight } } = {}
	for _, id in StageRolls.spawnableSpecies(stage, creatureById, ready) do
		local rarity = creatureById[id].rarity
		local list = byRarity[rarity]
		if not list then
			list = {}
			byRarity[rarity] = list
		end
		table.insert(list, { id = id, weight = if id == stage.spotlight then StageRolls.SPOTLIGHT_MULTIPLIER else 1 })
	end
	local buckets: { RarityBucket } = {}
	local total = 0
	for rarity, list in byRarity do
		local w = weights[rarity]
		if w ~= nil and w > 0 then
			local st = 0
			for _, s in list do
				st += s.weight
			end
			table.insert(buckets, { id = rarity, rank = rarityRank[rarity] or 0, weight = w, species = list, speciesTotal = st })
			total += w
		end
	end
	table.sort(buckets, function(a, b)
		return a.rank < b.rank
	end)
	return { buckets = buckets, total = total }
end

function StageRolls.isEmpty(tbl: RollTable): boolean
	return #tbl.buckets == 0 or tbl.total <= 0
end

-- Rarities the table can produce, lowest first. Feeds TameLogic's `available` (banner odds).
function StageRolls.rarities(tbl: RollTable): { string }
	local out: { string } = {}
	for _, b in tbl.buckets do
		table.insert(out, b.id)
	end
	return out
end

local function pickSpeciesIn(bucket: RarityBucket, rng: () -> number): string
	local x = rng() * bucket.speciesTotal
	for _, s in bucket.species do
		x -= s.weight
		if x < 0 then
			return s.id
		end
	end
	return bucket.species[#bucket.species].id
end

-- Rarity by weight, then species within it. nil when the table is empty.
function StageRolls.pick(tbl: RollTable, rng: () -> number): string?
	if StageRolls.isEmpty(tbl) then
		return nil
	end
	local x = rng() * tbl.total
	for _, b in tbl.buckets do
		x -= b.weight
		if x < 0 then
			return pickSpeciesIn(b, rng)
		end
	end
	return pickSpeciesIn(tbl.buckets[#tbl.buckets], rng) -- float rounding safety
end

-- A species of exactly this rarity (Lucky Lure and Pity picks stay on the player's stage when it has one).
function StageRolls.pickOfRarity(tbl: RollTable, rarity: string, rng: () -> number): string?
	for _, b in tbl.buckets do
		if b.id == rarity then
			return pickSpeciesIn(b, rng)
		end
	end
	return nil
end

-- Probability of each species per spawn, for tests and tuning.
function StageRolls.probabilities(tbl: RollTable): { [string]: number }
	local out: { [string]: number } = {}
	if tbl.total <= 0 then
		return out
	end
	for _, b in tbl.buckets do
		for _, s in b.species do
			out[s.id] = (b.weight / tbl.total) * (s.weight / b.speciesTotal)
		end
	end
	return out
end

-- Paint hits to tame: the rarity's base x the stage's toughness (1.05 ^ (order - 1)), x3 for an Alpha,
-- x the flock multiplier (0.5) for a Golden Flock member.
function StageRolls.hitsNeeded(baseHits: number, toughness: number, alpha: boolean, flock: boolean, alphaMul: number, flockMul: number): number
	local h = baseHits * math.max(1, toughness)
	if alpha then
		h *= alphaMul
	end
	if flock then
		h *= flockMul
	end
	return h
end

-- The Meadow starter: the first species of the order-1 stage. The first tame is always this species,
-- never a random Meadow Common (the 80-stage species list made the old pick random).
function StageRolls.starterSpecies(stages: { { order: number, species: { string } } }): string
	for _, s in stages do
		if s.order == 1 and s.species[1] then
			return s.species[1]
		end
	end
	return "PuffBun"
end

return StageRolls
