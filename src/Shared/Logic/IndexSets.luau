--!strict
-- Index set rewards: finishing an island's Common..Legendary creatures gives a permanent income
-- boost. Pure. The boost per island is Config.Economy.indexSetBoost, passed in.

export type Creature = { id: string, rarity: string, island: string? }

local IndexSets = {}

local SET_RARITIES: { [string]: boolean } = { Common = true, Uncommon = true, Rare = true, Epic = true, Legendary = true }

function IndexSets.members(creatures: { Creature }, islandId: string): { string }
	local out = {}
	for _, c in creatures do
		if c.island == islandId and SET_RARITIES[c.rarity] then
			table.insert(out, c.id)
		end
	end
	return out
end

-- index: CreatureId -> { count: number, ... }
function IndexSets.isComplete(creatures: { Creature }, islandId: string, index: { [string]: { count: number } }): boolean
	local members = IndexSets.members(creatures, islandId)
	if #members == 0 then
		return false
	end
	for _, id in members do
		local e = index[id]
		if not e or e.count < 1 then
			return false
		end
	end
	return true
end

-- Whole-island sets: indexRewards[IslandId] = true. Pass 4 keeps its set STEPS in the same table under
-- "<island>:<step>" keys (25, 50, 75, Shiny, Gold); those are not whole sets and are counted by stepBonus.
function IndexSets.totalBoost(indexRewards: { [string]: boolean }, perIsland: number): number
	local n = 0
	for key, claimed in indexRewards do
		if claimed == true and (type(key) ~= "string" or string.find(key, ":", 1, true) == nil) then
			n += 1
		end
	end
	return n * perIsland
end

-- Standing bonuses of the claimed set steps (cfg = Config.Retention.indexSets): the found-share steps below
-- 100% add coins, every species Shiny adds luck, every species Gold adds paint damage. Fractions.
export type StepBonus = { coins: number, luck: number, paintDamage: number }
function IndexSets.stepBonus(cfg: any, indexRewards: { [string]: boolean }): StepBonus
	local out: StepBonus = { coins = 0, luck = 0, paintDamage = 0 }
	for key, claimed in indexRewards do
		local step = if claimed == true and type(key) == "string" then string.match(key, ":(%w+)$") else nil
		if step == "Shiny" then
			out.luck += cfg.shinySet.luck
		elseif step == "Gold" then
			out.paintDamage += cfg.goldSet.paintDamage
		elseif step ~= nil then
			for _, row in cfg.steps do
				if row.found < 1 and tostring(math.floor(row.found * 100 + 0.5)) == step then
					out.coins += row.coins
				end
			end
		end
	end
	return out
end

return IndexSets
