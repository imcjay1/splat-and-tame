--!strict
-- Pure view-models for the panels (index, rebirth, daily gift, offline, shop, pod shop). Config tables and
-- cost functions are passed in so this file requires nothing and Lune can test it.

local PanelModels = {}

------------------------------------------------------------------------ index
export type IndexEntry = { id: string, name: string, rarity: string, rank: number, colour: number, found: boolean, count: number, finishes: number }
export type IndexGroup = {
	id: string, name: string, entries: { IndexEntry }, found: number, total: number,
	complete: boolean, claimed: boolean, claimable: boolean, hasReward: boolean,
	setTotal: number?, -- creatures that count towards the set bonus
}

local REWARD_MAX_RANK = 5 -- Common to Legendary count towards the island set reward

function PanelModels.index(state: any, creatures: { any }, islands: { any }, rarityById: { [string]: any }): { IndexGroup }
	local groups: { IndexGroup } = {}
	local byIsland: { [string]: IndexGroup } = {}
	local ordered = table.clone(islands)
	table.sort(ordered, function(a, b)
		return a.order < b.order
	end)
	for _, isl in ordered do
		if isl.id ~= "Home" then
			local g: IndexGroup = { id = isl.id, name = isl.displayName, entries = {}, found = 0, total = 0, complete = false, claimed = false, claimable = false, hasReward = true }
			byIsland[isl.id] = g
			table.insert(groups, g)
		end
	end
	local special: IndexGroup = { id = "Special", name = "Mythic and Secret", entries = {}, found = 0, total = 0, complete = false, claimed = false, claimable = false, hasReward = false }
	local index = state.index or {}
	for _, c in creatures do
		local r = rarityById[c.rarity]
		local g = if c.island then byIsland[c.island] else special
		if g and r then
			local rec = index[c.id]
			local count = if rec then rec.count or 0 else 0
			local nFin = 0
			if rec and rec.finishes then
				for _ in rec.finishes do
					nFin += 1
				end
			end
			table.insert(g.entries, { id = c.id, name = c.displayName, rarity = c.rarity, rank = r.rank, colour = r.colour, found = rec ~= nil, count = count, finishes = nFin })
		end
	end
	table.insert(groups, special)
	for _, g in groups do
		table.sort(g.entries, function(a, b)
			if a.rank ~= b.rank then
				return a.rank < b.rank
			end
			return a.id < b.id
		end)
		local setComplete = true
		local setTotal = 0
		for _, e in g.entries do
			g.total += 1
			if e.found then
				g.found += 1
			end
			if e.rank <= REWARD_MAX_RANK then
				setTotal += 1
				if not e.found then
					setComplete = false
				end
			end
		end
		g.complete = g.total > 0 and g.found == g.total
		g.claimed = (state.indexRewards and state.indexRewards[g.id]) == true
		g.claimable = g.hasReward and setTotal > 0 and setComplete and not g.claimed
		g.setTotal = setTotal
	end
	return groups
end

-- Which state the set-bonus button shows: "claimed" (tick), "claimable" (bright, pulses) or "locked"
-- (muted, not interactive, "Find all N").
function PanelModels.claimState(g: { claimed: boolean, claimable: boolean }): string
	if g.claimed then
		return "claimed"
	elseif g.claimable then
		return "claimable"
	end
	return "locked"
end

function PanelModels.indexTotals(groups: { IndexGroup }): (number, number)
	local f, t = 0, 0
	for _, g in groups do
		f += g.found
		t += g.total
	end
	return f, t
end

-- Income boost from claimed set rewards. boostEach = Config.Economy.indexSetBoost.
function PanelModels.indexBoost(groups: { IndexGroup }, boostEach: number): (number, number)
	local claimed = 0
	for _, g in groups do
		if g.hasReward and g.claimed then
			claimed += 1
		end
	end
	return claimed * boostEach, claimed
end

------------------------------------------------------------------------ rebirth
export type CostFns = { rebirthCost: (any, number) -> number, rebirthMultiplier: (any, number) -> number }

PanelModels.fallbackRebirth = {
	rebirthCost = function(economy: any, rebirths: number): number
		return economy.rebirth.baseCost * economy.rebirth.costGrowth ^ rebirths
	end,
	rebirthMultiplier = function(economy: any, rebirths: number): number
		return 1 + rebirths * economy.rebirth.multiplierPerRebirth
	end,
}

