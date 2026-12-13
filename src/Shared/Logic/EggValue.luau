--!strict
-- Hub pod value: what a pod is worth to THIS player, and how the Eggs panel should label it. Pure.
--
-- The server (Engine.eggShopState) works out `incomeEach` per slot with expectedBase + scaleIncome, the same
-- rarity weights, tame upgrade chances, finish roll, stage scale, island chest bonus and multiplier that
-- rollEgg and Income.total use. The client (Panels/Eggs) never re-derives income: it reads the wire value and
-- uses classify / confirmReasons / durationText below to label, sort and guard the buy.

-- Pure modules never require each other (AGENTS.md), so the few rules shared with Rolls and Income are restated
-- here and pinned against the real modules in tests/eggvalue.spec.luau.

export type Rarity = { id: string, rank: number, spawnWeight: number?, tameOneIn: number?, luckAffected: boolean }
export type Creature = { id: string, rarity: string, island: string?, incomePerSecond: number }
export type Finish = { id: string, oneIn: number?, incomeMultiplier: number }

local EggValue = {}

-- Tuning for the labels (display rules, not economy numbers).
EggValue.CONFIRM_WALLET_SHARE = 0.9 -- confirm a non-best pod that spends this share of the player's coins or more
EggValue.CONFIRM_PAYBACK_RATIO = 3 -- confirm when payback is this many times the best pod's or worse
EggValue.SAME_PAYBACK_RATIO = 1.25 -- within this of the best pod's payback counts as just as good

-- Mean income multiplier of one finish roll (Rolls.rollFinish: rarest first, first hit wins, None otherwise).
function EggValue.finishMean(finishes: { Finish }, luck: number): number
	local ordered: { Finish } = {}
	local fallback = 1
	for _, f in finishes do
		if f.oneIn ~= nil then
			table.insert(ordered, f)
		else
			fallback = f.incomeMultiplier
		end
	end
	table.sort(ordered, function(a, b)
		return (a.oneIn :: number) > (b.oneIn :: number)
	end)
	local mean, miss = 0, 1
	for _, f in ordered do
		local p = math.min(1, luck / (f.oneIn :: number))
		mean += miss * p * f.incomeMultiplier
		miss *= 1 - p
	end
	return mean + miss * fallback
end

local function meanIncome(creatures: { Creature }, pick: (Creature) -> boolean): number
	local sum, n = 0, 0
	for _, c in creatures do
		if pick(c) then
			sum += c.incomePerSecond
			n += 1
		end
	end
	return if n > 0 then sum / n else 0
end

-- Expected base income (coins/s) of ONE creature from a hub pod: rarity by weight over what the island has
-- (at or above minRank, luck on the luckAffected rarities), species uniform inside a rarity, the Mythic and
-- Secret tame upgrade, and the finish roll. Before the stage scale, island bonus and multipliers.
function EggValue.expectedBase(rarities: { Rarity }, creatures: { Creature }, finishes: { Finish }, poolIsland: string, minRank: number?, luck: number): number
	-- Rolls.availableRarities: rarities with a spawn weight that the island has a species for, at or above minRank
	local has: { [string]: boolean } = {}
	for _, c in creatures do
		if c.island == poolIsland then
			has[c.rarity] = true
		end
	end
	local total = 0
	local weights: { [string]: number } = {}
	for _, r in rarities do
		if r.spawnWeight ~= nil and has[r.id] and r.rank >= (minRank or 1) then
			local w = r.spawnWeight * (if r.luckAffected then luck else 1)
			weights[r.id] = w
			total += w
		end
	end
	if total <= 0 then
		return 0
	end
	local species = 0
	for id, w in weights do
		species += (w / total) * meanIncome(creatures, function(c)
			return c.island == poolIsland and c.rarity == id
		end)
	end
	-- Rolls.tameUpgradeChances
	local pMythic, pSecret = 0, 0
	for _, r in rarities do
		if r.tameOneIn ~= nil then
			local p = math.min(1, (if r.luckAffected then luck else 1) / r.tameOneIn)
			if r.id == "Mythic" then
				pMythic = p
			elseif r.id == "Secret" then
				pSecret = p
			end
		end
	end
	pSecret = math.min(1, pSecret)
	pMythic = math.min(1 - pSecret, pMythic)
	local mythic = meanIncome(creatures, function(c)
		return c.rarity == "Mythic"
	end)
	local secret = meanIncome(creatures, function(c)
		return c.rarity == "Secret"
	end)
	local base = (1 - pSecret - pMythic) * species + pMythic * mythic + pSecret * secret
	return base * EggValue.finishMean(finishes, luck)
