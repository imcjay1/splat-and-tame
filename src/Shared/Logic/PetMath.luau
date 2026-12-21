--!strict
-- Pet maths. Pure: every Config table (and Logic/Design4) is passed in, nothing is required.
--
-- PASS 4 (docs/pass4_design.md section 3) is the section at the bottom: power, boosts, pet levels bought with
-- coins once the banked XP is there, copies and fusion, the auto-attack numbers, variants and fuse tiers. It
-- reads Config.PetPower through a context table (PetMath.context) and calls Design4 for every shared formula,
-- so the pets server, the pets UI and the tests cannot disagree. tests/pets_petmath.spec.luau pins it.
--
-- LEGACY (world spec 5.1, Config.Pets): the functions from here to the pass 4 banner. The pets server no
-- longer uses the trait-value ones (traitValue, sumPets, sumBuffs, bestSet, levelOf, addXp); they stay only
-- because Server/Data/Engine and the pets client still call them. Slots (slotTotal, slotLimit, slotsEarned)
-- and walkSpeed are unchanged in pass 4 and are not legacy.

export type Cfg = {
	traitBase: { [string]: number },
	finishMultiplier: { [string]: number },
	levelBonus: number,
	maxLevel: number,
	xpBase: number,
	xpStep: number,
	caps: { [string]: number },
	traits: { string },
	slotsMax: number,
	passSlots: number,
	islandTier: { [string]: number }?, -- IslandId -> trait multiplier for creatures tamed there (12 Dec)
}
export type PetEntry = { trait: string, rarity: string, finish: string, level: number, islandId: string? }
export type Progress = { level: number, xpIntoLevel: number, xpToNext: number, maxed: boolean }
export type StageRow = { order: number, id: string, firstEntry: { { kind: string } } }

local PetMath = {}

-- XP needed to go from `level` to level + 1 (0 at the maximum level).
function PetMath.xpToNext(level: number, cfg: Cfg): number
	if level >= cfg.maxLevel then
		return 0
	end
	return cfg.xpBase + cfg.xpStep * math.max(1, math.floor(level))
end

-- Lifetime XP at which `level` is first reached (level 1 = 0). Level 25 needs 1,344 with the shipped numbers.
function PetMath.totalXpForLevel(level: number, cfg: Cfg): number
	local total = 0
	for l = 1, math.min(math.floor(level), cfg.maxLevel) - 1 do
		total += cfg.xpBase + cfg.xpStep * l
	end
	return total
end

-- Bad input (nil, NaN, negative) reads as 0 XP so a corrupt save can never produce level 0 or NaN.
local function cleanXp(xp: any): number
	if type(xp) ~= "number" or xp ~= xp or xp < 0 or xp == math.huge then
		return 0
	end
	return xp
end

function PetMath.progress(xp: any, cfg: Cfg): Progress
	local left = cleanXp(xp)
	local level = 1
	while level < cfg.maxLevel do
		local need = cfg.xpBase + cfg.xpStep * level
		if left < need then
			return { level = level, xpIntoLevel = left, xpToNext = need, maxed = false }
		end
		left -= need
		level += 1
	end
	return { level = level, xpIntoLevel = 0, xpToNext = 0, maxed = true }
end

-- Level only (number). Engine uses this; levelFromXp below is the (level, into, need) form Pets expects.
function PetMath.levelOf(xp: any, cfg: Cfg): number
	return PetMath.progress(xp, cfg).level
end

-- Same shape as Pets' PetMathLocal.levelFromXp so Pets can switch to this module by renaming the require:
-- level, xp into the current level, xp still needed for the next (0 at the cap).
function PetMath.levelFromXp(xp: any, cfg: Cfg): (number, number, number)
	local p = PetMath.progress(xp, cfg)
	return p.level, p.xpIntoLevel, p.xpToNext
end