function PanelModels.rebirth(state: any, economy: any, costs: CostFns)
	local n = state.rebirths or 0
	local cost = costs.rebirthCost(economy, n)
	local coins = state.coins or 0
	return {
		count = n,
		cost = cost,
		multiplier = costs.rebirthMultiplier(economy, n),
		nextMultiplier = costs.rebirthMultiplier(economy, n + 1),
		canAfford = coins >= cost,
		ratio = math.clamp(coins / math.max(cost, 1), 0, 1),
	}
end

------------------------------------------------------------------------ daily gift
export type DailyDay = { day: number, kind: string, status: string, amount: number?, minutes: number?, eggId: string? }

-- schedule = Config.Economy.dailyGift. nowUnix = os.time(). Day numbers are UTC days like the server uses.
function PanelModels.daily(state: any, schedule: { any }, nowUnix: number, incomePerSecond: number)
	local today = nowUnix // 86400
	local last = (state.daily and state.daily.lastClaimDay) or 0
	local streak = (state.daily and state.daily.streak) or 0
	local claimedToday = last == today
	local day: number
	if claimedToday then
		day = ((math.max(streak, 1) - 1) % #schedule) + 1 -- the server's streak keeps counting past 7; the reward day wraps
	elseif last == today - 1 and streak > 0 then
		day = (streak % #schedule) + 1
	else
		day = 1
	end
	local days: { DailyDay } = {}
	for i, g in schedule do
		local status = "locked"
		if i < day or (claimedToday and i == day) then
			status = "claimed"
		elseif i == day then
			status = "today"
		end
		local entry: DailyDay = { day = i, kind = g.kind, status = status }
		if g.kind == "Coins" then
			entry.amount = math.max(g.min or 0, math.floor((g.incomeSeconds or 0) * incomePerSecond))
		elseif g.kind == "LuckBoost" then
			entry.minutes = g.minutes
		elseif g.kind == "Egg" then
			entry.eggId = g.eggId
		end
		table.insert(days, entry)
	end
	return { day = day, claimable = not claimedToday, claimedToday = claimedToday, days = days }
end

------------------------------------------------------------------------ offline
function PanelModels.offline(state: any, minSeconds: number)
	local o = state.offline or { pendingCoins = 0, pendingSeconds = 0 }
	return { show = o.pendingCoins > 0 and o.pendingSeconds >= minSeconds, coins = o.pendingCoins, seconds = o.pendingSeconds }
end

------------------------------------------------------------------------ shop
export type ShopRow = { id: string, name: string, kind: string, price: number, buyable: boolean, owned: boolean, robloxId: number, blurb: string }

-- blurbs: player-facing copy keyed by product id (Copy.shopBlurbs). Products.grants is a spec for Commerce and is
-- never shown; a product without copy shows no blurb.
function PanelModels.shop(products: { any }, passes: { [string]: boolean }?, blurbs: { [string]: string }?): { ShopRow }
	local rows: { ShopRow } = {}
	for _, p in products do
		local owned = p.kind == "Pass" and passes ~= nil and passes[p.id] == true
		table.insert(rows, {
			id = p.id, name = p.displayName, kind = p.kind, price = p.priceRobux, robloxId = p.robloxId,
			owned = owned, buyable = p.robloxId > 0 and not owned, blurb = if blurbs and blurbs[p.id] then blurbs[p.id] else "",
		})
	end
	return rows
end

------------------------------------------------------------------------ pod shop
-- slots from the EggShopState remote: { { eggId, stock, price } }. restockAt is server time.
function PanelModels.eggs(slots: any, eggById: { [string]: any }, coins: number, restockAt: number, serverNow: number)
	local rows = {}
	if type(slots) == "table" then
		for i, s in slots do
			local egg = if type(s) == "table" then eggById[s.eggId] else nil
			if egg then
				table.insert(rows, {
					slot = i, name = egg.displayName, price = s.price, stock = s.stock,
					soldOut = s.stock <= 0, canAfford = coins >= s.price and s.stock > 0,
				})
			end
		end
	end
	return { rows = rows, restockIn = math.max(0, restockAt - serverNow) }
end

return PanelModels
