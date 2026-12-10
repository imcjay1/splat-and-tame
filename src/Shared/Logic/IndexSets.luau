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

function IndexSets.totalBoost(indexRewards: { [string]: boolean }, perIsland: number): number
	local n = 0
	for _, claimed in indexRewards do
		if claimed then
			n += 1
		end
	end
	return n * perIsland
end

return IndexSets
