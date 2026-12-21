--!strict
-- Pass 4 contract maths (docs/pass4_design.md). Pure: every Config table is passed in, nothing is required.
-- These are the formulas more than one builder needs (pets server and pets UI both show power; combat and the
-- pacing model both need creature hp), written once so they cannot disagree. Builders extend their own Logic
-- modules for anything else. tests/design4_logic.spec.luau pins the numbers quoted in the design doc.

local Design4 = {}

local function num(v: any, fallback: number): number
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
		return fallback
	end
	return v
end

------------------------------------------------------------------------ rarity bands
-- Stage index 1..20 -> band 1..4 (A = 1-5, B = 6-10, C = 11-15, D = 16-20).
function Design4.bandOf(stageIndex: number): number
	return math.clamp(math.floor((num(stageIndex, 1) - 1) / 5) + 1, 1, 4)
end

function Design4.bandFor(tables: any, islandId: string, stageIndex: number): any?
	local bands = tables.bands[islandId]
	if bands == nil then
		return nil
	end
	return bands[Design4.bandOf(stageIndex)]
end

------------------------------------------------------------------------ combat
-- Creature health is Server/Creatures/CombatMath (Config.Combat.hp); this module only prices a pet's attack.
-- ownerDamage = CombatService.getStats(owner).damage. attack = Config.PetPower.attack.
function Design4.petHitDamage(attack: any, ownerDamage: number, rarity: string, star: number, treePetDamage: number, finish: string?): number
	local fin = if finish ~= nil and attack.finishAttack ~= nil then attack.finishAttack[finish] or 1 else 1
	return attack.hitShare * math.max(0, num(ownerDamage, 0)) * (attack.rarityAttack[rarity] or 1) * (1 + attack.starAttack * math.max(0, num(star, 0)))
		* fin * (1 + math.max(0, num(treePetDamage, 0)))
end

-- Studs one pet reaches from its owner: base x rarity x stars x finish (Shiny, Gold...), then x (1 + bonus) where
-- bonus is the tree's PetRange plus the Pet Range stand; never past hardCap (Config.Combat.pets.rangeMax).
function Design4.petReach(attack: any, rarity: string, star: number, finish: string?, bonus: number, hardCap: number): number
	local fin = if finish ~= nil and attack.finishRange ~= nil then attack.finishRange[finish] or 1 else 1
	local base = attack.range * ((attack.rarityRange or {})[rarity] or 1) * (1 + (attack.starRange or 0) * math.max(0, num(star, 0))) * fin
	return math.min(base * (1 + math.max(0, num(bonus, 0))), hardCap)
end

function Design4.petAttackSeconds(attack: any, treePetAttackSpeed: number): number
	return attack.attackSeconds / (1 + math.clamp(num(treePetAttackSpeed, 0), 0, attack.maxAttackSpeedBonus))
end

------------------------------------------------------------------------ pets
export type PetInfo = { rarity: string, finish: string, petLevel: number, star: number, islandId: string?, stageIndex: number?, tier: string? }

-- Pass 11 luck tiers (Config.LuckTiers power, mirrored; tests/luck11.spec.luau pins it). No tier = x1.
Design4.tierPower = { Gold = 1.5, Rainbow = 2.5, Cosmic = 4 } :: { [string]: number }

function Design4.variantMultiplier(variants: { any }, finish: string): number
	for _, v in variants do
		if v.finishId == finish then
			return v.petMultiplier
		end
	end
	return 1
end

function Design4.petLevelCap(cfg: any, rarity: string, star: number): number
	return (cfg.levelCap[rarity] or cfg.levelCap.Common) + cfg.starLevelCap * math.clamp(math.floor(num(star, 0)), 0, cfg.maxStar)
end

function Design4.petPower(cfg: any, variants: { any }, pet: PetInfo): number
	local base = cfg.rarityPower[pet.rarity]
	if base == nil then
		return 0
	end
	local star = math.clamp(math.floor(num(pet.star, 0)), 0, cfg.maxStar)
	local level = math.clamp(math.floor(num(pet.petLevel, 1)), 1, Design4.petLevelCap(cfg, pet.rarity, star))
	local island = cfg.islandPower[pet.islandId or "Meadow"] or 1
	local index = math.clamp(math.floor(num(pet.stageIndex, 1)), 1, 20)
	local power = 100 * base * Design4.variantMultiplier(variants, pet.finish) * (1 + cfg.levelBonus * (level - 1)) * cfg.starMultiplier[star]
		* island * cfg.stagePowerGrowth ^ (index - 1) * (if pet.tier ~= nil then Design4.tierPower[pet.tier] or 1 else 1)
	return math.floor(power + 0.5)