-- Section 5.1: every tame gives EACH equipped pet XP equal to the tamed creature's rarity rank, so the
-- "split" across pets is the full amount per pet (Services.DataService.addPetXp: "splits it across
-- equipped pets"). Zero pets means nobody gets any.
function PetMath.splitXp(amount: number, petCount: number): number
	if petCount <= 0 or amount ~= amount or amount <= 0 or amount == math.huge then
		return 0
	end
	return math.floor(amount)
end

-- Adds XP and reports the level change: (newXp, oldLevel, newLevel).
function PetMath.addXp(xp: any, gain: number, cfg: Cfg): (number, number, number)
	local old = cleanXp(xp)
	local new = old + math.max(0, gain)
	return new, PetMath.levelOf(old, cfg), PetMath.levelOf(new, cfg)
end

-- Island tier (Config.Pets.islandTier): a pet from a later island is stronger, so better islands give
-- better pets. Unknown or missing islands read as 1.
function PetMath.islandTier(islandId: string?, cfg: Cfg): number
	local tiers = cfg.islandTier
	if tiers == nil or islandId == nil then
		return 1
	end
	local v = tiers[islandId]
	if type(v) ~= "number" or v ~= v or v <= 0 then
		return 1
	end
	return v
end

-- islandId (optional, where the creature was tamed) applies the island tier; leaving it out gives tier 1.
function PetMath.traitValue(rarity: string, finish: string, level: number, cfg: Cfg, islandId: string?): number
	local base = cfg.traitBase[rarity]
	local mult = cfg.finishMultiplier[finish] or cfg.finishMultiplier["None"] or 1
	if base == nil then
		return 0
	end
	local lv = math.max(1, math.min(cfg.maxLevel, math.floor(level)))
	return base * mult * (1 + cfg.levelBonus * (lv - 1)) * PetMath.islandTier(islandId, cfg)
end

-- Pets' name for totalXpForLevel.
function PetMath.xpForLevel(level: number, cfg: Cfg): number
	return PetMath.totalXpForLevel(level, cfg)
end

function PetMath.zeroBuffs(cfg: Cfg): { [string]: number }
	local out = {}
	for _, trait in cfg.traits do
		out[trait] = 0
	end
	return out
end

-- Adds already-valued entries per trait, then applies each trait's cap. Every trait is present in the
-- result (0 when nothing feeds it). Same contract as Pets' PetMathLocal.sumBuffs.
export type Entry = { trait: string, value: number }
function PetMath.sumBuffs(entries: { Entry }, cfg: Cfg): { [string]: number }
	local out = PetMath.zeroBuffs(cfg)
	for _, e in entries do
		if out[e.trait] ~= nil and e.value == e.value and e.value > 0 then
			out[e.trait] += e.value
		end
	end
	for trait, v in out do
		out[trait] = math.min(v, cfg.caps[trait] or v)
	end
	return out
end

-- Convenience for Engine: values each equipped pet (rarity, finish, level) then sums.
function PetMath.sumPets(pets: { PetEntry }, cfg: Cfg): { [string]: number }
	local entries: { Entry } = {}
	for _, p in pets do
		table.insert(entries, { trait = p.trait, value = PetMath.traitValue(p.rarity, p.finish, p.level, cfg, p.islandId) })
	end
	return PetMath.sumBuffs(entries, cfg)
end

-- Clamps a hand-over of buffs (Pets -> Economy) to finite, non-negative, capped numbers.
function PetMath.sanitiseBuffs(buffs: any, cfg: Cfg): { [string]: number }
	local out = PetMath.zeroBuffs(cfg)
	if type(buffs) ~= "table" then
		return out
	end
	for _, trait in cfg.traits do
		local v = buffs[trait]
		if type(v) == "number" and v == v and v > 0 and v ~= math.huge then
			out[trait] = math.min(v, cfg.caps[trait] or v)
		end
	end
	return out
end

-- Slots a player may fill: the stage-earned slots (never above slotsMax) plus the pass.
function PetMath.slotLimit(earnedSlots: number, hasPass: boolean, cfg: Cfg): number
	local base = math.max(0, math.min(cfg.slotsMax, math.floor(earnedSlots)))
	return base + (if hasPass then cfg.passSlots else 0)
end

-- Stage orders whose first entry grants a pet slot (3, 8, 15, 21, 30 with the shipped Config.Stages).
function PetMath.slotStageOrders(stages: { StageRow }): { number }
	local out = {}
	for _, st in stages do
		for _, r in st.firstEntry do
			if r.kind == "PetSlot" then
				table.insert(out, st.order)
			end
		end
	end
	table.sort(out)
	return out
end

-- Slots earned from the stages the player has visited (first entry reached), at most slotsMax.
-- Derived rather than counted so granting twice or migrating can never drift.
function PetMath.slotsEarned(stageVisited: { [string]: boolean }, stages: { StageRow }, cfg: Cfg): number
	local n = 0
	for _, st in stages do
		if stageVisited[st.id] == true then
			for _, r in st.firstEntry do
				if r.kind == "PetSlot" then
					n += 1
				end
			end
		end
	end
	return math.min(n, cfg.slotsMax)
end

-- Walk speed with the Speed buff (16 base, +40% cap = 22.4), for World.
function PetMath.walkSpeed(base: number, speedBuff: number, cfg: Cfg): number
	return base * (1 + math.min(math.max(0, speedBuff), cfg.caps.Speed or speedBuff))
end

-- Slots the player may fill: saved pets.slots, floored by the PetSlot stages already visited (so a missed
-- increment cannot lock an earned slot), never above slotsMax, plus the pass. Same as PetMathLocal.slotTotal.
function PetMath.slotTotal(savedSlots: number?, visitedSlotStages: number, passOwned: boolean, cfg: Cfg): number
	local saved = if type(savedSlots) == "number" and savedSlots == savedSlots then math.floor(savedSlots) else 0
	local fromStages = math.clamp(math.max(saved, math.floor(visitedSlotStages)), 0, cfg.slotsMax)
	return fromStages + (if passOwned then cfg.passSlots else 0)
end

-- EquipBestPets: greedy fill, each step taking the pet adding most after the trait cap. Ties: higher raw
-- value, higher rank, then uid. Slots fill even when every cap is hit (every equipped pet earns XP).
export type Candidate = { uid: string, trait: string, value: number, rank: number }
function PetMath.bestSet(cands: { Candidate }, slots: number, cfg: Cfg): { string }
	local chosen: { string } = {}
	local taken: { [string]: boolean } = {}
	local acc: { [string]: number } = {}
	for _, trait in cfg.traits do
		acc[trait] = 0
	end
	for _ = 1, math.max(0, math.floor(slots)) do
		local best: Candidate? = nil
		local bestMarginal = -1
		for _, c in cands do
			if not taken[c.uid] and acc[c.trait] ~= nil then
				local room = math.max(0, (cfg.caps[c.trait] or math.huge) - acc[c.trait])
				local marginal = math.min(c.value, room)
				local better = false
				if best == nil or marginal > bestMarginal then
					better = true
				elseif marginal == bestMarginal then
					if c.value ~= best.value then
						better = c.value > best.value
					elseif c.rank ~= best.rank then
						better = c.rank > best.rank
					else
						better = c.uid < best.uid
					end
				end
				if better then
					best, bestMarginal = c, marginal
				end
			end
		end
		if not best then
			break
		end
		taken[best.uid] = true
		table.insert(chosen, best.uid)
		acc[best.trait] += best.value
	end
	return chosen
end

------------------------------------------------------------------------------------------------------------
-- PASS 4: power, boosts, upgrades, fusion, auto-attack (Config.PetPower through a context)
------------------------------------------------------------------------------------------------------------
-- ctx carries the tables this section reads. Build it once with PetMath.context:
--   D            Logic/Design4 (the shared formulas)
--   power        Config.PetPower
--   variants     Config.RarityTables.variants; shinyFinishId / goldFinishId from the same file
--   pets         Config.Pets (xpBase, xpStep: the XP curve is unchanged)
--   stages       Config.Stages (order -> stage: island, index, incomeScale)
--   creatureById, rarityById
--   islandXp     Config.Progression.islandXp
--   fuseTiers    optional override of PetMath.FUSE_TIERS
export type Ctx = {
	D: any,
	power: any,
	variants: { any },
	shinyFinishId: string,
	goldFinishId: string,
	pets: any,
	stages: { any },
	creatureById: { [string]: any },
	rarityById: { [string]: any },
	islandXp: { [string]: number },
	fuseTiers: { FuseTier }?,
}
export type FuseTier = { tier: number, minStar: number, scale: number }
export type Owned = { uid: string, creatureId: string, rarity: string, finish: string, islandId: string?, stageOrder: number?, petXp: number?, petLevel: number?, star: number?, tier: string? }

-- Fuse tier = the pet's look as its stars grow (assets/creatures/PASS4_VARIANTS.md: tier 2 is the crown and
-- trim at x1.15, tier 3 adds wings, halo and the island aura at x1.3). The art spec fixes the tiers and scales;
-- which star reaches which tier is set here (2 stars, the Make Gold requirement, and 4 stars).
PetMath.FUSE_TIERS = {
	{ tier = 1, minStar = 0, scale = 1 },
	{ tier = 2, minStar = 2, scale = 1.15 },
	{ tier = 3, minStar = 4, scale = 1.3 },
} :: { FuseTier }