end

-- Pass 4: expected base income of ONE creature from a pod rolled on a stage (Engine.rollFromStage): the stage's
-- weights (already floored for a rare slot) with luck on the luckAffected rarities, species uniform inside a
-- rarity from the stage's own list, that band's Mythic and Secret odds, and the island's variant odds.
-- tables = Config.RarityTables. Mirrors Logic/Rolls (pure modules never require each other).
function EggValue.expectedStage(rarities: { Rarity }, creatures: { Creature }, tables: any, stage: any, weights: { [string]: number }, luck: number): number
	local rarityOf: { [string]: string } = {}
	local incomeOf: { [string]: number } = {}
	for _, c in creatures do
		rarityOf[c.id] = c.rarity
		incomeOf[c.id] = c.incomePerSecond
	end
	local total, weighted = 0, 0
	for _, r in rarities do
		local w = weights[r.id]
		if r.spawnWeight ~= nil and w ~= nil and w > 0 then
			local sum, n = 0, 0
			for _, id in stage.species do
				if rarityOf[id] == r.id then
					sum += incomeOf[id]
					n += 1
				end
			end
			if n > 0 then
				local lw = w * (if r.luckAffected then luck else 1)
				total += lw
				weighted += lw * sum / n
			end
		end
	end
	if total <= 0 then
		return 0
	end
	local species = weighted / total
	local bands = tables.bands[stage.island]
	local band = if bands then bands[math.clamp(math.floor((stage.index - 1) / 5) + 1, 1, 4)] else nil
	local pMythic, pSecret = 0, 0
	if band ~= nil then
		local rareLuck = math.max(1, math.min(tables.rareLuckCap[stage.island] or 1, luck))
		if band.mythicOneIn > 0 then
			pMythic = math.min(1, rareLuck / band.mythicOneIn)
		end
		if band.secretOneIn > 0 then
			pSecret = math.min(1, rareLuck / band.secretOneIn)
		end
	end
	pMythic = math.min(1 - pSecret, pMythic)
	local mythic = meanIncome(creatures, function(c)
		return c.rarity == "Mythic"
	end)
	local secret = meanIncome(creatures, function(c)
		return c.rarity == "Secret"
	end)
	local base = (1 - pSecret - pMythic) * species + pMythic * mythic + pSecret * secret
	-- variant mean: rarest first, first hit wins
	local variantLuck = math.max(1, math.min(tables.variantLuckCap or 5, luck))
	local list = {}
	for _, v in tables.variants do
		local oneIn = v.oneIn[stage.island] or 0
		if oneIn > 0 then
			table.insert(list, { oneIn = oneIn, mult = v.incomeMultiplier })
		end
	end
	table.sort(list, function(a, b)
		return a.oneIn > b.oneIn
	end)
	local mean, miss = 0, 1
	for _, v in list do
		local p = math.min(1, variantLuck / v.oneIn)
		mean += miss * p * v.mult
		miss *= 1 - p
	end
	return base * (mean + miss)
end