end

-- One equipped pet's boosts before caps: its own trait in full, and from 1 star a share to every other trait.
function Design4.petBoosts(cfg: any, trait: string, power: number, star: number): { [string]: number }
	local out: { [string]: number } = {}
	local p = math.max(0, num(power, 0)) / 100
	local share = cfg.starAllTraitShare[math.clamp(math.floor(num(star, 0)), 0, cfg.maxStar)] or 0
	for t, scale in cfg.traitScale do
		local value = scale * p ^ cfg.traitExponent[t]
		out[t] = if t == trait then value else value * share
	end
	return out
end

-- Adds every equipped pet's boosts, scales by the tree's PetBoost, then applies the caps.
function Design4.sumBoosts(cfg: any, list: { { [string]: number } }, treePetBoost: number): { [string]: number }
	local out: { [string]: number } = {}
	for t in cfg.traitScale do
		out[t] = 0
	end
	for _, boosts in list do
		for t, v in boosts do
			if out[t] ~= nil and v == v and v > 0 then
				out[t] += v
			end
		end
	end
	for t, v in out do
		out[t] = math.min(v * (1 + math.max(0, num(treePetBoost, 0))), cfg.caps[t])
	end
	return out
end

-- Coins to take a pet from `level` to level + 1. incomeScale = Stages[pet.stageOrder].incomeScale.
function Design4.petUpgradeCost(cfg: any, rarity: string, level: number, incomeScale: number): number
	local l = math.max(1, math.floor(num(level, 1)))
	return math.floor(cfg.upgradeCostBase * (cfg.rarityCost[rarity] or 1) * cfg.upgradeCostGrowth ^ (l - 1) * math.max(1, num(incomeScale, 1)) + 0.5)
end

-- Copies an action costs. star = the pet's CURRENT stars. nil = the action is not possible (5 stars already,
-- Gold below goldMinStar stars).
function Design4.fuseCopies(cfg: any, action: string, rarity: string, star: number): number?
	local s = math.floor(num(star, 0))
	if action == "Star" then
		local row = cfg.starCopies[rarity]
		return if row ~= nil and s < cfg.maxStar then row[s + 1] else nil
	elseif action == "Shiny" then
		return cfg.shinyCopies[rarity]
	elseif action == "Gold" then
		return if s >= cfg.goldMinStar then cfg.goldCopies[rarity] else nil
	end
	return nil
end

function Design4.fuseCost(cfg: any, action: string, rarity: string, star: number, incomeScale: number): number
	local tier = if action == "Star" then math.floor(num(star, 0)) + 1 elseif action == "Shiny" then cfg.shinyCostStar else cfg.goldCostStar
	return math.floor(cfg.fuseCostBase * (cfg.rarityCost[rarity] or 1) * cfg.fuseCostGrowth ^ tier * math.max(1, num(incomeScale, 1)) + 0.5)
end

------------------------------------------------------------------------ player level
function Design4.xpToNext(progression: any, level: number): number
	local l = math.floor(num(level, 1))
	if l >= progression.levelCap then
		return 0
	end
	return math.floor(progression.xpBase * math.max(1, l) ^ progression.xpExponent + 0.5)
end

-- Returns the new level, the XP into it and how many levels were gained.
function Design4.addXp(progression: any, level: number, xp: number, gain: number): (number, number, number)
	local l = math.clamp(math.floor(num(level, 1)), 1, progression.levelCap)
	local x = math.max(0, num(xp, 0)) + math.max(0, num(gain, 0))
	local gained = 0
	while l < progression.levelCap do
		local need = Design4.xpToNext(progression, l)
		if x < need then
			break
		end
		x -= need
		l += 1
		gained += 1
	end
	if l >= progression.levelCap then
		x = 0
	end
	return l, x, gained
end

function Design4.pointsTotal(progression: any, level: number, rebirths: number, bonusPoints: number): number
	return (math.max(1, math.floor(num(level, 1))) - 1) * progression.pointsPerLevel + math.max(0, math.floor(num(rebirths, 0))) * progression.pointsPerRebirth
		+ math.max(0, math.floor(num(bonusPoints, 0)))
end

------------------------------------------------------------------------ stat tree
local function nodeById(tree: any, nodeId: string): any?
	for _, n in tree.nodes do
		if n.id == nodeId then
			return n
		end
	end
	return nil
end

local function rankOf(ranks: { [string]: number }, node: any): number
	return math.clamp(math.floor(num(ranks[node.id], 0)), 0, node.maxRank)
end

function Design4.pointsSpent(tree: any, ranks: { [string]: number }): number
	local spent = 0
	for _, n in tree.nodes do
		spent += rankOf(ranks, n) * n.cost
	end
	return spent
