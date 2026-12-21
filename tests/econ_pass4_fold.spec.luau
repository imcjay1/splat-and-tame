-- Pass 4 fold (docs/pass4_design.md): what Economy folded from Config.Rebalance and Config.RarityTables into the
-- live tables and rules. Rarity by island, ceilings, Shiny and Gold, pity, copies, player XP in every reward path,
-- offline rules, the streak, stands, the new pets' placement.
local t = require("./lib/t")
local Env = require("./lib/econ_env")
local Prng = require("../src/Shared/Logic/Prng")
local Rolls = require("../src/Shared/Logic/Rolls")
local Costs = require("../src/Shared/Logic/Costs")
local Daily = require("../src/Shared/Logic/Daily")
local IndexSets = require("../src/Shared/Logic/IndexSets")
local Design4 = require("../src/Shared/Logic/Design4")

local Config, E, NOW = Env.Config, Env.E, Env.NOW
local newSession, ctxAt = Env.newSession, Env.ctxAt
local Tables, Rarities, Creatures, Stages = Config.RarityTables, Config.Rarities, Config.Creatures, Config.Stages
local Rebalance = require("../src/Shared/Config/Rebalance") :: any
local ISLANDS = { "Meadow", "Candy", "Crystal", "Storm" }
local RANK: { [string]: number } = {}
for _, r in Rarities do RANK[r.id] = r.rank end