-- Attribute names for a pet's look. The server publishes star and uid in the EquippedPets player attribute;
-- whoever builds a pet Model (the client follower, the pen display) stamps these on it with
-- PetMath.lookAttributes so VFX can dress it without knowing the maths.
PetMath.Attr = {
	PetUid = "PetUid", -- CreatureUid of the owned pet
	PetVariant = "PetVariant", -- "None" | "Shiny" | "Gold" | "Aurora" | "Stormglass" (RarityTables.variants displayName)
	FuseTier = "FuseTier", -- integer 1..3
	FuseScale = "FuseScale", -- number, model scale multiplier for the tier
	Star = "Star", -- integer 0..5
	PetPower = "PetPower", -- integer
}

function PetMath.context(D: any, config: any): Ctx
	return {
		D = D,
		power = config.PetPower,
		variants = config.RarityTables.variants,
		shinyFinishId = config.RarityTables.shinyFinishId,
		goldFinishId = config.RarityTables.goldFinishId,
		pets = config.Pets,
		stages = config.Stages,
		creatureById = config.CreatureById,
		rarityById = config.RarityById,
		islandXp = config.Progression.islandXp,
	}
end

local function whole(v: any, fallback: number): number
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
		return fallback
	end
	return math.floor(v)
end

function PetMath.starOf(ctx: Ctx, owned: Owned): number
	return math.clamp(whole(owned.star, 0), 0, ctx.power.maxStar)
