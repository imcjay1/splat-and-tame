--!strict
-- Everything sold for Robux (docs/robux12.md). THE one table of Roblox ids: a pass or product exists for the game only
-- when its robloxId here is above 0. The names, descriptions and prices to type into the Creator Dashboard are in
-- tools/store/products12.json (tests/robux12_config.spec.luau keeps the two in step).
-- priceRobux is that dashboard price. It is NEVER shown to a player: prices differ by region and for Plus members, so
-- the store reads the live price from MarketplaceService (Client/UI/Store/Prices).
-- What each item does lives in Config/Store (grants) and Config/StoreAnimals. Pure data.

export type Product = {
	id: string,
	kind: "Pass" | "Product",
	displayName: string,
	priceRobux: number,
	robloxId: number,
	grants: string, -- one line for us; players read Copy.store
	retired: boolean?, -- never offered or prompted again; an old receipt is still honoured
}

local Products: { Product } = {
	{ id = "DoubleCoins", kind = "Pass", displayName = "2x Coins", priceRobux = 149, robloxId = 2120684601,
		grants = "Pen income x2, live and offline, permanent." },
	{ id = "AutoTag", kind = "Pass", displayName = "Auto Tag", priceRobux = 199, robloxId = 2121782572,
		grants = "Fires at the nearest creature in range, walking or standing, at half the blaster's rate (at most once a second)." },
	{ id = "BiggerPen", kind = "Pass", displayName = "Bigger Pen", priceRobux = 99, robloxId = 2120942686,
		grants = "+10 pen slots." },
	{ id = "VIP", kind = "Pass", displayName = "VIP", priceRobux = 299, robloxId = 2120624597,
		grants = "+15% coins, +2 h offline cap, gold name and chat tag, gold paint. No luck: passes hold nothing random." },
	{ id = "PetSlots", kind = "Pass", displayName = "+2 Pet Slots", priceRobux = 199, robloxId = 2121176626,
		grants = "+2 pet slots." },
	{ id = "LuckyLure", kind = "Product", displayName = "Lucky Lure", priceRobux = 49, robloxId = 3743541163, retired = true,
		grants = "Retired 22 Dec 2026. An old receipt becomes 5 Lucky Splats." },
	{ id = "LuckBoost30", kind = "Product", displayName = "Luck Boost (30 min)", priceRobux = 39, robloxId = 3743541192,
		grants = "Luck x2 for 30 minutes; stacks time, not multiplier." },
	-- robux12, new: robloxId stays 0 (hidden everywhere) until the item exists on the dashboard
	{ id = "StarterSplash", kind = "Pass", displayName = "Starter Splash", priceRobux = 49, robloxId = 2129397195,
		grants = "Dribbles, +3 pen slots, and once 30 minutes of double coins." },
	{ id = "Rollodillo", kind = "Pass", displayName = "Rollodillo", priceRobux = 299, robloxId = 2129947046,
		grants = "The exclusive animal Rollodillo." },
	{ id = "Sledgehog", kind = "Pass", displayName = "Sledgehog", priceRobux = 249, robloxId = 2132118732,
		grants = "The winter exclusive animal Sledgehog. Leaves the shop at Config.Store.seasonEnds.Sledgehog." },
	{ id = "FullPaintbox", kind = "Pass", displayName = "The Full Paintbox", priceRobux = 749, robloxId = 2129078674,
		grants = "Bigger Pen, 2x Coins, Auto Tag, +2 Pet Slots and VIP together." },
	{ id = "MasterpiecePod", kind = "Product", displayName = "Masterpiece Pod", priceRobux = 149, robloxId = 3750024033,
		grants = "One pull of the premium pod. No repeats: 3 pods complete the set." },
	{ id = "MasterpieceSet", kind = "Product", displayName = "Masterpiece Set", priceRobux = 399, robloxId = 3750024042,
		grants = "All three animals of the premium pod at once (three pulls)." },
	{ id = "LuckySplat1", kind = "Product", displayName = "Lucky Splat", priceRobux = 15, robloxId = 3750024049,
		grants = "The next tag lands a Gold aura or better, rolled at aura luck x5." },
	{ id = "LuckySplat5", kind = "Product", displayName = "5 Lucky Splats", priceRobux = 59, robloxId = 3750024060,
		grants = "The next five tags, as Lucky Splat." },
	{ id = "LuckBoost120", kind = "Product", displayName = "Luck Boost (2 hours)", priceRobux = 119, robloxId = 3750024070,
		grants = "Luck x2 for 120 minutes; stacks time, not multiplier." },
	{ id = "PaintStorm15", kind = "Product", displayName = "Paint Storm for everyone", priceRobux = 99, robloxId = 3750024081,
		grants = "Luck x2 for the whole server for 15 minutes, crediting the buyer." },
	{ id = "CoinRush15", kind = "Product", displayName = "Coin Rush for everyone", priceRobux = 79, robloxId = 3750024094,
		grants = "Pen income x1.5 for the whole server for 15 minutes, crediting the buyer." },
	{ id = "GateTicketMeadow", kind = "Product", displayName = "Gate Ticket: Puffmeadow", priceRobux = 29, robloxId = 3750024105,
		grants = "Pays the coin part of one Puffmeadow gate." },
	{ id = "GateTicketCandy", kind = "Product", displayName = "Gate Ticket: Sugar Shelf", priceRobux = 39, robloxId = 3750024117,
		grants = "Pays the coin part of one gate up to Sugar Shelf." },
	{ id = "GateTicketCrystal", kind = "Product", displayName = "Gate Ticket: Glassreach", priceRobux = 49, robloxId = 3750024132,
		grants = "Pays the coin part of one gate up to Glassreach." },
	{ id = "GateTicketStorm", kind = "Product", displayName = "Gate Ticket: Thunderhead", priceRobux = 79, robloxId = 3750024147,
		grants = "Pays the coin part of one gate up to Thunderhead." },
	{ id = "CoinHaulS", kind = "Product", displayName = "Coin Haul: Cup", priceRobux = 19, robloxId = 0,
		grants = "Coins scaled to progress (Config.Store.hauls.S). Hidden while Store.coinsForSale is false." },
	{ id = "CoinHaulM", kind = "Product", displayName = "Coin Haul: Bucket", priceRobux = 49, robloxId = 0,
		grants = "Coins scaled to progress (Config.Store.hauls.M). Hidden while Store.coinsForSale is false." },
	{ id = "CoinHaulL", kind = "Product", displayName = "Coin Haul: Cart", priceRobux = 149, robloxId = 0,
		grants = "Coins scaled to progress (Config.Store.hauls.L). Hidden while Store.coinsForSale is false." },
	{ id = "OfflineDouble", kind = "Product", displayName = "Double it", priceRobux = 39, robloxId = 0,
		grants = "Pays the last welcome-back coins once more. Hidden while Store.coinsForSale is false." },
	{ id = "Gift_BiggerPen", kind = "Product", displayName = "Gift: Bigger Pen", priceRobux = 99, robloxId = 3750024162,
		grants = "Bigger Pen for another player." },
	{ id = "Gift_DoubleCoins", kind = "Product", displayName = "Gift: 2x Coins", priceRobux = 149, robloxId = 3750024181,
		grants = "2x Coins for another player." },
	{ id = "Gift_AutoTag", kind = "Product", displayName = "Gift: Auto Tag", priceRobux = 199, robloxId = 3750024194,
		grants = "Auto Tag for another player." },
	{ id = "Gift_PetSlots", kind = "Product", displayName = "Gift: +2 Pet Slots", priceRobux = 199, robloxId = 3750024203,
		grants = "+2 Pet Slots for another player." },
	{ id = "Gift_VIP", kind = "Product", displayName = "Gift: VIP", priceRobux = 299, robloxId = 3750024221,
		grants = "VIP for another player." },
	{ id = "Gift_Rollodillo", kind = "Product", displayName = "Gift: Rollodillo", priceRobux = 299, robloxId = 3750024239,
		grants = "Rollodillo for another player." },
	{ id = "Gift_Sledgehog", kind = "Product", displayName = "Gift: Sledgehog", priceRobux = 249, robloxId = 3750024246,
		grants = "Sledgehog for another player." },
}

return Products
