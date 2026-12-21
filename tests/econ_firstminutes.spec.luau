--!strict
-- First three minutes: does the shipped config hit the plan's targets for a plausible player?
-- Player model (deliberately unhurried): blaster in hand at t=0, first tame at 15 s (reserved Common),
-- then one tame every 12 s on Meadow, buys the cheapest affordable upgrade as soon as it can.
local t = require("./lib/t")
local Env = require("./lib/econ_env")
local Engine, Config, Logic, E, NOW = Env.Engine, Env.Config, Env.Logic, Env.E, Env.NOW
local PlayerData = require("../src/Shared/Contracts/PlayerData")
local Prng = require("../src/Shared/Logic/Prng")
-- Pass 4 targets (design section 7): Clover Steps opens around 2.5 minutes and Mushroom Hollow around 5.
local HORIZON = 480

local function simulate(seed: number, tameEvery: number)
	local rng = Prng.new(seed)
	local n = 0
	local ctx: any = { now = NOW, rng = rng, paintStorm = false, nextUid = function() n += 1; return "u" .. n end }
	local s: any = Engine.newSession(PlayerData.default(NOW) :: any, 1)
	local out = { firstTame = 0, firstIncome = 0, thirdTame = 0, firstUpgrade = 0, stage2 = 0, stage3 = 0, level3 = 0 }
	local nextTame = 15
	E.markStageVisited(s, ctx, "Meadow_01")
	for sec = 1, HORIZON do
		ctx.now = NOW + sec
		if sec >= nextTame then
			-- Pass 4: the creatures are the ones of the stage the player has reached (its band's weights).
			local stage = Config.Stages[s.data.highestStage]
			local rarity = if s.data.stats.tames == 0 then "Common" else Logic.Rolls.pickStageRarity(Config.Rarities, stage.rarityWeights, 1, rng)
			local id = Logic.Rolls.pickStageSpecies(Config.Creatures, stage.species, rarity, stage.spotlight, rng)
			E.grantTame(s, ctx, { creatureId = id, rarity = rarity, finish = "None", islandId = "Meadow", stageOrder = stage.order, source = "Tag", oddsOneIn = 2, luck = 1 })
			nextTame = sec + tameEvery
			if s.data.stats.tames == 1 then out.firstTame = sec end
			if s.data.stats.tames == 3 then out.thirdTame = sec end
		end
		E.tick(s, ctx, 1)
		if out.firstIncome == 0 and s.data.stats.tames > 0 and s.data.coins > 0 then out.firstIncome = sec end
		if out.level3 == 0 and s.data.level >= 3 then out.level3 = sec end
		if out.firstUpgrade == 0 then
			for _, u in { "FireRate", "BlasterRange", "PaintStrength" } do
				if E.buyUpgrade(s, ctx, u).ok then out.firstUpgrade = sec break end
			end
		end
		-- A player who opens each gate the moment they can afford it (the funnel's Stage3Unlocked step), walks
		-- in and finds the chest.
		for _, id in { "Meadow_02", "Meadow_03" } do
			if not s.data.stages[id] and E.unlockStage(s, ctx, id).ok then
				if id == "Meadow_02" then out.stage2 = sec else out.stage3 = sec end
				E.markStageVisited(s, ctx, id)
				E.claimChest(s, ctx, id)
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

t.test("pass 4 first session: Clover Steps in 1.5 to 4 minutes, Mushroom Hollow in 2.5 to 7 (a 12 s cadence player)", function()
	local o = simulate(3, 12)
	t.ok(o.stage2 > 0 and o.stage3 > 0, string.format("stage 2 at %d, stage 3 at %d", o.stage2, o.stage3))
	t.ok(o.stage2 >= 90 and o.stage2 <= 240, "stage 2 at " .. o.stage2)
	-- pass 11: the free first hatch on entering Clover Steps (an Epic, Config.FirstSession.firstHatch) earns from then on,
	-- so Mushroom Hollow comes up to half a minute sooner: 2.5 to 7 minutes
	t.ok(o.stage3 >= 150 and o.stage3 <= 420, "stage 3 at " .. o.stage3)
	t.ok(o.stage3 >= 3 * 12, "needs 3 tames first")
end)

t.test("a quick player (8 s cadence) is faster, but the first gate is never a walkover", function()
	local quick, slow = simulate(4, 8), simulate(4, 12)
	t.ok(quick.stage3 > 0 and quick.stage3 <= slow.stage3, "stage 3 at " .. quick.stage3)
	t.ok(quick.stage2 >= 60, "the first gate takes at least a minute: " .. quick.stage2)
end)

t.test("level 3 (the skill tree) arrives inside the first 6 minutes", function()
	local o = simulate(5, 12)
	t.ok(o.level3 > 0 and o.level3 <= 360, "level 3 at " .. o.level3)
end)

t.test("progression sanity: Crystal gate, pen space and rebirth costs are in sensible ratio", function()
	local C = Logic.Costs
	local rangeTo4 = 0
	for lv = 2, 4 do rangeTo4 += C.upgradeCost(Config.UpgradeById.BlasterRange, lv) end
	-- pass 4: stands cost real money (Range 50 x 2.6^n), but the first levels stay inside the first gates
	t.ok(rangeTo4 < 700, "range 4 costs " .. rangeTo4)
	t.ok(rangeTo4 < Config.StageById.Meadow_03.gate[1].amount, "three Range levels cost less than Mushroom Hollow's gate")
	-- pass 9: rebirth 1 opens on Sugar Shelf (about hour 2.5) and costs about 10 minutes of income there, under
	-- the gate it opens beside
	local opens = Config.Stages[Config.Economy.rebirth.minHighestStage]
	t.ok(opens.island == "Candy", "rebirth opens on Sugar Shelf")
	t.ok(C.rebirthCost(Config.Economy, 0) < Config.Stages[opens.order + 1].gate[1].amount, "rebirth 1 costs less than the next gate")
	t.ok(C.rebirthCost(Config.Economy, 0) >= Config.Stages[opens.order - 5].gate[1].amount, "and is no impulse buy")
end)

return t.finish()