local function fixed(values: { number }): () -> number
	local i = 0
	return function(): number
		i += 1
		return values[math.min(i, #values)]
	end
end
local function emitted(s: any, name: string): { any }
	local out = {}
	for _, e in s.queue.events do
		if e.name == name then table.insert(out, e.payload) end
	end
	return out
end
-- A session with XP off (level cap), so level-up pods never add creatures behind a test's back.
local function quiet(): any
	local s = newSession()
	s.data.level = Config.Progression.levelCap
	return s
end

------------------------------------------------------------------------------------------- rarity by island
t.test("bands: stage index to band, band rows, ceilings", function()
	t.eq(Rolls.bandOf(1), 1); t.eq(Rolls.bandOf(5), 1); t.eq(Rolls.bandOf(6), 2); t.eq(Rolls.bandOf(16), 4); t.eq(Rolls.bandOf(99), 4); t.eq(Rolls.bandOf(0 / 0), 1)
	t.eq(Rolls.bandFor(Tables, "Meadow", 3).ceiling, "Rare")
	t.eq(Rolls.bandFor(Tables, "Home", 1), nil)
	t.eq(Rolls.ceilingRank(Rarities, Tables, "Meadow", 1), 3)
	t.eq(Rolls.ceilingRank(Rarities, Tables, "Meadow", 8), 4)
	t.eq(Rolls.ceilingRank(Rarities, Tables, "Meadow", 20), 5)
	t.eq(Rolls.ceilingRank(Rarities, Tables, "Candy", 1), 6)
	t.eq(Rolls.ceilingRank(Rarities, Tables, "Candy", 6), 7)
	t.eq(Rolls.ceilingRank(Rarities, Tables, "Nowhere", 1), 0, "an unknown island allows nothing")
	t.ok(Rolls.allowedAt(Rarities, Tables, "Meadow", 1, "Rare") and not Rolls.allowedAt(Rarities, Tables, "Meadow", 1, "Epic"))
	t.ok(not Rolls.allowedAt(Rarities, Tables, "Meadow", 20, "Mythic") and Rolls.allowedAt(Rarities, Tables, "Candy", 1, "Mythic"))
	t.ok(not Rolls.allowedAt(Rarities, Tables, "Candy", 1, "Secret") and Rolls.allowedAt(Rarities, Tables, "Storm", 20, "Secret"))
end)

t.test("Mythic and Secret: never in early Puffmeadow, better on every later band, luck capped per island", function()
	local pm, ps = Rolls.bandUpgradeChances(Rarities, Tables, "Meadow", 1, 10)
	t.eq(pm, 0); t.eq(ps, 0)
	pm, ps = Rolls.bandUpgradeChances(Rarities, Tables, "Meadow", 10, 10)
	t.eq(pm, 0); t.eq(ps, 0)
	-- Meadow C: the band's row gives 1 in 50,000 but its ceiling is Legendary, and the ceiling always wins
	pm, ps = Rolls.bandUpgradeChances(Rarities, Tables, "Meadow", 12, 10)
	t.eq(pm, 0, "a Mythic is impossible under a Legendary ceiling"); t.eq(ps, 0)
	pm, ps = Rolls.bandUpgradeChances(Rarities, Tables, "Candy", 1, 1)
	t.near(pm, 1 / 12000, 1e-12); t.eq(ps, 0, "no Secret in Candy A")
	pm = Rolls.bandUpgradeChances(Rarities, Tables, "Candy", 1, 10)
	t.near(pm, 3 / 12000, 1e-12, "Candy luck cap 3")
	pm, ps = Rolls.bandUpgradeChances(Rarities, Tables, "Storm", 20, 1)
	t.near(pm, 1 / 1000, 1e-12); t.near(ps, 1 / 50000, 1e-12)
	pm, ps = Rolls.bandUpgradeChances(Rarities, Tables, "Storm", 20, 50)
	t.near(pm, 10 / 1000, 1e-12, "Storm luck cap 10"); t.near(ps, 10 / 50000, 1e-12)
	-- never worse from one band to the next, across the whole game
	local lastM, lastS = 0, 0
	for _, island in ISLANDS do
		for index = 1, 20 do
			local m, s = Rolls.bandUpgradeChances(Rarities, Tables, island, index, 1)
			t.ok(m >= lastM and s >= lastS, island .. " " .. index)
			lastM, lastS = m, s
		end
	end
end)

t.test("rollTameUpgradeAt: forced draws, the Mythic pity never breaks a ceiling", function()
	t.eq(Rolls.rollTameUpgradeAt(Rarities, Tables, "Storm", 20, 1, fixed({ 0 }), false), "Secret")
	t.eq(Rolls.rollTameUpgradeAt(Rarities, Tables, "Storm", 20, 1, fixed({ 1 / 50000 + 1e-9 }), false), "Mythic")
	t.eq(Rolls.rollTameUpgradeAt(Rarities, Tables, "Storm", 20, 1, fixed({ 0.5 }), false), nil)
	t.eq(Rolls.rollTameUpgradeAt(Rarities, Tables, "Storm", 20, 1, fixed({ 0.5 }), true), "Mythic", "pity")
	t.eq(Rolls.rollTameUpgradeAt(Rarities, Tables, "Meadow", 1, 10, fixed({ 0 }), true), nil, "nothing, even forced, on the first lawn")
	t.eq(Rolls.rollTameUpgradeAt(Rarities, Tables, "Meadow", 20, 10, fixed({ 0 }), true), nil)
	local rng = Prng.new(21)
	local n, m = 600000, 0
	for _ = 1, n do
		if Rolls.rollTameUpgradeAt(Rarities, Tables, "Crystal", 20, 1, rng, false) == "Mythic" then m += 1 end
	end
	t.near(m / n, 1 / 2200, 0.00012)
	t.eq(Rolls.bandOddsOneIn(Rarities, Tables, Stages[60].rarityWeights, "Mythic", "Crystal", 20, 1), 2200)
	t.eq(Rolls.bandOddsOneIn(Rarities, Tables, Stages[60].rarityWeights, "Secret", "Crystal", 20, 2), 80000)
	t.eq(Rolls.bandOddsOneIn(Rarities, Tables, Stages[1].rarityWeights, "Mythic", "Meadow", 1, 10), math.huge)
	t.eq(Rolls.bandOddsOneIn(Rarities, Tables, Stages[80].rarityWeights, "Legendary", "Storm", 20, 1), 20) -- 5 in 100
end)

t.test("stage weights are the band row; a later band always shows better creatures", function()
	for _, st in Stages do
		local want = Rolls.stageWeights(Tables, Creatures, st)
		for rid, w in want do t.eq(st.rarityWeights[rid], w, st.id .. " " .. rid) end
		for rid in st.rarityWeights do t.ok(want[rid] ~= nil, st.id .. " " .. rid) end
	end
	-- share of Rare and better never falls from one band to the next, Common's never rises
	local lastGood, lastCommon = 0, 101
	for _, island in ISLANDS do
		for b = 1, 4 do
			local w = Tables.bands[island][b].weights
			local good = w.Rare + w.Epic + w.Legendary
			t.ok(good >= lastGood and w.Common <= lastCommon, island .. " band " .. b)
			lastGood, lastCommon = good, w.Common
		end
	end
end)

t.test("pickAtOrBelow: the best a stage can give under a ceiling", function()
	local rng = Prng.new(3)
	local id, rarity = Rolls.pickAtOrBelow(Rarities, Creatures, Stages[4].species, 3, rng)
	t.eq(rarity, "Rare"); t.eq(id, "Emberbrush")
	id, rarity = Rolls.pickAtOrBelow(Rarities, Creatures, Stages[1].species, 3, rng)
	t.eq(id, "PuffBun"); t.eq(rarity, "Common")
	t.eq(Rolls.pickAtOrBelow(Rarities, Creatures, {}, 3, rng), nil)
end)

------------------------------------------------------------------------------------------- variants
t.test("Shiny and Gold: display names, saved ids unchanged, per-island odds, luck capped at 5", function()
	t.eq(Config.FinishById.WetPaint.displayName, "Shiny"); t.eq(Config.FinishById.Prism.displayName, "Gold")
	t.eq(Tables.shinyFinishId, "WetPaint"); t.eq(Tables.goldFinishId, "Prism")
	t.eq(Config.FinishById.WetPaint.incomeMultiplier, 2); t.eq(Config.FinishById.Prism.incomeMultiplier, 5)
	t.eq(Config.FinishById.Aurora.incomeMultiplier, 12); t.eq(Config.FinishById.Stormglass.incomeMultiplier, 30)
	for _, f in Config.Finishes do
		t.ok(string.find(f.displayName, "Wet Paint") == nil and string.find(f.displayName, "Prism") == nil, "old name shown: " .. f.displayName)
	end
	local function chance(island: string, finish: string, luck: number): number
		for _, v in Rolls.variantChances(Tables, island, luck) do
			if v.finishId == finish then return v.p end
		end
		return 0
	end
	t.near(chance("Meadow", "WetPaint", 1), 1 / 200, 1e-12); t.near(chance("Storm", "WetPaint", 1), 1 / 110, 1e-12)
	t.near(chance("Meadow", "Prism", 1), 1 / 5000, 1e-12); t.near(chance("Storm", "Prism", 1), 1 / 2200, 1e-12)
	t.eq(chance("Meadow", "Aurora", 5), 0, "never in Puffmeadow"); t.near(chance("Candy", "Aurora", 1), 1 / 40000, 1e-12)
	t.eq(chance("Crystal", "Stormglass", 5), 0); t.near(chance("Storm", "Stormglass", 1), 1 / 150000, 1e-12)
	t.near(chance("Meadow", "WetPaint", 50), 5 / 200, 1e-12, "variant luck cap")
	t.eq(Rolls.rollVariant(Tables, "Meadow", 1, fixed({ 0 })), "Prism", "rarest first: Gold is the best Puffmeadow has")
	t.eq(Rolls.rollVariant(Tables, "Storm", 1, fixed({ 0 })), "Stormglass")
	t.eq(Rolls.rollVariant(Tables, "Storm", 1, fixed({ 0.999 })), "None")
	t.eq(Rolls.betterVariant(Tables, "WetPaint", "Prism"), "Prism"); t.eq(Rolls.betterVariant(Tables, "Aurora", "None"), "Aurora")
	t.eq(Rolls.betterVariant(Tables, "None", "None"), "None")
	local rng = Prng.new(8)
	local n, shiny = 400000, 0
	for _ = 1, n do
		if Rolls.rollVariant(Tables, "Meadow", 1, rng) == "WetPaint" then shiny += 1 end
	end
	t.near(shiny / n, 1 / 200, 0.0005, "a Shiny is special again (it was 1 in 12)")
end)

------------------------------------------------------------------------------------------- pity
t.test("pity per island: off in early Puffmeadow, quicker on later islands, Mythic pity late only", function()
	local function every(island: string, index: number, kind: string): number
		return Rolls.pityThreshold(Rarities, Tables, island, index, kind)
	end
	t.eq(every("Meadow", 3, "Legendary"), 0); t.eq(every("Meadow", 10, "Legendary"), 0)
	t.eq(every("Meadow", 11, "Legendary"), 400); t.eq(every("Candy", 1, "Legendary"), 300)
	t.eq(every("Crystal", 1, "Legendary"), 250); t.eq(every("Storm", 20, "Legendary"), 200)
	t.eq(every("Meadow", 20, "Mythic"), 0); t.eq(every("Candy", 20, "Mythic"), 0)
	t.eq(every("Crystal", 1, "Mythic"), 6000); t.eq(every("Storm", 1, "Mythic"), 3000)
	t.eq(every("Home", 1, "Legendary"), 0)
	local s = newSession()
	s.data.pity.sinceLegendary = 399
	Env.openStages(s, 12)
	t.eq(E.pityDue(s), nil)
	s.data.pity.sinceLegendary = 400
	t.eq(E.pityDue(s), "Legendary")
	E.setCurrentStage(s, "Meadow_05")
	t.eq(E.pityDue(s), nil, "standing in a band whose ceiling is Rare: no pity Legendary there")
	E.setCurrentStage(s, "Meadow_12")
	t.eq(E.pityDue(s), "Legendary")
end)

------------------------------------------------------------------------------------------- tames
local function wild(s: any, ctx: any, id: string, stageOrder: number, extra: { [string]: any }?): any
	local c = Config.CreatureById[id]
	local input: { [string]: any } = { creatureId = id, rarity = c.rarity, finish = "None", islandId = Stages[stageOrder].island,
		stageOrder = stageOrder, source = "Tag", oddsOneIn = 2, luck = 1, rollBand = true }
	for k, v in extra or {} do input[k] = v end
	return E.grantTame(s, ctx, input)
end

t.test("the runtime's band roll: nothing above the ceiling is ever handed out, from any source", function()
	local s, ctx = quiet(), ctxAt(NOW, 5)
	-- a Legendary arriving on Meadow_04 (a lure, an old pity spawn, a flock) becomes the best that stage has
	local r = wild(s, ctx, "Bloomtrunk", 4, { source = "Lure" })
	t.eq(r.rarity, "Rare"); t.eq(r.creatureId, "Emberbrush")
	-- a Mythic from an old island-less roll on the first lawn is refused the same way
	r = wild(s, ctx, "HaloRam", 1, { rarity = "Mythic" })
	t.eq(r.rarity, "Common"); t.eq(r.creatureId, "PuffBun"); t.eq(s.data.stats.mythics, 0)
	-- Studio's dev hook may pass
	r = wild(s, ctx, "HaloRam", 1, { rarity = "Mythic", allowAboveCeiling = true })
	t.eq(r.rarity, "Mythic")
	-- where it is allowed it is kept
	r = wild(s, ctx, "Bloomtrunk", 12)
	t.eq(r.rarity, "Legendary"); t.eq(r.creatureId, "Bloomtrunk")
	-- a caller's own finish is ignored: the island's variant roll decides (no Stormglass in Puffmeadow)
	for i = 1, 200 do
		local v = wild(s, ctxAt(NOW, 100 + i), "PuffBun", 2, { finish = "Stormglass" })
		t.ok(v.finish == "None" or v.finish == "WetPaint" or v.finish == "Prism", v.finish)
	end
end)

t.test("the runtime's band roll: 200,000 Puffmeadow tames give no Mythic or Secret; Thunderhead gives them at its odds", function()
	local s = quiet()
	s.data.upgrades.PenSpace = 1
	local ctx = ctxAt(NOW, 77)
	for _ = 1, 40000 do
		for _, order in { 1, 5, 10, 15, 20 } do
			local r = wild(s, ctx, "PuffBun", order, { luck = 10 })
			if RANK[r.rarity] >= 6 then error("a " .. r.rarity .. " on " .. Stages[order].id) end
		end
	end
	t.eq(s.data.stats.mythics, 0); t.eq(s.data.stats.secrets, 0)
	local storm = quiet()
	local n = 60000
	for _ = 1, n do wild(storm, ctx, "Rumblecrab", 80) end
	-- 1 in 1,000 plus the pity every 3,000 tames
	t.ok(storm.data.stats.mythics >= 40 and storm.data.stats.mythics <= 110, "mythics " .. storm.data.stats.mythics)
	local up = emitted(storm, "CreatureTamed")
	t.ok(#up > 0)
end)

t.test("Mythic pity: a Glassreach player gets one by 6,000 wild tames, an Alpha is never swapped", function()
	local s, ctx = quiet(), ctxAt(NOW)
	ctx.rng = fixed({ 0.5 }) -- never lucky
	s.data.pity.sinceMythic = 5998
	local r = wild(s, ctx, "Glintpip", 41)
	t.eq(r.rarity, "Common"); t.eq(s.data.pity.sinceMythic, 5999)
	r = wild(s, ctx, "Glacier", 50, { source = "Alpha" })
	t.eq(r.creatureId, "Glacier", "the Alpha stays the Alpha"); t.eq(s.data.pity.sinceMythic, 6000)
	r = wild(s, ctx, "Glintpip", 41)
	t.eq(r.rarity, "Mythic"); t.eq(r.bandUpgraded, true); t.eq(s.data.pity.sinceMythic, 0)
	t.eq(r.oddsOneIn, 4000)
	-- Puffmeadow and Sugar Shelf never count
	local m = quiet()
	wild(m, ctx, "PuffBun", 3); wild(m, ctx, "Sherbet", 21)
	t.eq(m.data.pity.sinceMythic, 0)
end)

t.test("copies: every tame adds copies (1, 2 Shiny, 5 Gold), kept or not; a release adds 1", Env.hardPen(function()
	local s, ctx = quiet(), ctxAt(NOW)
	local r = Env.tame(s, ctx, "PuffBun")
	t.eq(r.copies, 1); t.eq(r.copiesGained, 1)
	r = Env.tame(s, ctx, "PuffBun", "WetPaint")
	t.eq(r.copies, 3); t.eq(r.copiesGained, 2); t.eq(r.isNewVariant, true); t.eq(r.isNewFinish, true)
	r = Env.tame(s, ctx, "PuffBun", "Prism")
	t.eq(r.copies, 8); t.eq(r.copiesGained, 5)
	r = Env.tame(s, ctx, "PuffBun", "WetPaint")
	t.eq(r.isNewVariant, false, "the second Shiny is a toast, not a reveal")
	t.eq(#emitted(s, "CopiesChanged"), 4)
	-- a full pen: the new one is not kept but still counts; the one pushed out leaves a copy behind
	local full, c2 = quiet(), ctxAt(NOW)
	for _ = 1, 8 do Env.tame(full, c2, "PuffBun") end
	t.eq(full.data.copies.PuffBun, 8)
	local lost = Env.tame(full, c2, "PuffBun")
	t.eq(lost.penFull, true); t.eq(lost.copies, 9)
	local swap = Env.tame(full, c2, "Emberbrush")
	t.eq(swap.penFull, false); t.eq(swap.copies, 1); t.eq(full.data.copies.PuffBun, 10, "the released Puff Bun left a copy")
	local uid = full.data.pen[1].uid
	local rel = E.release(full, c2, uid)
	t.ok(rel.ok); t.eq(rel.data.copies, full.data.copies[rel.data.creatureId])
end))

------------------------------------------------------------------------------------------- player XP
t.test("player XP: tames by rarity and island, x5 for a first catch, and every other reward path", function()
	local P = Config.Progression
	local s, ctx = newSession(), ctxAt(NOW)
	local r = Env.tame(s, ctx, "PuffBun")
	t.eq(r.playerXp, P.tameXp.Common * P.firstCatchMultiplier)
	r = Env.tame(s, ctx, "PuffBun")
	t.eq(r.playerXp, P.tameXp.Common)
	Env.openStages(s, 61)
	r = Env.tame(s, ctx, "Rumblecrab", nil, { islandId = "Storm", stageOrder = 61 })
	t.eq(r.playerXp, P.tameXp.Common * P.islandXp.Storm * P.firstCatchMultiplier)
	-- stage first entry
	local s2, c2 = newSession(), ctxAt(NOW)
	Env.openStages(s2, 5)
	local before = s2.data.xp + 0
	local v = E.markStageVisited(s2, c2, "Meadow_02")
	t.eq(v.reward.playerXp, math.floor(P.stageUnlockBase * 2 ^ P.stageUnlockExponent + 0.5))
	t.ok(s2.data.xp > before or s2.data.level > 1)
	-- chest
	local xpEvents = #emitted(s2, "PlayerXpGained")
	t.ok(E.claimChest(s2, c2, "Meadow_02").ok)
	local gains = emitted(s2, "PlayerXpGained")
	t.eq(#gains, xpEvents + 1); t.eq(gains[#gains].reason, "Chest"); t.eq(gains[#gains].amount, P.chestXp)
	-- alpha
	E.markAlphaTamed(s2, "Meadow_02", c2)
	gains = emitted(s2, "PlayerXpGained")
	t.eq(gains[#gains].reason, "Alpha"); t.eq(gains[#gains].amount, P.alphaXp)
	E.markAlphaTamed(s2, "Meadow_02", c2)
	t.eq(#emitted(s2, "PlayerXpGained"), #gains, "once per stage")
	-- daily gift: 50 x the cycle day
	local d = E.claimDaily(s2, ctxAt(20000 * 86400))
	t.eq(d.data.reward.playerXp, P.dailyXp * 1)
	-- quests
	local q = { id = "t1", def = "TameHere", kind = "Tame", tier = "hard", target = 1, progress = 1, fraction = 0.09, coins = 100, island = "Meadow" }
	s2.data.quests.active = { q }
	local claim = E.claimQuest(s2, c2, "t1")
	t.ok(claim.ok); t.eq(claim.data.playerXp, P.questXp.hard)
end)

t.test("island summit: 2 skill points and 30 minutes of luck, once", function()
	local s, ctx = newSession(), ctxAt(NOW)
	Env.openStages(s, 20)
	local v = E.markStageVisited(s, ctx, "Meadow_20")
	t.eq(v.reward.points, Config.Progression.pointsPerSummit); t.eq(s.data.bonusPoints, 2)
	t.ok(s.data.boosts.luckUntil >= NOW + Config.Retention.milestones.summit.luckMinutes * 60)
	E.markStageVisited(s, ctx, "Meadow_20")
	t.eq(s.data.bonusPoints, 2)
	t.eq(E.markStageVisited(s, ctx, "Meadow_19").reward.points, nil)
end)

------------------------------------------------------------------------------------------- tree, streak, sets
local function rankAll(s: any, stat: string)
	for _, n in Config.StatTree.nodes do
		if n.stat == stat then s.data.tree.ranks[n.id] = n.maxRank end
	end
	E.refreshTreeStats(s)
end

t.test("income: tree Coins, the streak tier and Index set steps add in one bracket with pets and sets", function()
	local s, ctx = quiet(), ctxAt(NOW)
	Env.tame(s, ctx, "Emberbrush")
	local base = E.incomePerSecond(s, NOW)
	rankAll(s, "Coins")
	local treeCoins = E.treeStat(s, "Coins")
	t.near(treeCoins, 0.75, 1e-9, "the tree's Coins tops out at +75%")
	t.near(E.incomePerSecond(s, NOW), base * (1 + treeCoins), 1e-9)
	local today = Daily.dayOf(NOW)
	s.data.daily = { streak = 7, lastClaimDay = today, best = 7, graceDay = 0 }
	t.near(E.incomePerSecond(s, NOW), base * (1 + treeCoins + 0.10), 1e-9, "7-day streak +10%")
	s.data.daily.lastClaimDay = today - 3
	t.near(E.incomePerSecond(s, NOW), base * (1 + treeCoins), 1e-9, "a dead streak pays nothing")
	s.data.indexRewards["Meadow:25"] = true; s.data.indexRewards["Meadow:50"] = true
	t.near(E.incomePerSecond(s, NOW), base * (1 + treeCoins + 0.06), 1e-9, "set steps +2% and +4%")
	s.data.indexRewards.Meadow = true
	t.near(E.incomePerSecond(s, NOW), base * (1 + treeCoins + 0.06 + 0.10), 1e-9, "and the whole set +10%")
end)

t.test("IndexSets: step keys are not whole sets; Shiny and Gold sets feed luck and damage", function()
	t.eq(IndexSets.totalBoost({ ["Meadow:25"] = true }, 1), 0, "the probe Retention uses")
	t.eq(IndexSets.totalBoost({ Meadow = true, ["Meadow:25"] = true, ["Candy:Gold"] = true, Candy = false }, 0.1), 0.1)
	local b = IndexSets.stepBonus(Config.Retention.indexSets, { ["Meadow:25"] = true, ["Meadow:75"] = true, ["Candy:Shiny"] = true, ["Storm:Gold"] = true, Meadow = true, ["Meadow:99"] = true })
	t.near(b.coins, 0.08, 1e-12); t.near(b.luck, 0.10, 1e-12); t.near(b.paintDamage, 0.25, 1e-12)
	local s, ctx = newSession(), ctxAt(NOW)
	local luck = E.luck(s, ctx)
	s.data.indexRewards["Candy:Shiny"] = true
	t.near(E.luck(s, ctx), luck * 1.1, 1e-9)
	t.eq(E.damageBonus(s), 0)
	s.data.indexRewards["Storm:Gold"] = true
	s.data.rebirthPerks = { Paint = 2 }
	t.near(E.damageBonus(s), 0.25 + 0.2, 1e-12, "the Perks stat provider: Gold set + rebirth Paint perk")
end)

t.test("offline: 30% (pass 9) for 2 hours; Night Shift, Long Nap and the streak raise it to their ceilings", function()
	local s, ctx = quiet(), ctxAt(NOW)
	Env.tame(s, ctx, "Emberbrush") -- 6 a second
	local rules = E.offlineRules(s, NOW)
	t.eq(rules.rate, 0.3); t.eq(rules.capSeconds, 2 * 3600)
	rankAll(s, "OfflineRate"); rankAll(s, "OfflineHours")
	s.data.daily = { streak = 30, lastClaimDay = Daily.dayOf(NOW), best = 30, graceDay = 0 }
	rules = E.offlineRules(s, NOW)
	t.near(rules.rate, 0.5, 1e-9); t.eq(rules.capSeconds, 10 * 3600) -- 2 + 4 (Long Nap) + 4 (30-day streak)
	local income = E.incomePerSecond(s, NOW)
	s.data.lastOnlineAt = NOW - 48 * 3600
	E.onLoad(s, ctx)
	t.eq(s.data.offline.pendingSeconds, 10 * 3600)
	t.near(s.data.offline.pendingCoins, math.floor(income * 0.5 * 10 * 3600), 1)
end)

t.test("streak: grace once a week, tiers, and the standing bonus only while alive", function()
	local cfg = Config.Retention.streak
	local st = Daily.status({ streak = 4, lastClaimDay = 100, graceDay = 0 }, 102, cfg)
	t.eq(st.newStreak, 5); t.eq(st.grace, true)
	st = Daily.status({ streak = 4, lastClaimDay = 100, graceDay = 98 }, 102, cfg)
	t.eq(st.newStreak, 1, "grace already used this week"); t.eq(st.grace, false)
	st = Daily.status({ streak = 4, lastClaimDay = 100, graceDay = 95 }, 102, cfg)
	t.eq(st.newStreak, 5, "a week on, the grace is back")
	st = Daily.status({ streak = 4, lastClaimDay = 100, graceDay = 0 }, 103, cfg)
	t.eq(st.newStreak, 1, "two missed days always reset")
	st = Daily.status({ streak = 4, lastClaimDay = 100 }, 102)
	t.eq(st.newStreak, 1, "without the pass 4 config the old rule stands")
	st = Daily.status({ streak = 9, lastClaimDay = 100, graceDay = 0 }, 101, cfg)
	t.eq(st.newStreak, 10); t.eq(st.rewardDay, 3, "the gift cycle wraps while the streak counts on")
	local s = newSession()
	local today = Daily.dayOf(NOW)
	s.data.daily = { streak = 14, lastClaimDay = today - 1, best = 14, graceDay = 0 }
	t.eq(E.streakTier(s, NOW).days, 14)
	s.data.daily.lastClaimDay = today - 2
	t.eq(E.streakTier(s, NOW).days, 14, "one missed day: the grace keeps it alive")
	s.data.daily.graceDay = today - 3
	t.eq(E.streakTier(s, NOW), nil)
	-- crossing a tier is reported on the claim
	local c = newSession()
	c.data.daily = { streak = 2, lastClaimDay = today - 1, best = 2, graceDay = 0 }
	local r = E.claimDaily(c, ctxAt(NOW))
	t.eq(r.data.reward.streak, 3); t.eq(r.data.reward.tierDays, 3)
	local changed = emitted(c, "StreakChanged")
	t.eq(changed[1].streak, 3); t.eq(changed[1].grace, false); t.eq(changed[1].tierDays, 3)
end)

t.test("tree: luck, reward coins and the Shiny chance reach their rules", function()
	local s, ctx = quiet(), ctxAt(NOW)
	local luck = E.luck(s, ctx)
	rankAll(s, "Luck")
	t.near(E.luck(s, ctx), luck * (1 + E.treeStat(s, "Luck")), 1e-9)
	t.near(E.treeStat(s, "Luck"), 0.35 + 0.15 + 0.15, 1e-9) -- Fortune 0.35, pass 11 Luck branch 0.3 (its TierLuck goes to the tier roll)
	Env.openStages(s, 3)
	local plain = require("../src/Shared/Logic/Progress").chestCoins(Stages[2], Stages, Config.Economy)
	rankAll(s, "RewardCoins")
	t.eq(E.claimChest(s, ctx, "Meadow_02").data.coins, math.floor(plain * (1 + E.treeStat(s, "RewardCoins"))))
end)

------------------------------------------------------------------------------------------- pods
t.test("pods roll the band of their stage: a Puffmeadow pod never gives more than its band", function()
	for _, highest in { 1, 5, 7, 12 } do
		local ceiling = Rolls.ceilingRank(Rarities, Tables, "Meadow", math.max(1, highest - 2))
		for seed = 1, 300 do
			local s = quiet()
			Env.openStages(s, highest)
			s.data.coins = 1e12
			for slot = 1, 4 do
				local r = E.buyEgg(s, ctxAt(NOW, seed * 7 + slot), slot)
				if r.ok then
					t.ok(RANK[r.data.rarity] <= ceiling, string.format("highest %d slot %d gave %s", highest, slot, r.data.rarity))
				end
			end
		end
	end
end)

t.test("special pods: a Shiny Pod makes the next pod Shiny; a Gold chance pod rolls Gold at 1 in 20", function()
	local s, ctx = quiet(), ctxAt(NOW)
	s.data.coins = 1e9
	E.grantBundle(s, ctx, { pod = "Shiny" }, "Milestone")
	local r = E.buyEgg(s, ctx, 1)
	t.ok(r.ok); t.eq(r.data.finish, "WetPaint"); t.eq(s.data.pods.shiny, 0)
	t.eq(E.buyEgg(s, ctx, 1).data.finish, "None", "only one pod is used")
	local gold, n = 0, 2000
	local g = quiet()
	g.data.pods.goldChance = n
	local c = ctxAt(NOW, 9)
	for _ = 1, n do
		g.data.coins = 1e9
		g.data.eggShop.bought = {}
		local e = E.buyEgg(g, c, 1)
		if e.ok and e.data.finish == "Prism" then gold += 1 end
	end
	t.eq(g.data.pods.goldChance, 0)
	t.near(gold / n, 1 / 20, 0.02)
	-- a wild tame never spends a pod
	local w = quiet()
	w.data.pods.shiny = 1
	Env.tame(w, ctx, "PuffBun")
	t.eq(w.data.pods.shiny, 1)
end)

------------------------------------------------------------------------------------------- stands and costs
t.test("stands: Paint Power is geometric, Fire Rate and Range cost real money, rebirth keeps them all", function()
	local paint = Config.UpgradeById.PaintStrength
	t.near(Costs.upgradeValue(paint, 1), 1, 1e-12); t.near(Costs.upgradeValue(paint, 2), 1.06, 1e-12)
	t.near(Costs.upgradeValue(paint, 100), 1.06 ^ 99, 1e-6); t.near(Costs.upgradeValue(paint, 500), 1.06 ^ 99, 1e-6, "clamped at max")
	t.eq(paint.maxLevel, 100)
	t.near(Costs.upgradeCost(paint, 30), 9900, 150); t.near(Costs.upgradeCost(paint, 60) / 1e6, 2.3, 0.2)
	local fire = Config.UpgradeById.FireRate
	t.eq(Costs.upgradeCost(fire, 2), 40); t.eq(Costs.upgradeCost(fire, 5), 1080); t.near(Costs.upgradeCost(fire, 12) / 1e6, 2.4, 0.1)
	t.near(Costs.upgradeValue(fire, 12), 6.9, 1e-9, "linear stands are unchanged")
	t.eq(Costs.upgradeCost(Config.UpgradeById.BlasterRange, 2), 50)
	for id, want in Rebalance.stands do
		local u = Config.UpgradeById[id]
		t.eq(u.base, want.base, id); t.eq(u.maxLevel, want.maxLevel, id); t.eq(u.costBase, want.costBase, id); t.eq(u.costGrowth, want.costGrowth, id)
		t.eq(u.valueGrowth, want.valueGrowth, id)
	end
	local keep = {}
	for _, id in Config.Economy.rebirth.keepUpgrades do keep[id] = true end
	for _, id in Rebalance.rebirth.keepUpgradesProposed do t.ok(keep[id], id .. " survives a rebirth") end
end)

t.test("rewards and gates folded from Config.Rebalance", function()
	local R, Eco = Rebalance.rewards, Config.Economy
	t.eq(Eco.rewards.firstEntryGateFractionFirst, R.firstEntryGateFractionFirst); t.eq(Eco.rewards.firstEntryGateFractionLast, R.firstEntryGateFractionLast)
	t.eq(Eco.chest.gateFractionFirst, R.chestGateFractionFirst); t.eq(Eco.chest.gateFractionLast, R.chestGateFractionLast)
	for tier, f in R.questTierFraction do t.eq(Config.Quests.tiers[tier].fraction, f, tier) end
	for rarity, f in R.indexFirstCatchGateFraction do t.eq(Eco.index.firstCatchGateFraction[rarity], f, rarity) end
	t.eq(Eco.offlineRate, Config.Retention.offline.rate); t.eq(Eco.offlineCapSeconds, Config.Retention.offline.capHours * 3600)
	-- the gate coins are the in-repo tuner's (the design's are "the first cut": doc section 11.3); they stay
	-- within a factor of 4 below and 12 above it (the rebirth gates moved most)
	for i, g in Rebalance.gates do
		local coins = Stages[i + 1].gate[1].amount
		t.ok(coins >= g.coins / 4 and coins <= g.coins * 12, string.format("%s: %g against the first cut %g", g.stageId, coins, g.coins))
	end
	-- stage pods follow the gates: StageShop.priceGateFraction (1.0 since 16 Dec) x their stage's gate
	local frac = Config.Eggs.StageShop.priceGateFraction
	for _, egg in Config.Eggs.StageEggs do
		t.near(egg.price, frac * Config.StageById[egg.stageId].gate[1].amount, 0.03 * egg.price, egg.id)
	end
end)

------------------------------------------------------------------------------------------- onboarding, misc
t.test("setOnboarding: the step only moves forward and a finished flow stays finished", function()
	local s = newSession()
	t.eq(E.setOnboarding(s, 4, false), true); t.eq(s.data.onboarding.step, 4)
	E.setOnboarding(s, 2, false)
	t.eq(s.data.onboarding.step, 4)
	E.setOnboarding(s, 17, true)
	t.eq(s.data.onboarding.done, true)
	E.setOnboarding(s, 17, false)
	t.eq(s.data.onboarding.done, true)
	t.eq(E.setOnboarding(s, 0 / 0, true), false); t.eq(E.setOnboarding(s, "3" :: any, true), false)
	t.ok(s.queue.dirty.onboarding)
end)

------------------------------------------------------------------------------------------- the new pets
t.test("50 new pets: rows for every manifest species, by pet id, on their own island's stages", function()
	local serde = require("@lune/serde")
	local fs = require("@lune/fs")
	local manifest = serde.decode("json", fs.readFile("assets/creatures/pass4_manifest.json"))
	t.eq(#manifest.species, 50)
	for _, sp in manifest.species do
		local c = Config.CreatureById[sp.id]
		t.ok(c ~= nil, "no row for " .. sp.id)
		t.eq(c.modelKey, sp.id, "the template is found by the pet id")
		t.eq(c.source, sp.source); t.eq(c.petTrait, sp.petTrait); t.eq(c.movement, sp.movement); t.eq(c.displayName, sp.displayName)
		t.eq(c.evolvesFrom, sp.evolvesFrom, sp.id)
		t.ok(RANK[c.rarity] <= 5 and c.island ~= nil and c.island ~= "Home", sp.id)
		local onStages = 0
		for _, st in Stages do
			if table.find(st.species, sp.id) then
				onStages += 1
				t.eq(st.island, c.island, sp.id)
			end
		end
		t.ok(onStages >= 4, sp.id .. " is on " .. onStages .. " stages")
		-- a grown form is always rarer than what it grew from, and first seen later
		if sp.evolvesFrom then
			local base = Config.CreatureById[sp.evolvesFrom]
			t.ok(RANK[c.rarity] > RANK[base.rarity], sp.id .. " outranks " .. base.id)
		end
	end
end)

t.test("species per stage: variety in every band, every allowed rarity present, nothing above the ceiling", function()
	local firstSeen: { [string]: number } = {}
	for _, st in Stages do
		t.ok(#st.species >= (if st.order <= 2 then 1 else 5) and #st.species <= 13, st.id .. " has " .. #st.species .. " species")
		local ceiling = Rolls.ceilingRank(Rarities, Tables, st.island, st.index)
		local last = 0
		for _, id in st.species do
			local rank = RANK[Config.CreatureById[id].rarity]
			t.ok(rank <= math.min(5, ceiling), st.id .. ": " .. id .. " is above the band's ceiling")
			t.ok(rank >= last, st.id .. " lists lowest rarity first")
			last = rank
			firstSeen[id] = firstSeen[id] or st.order
		end
	end
	-- each band of each island introduces something new
	for i, island in ISLANDS do
		for band = 1, 4 do
			local fresh = 0
			for id, order in firstSeen do
				if Config.CreatureById[id].island == island and order > (i - 1) * 20 + (band - 1) * 5 and order <= (i - 1) * 20 + band * 5 then
					fresh += 1
				end
			end
			t.ok(fresh >= 2, string.format("%s band %d introduces %d species", island, band, fresh))
		end
	end
	-- the first Legendary of the game is at Meadow_11, the first Epic at Meadow_06
	local firstEpic, firstLegendary = 99, 99
	for id, order in firstSeen do
		local r = Config.CreatureById[id].rarity
		if r == "Epic" then firstEpic = math.min(firstEpic, order) end
		if r == "Legendary" then firstLegendary = math.min(firstLegendary, order) end
	end
	t.eq(firstEpic, 6); t.eq(firstLegendary, 11)
end)

t.test("a pet from a later island is stronger: the same rarity always beats the island before", function()
	local function power(island: string, rarity: string): number
		return Design4.petPower(Config.PetPower, Tables.variants, { rarity = rarity, finish = "None", petLevel = 1, star = 0, islandId = island, stageIndex = 1 })
	end
	for i = 2, #ISLANDS do
		for _, rarity in { "Common", "Uncommon", "Rare", "Epic", "Legendary" } do
			t.ok(power(ISLANDS[i], rarity) > power(ISLANDS[i - 1], rarity) * 2, ISLANDS[i] .. " " .. rarity)
		end
	end
	t.ok(power("Candy", "Common") > Design4.petPower(Config.PetPower, Tables.variants, { rarity = "Uncommon", finish = "None", petLevel = 1, star = 0, islandId = "Meadow", stageIndex = 20 }))
end)

return t.finish()
