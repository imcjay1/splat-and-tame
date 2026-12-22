--!strict
-- Coins per second and offline earnings. Pure.

export type Creature = { id: string, incomePerSecond: number }
export type Finish = { id: string, incomeMultiplier: number }
export type Owned = { creatureId: string, finish: string, stageOrder: number?, islandId: string?, tier: string?, petLevel: number?, star: number?, exclusive: boolean?, baseIncome: number? }
export type Multipliers = {
	rebirth: number,
	doubleCoins: boolean,
	invite: boolean,
	indexBoost: number,
	petCoins: number?, -- summed equipped-pet Coins buff after its cap (0.25 = +25%), applies to all income
	bonus: number?, -- pass 4: tree Coins + streak tier + Index set steps (fractions, already summed)
	islandBonus: { [string]: number }?, -- IslandId -> extra fraction for creatures tamed there (all 20 chests: +0.05)
}
export type OfflineConfig = { offlineRate: number, offlineCapSeconds: number, offlineMinSeconds: number }

local Income = {}
-- Pass 11 luck tiers (Config.LuckTiers income, mirrored; tests/luck11.spec.luau pins it). No tier = x1.
Income.tierIncome = { Gold = 1.5, Rainbow = 2.5, Cosmic = 4 } :: { [string]: number }

-- look12 (Cameron 21 Dec: "each upgrade should increase this"): a pet's level and stars raise its coins too, so every
-- upgrade (tier, finish, level, star) is worth buying for the pen. Softer than pet power (Config.PetPower 6% a level,
-- x3.8 at 5 stars): coins compound through everything else. Nil or bad values read as level 1, 0 stars (x1).
Income.levelBonus = 0.03
Income.starMultiplier = { 1.2, 1.45, 1.75, 2.1, 2.5 } :: { number }

function Income.upgradeMultiplier(petLevel: number?, star: number?): number
	local l = if type(petLevel) == "number" and petLevel == petLevel then math.clamp(math.floor(petLevel), 1, 100) else 1
	local s = if type(star) == "number" and star == star then math.clamp(math.floor(star), 0, #Income.starMultiplier) else 0
	return (1 + Income.levelBonus * (l - 1)) * (if s > 0 then Income.starMultiplier[s] else 1)
end

function Income.creatureIncome(creature: Creature, finish: Finish): number
	return creature.incomePerSecond * finish.incomeMultiplier
end

-- World spec 4.1: income scale of the stage a creature was tamed on = incomeGrowth ^ (stageOrder - 1).
-- Missing or invalid stageOrder reads as stage 1 (scale 1), so a corrupt entry can never earn NaN.
function Income.stageScale(stageOrder: number?, incomeGrowth: number?): number
	if incomeGrowth == nil or type(stageOrder) ~= "number" or stageOrder ~= stageOrder or stageOrder < 1 then
		return 1
	end
	return incomeGrowth ^ (stageOrder - 1)
end

-- Scale from a per-order table (Config.Stages[order].incomeScale, which also carries the island step since
-- the 12 Dec rework). Orders outside the table clamp to its ends; a bad order reads as stage 1.
function Income.tableScale(stageOrder: number?, scales: { number }): number
	if type(stageOrder) ~= "number" or stageOrder ~= stageOrder or #scales == 0 then
		return scales[1] or 1
	end
	local o = math.clamp(math.floor(stageOrder), 1, #scales)
	return scales[o]
end

-- Income of one owned creature at the base level (no rebirth or boosts): the rarity rung x the stage
-- scale of where it was tamed x finish. Unknown ids earn 0. Pass incomeGrowth (Economy.stage.incomeGrowth)
-- to get the stage-scaled income; leaving it out gives the unscaled rung (stage 1). scales (optional, the
-- Config.Stages incomeScale column by order) wins over incomeGrowth when given.
function Income.ownedIncome(
	owned: Owned,
	creatureById: { [string]: Creature },
	finishById: { [string]: Finish },
	incomeGrowth: number?,
	scales: { number }?
): number
	-- robux12: an exclusive animal earns what the server wrote on it (Income.exclusiveShares), never a rung of its own
	if owned.exclusive == true then
		local v = owned.baseIncome
		return if type(v) == "number" and v == v and v > 0 and v ~= math.huge then v else 0
	end
	local c = creatureById[owned.creatureId]
	local f = finishById[owned.finish] or finishById["None"]
	if not c or not f then
		return 0
	end
	local scale = if scales ~= nil then Income.tableScale(owned.stageOrder, scales) else Income.stageScale(owned.stageOrder, incomeGrowth)
	local tierMult = if owned.tier ~= nil then Income.tierIncome[owned.tier] or 1 else 1
	return Income.creatureIncome(c, f) * scale * tierMult * Income.upgradeMultiplier(owned.petLevel, owned.star)
end

-- robux12: base coins a second of each exclusive animal. `ordinary` is the base income of every ordinary creature that is
-- earning; shares[i] is that exclusive's multiple of the best of them. Together they never pass `cap` x the ordinary
-- total (they shrink in step), so an exclusive helps a pen and can never replace one.
function Income.exclusiveShares(ordinary: { number }, shares: { number }, cap: number): { number }
	local best, sum = 0, 0
	for _, v in ordinary do
		best = math.max(best, v)
		sum += v
	end
	local want = 0
	for _, k in shares do
		want += math.max(0, k) * best
	end
	local limit = math.max(0, cap) * sum
	local fit = if want > limit and want > 0 then limit / want else 1
	local out: { number } = {}
	for i, k in shares do
		out[i] = math.max(0, k) * best * fit
	end
	return out
end

-- The pen-wide scalar: rebirth x (1 + index sets + pet Coins + bonus) x DoubleCoins x Invite. (Per-island chest
-- bonuses are per creature and handled in total.)
function Income.multiplier(m: Multipliers): number
	-- Pass 4 (design 9.2): one bracket, every standing bonus ADDS: index sets + pet Coins + bonus (tree Coins,
	-- streak tier, set steps). They multiplied each other before, which compounded past the design's ceilings.
	local mult = m.rebirth * (1 + m.indexBoost + (m.petCoins or 0) + (m.bonus or 0))
	if m.doubleCoins then
		mult *= 2
	end
	if m.invite then
		mult *= 2
	end
	return mult
end

-- indexBoost is a sum of permanent set bonuses (0.1 = +10%). Boosts multiply: DoubleCoins x2,
-- Invite x2 (these stack with each other and with rebirth). incomeGrowth turns on stage scaling.
function Income.total(
	pen: { Owned },
	creatureById: { [string]: Creature },
	finishById: { [string]: Finish },
	m: Multipliers,
	incomeGrowth: number?,
	scales: { number }?
): number
	local sum = 0
	local bonus = m.islandBonus
	for _, o in pen do
		local v = Income.ownedIncome(o, creatureById, finishById, incomeGrowth, scales)
		if bonus ~= nil and o.islandId ~= nil then
			v *= 1 + (bonus[o.islandId] or 0)
		end
		sum += v
	end
	return sum * Income.multiplier(m)
end

-- Returns (coins, seconds credited). Away less than offlineMinSeconds earns nothing.
function Income.offline(incomePerSecond: number, secondsAway: number, economy: OfflineConfig): (number, number)
	if secondsAway ~= secondsAway or secondsAway < economy.offlineMinSeconds or incomePerSecond <= 0 then
		return 0, 0
	end
	local seconds = math.min(secondsAway, economy.offlineCapSeconds)
	return math.floor(incomePerSecond * economy.offlineRate * seconds), seconds
end

return Income
