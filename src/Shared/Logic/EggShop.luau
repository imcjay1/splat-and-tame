--!strict
-- Per-player egg shop slots. Pure and deterministic for (seed, unlocked islands): the runtime
-- seeds with Prng.seed(userId, restockId) so a restock gives the same shop on every call.
--
-- Slots 1..(slots-1) roll a standard pod from the islands the player has unlocked. The last slot is
-- the rare slot: the rare pod (minRarity set), priced at the highest unlocked island pod x multiplier,
-- drawing from that island.

export type Egg = { id: string, island: string, price: number, luckBonus: number, minRarity: string? }
export type Island = { id: string, order: number }
export type ShopConfig = { slots: number, stockPerSlot: { number }, rareSlotPriceMultiplierPerIsland: number, restockSeconds: number }
export type Slot = {
	slot: number,
	eggId: string,
	poolIsland: string, -- which island's creatures this egg draws from
	price: number,
	stock: number,
	luckBonus: number,
	minRarity: string?,
}

local EggShop = {}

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

return EggShop