-- Coins per second one creature adds to the pen: base x the stage scale it is tamed at x the island's chest
-- bonus x the pen-wide multiplier (Income.multiplier). Same order of factors as Income.total.
function EggValue.scaleIncome(base: number, stageOrder: number, scales: { number }, islandBonus: number?, multiplier: number): number
	-- Income.tableScale: clamp to the table, a bad order reads as the first entry
	local scale = scales[1] or 1
	if type(stageOrder) == "number" and stageOrder == stageOrder and #scales > 0 then
		scale = scales[math.clamp(math.floor(stageOrder), 1, #scales)]
	end
	return base * scale * (1 + (islandBonus or 0)) * multiplier
end

function EggValue.paybackSeconds(price: number, incomeEach: number): number
	if price <= 0 then
		return 0
	end
	if incomeEach ~= incomeEach or incomeEach <= 0 then
		return math.huge
	end
	return price / incomeEach
end

-- "40 s", "12 min", "2 h", "3 days", "over 100 days". Always a rounded figure: the panel prefixes "about".
function EggValue.durationText(seconds: number): string
	if seconds ~= seconds or seconds == math.huge or seconds > 100 * 86400 then
		return "over 100 days"
	end
	if seconds < 90 then
		return string.format("%d s", math.max(1, math.floor(seconds + 0.5)))
	elseif seconds < 90 * 60 then
		return string.format("%d min", math.floor(seconds / 60 + 0.5))
	elseif seconds < 36 * 3600 then
		local h = seconds / 3600
		return if h < 10 then (string.gsub(string.format("%.1f h", h), "%.0 h", " h")) else string.format("%d h", math.floor(h + 0.5))
	end
	local d = math.floor(seconds / 86400 + 0.5)
	return if d == 1 then "1 day" else string.format("%d days", d)
end

-- One pod as the panel sees it.
export type Slot = { slot: number, poolIsland: string, price: number, stock: number, incomeEach: number }
export type Row = {
	slot: number,
	poolIsland: string,
	price: number,
	stock: number,
	incomeEach: number,
	payback: number, -- seconds, math.huge when it earns nothing
	relation: string, -- "current" (the player's highest-stage island), "earlier", "later"
	best: boolean, -- "Best for you": the quickest payback among in-stock pods of the current island
	locked: boolean, -- a later island's pod: not sold until that island is open
	soldOut: boolean,
	lowValue: boolean, -- payback at least SAME_PAYBACK_RATIO x the best pod's
}

-- Orders of islands: { [IslandId] = order }. currentIsland = island of the player's highest stage.
-- Rows come back sorted: the best pod first, then current-island pods, earlier islands (nearest first), later
-- islands; sold out last inside each group; ties by slot.
function EggValue.classify(slots: { Slot }, currentIsland: string, order: { [string]: number }): { Row }
	local here = order[currentIsland] or 0
	local rows: { Row } = {}
	for _, s in slots do
		local o = order[s.poolIsland] or 0
		local relation = if o == here then "current" elseif o < here then "earlier" else "later"
		table.insert(rows, {
			slot = s.slot, poolIsland = s.poolIsland, price = s.price, stock = s.stock, incomeEach = s.incomeEach,
			payback = EggValue.paybackSeconds(s.price, s.incomeEach), relation = relation, best = false,
			locked = relation == "later", soldOut = s.stock <= 0, lowValue = false,
		})
	end
	local bestRow: Row? = nil
	for _, r in rows do
		if r.relation == "current" and not r.soldOut and r.payback < math.huge and (bestRow == nil or r.payback < bestRow.payback) then
			bestRow = r
		end
	end
	if bestRow ~= nil then
		bestRow.best = true
	end
	-- low value is judged against the quickest payback among pods that can really be bought
	local quickest = math.huge
	for _, r in rows do
		if not r.locked and not r.soldOut and r.payback < quickest then
			quickest = r.payback
		end
	end
	for _, r in rows do
		r.lowValue = quickest < math.huge and r.payback >= quickest * EggValue.SAME_PAYBACK_RATIO
	end
	local rank = { current = 1, earlier = 2, later = 3 }
	table.sort(rows, function(a, b)
		if a.best ~= b.best then
			return a.best
		end
		if a.relation ~= b.relation then
			return rank[a.relation] < rank[b.relation]
		end
		if a.soldOut ~= b.soldOut then
			return b.soldOut
		end
		if a.relation == "earlier" and a.poolIsland ~= b.poolIsland then
			return (order[a.poolIsland] or 0) > (order[b.poolIsland] or 0)
		end
		if a.payback ~= b.payback then
			return a.payback < b.payback
		end
		return a.slot < b.slot
	end)
	return rows
end

-- Why a buy needs a second tap (empty when it does not). `coins` is the player's coins now. `quickest` is the
-- best buyable pod's payback (nil when there is none).
-- "Wallet": spends CONFIRM_WALLET_SHARE of the player's coins or more on a pod that is not the best one. (A price
-- above 10 x coins can never reach this step, because BuyEgg refuses a price above the player's coins.)
-- "Payback": payback at least CONFIRM_PAYBACK_RATIO x the best pod's.
function EggValue.confirmReasons(row: Row, coins: number, quickest: number?): { string }
	local out: { string } = {}
	if row.locked or row.soldOut then
		return out
	end
	if not row.best and coins > 0 and row.price >= coins * EggValue.CONFIRM_WALLET_SHARE then
		table.insert(out, "Wallet")
	end
	if quickest ~= nil and quickest < math.huge and row.payback >= quickest * EggValue.CONFIRM_PAYBACK_RATIO then
		table.insert(out, "Payback")
	end
	return out
end

-- The quickest payback among buyable rows.
function EggValue.quickestPayback(rows: { Row }): number?
	local q: number? = nil
	for _, r in rows do
		if not r.locked and not r.soldOut and (q == nil or r.payback < q) then
			q = r.payback
		end
	end
	return q
end

return EggValue
