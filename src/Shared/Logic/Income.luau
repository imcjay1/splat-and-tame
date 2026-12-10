--!strict
-- Coins per second and offline earnings. Pure.

export type Creature = { id: string, incomePerSecond: number }
export type Finish = { id: string, incomeMultiplier: number }
export type Owned = { creatureId: string, finish: string }
export type Multipliers = { rebirth: number, doubleCoins: boolean, invite: boolean, indexBoost: number }
export type OfflineConfig = { offlineRate: number, offlineCapSeconds: number, offlineMinSeconds: number }

local Income = {}

function Income.creatureIncome(creature: Creature, finish: Finish): number
	return creature.incomePerSecond * finish.incomeMultiplier
end

-- Income of one owned creature at the base level (no rebirth or boosts). Unknown ids earn 0.
function Income.ownedIncome(owned: Owned, creatureById: { [string]: Creature }, finishById: { [string]: Finish }): number
	local c = creatureById[owned.creatureId]
	local f = finishById[owned.finish] or finishById["None"]
	if not c or not f then
		return 0
	end
	return Income.creatureIncome(c, f)
end

-- indexBoost is a sum of permanent set bonuses (0.1 = +10%). Boosts multiply: DoubleCoins x2,
-- Invite x2 (these stack with each other and with rebirth).
function Income.total(
	pen: { Owned },
	creatureById: { [string]: Creature },
	finishById: { [string]: Finish },
	m: Multipliers
): number
	local sum = 0
	for _, o in pen do
		sum += Income.ownedIncome(o, creatureById, finishById)
	end
	local mult = m.rebirth * (1 + m.indexBoost)
	if m.doubleCoins then
		mult *= 2
	end
	if m.invite then
		mult *= 2
	end
	return sum * mult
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
