--!strict
-- Rarity, species and finish rolls. Pure: config and rng are passed in, nothing is required.
-- rng is a function returning a float in [0, 1).

export type Rarity = {
	id: string,
	rank: number,
	spawnWeight: number?,
	tameOneIn: number?,
	luckAffected: boolean,
}
export type Creature = { id: string, rarity: string, island: string? }
export type Finish = { id: string, oneIn: number?, incomeMultiplier: number }
type Rng = () -> number

local Rolls = {}

local function toSet(list: { string }): { [string]: boolean }
	local s = {}
	for _, v in list do
		s[v] = true
	end
	return s
end

-- Rarities (Common..Legendary) that an island actually has species for, optionally at or above
-- minRank. Callers feed this to pickSpawnRarity so a roll never lands on an empty bucket.
function Rolls.availableRarities(rarities: { Rarity }, creatures: { Creature }, islandId: string, minRank: number?): { string }
	local has: { [string]: boolean } = {}
	for _, c in creatures do
		if c.island == islandId then
			has[c.rarity] = true
		end
	end
	local out = {}
	for _, r in rarities do
		if r.spawnWeight ~= nil and has[r.id] and r.rank >= (minRank or 1) then
			table.insert(out, r.id)
		end
	end
	return out
end

local function adjustedWeights(rarities: { Rarity }, available: { string }, luck: number): ({ { id: string, w: number } }, number)
	local set = toSet(available)
	local list = {}
	local total = 0
	for _, r in rarities do
		if r.spawnWeight ~= nil and set[r.id] then
			local w = r.spawnWeight * (if r.luckAffected then luck else 1)
			table.insert(list, { id = r.id, w = w })
			total += w
		end
	end
	return list, total
end

function Rolls.pickSpawnRarity(rarities: { Rarity }, available: { string }, luck: number, rng: Rng): string
	local list, total = adjustedWeights(rarities, available, luck)
	if #list == 0 or total <= 0 then
		error("Rolls.pickSpawnRarity: no spawnable rarity in 'available'")
	end
	local x = rng() * total
	for _, e in list do
		x -= e.w
		if x < 0 then
			return e.id
		end
	end
	return list[#list].id -- float rounding safety
end

function Rolls.pickSpecies(creatures: { Creature }, islandId: string, rarity: string, rng: Rng): string
	local pool = {}
	for _, c in creatures do
		if c.island == islandId and c.rarity == rarity then
			table.insert(pool, c.id)
		end
	end
	if #pool == 0 then
		-- Misconfigured island: fall back to any creature of the island rather than break a tame.
		for _, c in creatures do
			if c.island == islandId then
				table.insert(pool, c.id)
			end
		end
	end
	if #pool == 0 then
		error("Rolls.pickSpecies: island " .. islandId .. " has no creatures")
	end
	return pool[math.min(#pool, math.floor(rng() * #pool) + 1)]
end

local function rarityById(rarities: { Rarity }, id: string): Rarity?
	for _, r in rarities do
		if r.id == id then
			return r
		end
	end
	return nil
end

-- Chance of a Mythic or Secret on this tame, after luck. One draw: Secret band first, then Mythic.
function Rolls.tameUpgradeChances(rarities: { Rarity }, luck: number): (number, number)
	local pMythic, pSecret = 0, 0
	local m, s = rarityById(rarities, "Mythic"), rarityById(rarities, "Secret")
	if m and m.tameOneIn then
		pMythic = math.min(1, (if m.luckAffected then luck else 1) / m.tameOneIn)
	end
	if s and s.tameOneIn then
		pSecret = math.min(1, (if s.luckAffected then luck else 1) / s.tameOneIn)
	end
	return pMythic, pSecret
end

function Rolls.rollTameUpgrade(rarities: { Rarity }, luck: number, rng: Rng): string?
	local pMythic, pSecret = Rolls.tameUpgradeChances(rarities, luck)
	local x = rng()
	if x < pSecret then
		return "Secret"
	elseif x < pSecret + pMythic then
		return "Mythic"
	end
	return nil
end

function Rolls.pickRareSpecies(creatures: { Creature }, rarity: string, rng: Rng): string
	local pool = {}
	for _, c in creatures do
		if c.rarity == rarity then
			table.insert(pool, c.id)
		end
	end
	if #pool == 0 then
		error("Rolls.pickRareSpecies: no creature of rarity " .. rarity)
	end
	return pool[math.min(#pool, math.floor(rng() * #pool) + 1)]
end

-- Rarest first, first hit wins. Luck multiplies every chance except None.
function Rolls.rollFinish(finishes: { Finish }, luck: number, rng: Rng): string
	local ordered: { Finish } = {}
	local fallback = "None"
	for _, f in finishes do
		if f.oneIn ~= nil then
			table.insert(ordered, f)
		else
			fallback = f.id
		end
	end
	table.sort(ordered, function(a, b)
		return (a.oneIn :: number) > (b.oneIn :: number)
	end)
	for _, f in ordered do
		if rng() < math.min(1, luck / (f.oneIn :: number)) then
			return f.id
		end
	end
	return fallback
end

-- "1 in N" for the banner, after luck, rounded to a whole number (never below 1).
function Rolls.oddsOneIn(rarities: { Rarity }, rarity: string, available: { string }, luck: number): number
	local r = rarityById(rarities, rarity)
	if not r then
		return math.huge
	end
	local p: number
	if r.tameOneIn ~= nil then
		p = math.min(1, (if r.luckAffected then luck else 1) / r.tameOneIn)
	else
		local list, total = adjustedWeights(rarities, available, luck)
		p = 0
		for _, e in list do
			if e.id == rarity then
				p = e.w / total
			end
		end
	end
	if p <= 0 then
		return math.huge
	end
	return math.max(1, math.floor(1 / p + 0.5))
end

return Rolls
