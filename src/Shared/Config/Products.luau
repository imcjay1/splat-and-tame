--!strict
-- Game passes and developer products. Prices are the plan's starting prices to test.
-- robloxId = 0 until Cameron creates the item on the Creator Dashboard (free to create); Commerce
-- must treat 0 as "not for sale" and never prompt it. Pure data.

export type Product = {
	id: string,
	kind: "Pass" | "Product",
	displayName: string,
	priceRobux: number,
	robloxId: number,
	grants: string, -- what Commerce does on purchase
}

local Products: { Product } = {
	{ id = "DoubleCoins", kind = "Pass", displayName = "2x Coins", priceRobux = 199, robloxId = 2120684601,
		grants = "Income x2, permanent." },
	{ id = "AutoTag", kind = "Pass", displayName = "Auto Tag", priceRobux = 299, robloxId = 2121782572,
		grants = "Tags the nearest creature in range while the player stands still." },
	{ id = "BiggerPen", kind = "Pass", displayName = "Bigger Pen", priceRobux = 149, robloxId = 2120942686,
		grants = "+10 pen slots." },
	{ id = "VIP", kind = "Pass", displayName = "VIP", priceRobux = 399, robloxId = 2120624597,
		grants = "VIP chat tag, gold-tone paint colour option, luck x1.25." },
	{ id = "PetSlots", kind = "Pass", displayName = "+2 Pet Slots", priceRobux = 249, robloxId = 2121176626,
		grants = "+2 pet slots." },
	{ id = "LuckyLure", kind = "Product", displayName = "Lucky Lure", priceRobux = 49, robloxId = 3743541163,
		grants = "Spawns a Rare or better creature near the buyer, reserved for them (Rare 60, Epic 30, Legendary 10)." },
	{ id = "LuckBoost30", kind = "Product", displayName = "Luck Boost (30 min)", priceRobux = 79, robloxId = 3743541192,
		grants = "Luck x2 for 30 minutes; stacks time, not multiplier." },
}

return Products
