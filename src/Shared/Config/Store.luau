--!strict
-- The Robux store's rules (docs/robux12.md). Ids and dashboard prices: Config/Products. Animals: Config/StoreAnimals.
-- Pure data; the maths is Logic/StorePod, StoreHaul and StoreView, the server's rules Server/Commerce/*.

local Store = {
	-- Coins for Robux (Coin Haul, Double it). OFF: while it is false nothing about them shows or can be prompted.
	-- Turning it on makes every coin pod a "paid random item" under Roblox's rules, so first the hub pods, altars and
	-- nest must show every outcome with its percentage (docs/robux12.md finding 3).
	coinsForSale = false,

	-- Robux of repeatables one player may spend here per UTC day before the store says "plenty for today". Passes and
	-- gifts are not counted. 0 = no stop.
	dailyRobuxStop = 1000,

	-- Server time (os.time) after which a seasonal item is never prompted again. A receipt already paid is honoured.
	seasonEnds = {
		Sledgehog = 1801439940, -- 31 Jan 2027 23:59:00 UTC
	} :: { [string]: number },
	seasonLabels = { Sledgehog = "31 Jan" } :: { [string]: string },

	exclusives = {
		penShareCap = 0.6, -- all exclusives together add at most this share of what the ordinary pen earns
		goldBonus = 0.5, -- added to coinShare when the animal is the Gold version (premium pod, round two)
		goldFinish = "Prism", -- the FinishId shown as Gold
	},

	starter = { penSlots = 3, doubleCoinsMinutes = 30 },
	vip = { coinBonus = 0.15, offlineHours = 2, paint = 0xFFD02E }, -- paint: every VIP paints in this gold
	-- What The Full Paintbox contains, in the order it is listed.
	paintbox = { "BiggerPen", "DoubleCoins", "AutoTag", "PetSlots", "VIP" },
	-- Pass id -> the exclusive animal it brings while it is owned.
	passAnimals = { StarterSplash = "Dribbles", Rollodillo = "Rollodillo", Sledgehog = "Sledgehog" } :: { [string]: string },

	-- The premium pod: `rounds` rounds of these animals, never the same one twice in a round. Weights are percent on
	-- the first pull of a round; later pulls share them out over what is left (Logic/StorePod). fixedOrder is what a
	-- player who may not buy random items gets, shown to them beforehand.
	pod = {
		weights = { Blendle = 60, Swatchtail = 30, Astrotter = 10 } :: { [string]: number },
		fixedOrder = { "Blendle", "Swatchtail", "Astrotter" },
		rounds = 2, -- round 1 the animals, round 2 their Gold versions
		modelKey = "MasterpiecePod", -- ReplicatedStorage.EggTemplates.<this> (tools/studio/world/EggsBuild)
	},

	-- Where an item's model may be (ReplicatedStorage): the animals, and the pod's template.
	modelFolders = { "CreatureModels", "EggTemplates" },

	luckySplat = { luck = 5, floorTier = "Gold" },
	serverBoost = {
		maxMinutes = 60, -- bought time on one server never stacks past this; the rest stays saved with the buyer
		coinMultiplier = 1.5,
	},
	-- Coin Haul: the smaller of a time (minutes of progress, Logic/EconBudget.progressRate) and a number of gates.
	hauls = {
		S = { minutes = 10, gates = 0.45 },
		M = { minutes = 30, gates = 1.3 },
		L = { minutes = 100, gates = 4.2 },
	} :: { [string]: { minutes: number, gates: number } },
	offlineDouble = { minSecondsAway = 1800, maxGates = 4.2 },
	-- Gate tickets sold per island, ever. More than one and a buyer of everything reaches Storm_20 in under 12 hours of
	-- play (three a day: 5 hours; tests/robux12_pacing.spec.luau).
	gateTicketsPerIsland = 1,
	giftWaitSeconds = 900, -- a gift choice waits this long for its receipt

	-- What each repeatable puts in the save. Tokens are banked first and used second, so a purchase can never be lost to
	-- a full pen, a dead character or a closing server. minutes: PaintStorm and CoinRush tokens are counted in minutes.
	grants = {
		LuckBoost30 = { kind = "Luck", minutes = 30 },
		LuckBoost120 = { kind = "Luck", minutes = 120 },
		LuckySplat1 = { kind = "Token", token = "LuckySplat", count = 1 },
		LuckySplat5 = { kind = "Token", token = "LuckySplat", count = 5 },
		LuckyLure = { kind = "Token", token = "LuckySplat", count = 5 }, -- retired product, old receipts only
		PaintStorm15 = { kind = "Token", token = "PaintStorm", count = 15 },
		CoinRush15 = { kind = "Token", token = "CoinRush", count = 15 },
		GateTicketMeadow = { kind = "Token", token = "GateMeadow", count = 1 },
		GateTicketCandy = { kind = "Token", token = "GateCandy", count = 1 },
		GateTicketCrystal = { kind = "Token", token = "GateCrystal", count = 1 },
		GateTicketStorm = { kind = "Token", token = "GateStorm", count = 1 },
		CoinHaulS = { kind = "Coins", size = "S" },
		CoinHaulM = { kind = "Coins", size = "M" },
		CoinHaulL = { kind = "Coins", size = "L" },
		OfflineDouble = { kind = "Offline" },
		MasterpiecePod = { kind = "Pod", pulls = 1 },
		MasterpieceSet = { kind = "Pod", pulls = 3 },
		Gift_BiggerPen = { kind = "Gift", pass = "BiggerPen" },
		Gift_DoubleCoins = { kind = "Gift", pass = "DoubleCoins" },
		Gift_AutoTag = { kind = "Gift", pass = "AutoTag" },
		Gift_PetSlots = { kind = "Gift", pass = "PetSlots" },
		Gift_VIP = { kind = "Gift", pass = "VIP" },
		Gift_Rollodillo = { kind = "Gift", pass = "Rollodillo" },
		Gift_Sledgehog = { kind = "Gift", pass = "Sledgehog" },
	} :: { [string]: { [string]: any } },

	-- Purchases of one item a player may make per UTC day (server-kept, checked before the prompt).
	dailyCounts = { CoinHaulL = 3 } :: { [string]: number },
	-- Items whose result is random or that change the odds of something random: the odds page is opened first, and a
	-- player who may not buy random items is treated by Logic/StoreView.restrictedView.
	random = { MasterpiecePod = true, MasterpieceSet = true, LuckySplat1 = true, LuckySplat5 = true, LuckBoost30 = true, LuckBoost120 = true,
		PaintStorm15 = true } :: { [string]: boolean },
	-- Not shown at all to a player who may not buy random items (the others change shape instead).
	hiddenWhenRestricted = { LuckBoost30 = true, LuckBoost120 = true, PaintStorm15 = true, CoinHaulS = true, CoinHaulM = true,
		CoinHaulL = true, OfflineDouble = true } :: { [string]: boolean },
	coinItems = { CoinHaulS = true, CoinHaulM = true, CoinHaulL = true, OfflineDouble = true } :: { [string]: boolean },

	-- Shelf: sections in page order, each with its items in order. Gate tickets, Double it and gifts have no card: they
	-- are placed where they are needed (the gate board, the welcome-back card, the gift button on a card).
	sections = {
		{ id = "Animals", items = { "Rollodillo", "Sledgehog", "MasterpiecePod", "MasterpieceSet", "StarterSplash" } },
		{ id = "Boosts", items = { "LuckySplat1", "LuckySplat5", "LuckBoost30", "LuckBoost120", "PaintStorm15", "CoinRush15", "CoinHaulS", "CoinHaulM", "CoinHaulL" } },
		{ id = "ForGood", items = { "BiggerPen", "DoubleCoins", "AutoTag", "PetSlots", "VIP", "FullPaintbox" } },
	},
	-- First one the player can still buy is the big card.
	hero = { "StarterSplash", "Sledgehog", "MasterpiecePod", "Rollodillo", "FullPaintbox" },

	-- Offers (docs/robux12.md D). Pop-ups only; placed offers have no limits.
	offers = {
		minMinutesPlayed = 8, -- of this account's play time, and the pen has been full once
		firstSessionMax = 1,
		sessionMax = 2,
		dayMax = 3,
		gapMinutes = 12,
		afterPurchaseMinutes = 20,
		afterJoinSeconds = 60,
		restDays = { 3, 14 }, -- after the first and second "No thanks"; the third is for ever
		seasonNoticeDays = 7,
		vipFromSession = 3,
		moments = {
			PenFull = { "StarterSplash", "BiggerPen" },
			FullPenRare = { "BiggerPen", "StarterSplash" },
			GateStuck = { "DoubleCoins" },
			VipSession = { "VIP" },
			SeasonEnding = { "Sledgehog" },
		} :: { [string]: { string } },
	},
}

return Store
