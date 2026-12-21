--!strict
-- look12 (Cameron 21 Dec 21:37): every pet upgrade raises its coins, the inventory shows what each pet earns, luck
-- tiers change the animal's body, and each pen pet pops its own rate.

local t = require("./lib/t") :: any
local fs = require("@lune/fs")
local Income = require("../src/Shared/Logic/Income") :: any
local B = require("../src/Client/Pen/PenBudget") :: any
local VS = require("../src/Client/Pets/VariantSpec") :: any
local PM = require("../src/Client/UI/PetsUi/PetsModel") :: any
local D4 = require("../src/Shared/Logic/Design4") :: any
local Config = (require("./lib/econ_env") :: any).Config
Config.PetPower = Config.PetPower or require("../src/Shared/Config/PetPower")
Config.Pets = Config.Pets or require("../src/Shared/Config/Pets")
Config.RarityTables = Config.RarityTables or require("../src/Shared/Config/RarityTables")

local function inc(o: any): number
	local e = { creatureId = "PuffBun", finish = "None", stageOrder = 1, rarity = "Common" }
	for k, v in o do
		(e :: any)[k] = v
	end
	return Income.ownedIncome(e, Config.CreatureById, Config.FinishById)
end

t.test("each upgrade pays more: tier, finish, level and star", function()
	local base = inc({})
	t.ok(base > 0)
	t.ok(inc({ tier = "Gold" }) > base and inc({ tier = "Rainbow" }) > inc({ tier = "Gold" }) and inc({ tier = "Cosmic" }) > inc({ tier = "Rainbow" }))
	t.ok(inc({ finish = "WetPaint" }) > base and inc({ finish = "Prism" }) > inc({ finish = "WetPaint" }))
	for l = 2, 50 do
		t.ok(inc({ petLevel = l }) > inc({ petLevel = l - 1 }), "level " .. l)
	end
	for s = 1, 5 do
		t.ok(inc({ star = s }) > inc({ star = s - 1 }), "star " .. s)
	end
	t.near(inc({ petLevel = 1, star = 0 }), base, 1e-9)
	t.near(inc({ petLevel = 0 / 0, star = 0 / 0 }), base, 1e-9, "a corrupt save reads as no upgrade")
end)

t.test("the card: luck tier counts in power, and income adds up to the HUD's rate", function()
	local stageByOrder = {}
	for _, s in Config.Stages do
		stageByOrder[s.order] = s
	end
	local rt = Config.RarityTables
	local deps = { D4 = D4, power = Config.PetPower, variants = rt.variants, shinyFinishId = rt.shinyFinishId, goldFinishId = rt.goldFinishId,
		creatureById = Config.CreatureById, rarityById = Config.RarityById, stageByOrder = stageByOrder, xpBase = Config.Pets.xpBase, xpStep = Config.Pets.xpStep,
		incomeOf = function(e: any): number
			return Income.ownedIncome(e, Config.CreatureById, Config.FinishById)
		end, incomeScale = 2 }
	local function card(tier: string?): any
		return PM.card({ uid = "a", creatureId = "PuffBun", rarity = "Common", finish = "None", stageOrder = 1, tier = tier }, {}, deps)
	end
	t.near(card("Cosmic").power, card(nil).power * 4, 1)
	t.near(card("Cosmic").income, card(nil).income * 4, 1e-6)
	t.eq(card("Normal").tier, nil)
	t.eq(card("Rainbow").tier, "Rainbow")
	t.eq(PM.rate(3), "3/s"); t.eq(PM.rate(2.25), "2.3/s"); t.eq(PM.rate(0.01), "0.1/s"); t.eq(PM.rate(0), "0/s"); t.eq(PM.rate(45.2), "45/s")
end)

t.test("the body follows the tier, and the atlas is not hidden by the skin", function()
	t.eq(VS.bodyLook("None", "Gold"), "Gold"); t.eq(VS.bodyLook("Shiny", "Gold"), "Gold")
	t.eq(VS.bodyLook("None", "Rainbow"), "Shiny"); t.eq(VS.bodyLook("Gold", "Cosmic"), "Cosmic")
	t.eq(VS.bodyLook("Shiny", nil), "Shiny"); t.eq(VS.bodyLook("None", "Normal"), "None")
	for _, tier in { "Gold", "Rainbow", "Cosmic" } do
		t.ok(VS.luck[tier].fillT >= 0.6, tier .. ": the face reads through the glow")
	end
	local src = fs.readFile("src/Client/Pets/PetDress.luau")
	local _, n = string.gsub(src, "%(o%.skin :: any%)%.Parent = nil", "")
	t.eq(n, 2, "the SurfaceAppearance comes off for the atlas and for the fallback")
end)

t.test("pen coins: every pet pops, a big pen is spread out", function()
	t.eq(B.coinEvery(1), 2); t.eq(B.coinEvery(16), 2); t.eq(B.coinEvery(40), 5)
	t.eq(B.formatRate(3), "+3/s"); t.eq(B.formatRate(0.01), "+0.1/s"); t.eq(B.formatRate(12500), "+12.5K/s")
end)

return t.finish()
