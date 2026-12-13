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

-- Stage rolls (world spec 4.1 and 4.5.7). A stage has its own rarity weights and species list, so
-- altar eggs and free first-entry eggs roll from those instead of the island pool. Luck multiplies the
-- luckAffected rarities, as in pickSpawnRarity.
local function stageWeightList(rarities: { Rarity }, weights: { [string]: number }, luck: number): ({ { id: string, w: number } }, number)
	local list = {}
	local total = 0
	for _, r in rarities do
		local base = weights[r.id]
		if r.spawnWeight ~= nil and base ~= nil and base > 0 then
			local w = base * (if r.luckAffected then luck else 1)
			table.insert(list, { id = r.id, w = w })
			total += w
		end
	end
	return list, total
end

function Rolls.pickStageRarity(rarities: { Rarity }, weights: { [string]: number }, luck: number, rng: Rng): string
	local list, total = stageWeightList(rarities, weights, luck)
	if #list == 0 or total <= 0 then
		error("Rolls.pickStageRarity: the stage has no spawnable rarity")
	end
	local x = rng() * total
	for _, e in list do
		x -= e.w
		if x < 0 then
			return e.id
		end
	end
	return list[#list].id
end

-- A species of `rarity` from the stage's own list; the spotlight species counts triple within its rarity.
function Rolls.pickStageSpecies(creatures: { Creature }, species: { string }, rarity: string, spotlight: string?, rng: Rng): string
	local rarityOf: { [string]: string } = {}
	for _, c in creatures do
		rarityOf[c.id] = c.rarity
	end
	local pool: { string } = {}
	local weights: { number } = {}
	local total = 0
	for _, id in species do
		if rarityOf[id] == rarity then
			local w = if id == spotlight then 3 else 1
			table.insert(pool, id)
			table.insert(weights, w)
			total += w
		end
	end
	if #pool == 0 then
		error("Rolls.pickStageSpecies: no " .. rarity .. " species in the stage list")
	end
	local x = rng() * total
	for i, id in pool do
		x -= weights[i]
		if x < 0 then
			return id
		end
	end
	return pool[#pool]
end

-- "1 in N" for a stage roll: Common..Legendary from the stage weights, Mythic/Secret from tameOneIn.
function Rolls.stageOddsOneIn(rarities: { Rarity }, weights: { [string]: number }, rarity: string, luck: number): number
	local r: Rarity? = nil
	for _, x in rarities do
		if x.id == rarity then
			r = x
		end
	end
	if r == nil then
		return math.huge
	end
	local p: number
	if r.tameOneIn ~= nil then
		p = math.min(1, (if r.luckAffected then luck else 1) / r.tameOneIn)
	else
		local list, total = stageWeightList(rarities, weights, luck)
		p = 0
		for _, e in list do
			if e.id == rarity and total > 0 then
				p = e.w / total
			end
		end
	end
	if p <= 0 then
		return math.huge
	end
	return math.max(1, math.floor(1 / p + 0.5))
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

-- The finish worth more (by incomeMultiplier); ties keep `a`.
function Rolls.betterFinish(finishes: { Finish }, a: string, b: string): string
	local va, vb = 0, 0
	for _, f in finishes do
		if f.id == a then
			va = f.incomeMultiplier
		end
		if f.id == b then
			vb = f.incomeMultiplier
		end
	end
	return if vb > va then b else a
end

-- Late-stage finish bonus (Stage.finishLuck, local stages 13 to 20, Economy 12 Dec): a second finish roll
-- at luck x (finishLuck - 1); the better of `rolled` and the bonus wins. finishLuck 3 roughly triples the
-- chance of any finish. No bonus (and no rng use) when finishLuck is nil or <= 1.
function Rolls.stageFinishBonus(finishes: { Finish }, rolled: string, luck: number, finishLuck: number?, rng: Rng): string
	if finishLuck == nil or finishLuck ~= finishLuck or finishLuck <= 1 then
		return rolled
	end
	local bonus = Rolls.rollFinish(finishes, luck * (finishLuck - 1), rng)
	return Rolls.betterFinish(finishes, rolled, bonus)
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

------------------------------------------------------------------------ pass 4: rarity by island
-- docs/pass4_design.md section 2. `tables` is Config.RarityTables: every island has 4 bands of 5 stages, each
-- with its own weights, a ceiling (the best rarity that band can EVER give, from any source) and its own
-- Mythic and Secret odds. Higher islands and later bands are always better, so a super-rare cannot come from an
-- early island. Everything below is pure: the tables are passed in.

export type Band = { weights: { [string]: number }, ceiling: string, mythicOneIn: number, secretOneIn: number }
export type VariantLuck = { variant: number?, rare: number? }

function Rolls.bandOf(stageIndex: number): number
	local i = if type(stageIndex) == "number" and stageIndex == stageIndex then stageIndex else 1
	return math.clamp(math.floor((i - 1) / 5) + 1, 1, 4)
end

-- nil for an island with no table (Home): callers then give nothing above the species roll.
function Rolls.bandFor(tables: any, islandId: string, stageIndex: number): Band?
	local bands = tables.bands[islandId]
	if bands == nil then
		return nil
	end
	return bands[Rolls.bandOf(stageIndex)]
end

local function rankOf(rarities: { Rarity }, id: string): number
	local r = rarityById(rarities, id)
	return if r then r.rank else 0
end
Rolls.rankOf = rankOf

-- Rank of the best rarity that stage band can give (0 for an unknown island: nothing is allowed).
function Rolls.ceilingRank(rarities: { Rarity }, tables: any, islandId: string, stageIndex: number): number
	local band = Rolls.bandFor(tables, islandId, stageIndex)
	return if band then rankOf(rarities, band.ceiling) else 0
end

function Rolls.allowedAt(rarities: { Rarity }, tables: any, islandId: string, stageIndex: number, rarity: string): boolean
	local rank = rankOf(rarities, rarity)
	return rank >= 1 and rank <= Rolls.ceilingRank(rarities, tables, islandId, stageIndex)
end

-- Stage.rarityWeights for a stage: its band's row, keeping only rarities that have a species on the stage and
-- a weight above 0 (a dropped rarity leaves the others' ratios as they were, because rolls normalise).
function Rolls.stageWeights(tables: any, creatures: { Creature }, stage: { island: string, index: number, species: { string } }): { [string]: number }
	local band = Rolls.bandFor(tables, stage.island, stage.index)
	local out: { [string]: number } = {}
	if band == nil then
		return out
	end
	local rarityOf: { [string]: string } = {}
	for _, c in creatures do
		rarityOf[c.id] = c.rarity
	end
	for _, id in stage.species do
		local r = rarityOf[id]
		local w = if r ~= nil then band.weights[r] else nil
		if w ~= nil and w > 0 then
			out[r] = w
		end
	end
	return out
end

-- Luck that counts on the Mythic and Secret rolls: capped per island (Meadow 1: luck does nothing there).
function Rolls.rareLuck(tables: any, islandId: string, luck: number): number
	local cap = tables.rareLuckCap[islandId] or 1
	local l = if type(luck) == "number" and luck == luck and luck > 0 then luck else 1
	return math.max(1, math.min(cap, l))
end

-- Chance of a Mythic and of a Secret on one tame in that band, after the capped luck. 0 when the band's
-- ceiling is below that rarity or its oneIn is 0 ("never").
function Rolls.bandUpgradeChances(rarities: { Rarity }, tables: any, islandId: string, stageIndex: number, luck: number): (number, number)
	local band = Rolls.bandFor(tables, islandId, stageIndex)
	if band == nil then
		return 0, 0
	end
	local ceiling = rankOf(rarities, band.ceiling)
	local l = Rolls.rareLuck(tables, islandId, luck)
	local pMythic, pSecret = 0, 0
	if band.mythicOneIn > 0 and ceiling >= rankOf(rarities, "Mythic") then
		pMythic = math.min(1, l / band.mythicOneIn)
	end
	if band.secretOneIn > 0 and ceiling >= rankOf(rarities, "Secret") then
		pSecret = math.min(1, l / band.secretOneIn)
	end
	return pMythic, pSecret
end

-- The tame-time roll for that band: "Secret", "Mythic" or nil. One draw, Secret first. forceMythic (Mythic
-- pity) gives a Mythic when the band allows one at all; it never breaks a ceiling.
function Rolls.rollTameUpgradeAt(rarities: { Rarity }, tables: any, islandId: string, stageIndex: number, luck: number, rng: Rng, forceMythic: boolean?): string?
	local pMythic, pSecret = Rolls.bandUpgradeChances(rarities, tables, islandId, stageIndex, luck)
	local x = rng()
	if x < pSecret then
		return "Secret"
	elseif x < pSecret + pMythic then
		return "Mythic"
	end
	if forceMythic and pMythic > 0 then
		return "Mythic"
	end
	return nil
end

-- "1 in N" for the banner: Common..Legendary from the stage weights, Mythic and Secret from the band.
function Rolls.bandOddsOneIn(rarities: { Rarity }, tables: any, weights: { [string]: number }, rarity: string, islandId: string, stageIndex: number, luck: number): number
	local r = rarityById(rarities, rarity)
	if r == nil then
		return math.huge
	end
	local p = 0
	if r.spawnWeight == nil then
		local pMythic, pSecret = Rolls.bandUpgradeChances(rarities, tables, islandId, stageIndex, luck)
		p = if rarity == "Secret" then pSecret else pMythic
	else
		local list, total = stageWeightList(rarities, weights, luck)
		for _, e in list do
			if e.id == rarity and total > 0 then
				p = e.w / total
			end
		end
	end
	if p <= 0 then
		return math.huge
	end
	return math.max(1, math.floor(1 / p + 0.5))
end

-- A species of the highest rarity at or under maxRank from a stage's own list (the ceiling backstop: what a
-- tame above the band's ceiling is turned into). nil when the stage has nothing that low.
function Rolls.pickAtOrBelow(rarities: { Rarity }, creatures: { Creature }, species: { string }, maxRank: number, rng: Rng): (string?, string?)
	local rarityOf: { [string]: string } = {}
	for _, c in creatures do
		rarityOf[c.id] = c.rarity
	end
	local bestRank, pool = 0, {} :: { string }
	for _, id in species do
		local rarity = rarityOf[id]
		local rank = if rarity then rankOf(rarities, rarity) else 0
		if rank >= 1 and rank <= maxRank then
			if rank > bestRank then
				bestRank, pool = rank, { id }
			elseif rank == bestRank then
				table.insert(pool, id)
			end
		end
	end
	if #pool == 0 then
		return nil, nil
	end
	local id = pool[math.min(#pool, math.floor(rng() * #pool) + 1)]
	return id, rarityOf[id]
end

------------------------------------------------------------------------ pass 4: Shiny and Gold (variants)
-- The finish ladder under its pass 4 odds (tables.variants): one roll per tame, rarest first, first hit wins.
-- oneIn is per island (0 = never there). Variant luck is capped separately (tables.variantLuckCap) so a luck
-- stack cannot make Gold routine. The saved ids do not change: WetPaint is Shiny, Prism is Gold.
function Rolls.variantLuck(tables: any, luck: number): number
	local l = if type(luck) == "number" and luck == luck and luck > 0 then luck else 1
	return math.max(1, math.min(tables.variantLuckCap or 5, l))
end

-- Chance of each variant on one roll on that island: { { finishId, p } }, rarest first.
function Rolls.variantChances(tables: any, islandId: string, luck: number): { { finishId: string, p: number } }
	local l = Rolls.variantLuck(tables, luck)
	local out = {}
	for _, v in tables.variants do
		local oneIn = v.oneIn[islandId] or 0
		if oneIn > 0 then
			table.insert(out, { finishId = v.finishId, p = math.min(1, l / oneIn), oneIn = oneIn })
		end
	end
	table.sort(out, function(a: any, b: any)
		return a.oneIn > b.oneIn
	end)
	return out
end

function Rolls.rollVariant(tables: any, islandId: string, luck: number, rng: Rng): string
	for _, v in Rolls.variantChances(tables, islandId, luck) do
		if rng() < v.p then
			return v.finishId
		end
	end
	return "None"
end

-- The better of two variants by pet multiplier ("None" loses to everything); ties keep `a`.
function Rolls.betterVariant(tables: any, a: string, b: string): string
	local function value(id: string): number
		for _, v in tables.variants do
			if v.finishId == id then
				return v.petMultiplier
			end
		end
		return 0
	end
	return if value(b) > value(a) then b else a
end

-- All the variant rolls of one tame: the base roll, the late-stage bonus roll (Stage.finishLuck, at
-- luck x (finishLuck - 1)) and a second full roll for the tree's Master Tamer. The best one is kept.
function Rolls.rollTameVariant(tables: any, islandId: string, luck: number, finishLuck: number?, secondRoll: boolean, rng: Rng): string
	local best = Rolls.rollVariant(tables, islandId, luck, rng)
	if finishLuck ~= nil and finishLuck == finishLuck and finishLuck > 1 then
		best = Rolls.betterVariant(tables, best, Rolls.rollVariant(tables, islandId, luck * (finishLuck - 1), rng))
	end
	if secondRoll then
		best = Rolls.betterVariant(tables, best, Rolls.rollVariant(tables, islandId, luck, rng))
	end
	return best
end

------------------------------------------------------------------------ pass 4: pity per island
-- Tames without a Legendary (kind "Legendary") or a Mythic (kind "Mythic") before one is given on that island
-- band. 0 = pity is off there: before the island's fromBand, where the number is 0, or where the band's
-- ceiling is below that rarity (pity never breaks a ceiling).
function Rolls.pityThreshold(rarities: { Rarity }, tables: any, islandId: string, stageIndex: number, kind: string): number
	local row = tables.pity[islandId]
	local band = Rolls.bandFor(tables, islandId, stageIndex)
	if row == nil or band == nil or Rolls.bandOf(stageIndex) < (row.fromBand or 1) then
		return 0
	end
	local every = if kind == "Mythic" then row.mythicEvery else row.legendaryEvery
	if type(every) ~= "number" or every <= 0 or rankOf(rarities, band.ceiling) < rankOf(rarities, kind) then
		return 0
	end
	if kind == "Mythic" and band.mythicOneIn <= 0 then
		return 0
	end
	return every
end

return Rolls