end

function PetMath.levelCap(ctx: Ctx, owned: Owned): number
	return ctx.D.petLevelCap(ctx.power, owned.rarity, PetMath.starOf(ctx, owned))
end

-- The saved level, never outside 1..cap. A save from before pass 4 has no petLevel: level 1.
function PetMath.petLevel(ctx: Ctx, owned: Owned): number
	return math.clamp(whole(owned.petLevel, 1), 1, PetMath.levelCap(ctx, owned))
end

-- The stage a creature was tamed on decides its island and stage index (hub pods carry the stage they were
-- priced from). Without a valid stageOrder it falls back to the island alone, at index 1.
function PetMath.stageOf(ctx: Ctx, owned: Owned): any?
	local order = whole(owned.stageOrder, 0)
	return if order >= 1 then ctx.stages[order] else nil
end

-- The Design4.PetInfo for an owned creature. Everything that shows or uses a pet's power goes through this.
function PetMath.petInfo(ctx: Ctx, owned: Owned): any
	local stage = PetMath.stageOf(ctx, owned)
	return {
		rarity = owned.rarity,
		finish = owned.finish,
		petLevel = PetMath.petLevel(ctx, owned),
		star = PetMath.starOf(ctx, owned),
		islandId = if stage then stage.island else owned.islandId,
		stageIndex = if stage then stage.index else 1,
		tier = owned.tier, -- pass 11 luck tier (Design4.tierPower)
	}