end

-- Every stat any node feeds is present (0 when no rank feeds it), so readers never see nil.
function Design4.treeStats(tree: any, ranks: { [string]: number }): { [string]: number }
	local out: { [string]: number } = {}
	for _, n in tree.nodes do
		out[n.stat] = (out[n.stat] or 0) + n.perRank * rankOf(ranks, n)
	end
	return out
end

-- reason: "Invalid" | "MaxLevel" | "Requires" | "Level" | "Stage" | "Points"
function Design4.canBuyNode(tree: any, ranks: { [string]: number }, nodeId: string, level: number, highestStage: number, pointsLeft: number): (boolean, string?)
	local node = nodeById(tree, nodeId)
	if node == nil then
		return false, "Invalid"
	end
	if rankOf(ranks, node) >= node.maxRank then
		return false, "MaxLevel"
	end
	for _, req in node.requires do
		local r = nodeById(tree, req)
		if r == nil or rankOf(ranks, r) < 1 then
			return false, "Requires"
		end
	end
	if level < node.level then
		return false, "Level"
	end
	if highestStage < node.stage then
		return false, "Stage"
	end
	if pointsLeft < node.cost then
		return false, "Points"
	end
	return true, nil
end

------------------------------------------------------------------------ feature gating
local function featureOpen(f: any, highestStage: number, level: number, tames: number): boolean
	return (f.stage == nil or highestStage >= f.stage) and (f.level == nil or level >= f.level) and (f.tames == nil or tames >= f.tames)
end

-- An unknown feature id is locked (a typo must never open something).
function Design4.featureUnlocked(unlocks: { any }, featureId: string, highestStage: number, level: number, tames: number): boolean
	for _, f in unlocks do
		if f.id == featureId then
			return featureOpen(f, highestStage, level, tames)
		end
	end
	return false
end

-- The first locked feature in list order (the list is in unlock order), for the goal chip's second line.
function Design4.nextLocked(unlocks: { any }, highestStage: number, level: number, tames: number): any?
	for _, f in unlocks do
		if not featureOpen(f, highestStage, level, tames) then
			return f
		end
	end
	return nil
end

-- Value of the player attribute "Unlock_<featureId>" the UI locks read (UI/LockModel.parse): true when open,
-- else "Tames:N", "Level:N" or "Stage:<StageId>" for the first rule that is not met. stageIdByOrder[order] = StageId.
function Design4.unlockAttribute(feature: any, highestStage: number, level: number, tames: number, stageIdByOrder: { [number]: string }): any
	if feature.tames ~= nil and tames < feature.tames then
		return "Tames:" .. tostring(feature.tames)
	end
	if feature.level ~= nil and level < feature.level then
		return "Level:" .. tostring(feature.level)
	end
	if feature.stage ~= nil and highestStage < feature.stage then
		return "Stage:" .. (stageIdByOrder[feature.stage] or tostring(feature.stage))
	end
	return true
end

------------------------------------------------------------------------ retention
function Design4.streakTier(retention: any, streak: number): any?
	local best = nil
	for _, tier in retention.streak.tiers do
		if streak >= tier.days then
			best = tier
		end
	end
	return best
end

-- Returns coins, the seconds counted, the cap in seconds and the rate used.
-- Base offline rate at this highest stage: Retention.offline.rate, falling in a straight line to lateRate between
-- lateFromStage and lateToStage (pass 9 length). Without those fields, or without a stage, the plain rate.
function Design4.offlineBaseRate(retention: any, highestStage: number?): number
	local o = retention.offline
	if highestStage == nil or o.lateRate == nil or o.lateFromStage == nil or o.lateToStage == nil then
		return o.rate
	end
	local t = math.clamp((num(highestStage, 1) - o.lateFromStage) / math.max(1, o.lateToStage - o.lateFromStage), 0, 1)
	return o.rate + (o.lateRate - o.rate) * t
end

function Design4.offlineCoins(retention: any, incomePerSecond: number, secondsAway: number, treeRate: number, treeHours: number, streakHours: number, highestStage: number?): (number, number, number, number)
	local o = retention.offline
	local rate = math.min(o.maxRate, Design4.offlineBaseRate(retention, highestStage) + math.max(0, num(treeRate, 0)))
	local capSeconds = math.min(o.maxCapHours, o.capHours + math.max(0, num(treeHours, 0)) + math.max(0, num(streakHours, 0))) * 3600
	local seconds = math.clamp(num(secondsAway, 0), 0, capSeconds)
	return math.floor(math.max(0, num(incomePerSecond, 0)) * seconds * rate), seconds, capSeconds, rate
end

return Design4
