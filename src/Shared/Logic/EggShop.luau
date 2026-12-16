--!strict
-- Per-player egg shop slots. Pure and deterministic for (seed, unlocked islands): the runtime
-- seeds with Prng.seed(userId, restockId) so a restock gives the same shop on every call.
--
-- Slots 1..(slots-1) roll a standard pod from the islands the player has unlocked. The last slot is
-- the rare slot: the rare pod (minRarity set), priced at the highest unlocked island pod x multiplier,
-- drawing from that island.

export type Egg = { id: string, island: string, price: number, luckBonus: number, minRarity: string? }
export type Island = { id: string, order: number }
export type ShopConfig = {
	slots: number,
	stockPerSlot: { number },
	rareSlotPriceMultiplierPerIsland: number,
	restockSeconds: number,
	podGateFraction: number?, -- 12 Dec: pod price = this x the player's next gate (Eggs.price is the floor)
	rareGateFraction: number?, -- 12 Dec: rare slot price = this x the player's next gate
}
export type Slot = {
	slot: number,
	eggId: string,
	poolIsland: string, -- which island's creatures this egg draws from
	price: number,
	stock: number,
	luckBonus: number,
	minRarity: string?,
	stageOrder: number?, -- set by applyProgress: the stage the tame counts for (income scale)
	incomeEach: number?, -- set by Engine.eggShopState: expected coins per second of one creature from this pod (Logic/EggValue)
}

local EggShop = {}

-- Two significant figures, like every displayed gate cost.
function EggShop.sig2(x: number): number
	if x <= 0 or x ~= x or x == math.huge then
		return x
	end
	local p = 10 ^ (math.floor(math.log10(x)) - 1)
	return math.floor(x / p + 0.5) * p
end

-- Stage a hub pod's tame counts for: the player's highest stage minus offset, kept inside the pod island's
-- own stages. A Meadow Pod bought on Thunderhead is a Meadow_20 creature, not a near-Thunderhead one (the
-- 12 Dec audit: a 150-coin pod gave a near top-tier creature). ranges: IslandId -> { first, last } orders.
export type Range = { first: number, last: number }
function EggShop.podStageOrder(poolIsland: string, highestStage: number, offset: number, ranges: { [string]: Range }): number
	local o = math.max(1, math.floor(highestStage) - offset)
	local r = ranges[poolIsland]
	if r ~= nil then
		o = math.clamp(o, r.first, r.last)
	end
	return o
end

-- Re-prices built slots relative to progress and records each slot's stageOrder. A pod costs
-- podGateFraction x the gate after its reference stage (the player's highest stage, or the pod island's
-- last stage + offset for an older island's pod), never below the Eggs price; the rare slot costs
-- rareGateFraction x the player's next gate. nextGate(order) = coin cost of the gate after `order`.
function EggShop.applyProgress(slots: { Slot }, highestStage: number, offset: number, ranges: { [string]: Range },
	nextGate: (number) -> number, shop: ShopConfig)
	for _, slot in slots do
		local o = EggShop.podStageOrder(slot.poolIsland, highestStage, offset, ranges)
		slot.stageOrder = o
		local frac = if slot.minRarity ~= nil then shop.rareGateFraction else shop.podGateFraction
		if frac ~= nil then
			local ref = math.min(math.max(1, math.floor(highestStage)), o + offset)
			slot.price = math.max(slot.price, EggShop.sig2(frac * nextGate(ref)))
		end
	end
end

function EggShop.restockId(now: number, shop: ShopConfig): number
	return math.floor(now / shop.restockSeconds)
end

function EggShop.build(shop: ShopConfig, eggs: { Egg }, islands: { Island }, unlocked: { [string]: boolean }, rng: () -> number): { Slot }
	local order: { [string]: number } = {}
	for _, i in islands do
		order[i.id] = i.order
	end
	local pods: { Egg } = {}
	local rareEgg: Egg? = nil
	for _, e in eggs do
		if e.minRarity ~= nil then
			rareEgg = rareEgg or e
		elseif unlocked[e.island] then
			table.insert(pods, e)
		end
	end
	table.sort(pods, function(a, b)
		return (order[a.island] or 0) < (order[b.island] or 0)
	end)
	local slots: { Slot } = {}
	if #pods == 0 then
		return slots
	end
	local top = pods[#pods]
	for i = 1, shop.slots do
		local stock = shop.stockPerSlot[i] or 1
		if i == shop.slots and rareEgg ~= nil then
			table.insert(slots, {
				slot = i, eggId = rareEgg.id, poolIsland = top.island,
				price = top.price * shop.rareSlotPriceMultiplierPerIsland,
				stock = stock, luckBonus = rareEgg.luckBonus, minRarity = rareEgg.minRarity,
			})
		else
			local pod = pods[math.min(#pods, math.floor(rng() * #pods) + 1)]
			table.insert(slots, {
				slot = i, eggId = pod.id, poolIsland = pod.island, price = pod.price,
				stock = stock, luckBonus = pod.luckBonus, minRarity = nil,
			})
		end
	end
	return slots
end

-- Altar odds (16 Dec): every rarity at or above minRank gets `boost` x its stage weight (1.2 = +20% relative
-- weight), the rest keep theirs. A fresh table; the stage's own weights are never touched. Weights still sum to a
-- positive total, so the roll normalises them as before.
function EggShop.boostWeights(rarities: { { id: string, rank: number } }, weights: { [string]: number }, boost: number, minRank: number): { [string]: number }
	local rankOf: { [string]: number } = {}
	for _, r in rarities do
		rankOf[r.id] = r.rank
	end
	local b = if type(boost) == "number" and boost == boost and boost > 0 and boost < math.huge then boost else 1
	local out: { [string]: number } = {}
	for id, w in weights do
		out[id] = if (rankOf[id] or 0) >= minRank then w * b else w
	end
	return out
end

-- Altar multi-open (16 Dec): how many pods one press opens. want = 1, 3 or "max" (math.huge); never more than cap
-- (Eggs.Hatch.maxPerBuy) or what the coins pay for. 0 when not even one is affordable.
function EggShop.altarCount(coins: number, price: number, want: number, cap: number): number
	if type(price) ~= "number" or price ~= price or price <= 0 or price == math.huge then
		return 0
	end
	local c = if type(coins) == "number" and coins == coins and coins > 0 then coins else 0
	local afford = math.floor(c / price)
	return math.max(0, math.min(want, cap, afford))
end

return EggShop