end

function PetMath.incomeScale(ctx: Ctx, owned: Owned): number
	local stage = PetMath.stageOf(ctx, owned)
	local scale = if stage then stage.incomeScale else 1
	return if type(scale) == "number" and scale == scale and scale >= 1 then scale else 1
end

function PetMath.powerOf(ctx: Ctx, owned: Owned): number
	return ctx.D.petPower(ctx.power, ctx.variants, PetMath.petInfo(ctx, owned))
end

function PetMath.traitOf(ctx: Ctx, owned: Owned): string?
	local def = ctx.creatureById[owned.creatureId]
	local trait = if def then def.petTrait else nil
	return if trait ~= nil and ctx.power.traitScale[trait] ~= nil then trait else nil
end

function PetMath.zeroBoosts(ctx: Ctx): { [string]: number }
	local out: { [string]: number } = {}
	for trait in ctx.power.traitScale do
		out[trait] = 0
	end
	return out
end

-- Summed boosts of the equipped pets: each pet's own trait in full plus its star share to the others, times
-- the tree's PetBoost, then Config.PetPower.caps. Every trait is present.
function PetMath.teamBoosts(ctx: Ctx, equipped: { Owned }, treePetBoost: number?): { [string]: number }
	local list: { { [string]: number } } = {}
	for _, owned in equipped do
		local trait = PetMath.traitOf(ctx, owned)
		if trait then
			table.insert(list, ctx.D.petBoosts(ctx.power, trait, PetMath.powerOf(ctx, owned), PetMath.starOf(ctx, owned)))
		end
	end
	return ctx.D.sumBoosts(ctx.power, list, treePetBoost or 0)
end

function PetMath.teamPower(ctx: Ctx, equipped: { Owned }): number
	local total = 0
	for _, owned in equipped do
		total += PetMath.powerOf(ctx, owned)
	end
	return total
end

