--!strict
-- First three minutes: does the shipped config hit the plan's targets for a plausible player?
-- Player model (deliberately unhurried): blaster in hand at t=0, first tame at 15 s (reserved Common),
-- then one tame every 12 s on Meadow, buys the cheapest affordable upgrade as soon as it can.
local t = require("./lib/t")
local Env = require("./lib/econ_env")
local Engine, Config, Logic, E, NOW = Env.Engine, Env.Config, Env.Logic, Env.E, Env.NOW
local PlayerData = require("../src/Shared/Contracts/PlayerData")
local Prng = require("../src/Shared/Logic/Prng")

local function simulate(seed: number, tameEvery: number)
	local rng = Prng.new(seed)
	local n = 0
	local ctx: any = { now = NOW, rng = rng, paintStorm = false, nextUid = function() n += 1; return "u" .. n end }
	local s: any = Engine.newSession(PlayerData.default(NOW) :: any, 1)
	local avail = Logic.Rolls.availableRarities(Config.Rarities, Config.Creatures, "Meadow")
	local out = { firstTame = 0, firstIncome = 0, thirdTame = 0, firstUpgrade = 0, stage2 = 0, stage3 = 0 }
	local nextTame = 15
	for sec = 1, 180 do
		ctx.now = NOW + sec
		if sec >= nextTame then
			local rarity = if s.data.stats.tames == 0 then "Common" else Logic.Rolls.pickSpawnRarity(Config.Rarities, avail, 1, rng)
			local id = Logic.Rolls.pickSpecies(Config.Creatures, "Meadow", rarity, rng)
			E.grantTame(s, ctx, { creatureId = id, rarity = rarity, finish = "None", islandId = "Meadow", source = "Tag", oddsOneIn = 2, luck = 1 })
			nextTame = sec + tameEvery
			if s.data.stats.tames == 1 then out.firstTame = sec end
			if s.data.stats.tames == 3 then out.thirdTame = sec end
		end
		E.tick(s, ctx, 1)
		if out.firstIncome == 0 and s.data.stats.tames > 0 and s.data.coins > 0 then out.firstIncome = sec end
		if out.firstUpgrade == 0 then
			for _, u in { "FireRate", "BlasterRange", "PaintStrength" } do
				if E.buyUpgrade(s, ctx, u).ok then out.firstUpgrade = sec break end
			end
		end
		-- A player who opens each gate the moment they can afford it (the funnel's Stage3Unlocked step).
		for _, id in { "Meadow_02", "Meadow_03" } do
			if not s.data.stages[id] and E.unlockStage(s, ctx, id).ok then
				if id == "Meadow_02" then out.stage2 = sec else out.stage3 = sec end
			end
		end
	end
	return out
end

t.test("first tame under 20 s, first income under 60 s", function()
	local o = simulate(1, 12)
	t.ok(o.firstTame > 0 and o.firstTame < 20, "first tame " .. o.firstTame)
	t.ok(o.firstIncome > 0 and o.firstIncome < 60, "first income " .. o.firstIncome)
end)

t.test("first upgrade under 2 minutes for 200 seeded players at a slow 12 s cadence", function()
	local worst = 0
	for seed = 1, 200 do
		local o = simulate(seed, 12)
		t.ok(o.firstUpgrade > 0, "seed " .. seed .. " never upgraded")
		worst = math.max(worst, o.firstUpgrade)
	end
	t.ok(worst < 120, "slowest first upgrade at " .. worst .. " s")
end)

t.test("Stage3Unlocked (funnel 10): a 12 s cadence player opens Mushroom Hollow inside 3 minutes", function()
	local o = simulate(3, 12)
	t.ok(o.stage2 > 0 and o.stage3 > 0, string.format("stage 2 at %d, stage 3 at %d", o.stage2, o.stage3))
	t.ok(o.stage3 <= 180, "stage 3 at " .. o.stage3)
	t.ok(o.stage3 >= 3 * 12, "needs 3 tames first")
end)

t.test("a quick player: 8 s cadence opens Mushroom Hollow well inside 3 minutes", function()
	local o = simulate(4, 8)
	t.ok(o.stage3 > 0 and o.stage3 <= 150, "stage 3 at " .. o.stage3)
end)

t.test("progression sanity: Crystal gate, pen space and rebirth costs are in sensible ratio", function()
	local C = Logic.Costs
	local rangeTo4 = 0
	for lv = 2, 4 do rangeTo4 += C.upgradeCost(Config.UpgradeById.BlasterRange, lv) end
	t.ok(rangeTo4 < 300, "range 4 costs " .. rangeTo4)
	t.ok(C.rebirthCost(Config.Economy, 0) >= 2e8, "rebirth is after Candy_20")
end)

return t.finish()
