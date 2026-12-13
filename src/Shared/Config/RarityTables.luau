--!strict
-- Pass 4 rarity by island (docs/pass4_design.md section 2). Pure data.
-- Every island has 4 bands of 5 stages: A = stages 1-5, B = 6-10, C = 11-15, D = 16-20.
-- weights: percent of wild spawns by rarity (each row sums to 100). econ4 regenerates Stage.rarityWeights from
--   this table; a rarity with no species on a stage is dropped there and the rest keep their ratios.
-- ceiling: the highest rarity that band can EVER give from any source (spawn, egg, flock, lure, pity). Luck
--   only reweights rarities at or below the ceiling.
-- mythicOneIn / secretOneIn: the tame-time roll (was Rarities.tameOneIn, the same everywhere). 0 = never.
-- rareLuckCap: luck on the Mythic and Secret rolls is capped at this on that island (1 = luck does nothing).
-- Rule the tests pin: for Rare, Epic and Legendary the share never falls from one band to the next, Common's
-- never rises, and the Mythic and Secret odds never get worse.

export type Band = {
	weights: { Common: number, Uncommon: number, Rare: number, Epic: number, Legendary: number },
	ceiling: string,
	mythicOneIn: number,
	secretOneIn: number,
}

local function band(c: number, u: number, r: number, e: number, l: number, ceiling: string, mythic: number, secret: number): Band
	return { weights = { Common = c, Uncommon = u, Rare = r, Epic = e, Legendary = l }, ceiling = ceiling, mythicOneIn = mythic, secretOneIn = secret }
end

local RarityTables = {
	bandSize = 5,
	bandNames = { "A", "B", "C", "D" },
	islandOrder = { "Meadow", "Candy", "Crystal", "Storm" },
	bands = {
		Meadow = {
			band(78, 20, 2, 0, 0, "Rare", 0, 0),
			band(68, 25, 6, 1, 0, "Epic", 0, 0),
			band(60, 27, 10, 2.8, 0.2, "Legendary", 50000, 0),
			band(54, 28, 13, 4.5, 0.5, "Legendary", 25000, 0),
		},
		Candy = {
			band(50, 29, 15, 5.4, 0.6, "Mythic", 12000, 0),
			band(46, 29, 17.2, 7, 0.8, "Secret", 8000, 2000000),
			band(42, 29, 19, 9, 1.0, "Secret", 6000, 1000000),
			band(38, 29, 21, 10.7, 1.3, "Secret", 5000, 600000),
		},
		Crystal = {
			band(34, 29, 23, 12.4, 1.6, "Secret", 4000, 400000),
			band(31, 28, 25, 14, 2.0, "Secret", 3200, 300000),
			band(28, 27, 27, 15.6, 2.4, "Secret", 2600, 220000),
			band(25, 26, 29, 17.2, 2.8, "Secret", 2200, 160000),
		},
		Storm = {
			band(22, 25, 30, 19.7, 3.3, "Secret", 1800, 120000),
			band(19, 24, 31, 22.2, 3.8, "Secret", 1500, 90000),
			band(16, 23, 32, 24.6, 4.4, "Secret", 1200, 70000),
			band(13, 22, 33, 27, 5, "Secret", 1000, 50000),
		},
	} :: { [string]: { Band } },
	rareLuckCap = { Meadow = 1, Candy = 3, Crystal = 6, Storm = 10 },
	-- Pity. legendaryEvery: tames on that island without a Legendary or better before one spawns reserved for the
	-- player (0 = off; the counter still runs). mythicEvery: the same for a Mythic tame roll. Pity never breaks a
	-- band's ceiling: it is off in Meadow A and B whatever the number says.
	pity = {
		Meadow = { legendaryEvery = 400, mythicEvery = 0, fromBand = 3 },
		Candy = { legendaryEvery = 300, mythicEvery = 0, fromBand = 1 },
		Crystal = { legendaryEvery = 250, mythicEvery = 6000, fromBand = 1 },
		Storm = { legendaryEvery = 200, mythicEvery = 3000, fromBand = 1 },
	},
	-- Variants: the finish ladder renamed (Cameron, 13 Dec: Shiny and Gold by name). The saved FinishId does not
	-- change, so no save or art key moves: WetPaint IS Shiny and Prism IS Gold. One roll per tame, rarest first,
	-- first hit wins (Logic/Rolls.rollFinish), luck multiplies every chance. oneIn by island; 0 = never there.
	-- petMultiplier feeds pet power, incomeMultiplier the pen. Gold also comes from fusion (Config.PetPower).
	variants = {
		{ finishId = "WetPaint", displayName = "Shiny", petMultiplier = 1.5, incomeMultiplier = 2,
			oneIn = { Meadow = 200, Candy = 170, Crystal = 140, Storm = 110 }, fusable = true },
		{ finishId = "Prism", displayName = "Gold", petMultiplier = 2.5, incomeMultiplier = 5,
			oneIn = { Meadow = 5000, Candy = 4000, Crystal = 3000, Storm = 2200 }, fusable = true },
		{ finishId = "Aurora", displayName = "Aurora", petMultiplier = 4, incomeMultiplier = 12,
			oneIn = { Meadow = 0, Candy = 40000, Crystal = 25000, Storm = 15000 }, fusable = false },
		{ finishId = "Stormglass", displayName = "Stormglass", petMultiplier = 6, incomeMultiplier = 30,
			oneIn = { Meadow = 0, Candy = 0, Crystal = 0, Storm = 150000 }, fusable = false },
	},
	shinyFinishId = "WetPaint",
	goldFinishId = "Prism",
	-- Variant luck is capped separately so a luck stack cannot make Gold routine.
	variantLuckCap = 5,
}

return RarityTables
