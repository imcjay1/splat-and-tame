--!strict
-- LOCAL COPY OF THE PET MATHS. Economy owns the real one (Shared/Logic/PetMath, not landed when this
-- was written). Everything here follows Config.Pets and world spec 5.1 to the letter, so swapping to
-- Logic/PetMath later is a rename of the require, not a rewrite. The same file lives byte for byte in
-- src/Client/Pets/PetMathLocal.luau (the client cannot require ServerScriptService); the test
-- tests/pets_logic.spec.luau fails if the two copies drift apart.
--
-- Pure: no requires, no Roblox globals. Config tables are passed in so Lune can load it by path.

local PetMath = {}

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
	islandTier: { [string]: number }?, -- IslandId -> trait multiplier for creatures tamed there (Config.Pets.islandTier, 12 Dec)
}

-- One equipped or candidate pet reduced to what the sums need.
export type Entry = { trait: string, value: number }

-- One pen creature that could be equipped (EquipBestPets input).
export type Candidate = { uid: string, trait: string, value: number, rank: number }

-- XP needed to go from `level` to `level + 1` (spec: 6 + 4 x level). 0 at the level cap.
function PetMath.xpToNext(level: number, cfg: Cfg): number
	if level >= cfg.maxLevel then
		return 0
	end
	return cfg.xpBase + cfg.xpStep * level
end

-- Lifetime XP at which `level` is reached (level 1 = 0, level 25 = 1,344 with the shipped config).
function PetMath.xpForLevel(level: number, cfg: Cfg): number
	local total = 0
	for l = 1, math.min(level, cfg.maxLevel) - 1 do
		total += cfg.xpBase + cfg.xpStep * l
	end
	return total
end

-- level, xp into the current level, xp still needed for the next (0 at the cap). Loops at most
-- maxLevel times; bad input (negative, NaN) reads as level 1.
function PetMath.levelFromXp(xp: number, cfg: Cfg): (number, number, number)
	local left = if xp == xp and xp > 0 then xp else 0
	local level = 1
	while level < cfg.maxLevel do
		local need = cfg.xpBase + cfg.xpStep * level
		if left < need then
			return level, left, need
		end
		left -= need
		level += 1
	end
	return level, 0, 0
end

-- Island tier (Config.Pets.islandTier): a pet from a later island is stronger. Unknown or missing islands read
-- as 1. Same rule as Shared/Logic/PetMath.islandTier (tests/pets_logic.spec.luau pins the two together).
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

-- One pet's value for its trait: traitBase x finish multiplier x (1 + levelBonus x (level - 1)) x island tier.
-- Pass owned.islandId, or Equip Best ranks a Meadow pet like a Storm one.
function PetMath.traitValue(rarity: string, finish: string, level: number, cfg: Cfg, islandId: string?): number
	local base = cfg.traitBase[rarity] or 0
	local mul = cfg.finishMultiplier[finish] or 1
	local lv = math.clamp(math.floor(level), 1, cfg.maxLevel)
	return base * mul * (1 + cfg.levelBonus * (lv - 1)) * PetMath.islandTier(islandId, cfg)
end

-- Adds the equipped pets' values per trait, then applies each trait's cap. Every trait is present
-- in the result (0 when nothing feeds it), so the table can go straight into setPetBuffs.
function PetMath.sumBuffs(entries: { Entry }, cfg: Cfg): { [string]: number }
	local out: { [string]: number } = {}
	for _, trait in cfg.traits do
		out[trait] = 0
	end
	for _, e in entries do
		if out[e.trait] ~= nil and e.value == e.value and e.value > 0 then
			out[e.trait] += e.value
		end
	end
	for trait, v in out do
		local cap = cfg.caps[trait]
		if cap and v > cap then
			out[trait] = cap
		end
	end
	return out
end

-- Slots the player may fill. `savedSlots` is PlayerData.pets.slots (Economy adds one per PetSlot
-- first-entry reward); `visitedSlotStages` counts PetSlot stages already in stageVisited, so a
-- missed increment cannot lock a slot the player earned. Stage slots never pass slotsMax; the
-- PetSlots pass adds passSlots on top.
function PetMath.slotTotal(savedSlots: number?, visitedSlotStages: number, passOwned: boolean, cfg: Cfg): number
	local saved = if type(savedSlots) == "number" and savedSlots == savedSlots then math.floor(savedSlots) else 0
	local fromStages = math.clamp(math.max(saved, math.floor(visitedSlotStages)), 0, cfg.slotsMax)
	return fromStages + (if passOwned then cfg.passSlots else 0)
end

-- EquipBestPets: greedy fill of `slots`, each step taking the pet that adds the most after the trait
-- cap (so a sixth Paint pet is passed over once Paint is capped). Ties: higher raw value, then
-- higher rarity rank, then uid (stable, so two taps never shuffle the same pets). Slots are still
-- filled when every cap is reached, because every equipped pet earns XP.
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
