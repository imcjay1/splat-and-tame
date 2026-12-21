--!strict
-- A pod's drop table (pass 9 egg hatch): the chance of each rarity on one open and the species that rarity can be.
-- Pure: config, weights and the band's Mythic and Secret chances are passed in. It follows the roll exactly
-- (Engine rollFromStage): the stage weights pick Common..Legendary with luck on the luckAffected rarities, then the
-- band's Mythic and Secret roll replaces the result with a species of that rarity from any island.
--   PodOdds.rows(rarities, creatures, weights, species, luck, pMythic, pSecret) -> rows, lowest rarity first
--   PodOdds.wire(rows) -> { { r, p, s } } (the EggShopState slot field "odds")

export type Rarity = { id: string, rank: number, spawnWeight: number?, luckAffected: boolean }
export type Creature = { id: string, rarity: string }
export type Row = { rarity: string, rank: number, chance: number, species: { string } }

local PodOdds = {}

local function num(v: any): number
	return if type(v) == "number" and v == v and v > -math.huge and v < math.huge then v else 0
end

function PodOdds.rows(rarities: { Rarity }, creatures: { Creature }, weights: { [string]: number }, species: { string }, luck: number,
	pMythic: number, pSecret: number): { Row }
	local l = if num(luck) > 0 then luck else 1
	local pm, ps = math.clamp(num(pMythic), 0, 1), math.clamp(num(pSecret), 0, 1)
	local rest = math.max(0, 1 - pm - ps)
	local rarityOf: { [string]: string } = {}
	for _, c in creatures do
		rarityOf[c.id] = c.rarity
	end
	local list: { { id: string, rank: number, w: number } } = {}
	local total = 0
	for _, r in rarities do
		local base = num(weights[r.id])
		if r.spawnWeight ~= nil and base > 0 then
			local w = base * (if r.luckAffected then l else 1)
			table.insert(list, { id = r.id, rank = r.rank, w = w })
			total += w
		end
	end
	local out: { Row } = {}
	for _, e in list do
		local ids: { string } = {}
		for _, id in species do
			if rarityOf[id] == e.id then
				table.insert(ids, id)
			end
		end
		if #ids > 0 and total > 0 then
			table.insert(out, { rarity = e.id, rank = e.rank, chance = e.w / total * rest, species = ids })
		end
	end
	for _, r in rarities do
		local p = if r.id == "Mythic" then pm elseif r.id == "Secret" then ps else 0
		if r.spawnWeight == nil and p > 0 then
			local ids: { string } = {}
			for _, c in creatures do
				-- a stage-locked species never comes out of a pod, so never list it
				if c.rarity == r.id and (c :: any).rareStages == nil then
					table.insert(ids, c.id)
				end
			end
			if #ids > 0 then
				table.insert(out, { rarity = r.id, rank = r.rank, chance = p, species = ids })
			end
		end
	end
	table.sort(out, function(a: Row, b: Row): boolean
		return a.rank < b.rank
	end)
	return out
end

-- The wire form: short keys, chances rounded to 6 significant digits so a long list stays small.
function PodOdds.wire(rows: { Row }): { { r: string, p: number, s: { string } } }
	local out = {}
	for _, row in rows do
		local p = row.chance
		local rounded = if p > 0 then tonumber(string.format("%.6g", p)) or p else 0
		table.insert(out, { r = row.rarity, p = rounded, s = table.clone(row.species) })
	end
	return out
end

return PodOdds
