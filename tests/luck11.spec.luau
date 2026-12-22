--!strict
-- Pass 11 luck tiers (W3): Logic/Luck tiers, Config mirror, Engine integration (roll, jackpot, force, stand,
-- saved tier, income and pet power), PlayerData additive field, odds-panel model, remotes.
local t = require("./lib/t")
local fs = require("@lune/fs")
local Luck = require("../src/Shared/Logic/Luck") :: any
local Income = require("../src/Shared/Logic/Income") :: any
local Design4 = require("../src/Shared/Logic/Design4") :: any
local Prng = require("../src/Shared/Logic/Prng") :: any
local LuckTiers = require("../src/Shared/Config/LuckTiers") :: any
local PlayerData = require("../src/Shared/Contracts/PlayerData") :: any
local Remotes = require("../src/Shared/Contracts/Remotes") :: any
local LuckModel = require("../src/Client/UI/LuckModel") :: any
local Env = require("./lib/econ_env") :: any

t.test("config mirror: Luck defaults, Income and Design4 multipliers equal Config.LuckTiers", function()
	t.eq(#LuckTiers.tiers, #Luck.DEFAULT_TIERS.tiers)
	for i, tier in LuckTiers.tiers do
		local d = Luck.DEFAULT_TIERS.tiers[i]
		for _, k in { "id", "oneIn", "cap", "power", "income", "colour", "spinSeconds" } do
			t.eq(d[k], tier[k], tier.id .. "." .. k)
		end
		t.eq(Luck.TIERS[i], tier.id)
		if tier.id ~= "Normal" then
			t.eq(Income.tierIncome[tier.id], tier.income, "income " .. tier.id)
			t.eq(Design4.tierPower[tier.id], tier.power, "power " .. tier.id)
		end
	end
	t.eq(Luck.DEFAULT_TIERS.luckCap, LuckTiers.luckCap)
end)

t.test("tierChances: sum to 1, rise with luck, respect caps", function()
	local prev = -1
	for _, l in { 1, 1.5, 2, 4, 10, 50 } do
		local c = Luck.tierChances(l, LuckTiers)
		local sum = 0
		for _, p in c do
			sum += p
			t.ok(p >= 0)
		end
		t.near(sum, 1, 1e-12, "sum at luck " .. l)
		t.ok(c.Gold + c.Rainbow + c.Cosmic >= prev, "monotone")
		prev = c.Gold + c.Rainbow + c.Cosmic
		t.ok(c.Cosmic <= 0.03 + 1e-12 and c.Rainbow <= 0.15 + 1e-12 and c.Gold <= 0.5 + 1e-12, "caps")
	end
	local base = Luck.tierChances(1, LuckTiers)
	t.near(base.Cosmic, 1 / 1500, 1e-12)
	t.near(base.Rainbow, (1 - 1 / 1500) / 150, 1e-12)
	-- luck over the cap reads as the cap
	t.near(Luck.tierChances(1000, LuckTiers).Gold, Luck.tierChances(10, LuckTiers).Gold, 1e-12)
	t.near(Luck.tierChances(0 / 0, LuckTiers).Normal, base.Normal, 1e-12, "NaN luck is luck 1")
end)

t.test("roll matches tierChances over many seeded rolls", function()
	local rng = Prng.new(77)
	local n, counts = 200000, { Normal = 0, Gold = 0, Rainbow = 0, Cosmic = 0 }
	for _ = 1, n do
		local tier = Luck.roll(3, rng, LuckTiers)
		counts[tier] += 1
	end
	local c = Luck.tierChances(3, LuckTiers)
	for id, p in c do
		t.near(counts[id] / n, p, 0.004 + p * 0.1, id)
	end
	t.eq(Luck.roll(1, function() return 0.999999 end, LuckTiers), "Normal")
	t.eq(Luck.roll(1, function() return 0 end, LuckTiers), "Cosmic")
end)

t.test("forceTier, better, multiplier, tierLuck, stand", function()
	t.eq(Luck.forceTier("Rainbow", LuckTiers), "Rainbow")
	t.eq(Luck.forceTier("Nope", LuckTiers), "Cosmic")
	t.eq(Luck.better("Gold", "Rainbow", LuckTiers), "Rainbow")
	t.eq(Luck.better("Cosmic", "Gold", LuckTiers), "Cosmic")
	t.eq(Luck.better(nil, nil, LuckTiers), "Normal")
	t.eq(Luck.multiplier("Rainbow", "power", LuckTiers), 2.5)
	t.eq(Luck.multiplier(nil, "income", LuckTiers), 1)
	t.near(Luck.tierLuck(2, { 0.3, 0.2, -5, 0 / 0 }, LuckTiers), 3, 1e-12, "sources add, then multiply once")
	t.eq(Luck.tierLuck(9, { 5 }, LuckTiers), 10, "capped")
	t.eq(Luck.tierLuck(0, nil, LuckTiers), 1)
	t.near(Luck.standBonus(LuckTiers.stand, 3), 0.3, 1e-12)
	t.eq(Luck.standCost(LuckTiers.stand, 0), 400)
	t.eq(Luck.standCost(LuckTiers.stand, 1), 880)
	t.eq(Luck.standCost(LuckTiers.stand, LuckTiers.stand.maxLevel), nil)
end)

t.test("spinPlan escalates per tier and lands on the result", function()
	t.eq(#Luck.spinPlan("Normal", LuckTiers).ticks, 0)
	local prevSec, prevTicks = 0, 0
	for _, id in { "Gold", "Rainbow", "Cosmic" } do
		local p = Luck.spinPlan(id, LuckTiers)
		t.eq(p.ticks[#p.ticks], id, "lands")
		t.ok(p.ticks[#p.ticks - 1] ~= id, "no early landing")
		local sum = 0
		for i, g in p.gaps do
			sum += g
			if i > 1 then
				t.ok(g >= p.gaps[i - 1] - 1e-9, "slows down")
			end
		end
		t.near(sum, p.seconds, 1e-9)
		t.ok(p.seconds > prevSec and #p.ticks > prevTicks, "escalates")
		prevSec, prevTicks = p.seconds, #p.ticks
	end
end)

-- Engine with the pass 11 tiers installed (econ_env's shared engine stays as it was).
local Config = table.clone(Env.Config)
-- the W3 jackpot trigger is off in the live Config (Config.FirstSession.jackpot forces it on the 6th tame through
-- input.forceTier); its own rule is still tested here with atTame = 3
Config.LuckTiers = table.clone(LuckTiers)
;(Config.LuckTiers :: any).jackpot = { atTame = 3, tier = "Rainbow" }
local Engine = Env.Engine
local E = Engine.create({ Config = Config, Logic = Env.Logic, PlayerData = PlayerData, QuestFlow = require("../src/Server/Data/QuestFlow"),
	Pass4 = require("../src/Server/Data/Pass4"), LuckTier = require("../src/Server/Data/LuckTier") })
local common: string = ""
for _, c in Config.Creatures do
	if c.rarity == "Common" then
		common = c.id
		break
	end
end
local function tame(s: any, ctx: any, extra: any?): any
	local c = Config.CreatureById[common]
	local input = { creatureId = common, rarity = c.rarity, finish = "None", islandId = c.island or "Meadow", source = "Tag", oddsOneIn = 2, luck = 1 }
	for k, v in extra or {} do
		(input :: any)[k] = v
	end
	return E.grantTame(s, ctx, input)
end

t.test("engine: jackpot on the 3rd tame, once; tier saved on the pen entry", function()
	local s = Env.newSession()
	local ctx = Env.ctxAt(Env.NOW, 5)
	ctx.tierRng = function() return 0.99 end -- every natural roll is Normal
	local r1, r2, r3 = tame(s, ctx), tame(s, ctx), tame(s, ctx)
	t.eq(r1.tier, "Normal"); t.eq(r2.tier, "Normal")
	t.eq(r3.tier, "Rainbow"); t.eq(r3.tierForced, true)
	t.eq(s.data.luck.jackpot, true)
	local entry = nil
	for _, o in s.data.pen do
		if o.uid == r3.uid then
			entry = o
		end
	end
	t.ok(entry ~= nil and entry.tier == "Rainbow", "saved")
	t.eq(tame(s, ctx).tier, "Normal", "jackpot never twice")
	t.eq(s.data.luck.upgrades, 1)
	-- forced tier input (W1 hook), never worse than the roll
	local r = tame(s, ctx, { forceTier = Luck.forceTier("Gold") })
	t.eq(r.tier, "Gold"); t.eq(r.tierForced, true)
	ctx.tierRng = function() return 0 end
	t.eq(tame(s, ctx, { forceTier = "Gold" }).tier, "Cosmic", "a luckier roll wins over the force")
	t.eq(tame(s, ctx, { assist = true }).tier, nil, "assists never roll")
end)

t.test("engine: tier multiplies income and pet power", function()
	local base = { creatureId = common, finish = "None", stageOrder = 1 }
	local rainbow = table.clone(base); (rainbow :: any).tier = "Rainbow"
	local a = Income.ownedIncome(base :: any, Config.CreatureById, Config.FinishById, nil, nil)
	local b = Income.ownedIncome(rainbow :: any, Config.CreatureById, Config.FinishById, nil, nil)
	t.near(b, a * 2.5, 1e-9)
	local pet = { rarity = "Common", finish = "None", petLevel = 1, star = 0 }
	local p1 = Design4.petPower(Config.PetPower, Config.RarityTables.variants, pet)
	local pet2 = table.clone(pet); (pet2 :: any).tier = "Gold"
	local p2 = Design4.petPower(Config.PetPower, Config.RarityTables.variants, pet2)
	t.near(p2, p1 * 1.5, 1)
end)

t.test("engine: luck stand and luck state", function()
	local s = Env.newSession()
	local ctx = Env.ctxAt(Env.NOW, 1)
	s.data.coins = 0
	t.eq(E.buyLuckStand(s, ctx).code, "NotEnoughCoins")
	s.data.coins = 1e12
	local st0 = E.luckState(s, ctx)
	t.eq(st0.stand, 0); t.eq(st0.standCost, 400)
	t.ok(E.buyLuckStand(s, ctx).ok)
	t.eq(s.data.luck.stand, 1)
	local st1 = E.luckState(s, ctx)
	t.near(st1.luck, st0.luck * 1.1, 1e-9, "+10% per level")
	t.ok(st1.chances.Gold > st0.chances.Gold)
	for _ = 2, LuckTiers.stand.maxLevel do
		t.ok(E.buyLuckStand(s, ctx).ok)
	end
	t.eq(E.buyLuckStand(s, ctx).code, "MaxLevel")
	-- the timed Luck Boost (a Robux product) changes the shown odds live
	s.data.boosts.luckUntil = Env.NOW + 600
	t.near(E.luckState(s, ctx).luck, math.min(10, st1.luck / 1.1 * 2 * 2), 1e-9)
	-- other systems' additive sources (W4 nodes can use this or the TierLuck tree stat)
	local before = E.tierLuck(s, ctx)
	E.setTierLuckSource(s, "test", 0.5)
	t.ok(E.tierLuck(s, ctx) > before or before == 10)
end)

t.test("PlayerData: old save gains data.luck; client state carries it", function()
	local old = PlayerData.default(Env.NOW)
	old.luck = nil
	local d = PlayerData.migrate(old, Env.NOW)
	t.eq(d.luck.stand, 0); t.eq(d.luck.jackpot, false); t.eq(d.luck.upgrades, 0)
	local cs = PlayerData.toClientState(d, 0, 8, {}, nil)
	t.eq(cs.luck.stand, 0)
end)

t.test("odds panel model", function()
	t.eq(LuckModel.percent(1 / 15), "6.667%")
	t.eq(LuckModel.percent(1 / 1500), "0.06667%")
	t.eq(LuckModel.percent(0), "0%")
	t.eq(LuckModel.percent(1), "100%")
	t.eq(LuckModel.luckText(2.04), "x2.0")
	local rows = LuckModel.rows(Luck.tierChances(1, LuckTiers), LuckTiers.tiers)
	t.eq(rows[1].tier, "Cosmic"); t.eq(rows[4].tier, "Normal")
	-- robux12: which items need odds is Config.Store.random; the odds come from the server (tests/robux12_store)
	local Store = require("../src/Shared/Config/Store") :: any
	t.ok(Store.random.LuckBoost30 and not Store.random.VIP and not Store.random.PetSlots, "VIP holds no luck any more")
	t.eq(LuckModel.oddsUnlocked({ luck = { upgrades = 0 }, onboarding = { done = false } }), false)
	t.eq(LuckModel.oddsUnlocked({ luck = { upgrades = 1 } }), true)
	t.eq(LuckModel.oddsUnlocked({ onboarding = { done = true } }), true)
	t.ok(LuckModel.landing("Cosmic").hold > LuckModel.landing("Rainbow").hold and LuckModel.landing("Rainbow").hold > LuckModel.landing("Gold").hold)
	t.eq(LuckModel.landSound("Gold", false), "LuckLand_Gold")
	t.eq(LuckModel.landSound("Rainbow", false), "LuckLand_Rainbow")
	t.eq(LuckModel.landSound("Rainbow", true), "Jackpot")
end)

t.test("contracts: remotes, Config entry, shop shows odds before purchase, no per-frame handler", function()
	t.eq(Remotes.BuyLuckStand.dir, "C2S"); t.eq(Remotes.BuyLuckStand.kind, "Function")
	t.eq(Remotes.LuckState.dir, "S2C")
	t.ok(string.find(fs.readFile("src/Shared/Config/init.luau"), "LuckTiers = require", 1, true) ~= nil)
	t.ok(string.find(fs.readFile("src/Server/Commerce/CommerceService.luau"), 'refuse("OddsFirst")', 1, true) ~= nil, "the server refuses a random item without its odds")
	for _, f in { "src/Client/UI/LuckSpin.luau", "src/Client/UI/LuckOdds.luau", "src/Server/Data/LuckService.luau" } do
		local src = fs.readFile(f)
		t.ok(not string.find(src, "Heartbeat", 1, true) and not string.find(src, "RenderStepped", 1, true), f)
	end
end)

return t.finish()