-- Equip Best: the strongest pets by power. Ties go to the higher rarity, then the lower uid, so the answer
-- never depends on pen order.
function PetMath.bestByPower(ctx: Ctx, pen: { Owned }, slots: number): { string }
	local rows: { { uid: string, power: number, rank: number } } = {}
	local seen: { [string]: boolean } = {}
	for _, owned in pen do
		local rarity = ctx.rarityById[owned.rarity]
		if type(owned.uid) == "string" and not seen[owned.uid] and rarity and PetMath.traitOf(ctx, owned) then
			seen[owned.uid] = true
			table.insert(rows, { uid = owned.uid, power = PetMath.powerOf(ctx, owned), rank = rarity.rank })
		end
	end
	table.sort(rows, function(a, b)
		if a.power ~= b.power then
			return a.power > b.power
		elseif a.rank ~= b.rank then
			return a.rank > b.rank
		end
		return a.uid < b.uid
	end)
	local out: { string } = {}
	for i = 1, math.min(#rows, math.max(0, whole(slots, 0))) do
		out[i] = rows[i].uid
	end
	return out
end

------------------------------------------------------------------------ pet XP and levels
-- Banked XP at which `level` is qualified for (level 1 = 0). Same curve as the legacy totalXpForLevel
-- (xpBase + xpStep x L per step) without the old level-25 ceiling: pass 4 caps go to 75.
function PetMath.xpForPetLevel(ctx: Ctx, level: number): number
	local n = math.max(1, whole(level, 1)) - 1
	return n * ctx.pets.xpBase + ctx.pets.xpStep * n * (n + 1) / 2
end

-- The highest level the banked XP qualifies for, at most `cap`.
function PetMath.xpLevel(ctx: Ctx, xp: any, cap: number): number
	local banked = cleanXp(xp)
	local level = 1
	while level < cap and banked >= PetMath.xpForPetLevel(ctx, level + 1) do
		level += 1
	end
	return level
end

-- XP every equipped pet banks from one tame: rarity rank x the island's XP x (1 + tree PetXp). At least 1.
function PetMath.tameXp(ctx: Ctx, rarity: string, islandId: string?, treePetXp: number?): number
	local def = ctx.rarityById[rarity]
	if not def then
		return 0
	end
	local island = ctx.islandXp[islandId or "Meadow"]
	if type(island) ~= "number" or island ~= island or island <= 0 then
		island = 1
	end
	local bonus = if type(treePetXp) == "number" and treePetXp == treePetXp and treePetXp > 0 and treePetXp ~= math.huge then treePetXp else 0
	return math.max(1, math.floor(def.rank * island * (1 + bonus) + 0.5))
end

local MAX_DISCOUNT = 0.5 -- the tree tops out at 15% (upgrades) and 25% (fusion); a bad stat can never make things free

local function discounted(cost: number, discount: any): number
	local d = if type(discount) == "number" and discount == discount then math.clamp(discount, 0, MAX_DISCOUNT) else 0
	return math.max(1, math.floor(cost * (1 - d) + 0.5))
end

export type UpgradePlan = { ok: boolean, code: string, data: any?, levels: number, toLevel: number, cost: number }

-- UpgradePet: buys up to `levels` (1..10) levels. Each needs the banked XP for that level and its coin cost;
-- stops at the first it cannot buy. Fails (NotEnoughXp or NotEnoughCoins) only when not even one was bought.
function PetMath.planUpgrade(ctx: Ctx, owned: Owned, levels: any, coins: any, discount: number?): UpgradePlan
	local function fail(code: string, data: any?): UpgradePlan
		return { ok = false, code = code, data = data, levels = 0, toLevel = 0, cost = 0 }
	end
	if type(levels) ~= "number" or levels ~= levels or levels ~= math.floor(levels) or levels < 1 or levels > 10 then
		return fail("Invalid")
	end
	if ctx.power.rarityPower[owned.rarity] == nil or PetMath.traitOf(ctx, owned) == nil then
		return fail("Invalid")
	end
	local cap = PetMath.levelCap(ctx, owned)
	local level = PetMath.petLevel(ctx, owned)
	if level >= cap then
		return fail("MaxLevel")
	end
	local banked = cleanXp(owned.petXp)
	local wallet = if type(coins) == "number" and coins == coins and coins > 0 then coins else 0
	local scale = PetMath.incomeScale(ctx, owned)
	local bought, total = 0, 0
	local stop: UpgradePlan? = nil
	while bought < levels and level + bought < cap do
		local from = level + bought
		local needXp = PetMath.xpForPetLevel(ctx, from + 1)
		if banked < needXp then
			stop = fail("NotEnoughXp", { need = needXp, have = banked })
			break
		end
		local price = discounted(ctx.D.petUpgradeCost(ctx.power, owned.rarity, from, scale), discount)
		if total + price > wallet then
			stop = fail("NotEnoughCoins", { need = total + price, have = wallet })
			break
		end
		total += price
		bought += 1
	end
	if bought == 0 then
		return stop or fail("MaxLevel")
	end
	return { ok = true, code = "Ok", levels = bought, toLevel = level + bought, cost = total }
end

------------------------------------------------------------------------ fusion
export type FusePlan = { ok: boolean, code: string, data: any?, spend: { [string]: number }, cost: number, star: number, finish: string }

local function copiesOf(copies: any, id: string): number
	local v = if type(copies) == "table" then copies[id] else nil
	return math.max(0, whole(v, 0))
end

-- FusePet. action: "Star" | "Shiny" | "Gold". Spends the pet's own species first; with `substitute`, the
-- shortfall comes from other species of the same rarity at substituteRatio copies for 1, most copies first
-- (ties by id). Returns what to spend and the pet's star and finish afterwards; it changes nothing itself.
function PetMath.planFuse(ctx: Ctx, owned: Owned, action: any, substitute: any, copies: any, coins: any, discount: number?): FusePlan
	local function fail(code: string, data: any?): FusePlan
		return { ok = false, code = code, data = data, spend = {}, cost = 0, star = 0, finish = "" }
	end
	local cfg = ctx.power
	local def = ctx.creatureById[owned.creatureId]
	if def == nil or cfg.rarityPower[owned.rarity] == nil then
		return fail("Invalid")
	end
	local star = PetMath.starOf(ctx, owned)
	local nextStar, nextFinish = star, owned.finish
	if action == "Star" then
		if star >= cfg.maxStar then
			return fail("MaxLevel")
		end
		nextStar = star + 1
	elseif action == "Shiny" then
		if owned.finish ~= "None" then
			return fail("Invalid")
		end
		nextFinish = ctx.shinyFinishId
	elseif action == "Gold" then
		if owned.finish ~= ctx.shinyFinishId or star < cfg.goldMinStar then
			return fail("Invalid")
		end
		nextFinish = ctx.goldFinishId
	else
		return fail("Invalid")
	end
	local need = ctx.D.fuseCopies(cfg, action, owned.rarity, star)
	if type(need) ~= "number" or need ~= need or need < 1 then
		return fail("Invalid")
	end
	need = math.floor(need)

	local spend: { [string]: number } = {}
	local own = math.min(copiesOf(copies, owned.creatureId), need)
	if own > 0 then
		spend[owned.creatureId] = own
	end
	local left = need - own
	local have = own
	if left > 0 and substitute == true and type(copies) == "table" then
		local ratio = math.max(1, whole(cfg.substituteRatio, 3))
		local others: { { id: string, n: number } } = {}
		for id in copies do
			local other = if type(id) == "string" then ctx.creatureById[id] else nil
			if other and id ~= owned.creatureId and other.rarity == owned.rarity then
				local n = copiesOf(copies, id)
				if n >= ratio then
					table.insert(others, { id = id, n = n })
				end
			end
		end
		table.sort(others, function(a, b)
			if a.n ~= b.n then
				return a.n > b.n
			end
			return a.id < b.id
		end)
		for _, o in others do
			local units = math.floor(o.n / ratio)
			have += units
			local take = math.min(units, left)
			if take > 0 then
				spend[o.id] = take * ratio
				left -= take
			end
		end
	end
	if left > 0 then
		return fail("NotEnoughCopies", { need = need, have = have })
	end
	local cost = discounted(ctx.D.fuseCost(cfg, action, owned.rarity, star, PetMath.incomeScale(ctx, owned)), discount)
	local wallet = if type(coins) == "number" and coins == coins and coins > 0 then coins else 0
	if wallet < cost then
		return fail("NotEnoughCoins", { need = cost, have = wallet })
	end
	return { ok = true, code = "Ok", spend = spend, cost = cost, star = nextStar, finish = nextFinish }
end

------------------------------------------------------------------------ variants and fuse tiers
-- "None", or the variant's player-facing id: WetPaint is Shiny and Prism is Gold (RarityTables.variants).
function PetMath.variantOf(ctx: Ctx, finish: string?): string
	for _, v in ctx.variants do
		if v.finishId == finish then
			return v.displayName
		end
	end
	return "None"
end

function PetMath.fuseTier(ctx: Ctx, star: any): FuseTier
	local s = math.clamp(whole(star, 0), 0, ctx.power.maxStar)
	local tiers = ctx.fuseTiers or PetMath.FUSE_TIERS
	local best = tiers[1]
	for _, t in tiers do
		if s >= t.minStar and t.tier >= best.tier then
			best = t
		end
	end
	return best
end

-- What a pet Model should carry so the client and VFX can dress it (names in PetMath.Attr).
function PetMath.lookAttributes(ctx: Ctx, owned: Owned): { [string]: any }
	local tier = PetMath.fuseTier(ctx, owned.star)
	return {
		[PetMath.Attr.PetUid] = owned.uid,
		[PetMath.Attr.PetVariant] = PetMath.variantOf(ctx, owned.finish),
		[PetMath.Attr.FuseTier] = tier.tier,
		[PetMath.Attr.FuseScale] = tier.scale,
		[PetMath.Attr.Star] = PetMath.starOf(ctx, owned),
		[PetMath.Attr.PetPower] = PetMath.powerOf(ctx, owned),
	}
end

-- The read-only view of one pet that the server hands to other roles and to the client in remote results.
function PetMath.petView(ctx: Ctx, owned: Owned): { [string]: any }
	local tier = PetMath.fuseTier(ctx, owned.star)
	local cap = PetMath.levelCap(ctx, owned)
	return {
		uid = owned.uid,
		creatureId = owned.creatureId,
		rarity = owned.rarity,
		finish = owned.finish,
		variant = PetMath.variantOf(ctx, owned.finish),
		star = PetMath.starOf(ctx, owned),
		fuseTier = tier.tier,
		fuseScale = tier.scale,
		petLevel = PetMath.petLevel(ctx, owned),
		levelCap = cap,
		xpLevel = PetMath.xpLevel(ctx, owned.petXp, cap),
		power = PetMath.powerOf(ctx, owned),
		trait = PetMath.traitOf(ctx, owned),
	}
end

------------------------------------------------------------------------ auto-attack numbers
-- Damage of one pet hit before Combat's own clamp. ownerDamage = CombatService.getStats(owner).damage.
function PetMath.attackDamage(ctx: Ctx, owned: Owned, ownerDamage: number, treePetDamage: number?): number
	return ctx.D.petHitDamage(ctx.power.attack, ownerDamage, owned.rarity, PetMath.starOf(ctx, owned), treePetDamage or 0, owned.finish)
end

-- Attack radius in studs of one pet (rarity, stars, finish), grown by `bonus` (tree PetRange + Pet Range stand).
function PetMath.attackRange(ctx: Ctx, owned: Owned, bonus: number?, hardCap: number): number
	return ctx.D.petReach(ctx.power.attack, owned.rarity, PetMath.starOf(ctx, owned), owned.finish, bonus or 0, hardCap)
end

-- What the Pets detail card shows (copy keys PetReach and PetHit in Client/UI/Copy): radius in studs and the hit
-- as a multiple of the owner's blaster hit, both with no upgrades.
function PetMath.attackStats(ctx: Ctx, owned: Owned, hardCap: number): { radius: number, damageShare: number }
	return { radius = PetMath.attackRange(ctx, owned, 0, hardCap), damageShare = PetMath.attackDamage(ctx, owned, 1, 0) }
end

-- damage.percent for the "Pets" combat stat provider. `folded` is the pet Paint buff Economy already
-- multiplies into the PaintStrength value it reports (0 once it stops): the provider then adds only the
-- rest, so the Damage boost is applied once in total, never twice.
function PetMath.damagePercent(boost: any, folded: any): number
	local b = if type(boost) == "number" and boost == boost and boost > 0 and boost ~= math.huge then boost else 0
	local f = if type(folded) == "number" and folded == folded and folded > 0 and folded ~= math.huge then folded else 0
	return math.max(0, (1 + b) / (1 + f) - 1)
end

function PetMath.attackSeconds(ctx: Ctx, treePetAttackSpeed: number?): number
	return ctx.D.petAttackSeconds(ctx.power.attack, treePetAttackSpeed or 0)
end

return PetMath
