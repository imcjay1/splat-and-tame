--!strict
-- Pet maths (world spec 5.1). Pure: Config.Pets is passed in as `cfg`, nothing is required.
--
-- A pet is an owned creature with `petXp`. Its level comes from lifetime XP; its trait value is
--   traitBase[rarity] x finishMultiplier[finish] x (1 + levelBonus x (level - 1)).
-- Equipped pets' values add up per trait, then Config.Pets.caps applies. The Luck cap is the
-- pet cap only; the global luck cap (Economy.luck.cap) is applied again by Logic/Luck.
-- tests/econ_petmath.spec.luau pins these against the numbers in the spec.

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

return PetMath
