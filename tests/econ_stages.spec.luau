--!strict
-- Economy v2: stage gates, first entry, chests, stage eggs, pets, stage-scaled income and the pure Logic
-- behind them (Gates, Income, Luck, Pen, Rolls). Engine is driven directly, like econ_engine.spec.
local t = require("./lib/t")
local Env = require("./lib/econ_env")
local Prng = require("../src/Shared/Logic/Prng")
local PlayerData = require("../src/Shared/Contracts/PlayerData")
local Config, Logic, E, NOW = Env.Config, Env.Logic, Env.E, Env.NOW
local newSession, ctxAt, tame = Env.newSession, Env.ctxAt, Env.tame

local function notified(s: any, key: string): any?
	for _, n in s.queue.notifies do
		if n.key == key then return n end
	end
	return nil
end
local function emitted(s: any, name: string): any?
	for _, e in s.queue.events do
		if e.name == name then return e.payload end
	end
	return nil
end

------------------------------------------------------------------------------ Logic: Gates
t.test("Gates.status: previous stage, non-coin requirements and the coin cost", function()
	local G = Logic.Gates
	local stage = Config.StageById.Meadow_03
	local p: any = { coins = 0, tames = 2, rebirths = 0, upgrades = {}, index = {}, stages = { Meadow_01 = true } }
	local st = G.status(stage, "Meadow_02", p, Config.Creatures)
	t.ok(not st.previousUnlocked and not st.requirementsMet); t.eq(st.coinCost, 1900); t.eq(#st.missing, 1)
	t.eq(st.missing[1].kind, "Tames")
	p.stages.Meadow_02 = true; p.tames = 3
	st = G.status(stage, "Meadow_02", p, Config.Creatures)
	t.ok(st.requirementsMet and #st.missing == 0 and not st.canAfford)
	p.coins = 1900
	t.ok(G.status(stage, "Meadow_02", p, Config.Creatures).canAfford)
	-- pass 4: PlayerLevel requirements (Meadow_05 needs level 3); a missing level reads as 1
	local five = Config.StageById.Meadow_05
	p.stages.Meadow_04 = true; p.tames = 10
	local lv = G.status(five, "Meadow_04", p, Config.Creatures)
	t.ok(not lv.requirementsMet); t.eq(lv.missing[1].kind, "PlayerLevel"); t.eq(lv.missing[1].level, 3)
	p.level = 3
	t.ok(G.status(five, "Meadow_04", p, Config.Creatures).requirementsMet)
	t.ok(not G.requirementMet({ kind = "PlayerLevel" }, p, Config.Creatures), "no level given: never opens")
	t.ok(G.status(Config.StageById.Meadow_01, nil, p, Config.Creatures).requirementsMet, "first stage has no previous or gate")
end)

t.test("Gates: Index, Upgrade and Rebirth requirements", function()
	local G = Logic.Gates
	local p: any = { coins = 0, tames = 0, rebirths = 0, upgrades = { BlasterRange = 5 }, index = {}, stages = {} }
	t.eq(G.indexSpeciesCount(Config.Creatures, "Meadow", p.index), 0)
	for _, id in { "PuffBun", "Mudlet", "Emberbrush", "Glimmerhorn", "Hopsprout" } do p.index[id] = { count = 1 } end
	p.index.HaloRam = { count = 4 }; p.index.Sherbet = { count = 1 }
	t.eq(G.indexSpeciesCount(Config.Creatures, "Meadow", p.index), 5, "Mythic and other islands do not count")
	t.ok(G.requirementMet({ kind = "IndexSpecies", islandId = "Meadow", count = 5 }, p, Config.Creatures))
	t.ok(not G.requirementMet({ kind = "IndexSpecies", islandId = "Meadow", count = 6 }, p, Config.Creatures))
	t.ok(G.requirementMet({ kind = "Upgrade", upgradeId = "BlasterRange", level = 5 }, p, Config.Creatures))
	t.ok(not G.requirementMet({ kind = "Upgrade", upgradeId = "BlasterRange", level = 6 }, p, Config.Creatures))
	t.ok(not G.requirementMet({ kind = "Upgrade", upgradeId = "FireRate", level = 2 }, p, Config.Creatures), "unset upgrades read as level 1")
	t.ok(not G.requirementMet({ kind = "Rebirths", count = 1 }, p, Config.Creatures))
	t.ok(not G.requirementMet({ kind = "Mystery" }, p, Config.Creatures), "unknown kinds never open a gate")
	t.eq(G.coinsShortFraction(0, 100), 1); t.eq(G.coinsShortFraction(50, 100), 0.5); t.eq(G.coinsShortFraction(500, 100), 0)
end)

t.test("Gates.distanceToBox: 0 inside, surface distance outside, range check", function()
	local G = Logic.Gates
	local half = { x = 8, y = 10, z = 1 }
	t.eq(G.distanceToBox({ x = 0, y = 0, z = 0 }, half), 0)
	t.eq(G.distanceToBox({ x = 8, y = 10, z = 1 }, half), 0)
	t.eq(G.distanceToBox({ x = 0, y = 0, z = 25 }, half), 24)
	t.near(G.distanceToBox({ x = 11, y = 0, z = 5 }, half), 5, 1e-9)
	t.ok(G.withinRange(24, 24)); t.ok(not G.withinRange(24.01, 24)); t.ok(not G.withinRange(nil, 24)); t.ok(not G.withinRange(0 / 0, 24))
end)

------------------------------------------------------------------------------ Logic: Income, Luck, Pen, Rolls
t.test("Income: stage-scaled rungs, pet Coins, island bonus", function()
	local I = Logic.Income
	local g = Config.Economy.stage.incomeGrowth
	local owned = { creatureId = "Bloomtrunk", finish = "None", stageOrder = 20, islandId = "Meadow" }
	t.near(I.ownedIncome(owned, Config.CreatureById, Config.FinishById, g), 40 * 1.16 ^ 19, 1e-9)
	t.eq(I.ownedIncome(owned, Config.CreatureById, Config.FinishById), 40, "no growth passed: unscaled rung")
	t.eq(I.ownedIncome({ creatureId = "PuffBun", finish = "None" }, Config.CreatureById, Config.FinishById, g), 1, "missing stageOrder = stage 1")
	t.eq(I.ownedIncome({ creatureId = "PuffBun", finish = "None", stageOrder = 0 / 0 }, Config.CreatureById, Config.FinishById, g), 1)
	local m = { rebirth = 1, doubleCoins = false, invite = false, indexBoost = 0, petCoins = 0.5, islandBonus = { Meadow = 0.05 } }
	t.near(I.total({ owned }, Config.CreatureById, Config.FinishById, m, g), 40 * 1.16 ^ 19 * 1.05 * 1.5, 1e-9)
	-- pass 4: sets and pet Coins add in one bracket (1 + 0.1 + 0.2), they no longer multiply each other
	t.near(I.multiplier({ rebirth = 1.5, doubleCoins = true, invite = false, indexBoost = 0.1, petCoins = 0.2 }), 1.5 * 1.3 * 2, 1e-12)
	-- Mythic and Secret rungs scale too (they used to earn only base).
	local secret = { creatureId = "TempestWhale", finish = "None", stageOrder = 40, islandId = "Candy" }
	t.near(I.ownedIncome(secret, Config.CreatureById, Config.FinishById, g), 4000 * 1.16 ^ 39, 1)
end)

t.test("Luck: pet buff multiplies, cap still applies", function()
	local L = Logic.Luck
	local base = { vip = false, luckBoost = false, paintStorm = false }
	t.eq(L.compute({ vip = false, luckBoost = false, paintStorm = false, pet = 0.5 }, Config.Economy), 1.5)
	t.eq(L.compute({ vip = false, luckBoost = true, paintStorm = false, pet = 1 }, Config.Economy), 4)
	t.eq(L.compute({ vip = true, luckBoost = true, paintStorm = true, pet = 1, extra = 3 }, Config.Economy), 10, "global cap 10")
	t.eq(L.compute(base, Config.Economy), 1)
	t.eq(L.compute({ vip = false, luckBoost = false, paintStorm = false, pet = 0 / 0 }, Config.Economy), 1)
end)

t.test("Pen.add never replaces a protected (equipped) creature", function()
	local pen: { any } = {}
	for i = 1, 3 do table.insert(pen, { uid = "p" .. i, creatureId = "PuffBun", rarity = "Common", finish = "None", tamedAt = 0, islandId = "Meadow" }) end
	local incomeOf = function(o: any): number return if o.uid == "p1" then 1 else 5 end
	local new = { uid = "n", creatureId = "Emberbrush", rarity = "Rare", finish = "None", tamedAt = 0, islandId = "Meadow" }
	local r = Logic.Pen.add(pen, new, 3, function(o: any): number return if o.uid == "n" then 10 else incomeOf(o) end, 30, { p1 = true })
	t.ok(r.added and r.released ~= nil and r.released.uid ~= "p1", "the weakest unprotected one goes")
	local pen2: { any } = { { uid = "p1" } }
	local r2 = Logic.Pen.add(pen2, new, 1, function(o: any): number return if o.uid == "n" then 10 else 1 end, 30, { p1 = true })
	t.ok(r2.penFull and not r2.added and pen2[1].uid == "p1", "everything protected: the new one is released instead")
end)

t.test("Rolls: stage rarity and species come only from the stage's own list", function()
	local R = Logic.Rolls
	local st = Config.StageById.Meadow_08 -- band B: the first band with an Epic, none with a Legendary
	local rng = Prng.new(7)
	local seen: { [string]: number } = {}
	for _ = 1, 4000 do
		local r = R.pickStageRarity(Config.Rarities, st.rarityWeights, 1, rng)
		t.ok(st.rarityWeights[r] ~= nil, "rolled " .. r)
		local sp = R.pickStageSpecies(Config.Creatures, st.species, r, st.spotlight, rng)
		t.ok(table.find(st.species, sp) ~= nil, sp)
		seen[r] = (seen[r] or 0) + 1
	end
	t.ok(seen.Epic ~= nil and seen.Common > seen.Rare, "Epic exists on Meadow_08 and Common dominates")
	t.eq(Config.StageById.Meadow_03.rarityWeights.Epic, nil, "pass 4: no Epic in Puffmeadow's first band")
	t.eq(seen.Legendary, nil)
	-- luck pushes weight to Rare and above
	local lucky = 0
	for _ = 1, 4000 do
		if R.pickStageRarity(Config.Rarities, st.rarityWeights, 10, rng) ~= "Common" then lucky += 1 end
	end
	t.ok(lucky > 4000 * 0.5)
	-- spotlight triples within its rarity
	local hop = Config.StageById.Meadow_04
	local hops = 0
	for _ = 1, 3000 do
		if R.pickStageSpecies(Config.Creatures, hop.species, "Common", hop.spotlight, rng) == "Hopsprout" then hops += 1 end
	end
	-- Meadow_04's Commons are Puff Bun, Clovertoe, Acornip, Daisycalf and Hopsprout (spotlight): 3 of 7 shares
	t.near(hops / 3000, 3 / 7, 0.04, "Hopsprout 3 of 7 shares")
	t.ok(not pcall(R.pickStageSpecies, Config.Creatures, st.species, "Legendary", nil, rng))
	t.eq(R.stageOddsOneIn(Config.Rarities, st.rarityWeights, "Common", 1), 1) -- 68 in 100
	-- pass 4: Mythic odds are the band's (never on Meadow_08), not one number for the whole game
	t.eq(R.bandOddsOneIn(Config.Rarities, Config.RarityTables, st.rarityWeights, "Mythic", "Meadow", 8, 10), math.huge)
	t.eq(R.bandOddsOneIn(Config.Rarities, Config.RarityTables, Config.StageById.Storm_20.rarityWeights, "Mythic", "Storm", 20, 1), 1000)
end)

------------------------------------------------------------------------------ Engine: income and tames
t.test("grantTame records stageOrder and petXp; hub eggs use highestStage - 2; bad input falls back", function()
	local s, ctx = newSession(), ctxAt(NOW)
	local a = tame(s, ctx, "PuffBun", nil, { stageOrder = 12 })
	t.eq(s.data.pen[1].stageOrder, 12); t.eq(s.data.pen[1].petXp, 0)
	t.near(a.incomePerSecond, 1.16 ^ 11, 1e-9)
	tame(s, ctx, "PuffBun")
	t.eq(s.data.pen[2].stageOrder, 1, "highestStage 1 - 2 never below 1")
	s.data.highestStage = 30
	tame(s, ctx, "PuffBun")
	t.eq(s.data.pen[3].stageOrder, 28)
	tame(s, ctx, "PuffBun", nil, { stageOrder = 999 }); t.eq(s.data.pen[4].stageOrder, #Config.Stages)
	tame(s, ctx, "PuffBun", nil, { stageOrder = -4 }); t.eq(s.data.pen[5].stageOrder, 1)
	tame(s, ctx, "PuffBun", nil, { stageOrder = 0 / 0 }); t.eq(s.data.pen[6].stageOrder, 28)
	tame(s, ctx, "PuffBun", nil, { stageOrder = 5.9 }); t.eq(s.data.pen[7].stageOrder, 5)
end)

t.test("income scales by tame stage for every rarity and island (the regression)", function()
	local s, ctx = newSession(), ctxAt(NOW)
	s.data.level = Config.Progression.levelCap -- no level-up pods in this test: the pen holds only what is tamed
	Env.tame(s, ctx, "HaloRam", nil, { stageOrder = 10 })
	t.near(E.incomePerSecond(s, NOW), 400 * 1.16 ^ 9, 1e-6)
	s = newSession()
	s.data.level = Config.Progression.levelCap
	Env.tame(s, ctx, "Taffycat", "Prism", { stageOrder = 30 })
	-- 12 Dec: the scale is Config.Stages[order].incomeScale, which carries the island step (Candy x3)
	t.near(E.incomePerSecond(s, NOW), 15 * 5 * Config.Stages[30].incomeScale, 1e-6, "Gold x5")
	t.near(Config.Stages[30].incomeScale, 1.16 ^ 29 * Config.Economy.stage.islandIncomeStep, 1e-6)
	t.eq(E.penCapacity(s), 8)
end)

t.test("source Alpha is a normal guaranteed tame and keeps its stage", function()
	local s, ctx = newSession(), ctxAt(NOW)
	local r = tame(s, ctx, "Glimmerhorn", nil, { source = "Alpha", stageOrder = 10 })
	t.eq(r.source, "Alpha"); t.eq(r.creatureId, "Glimmerhorn"); t.eq(s.data.pen[1].stageOrder, 10)
end)

t.test("Alpha memory: markAlphaTamed persists per stage and ignores unknown stages", function()
	local s = newSession()
	t.ok(not E.isAlphaTamed(s, "Meadow_10"))
	E.markAlphaTamed(s, "Meadow_10"); E.markAlphaTamed(s, "Nowhere_99")
	t.ok(E.isAlphaTamed(s, "Meadow_10")); t.ok(not E.isAlphaTamed(s, "Meadow_20"))
	t.ok(s.queue.dirty.alphasTamed)
end)

t.test("pen income: the stronger stage wins the swap, equipped pets never get replaced", Env.hardPen(function()
	local s, ctx = newSession(), ctxAt(NOW)
	for _ = 1, 8 do tame(s, ctx, "PuffBun") end
	local pet = s.data.pen[1].uid
	t.ok(E.setPetEquipped(s, ctx, { pet }).code == "NoSlot", "no slot yet")
	s.data.pets.slots = 1
	t.ok(E.setPetEquipped(s, ctx, { pet }).ok)
	tame(s, ctx, "PuffBun", nil, { stageOrder = 5 })
	local still = false
	for _, o in s.data.pen do if o.uid == pet then still = true end end
	t.ok(still, "equipped Common survives although it is among the weakest")
	t.eq(#s.data.pen, 8)
	t.eq(E.release(s, ctx, pet).code, "Locked", "unequip before releasing")
	t.ok(E.setPetEquipped(s, ctx, {}).ok)
	t.ok(E.release(s, ctx, pet).ok)
end))

------------------------------------------------------------------------------ Engine: stage gates
t.test("unlockStage: Invalid, Locked with missing list, NotEnoughCoins, then success", function()
	local s, ctx = newSession(), ctxAt(NOW)
	t.eq(E.unlockStage(s, ctx, "Nope_01").code, "Invalid"); t.eq(E.unlockStage(s, ctx, "Meadow_01").code, "Invalid", "already open")
	local skip = E.unlockStage(s, ctx, "Meadow_03")
	t.eq(skip.code, "Locked"); t.ok(skip.data.previousLocked)
	s.data.coins = 639
	t.eq(E.unlockStage(s, ctx, "Meadow_02").code, "NotEnoughCoins")
	s.data.coins = 640
	local r = E.unlockStage(s, ctx, "Meadow_02")
	t.ok(r.ok); t.eq(r.data.stageId, "Meadow_02"); t.eq(r.data.coins, 0)
	t.ok(s.data.stages.Meadow_02); t.eq(s.data.highestStage, 2)
	local ev = emitted(s, "StageUnlocked")
	t.ok(ev ~= nil and ev.stageId == "Meadow_02" and ev.order == 2 and ev.cost == 640)
	t.ok(notified(s, "StageUnlocked") ~= nil)
	t.eq(s.data.funnelStep, 0 + 0, "stage 2 is not the funnel step")
	s.data.coins = 5000
	local locked = E.unlockStage(s, ctx, "Meadow_03")
	t.eq(locked.code, "Locked"); t.eq(locked.data.missing[1].kind, "Tames"); t.ok(not locked.data.previousLocked)
	t.eq(s.data.coins, 5000, "nothing spent")
	for _ = 1, 3 do tame(s, ctx, "PuffBun") end
	local before = s.data.coins -- 5000 plus the PuffBun first-catch bonus
	t.ok(E.unlockStage(s, ctx, "Meadow_03").ok); t.eq(s.data.coins, before - 1900)
	t.eq(s.data.funnelStep >= 10, true); t.eq(s.data.highestStage, 3)
end)

t.test("funnel step 10 (Stage3Unlocked) fires on stage 3, not on Candy", function()
	local s, ctx = newSession(), ctxAt(NOW)
	t.eq(require("../src/Shared/Contracts/Analytics").Funnel[10].name, "Stage3Unlocked")
	s.data.coins = 1e9
	for _ = 1, 3 do tame(s, ctx, "PuffBun") end
	t.eq(s.data.funnelStep < 10, true, "3 tames alone no longer move step 10")
	E.unlockStage(s, ctx, "Meadow_02")
	t.eq(s.data.funnelStep < 10, true)
	E.unlockStage(s, ctx, "Meadow_03")
	t.eq(s.data.funnelStep, 10)
end)

t.test("island gate: Candy_01 needs Index 7 Meadow and its coins, opens the island and tells legacy listeners", function()
	local s, ctx = newSession(), ctxAt(NOW)
	Env.openStages(s, 20)
	s.data.level = Config.Progression.levelCap -- XP off for the tames below
	t.eq(E.unlockStage(s, ctx, "Candy_01").code, "Locked")
	for _, id in { "PuffBun", "Mudlet", "Emberbrush", "Glimmerhorn", "Hopsprout", "Burrowpup", "Mossloth" } do tame(s, ctx, id) end
	s.data.coins = Config.StageById.Candy_01.gate[1].amount
	-- pass 4: the island gate also needs a player level, so coins alone never open it
	s.data.level = 11
	local short = E.unlockStage(s, ctx, "Candy_01")
	t.eq(short.code, "Locked"); t.eq(short.data.missing[1].kind, "PlayerLevel"); t.eq(short.data.missing[1].level, 12)
	t.eq(s.data.coins, Config.StageById.Candy_01.gate[1].amount, "nothing spent")
	s.data.level = 12
	s.queue.events = {}; s.queue.notifies = {}
	t.ok(E.unlockStage(s, ctx, "Candy_01").ok)
	t.ok(s.data.islands.Candy and E.isIslandUnlocked(s, "Candy")); t.eq(s.data.highestStage, 21)
	t.ok(emitted(s, "IslandUnlocked") ~= nil and notified(s, "IslandUnlocked") ~= nil)
	local st = E.stageStatus(s, "Candy_02") :: any
	t.ok(st.previousUnlocked and not st.unlocked and st.coinCost == Config.StageById.Candy_02.gate[1].amount)
end)

t.test("Crystal_01 and Storm_01 need rebirths; every stage status is answerable", function()
	local s = newSession()
	Env.openStages(s, 40)
	local st = E.stageStatus(s, "Crystal_01") :: any
	local kinds = {}
	for _, m in st.missing do table.insert(kinds, m.kind) end
	t.ok(table.find(kinds, "Rebirths") ~= nil and table.find(kinds, "IndexSpecies") ~= nil)
	t.eq(E.stageStatus(s, "Atlantis"), nil)
	for _, stage in Config.Stages do t.ok(E.stageStatus(s, stage.id) ~= nil) end
end)

------------------------------------------------------------------------------ Engine: first entry, current stage, chests
t.test("markStageVisited: Coins reward once, repeat calls are safe", function()
	local s, ctx = newSession(), ctxAt(NOW)
	local r = E.markStageVisited(s, ctx, "Meadow_01")
	t.ok(r.firstVisit); t.eq(r.reward.coins, 64, "10% of Clover Steps' 640-coin gate"); t.eq(s.data.coins, 64)
	t.ok(s.data.stageVisited.Meadow_01); t.ok(notified(s, "StageFirstEntry") ~= nil)
	local again = E.markStageVisited(s, ctx, "Meadow_01")
	t.eq(again.firstVisit, false); t.eq(again.reward, nil); t.eq(s.data.coins, 64)
	t.eq(E.markStageVisited(s, ctx, "Meadow_02").firstVisit, false, "locked stage")
	t.eq(E.markStageVisited(s, ctx, "Nowhere").firstVisit, false)
	local reasons = {}
	for _, e in s.queue.events do if e.name == "CoinsChanged" then table.insert(reasons, e.payload.reason) end end
	t.ok(table.find(reasons, "StageReward") ~= nil)
end)

t.test("markStageVisited: coins are a fraction of the next gate, whatever the income (12 Dec)", function()
	local s, ctx = newSession(), ctxAt(NOW)
	Env.openStages(s, 6)
	for _ = 1, 4 do tame(s, ctx, "Emberbrush", nil, { stageOrder = 6 }) end
	local st = Config.StageById.Meadow_06
	local frac = 0
	for _, r in st.firstEntry do if r.kind == "Coins" then frac = r.gateFraction end end
	local r = E.markStageVisited(s, ctx, "Meadow_06")
	t.eq(r.reward.coins, math.floor(frac * Config.StageById.Meadow_07.gate[1].amount))
	-- the same for a player with a huge income
	local rich = newSession()
	Env.openStages(rich, 6)
	for _ = 1, 8 do tame(rich, ctx, "Glimmerhorn", "Stormglass", { stageOrder = 6 }) end
	t.eq(E.markStageVisited(rich, ctx, "Meadow_06").reward.coins, r.reward.coins)
end)

-- UI pass 7 (QA ui7b N4): slots come with OPENING stages 3, 8, 15, 21 and 30 (Engine.syncPetSlots in unlockStage),
-- no longer with the first visit; the first visit still reports petSlot and never double counts.
t.test("pet slots come from opening stages 3, 8, 15, 21, 30 and never double count", function()
	local s, ctx = newSession(), ctxAt(NOW)
	Env.openStages(s, 40) -- the helper writes d.stages directly, as an old save would
	t.eq(s.data.pets.slots, 0)
	t.eq(E.syncPetSlots(s, true), true)
	t.eq(s.data.pets.slots, 5)
	t.eq(notified(s, "PetSlotGained").params.slots, 5)
	for _, id in { "Meadow_03", "Meadow_08", "Meadow_15", "Candy_01", "Candy_10" } do
		local r = E.markStageVisited(s, ctx, id)
		t.ok(r.firstVisit and r.reward.petSlot, id)
		E.markStageVisited(s, ctx, id)
	end
	t.eq(s.data.pets.slots, 5)
	E.markStageVisited(s, ctx, "Meadow_04")
	t.eq(s.data.pets.slots, 5)
end)

t.test("first-entry LuckBoost, free pod (stage roll, stage order) and Alpha hand-off", function()
	local s, ctx = newSession(), ctxAt(NOW, 11)
	Env.openStages(s, 10)
	local lb = E.markStageVisited(s, ctx, "Meadow_07")
	t.eq(lb.reward.luckMinutes, 10); t.ok(s.data.boosts.luckUntil >= NOW + 600)
	local pod = E.markStageVisited(s, ctx, "Meadow_05")
	t.eq(pod.reward.egg, "WindmillPod"); t.ok(pod.reward.tame ~= nil)
	local o = s.data.pen[1]
	t.eq(o.stageOrder, 5); t.ok(table.find(Config.StageById.Meadow_05.species, o.creatureId) ~= nil or o.rarity == "Mythic" or o.rarity == "Secret")
	local alpha = E.markStageVisited(s, ctx, "Meadow_10")
	t.eq(alpha.reward.alpha, "Glimmerhorn"); t.eq(alpha.reward.egg, "OrchardPod")
	local crown = newSession()
	Env.openStages(crown, 20)
	t.eq(E.markStageVisited(crown, ctx, "Meadow_20").reward.badge, "SummitMeadow")
end)

t.test("setCurrentStage: stores unlocked stages into lastStage, ignores the rest, repeats are free", function()
	local s = newSession()
	E.setCurrentStage(s, "Meadow_01"); t.eq(s.currentStage, "Meadow_01"); t.eq(s.data.lastStage, "Meadow_01")
	s.queue.dirty = {}
	E.setCurrentStage(s, "Meadow_01")
	t.eq(next(s.queue.dirty), nil, "no patch when nothing changed")
	E.setCurrentStage(s, "Meadow_05"); t.eq(s.currentStage, nil, "locked stage"); t.eq(s.data.lastStage, "Meadow_01")
	Env.openStages(s, 5)
	E.setCurrentStage(s, "Meadow_05"); t.eq(s.data.lastStage, "Meadow_05"); t.ok(s.queue.dirty.lastStage)
	E.setCurrentStage(s, nil); t.eq(s.currentStage, nil); t.eq(s.data.lastStage, "Meadow_05", "hub keeps Continue")
	E.setCurrentStage(s, "Bogus"); t.eq(s.currentStage, nil)
end)

t.test("claimChest: pays a fraction of the next gate once, data.coins, Locked and AlreadyClaimed", function()
	local s, ctx = newSession(), ctxAt(NOW)
	t.eq(E.claimChest(s, ctx, "Meadow_02").code, "Locked"); t.eq(E.claimChest(s, ctx, "Zz_01").code, "Invalid")
	local want1 = math.max(50, math.floor(Config.Economy.chest.gateFractionFirst * Config.StageById.Meadow_02.gate[1].amount))
	local r = E.claimChest(s, ctx, "Meadow_01")
	t.ok(r.ok); t.eq(r.data.coins, want1); t.eq(s.data.coins, want1)
	t.ok(s.data.chests.Meadow_01); t.eq(notified(s, "ChestFound").params.coins, want1)
	t.eq(E.claimChest(s, ctx, "Meadow_01").code, "AlreadyClaimed"); t.eq(s.data.coins, want1)
	for _ = 1, 8 do tame(s, ctx, "Emberbrush") end
	Env.openStages(s, 2)
	t.eq(E.claimChest(s, ctx, "Meadow_02").data.coins, Logic.Progress.chestCoins(Config.StageById.Meadow_02, Config.Stages, Config.Economy),
		"income does not matter")
end)

t.test("all 20 chests of an island add +5 percent to that island's creatures only", function()
	local s, ctx = newSession(), ctxAt(NOW)
	Env.openStages(s, 40)
	tame(s, ctx, "Emberbrush"); tame(s, ctx, "Taffycat")
	local before = E.incomePerSecond(s, NOW)
	for i = 1, 19 do s.data.chests[string.format("Meadow_%02d", i)] = true end
	t.eq(E.incomePerSecond(s, NOW), before, "19 chests: nothing yet")
	t.ok(E.claimChest(s, ctx, "Meadow_20").ok)
	-- Only the Meadow creature (Emberbrush, rung 6) is boosted, at its own tame stage.
	local bonus = 6 * Config.Stages[s.data.pen[1].stageOrder].incomeScale * 0.05
	t.near(E.incomePerSecond(s, NOW), before + bonus, 1e-6)
	local seen = {}
	for _, p in E.takePatches(s, NOW) do seen[p.path[1]] = p.value end
	t.near(seen.incomePerSecond, before + bonus, 1e-6)
end)

------------------------------------------------------------------------------ Engine: stage eggs
t.test("buyStageEgg: Invalid, Locked, price, never sells out (16 Dec), stage tame", function()
	local s, ctx = newSession(), ctxAt(NOW, 5)
	t.eq(E.buyStageEgg(s, ctx, "Meadow_02").code, "Invalid", "no altar")
	t.eq(E.buyStageEgg(s, ctx, "Meadow_05").code, "Locked")
	Env.openStages(s, 5)
	t.eq(E.buyStageEgg(s, ctx, "Meadow_05").code, "NotEnoughCoins")
	local price = Config.StageEggById.WindmillPod.price
	s.data.coins = price * 6
	for i = 1, 5 do
		local r = E.buyStageEgg(s, ctx, "Meadow_05")
		t.ok(r.ok, "buy " .. i .. " (no stock limit)")
		t.eq(r.data.source, "Egg"); t.eq(s.data.pen[#s.data.pen].stageOrder, 5)
	end
	t.eq(s.data.eggShop.bought["stage:Meadow_05"], nil, "altars keep no stock count")
	local ev = emitted(s, "EggBought"); t.ok(ev ~= nil and ev.eggId == "WindmillPod" and ev.price == price)
end)

t.test("buyStageEgg: stage 1 altars sell the island pod and the summit pod rolls better", function()
	local s, ctx = newSession(), ctxAt(NOW, 9)
	Env.openStages(s, 21)
	s.data.coins = 1e12
	local before = s.data.coins
	local r = E.buyStageEgg(s, ctx, "Candy_01")
	-- 12 Dec: priced at StageShop.priceGateFraction x Candy_01's gate, like the other altars
	local want = Logic.EggShop.sig2(Config.Eggs.StageShop.priceGateFraction * Config.StageById.Candy_01.gate[1].amount)
	t.ok(r.ok); t.ok(want > Config.EggById.CandyPod.price)
	local ev = emitted(s, "EggBought"); t.eq(ev.price, want)
	t.ok(before - s.data.coins <= want, "spent the price (first-catch bonuses may come back)")
	t.eq(Config.CreatureById[r.data.creatureId].island, "Candy", "pool is the island")
	for _, st in Config.Stages do
		if st.eggId ~= nil then t.ok(Config.StageEggById[st.eggId] ~= nil or Config.EggById[st.eggId] ~= nil, st.id) end
	end
end)

t.test("stage egg odds: 1,000 Meadow_10 pods only roll that stage's species (or a Mythic/Secret)", function()
	local s = newSession()
	Env.openStages(s, 10)
	s.data.coins = 1e12
	local ctx = ctxAt(NOW, 3)
	local st = Config.StageById.Meadow_10
	local counts: { [string]: number } = {}
	for i = 1, 1000 do
		local c = ctxAt(NOW + (i // 3) * Config.Eggs.Shop.restockSeconds, 100 + i)
		local r = E.buyStageEgg(s, c, "Meadow_10")
		t.ok(r.ok)
		local d = Config.CreatureById[r.data.creatureId]
		t.ok(table.find(st.species, d.id) ~= nil or d.rarity == "Mythic" or d.rarity == "Secret", d.id)
		counts[d.rarity] = (counts[d.rarity] or 0) + 1
	end
	t.ok(counts.Common > counts.Epic, "weights respected")
	_ = ctx
end)

------------------------------------------------------------------------------ Engine: pets
local D4 = require("../src/Shared/Logic/Design4")
-- One pet's boost on its own trait at level 1, no stars, tamed on Meadow_01 (pass 4: Design4.petPower).
local function boostOf(rarity: string, trait: string): number
	local power = D4.petPower(Config.PetPower, Config.RarityTables.variants, { rarity = rarity, finish = "None", petLevel = 1, star = 0, islandId = "Meadow", stageIndex = 1 })
	return D4.petBoosts(Config.PetPower, trait, power, 0)[trait]
end

local function petSession(): (any, any, { string })
	local s, ctx = newSession(), ctxAt(NOW)
	s.data.level = Config.Progression.levelCap -- no level-up pods: the pen holds only these three
	local uids = {}
	for _, id in { "Emberbrush", "Mossloth", "HaloRam" } do -- Paint, Coins, Luck
		table.insert(uids, tame(s, ctx, id).uid)
	end
	return s, ctx, uids
end

t.test("setPetEquipped: validates ownership, duplicates and slots, persists, re-derives buffs", function()
	local s, ctx, uids = petSession()
	t.eq(E.setPetEquipped(s, ctx, uids).code, "NoSlot")
	s.data.pets.slots = 2
	t.eq(E.setPetEquipped(s, ctx, { "ghost" }).code, "Invalid")
	t.eq(E.setPetEquipped(s, ctx, { uids[1], uids[1] }).code, "Invalid", "no duplicates")
	t.eq(E.setPetEquipped(s, ctx, "x" :: any).code, "Invalid")
	t.eq(E.setPetEquipped(s, ctx, { uids[1], 5 :: any }).code, "Invalid")
	t.eq(E.setPetEquipped(s, ctx, { uids[1], uids[2], uids[3] }).code, "NoSlot")
	t.eq(#s.data.pets.equipped, 0, "failed calls change nothing")
	local r = E.setPetEquipped(s, ctx, { uids[1], uids[2] })
	t.ok(r.ok); t.eq(s.data.pets.equipped[2], uids[2]); t.ok(s.queue.dirty.pets and s.queue.dirty.petBuffs)
	local b = E.getPetBuffs(s)
	t.near(b.Paint, boostOf("Rare", "Paint"), 1e-12); t.near(b.Coins, boostOf("Rare", "Coins"), 1e-12); t.eq(b.Luck, 0)
	s.passes.PetSlots = true
	t.ok(E.setPetEquipped(s, ctx, { uids[1], uids[2], uids[3] }).ok, "the pass adds 2 slots")
	t.near(E.getPetBuffs(s).Luck, boostOf("Mythic", "Luck"), 1e-12)
	t.ok(E.setPetEquipped(s, ctx, {}).ok)
	t.eq(E.getPetBuffs(s).Paint, 0)
end)

t.test("pet buffs: Coins in income, Luck in luck (cap kept); Damage reaches the blaster through the Pets provider", function()
	local s, ctx, uids = petSession()
	s.data.pets.slots = 3
	local base = E.incomePerSecond(s, NOW)
	local paintBase = E.getUpgradeValue(s, "PaintStrength")
	local luckBase = E.luck(s, ctx)
	E.setPetEquipped(s, ctx, uids)
	t.near(E.incomePerSecond(s, NOW), base * (1 + boostOf("Rare", "Coins")), 1e-9, "the Coins boost")
	-- pass 4: the stand value is the stand alone (pet Damage is a CombatService stat provider, never counted twice)
	t.near(E.getUpgradeValue(s, "PaintStrength"), paintBase, 1e-12)
	t.near(E.luck(s, ctx), luckBase * (1 + boostOf("Mythic", "Luck")), 1e-9, "the Mythic's Luck boost")
	t.eq(E.luck(s, ctx, 100), 10, "cap")
	-- a hand-over is only the signal to re-derive: it can neither raise nor lower the boosts
	local own = E.computePetBuffs(s)
	E.setPetBuffs(s, { Paint = 9, Coins = 9, Luck = 9, Speed = 9, Reach = 9 })
	local b = E.getPetBuffs(s)
	for trait, v in own do t.near(b[trait], v, 1e-12, trait) end
	for trait, cap in Config.PetPower.caps do t.ok(b[trait] <= cap, trait) end
	local cs = E.clientState(s, NOW) :: any
	t.near(cs.petBuffs.Coins, own.Coins, 1e-12); t.eq(cs.pets.slots, 3)
	local seen = {}
	for _, p in E.takePatches(s, NOW) do seen[p.path[1]] = true end
	t.ok(seen.petBuffs and seen.incomePerSecond)
	E.setPetBuffs(s, nil)
	t.near(E.getPetBuffs(s).Coins, own.Coins, 1e-12)
	E.setPetEquipped(s, ctx, {})
	E.setPetBuffs(s, nil)
	t.eq(E.getPetBuffs(s).Coins, 0)
end)

t.test("pet buffs: the caps of Config.PetPower hold and the tree's Pack Bond scales the sum", function()
	local s, ctx = newSession(), ctxAt(NOW)
	s.data.level = Config.Progression.levelCap
	local uid = tame(s, ctx, "TempestWhale", "Stormglass", { islandId = "Storm", stageOrder = 80 }).uid -- Secret, Coins
	s.data.pets.slots = 1
	E.setPetEquipped(s, ctx, { uid })
	local plain = E.getPetBuffs(s).Coins
	t.ok(E.setPetProgress(s, uid, { star = 5, petLevel = 75 }))
	local b = E.getPetBuffs(s)
	t.ok(b.Coins > plain and b.Coins <= Config.PetPower.caps.Coins)
	t.ok(b.Paint > 0 and b.Speed > 0, "stars spread to the other traits")
	for _, n in Config.StatTree.nodes do
		if n.stat == "PetBoost" and #n.requires == 0 then
			local before = E.getPetBuffs(s).Speed
			s.data.tree.ranks = { [n.id] = 1 }
			E.refreshTreeStats(s)
			t.near(E.getPetBuffs(s).Speed, math.min(Config.PetPower.caps.Speed, before * (1 + n.perRank)), 1e-9)
		end
	end
end)

t.test("addPetXp: every equipped pet banks the amount; nothing levels up without a purchase (pass 4)", function()
	local s, ctx, uids = petSession()
	s.data.pets.slots = 2
	t.eq(#E.addPetXp(s, ctx, 3), 0, "nobody equipped")
	E.setPetEquipped(s, ctx, { uids[1], uids[2] })
	local ups = E.addPetXp(s, ctx, 4)
	t.eq(#ups, 0); t.eq(s.data.pen[1].petXp, 4); t.eq(s.data.pen[2].petXp, 4); t.eq(s.data.pen[3].petXp, 0)
	local before = E.getPetBuffs(s).Paint
	ups = E.addPetXp(s, ctx, 6)
	t.eq(#ups, 0, "XP only qualifies a level"); t.eq(s.data.pen[1].petXp, 10); t.eq(s.data.pen[1].petLevel, 1)
	t.eq(notified(s, "PetLevelUp"), nil)
	t.eq(E.getPetBuffs(s).Paint, before)
	t.eq(#E.addPetXp(s, ctx, -5), 0); t.eq(#E.addPetXp(s, ctx, 0 / 0), 0); t.eq(#E.addPetXp(s, ctx, "9" :: any), 0)
	E.addPetXp(s, ctx, 1e9)
	t.ok(s.data.pen[1].petXp <= 10 + 100, "one call is capped")
	t.ok(s.queue.dirty.pen)
	-- the bought level is what raises the boost
	t.ok(E.setPetProgress(s, uids[1], { petLevel = 5 }))
	t.ok(E.getPetBuffs(s).Paint > before)
end)

t.test("onLoad derives pet buffs and slots, so offline earnings include the Coins buff", function()
	local s, ctx = newSession(), ctxAt(NOW)
	s.data.level = Config.Progression.levelCap
	local uid = tame(s, ctx, "Mossloth").uid
	s.data.pets.equipped = { uid }
	s.data.stageVisited.Meadow_03 = true; s.data.stageVisited.Meadow_08 = true
	s.data.lastOnlineAt = NOW - 3600
	E.onLoad(s, ctxAt(NOW))
	local coinsBoost = boostOf("Rare", "Coins")
	t.near(s.petBuffs.Coins, coinsBoost, 1e-12); t.eq(s.data.pets.slots, 2)
	t.eq(s.data.offline.pendingCoins, math.floor(6 * (1 + coinsBoost) * 0.3 * 3600))
end)

------------------------------------------------------------------------------ Engine: reset, dev, save
t.test("devReset sends every v2 path and clears transient state", function()
	local s, ctx = newSession(), ctxAt(NOW)
	Env.openStages(s, 12); s.data.pets.slots = 2; s.petBuffs.Coins = 1; s.currentStage = "Meadow_05"
	E.devReset(s, NOW)
	for _, path in { "stages", "stageVisited", "chests", "highestStage", "lastStage", "pets", "petBuffs", "islands" } do
		t.ok(s.queue.dirty[path], path)
	end
	t.eq(s.data.highestStage, 1); t.eq(s.data.pets.slots, 0); t.eq(s.petBuffs.Coins, 0); t.eq(s.currentStage, nil)
	t.ok(s.data.stages.Meadow_01 and not s.data.stages.Meadow_02)
	_ = ctx
end)

t.test("pass 11 QA3: devReset starts at level 1 with no XP, and drops queued XP and level-ups", function()
	local s = newSession()
	s.data.level, s.data.xp, s.data.bonusPoints = 7, 40, 3
	s.queue.xp = { { amount = 50, reason = "Tame" } }
	s.queue.levelUps = { { level = 8, points = 1 } }
	s.xpPending = { amount = 10, reason = "Tame", biggest = 10 }
	E.devReset(s, NOW)
	t.eq(s.data.level, 1); t.eq(s.data.xp, 0); t.eq(s.data.bonusPoints, 0)
	t.ok(s.queue.dirty.level and s.queue.dirty.xp, "level and xp sent")
	t.eq(#s.queue.xp, 0); t.eq(#s.queue.levelUps, 0); t.eq(s.xpPending, nil)
end)

t.test("devUnlock by stage id opens everything before it; island ids stop at stage 1", function()
	local s = newSession()
	t.ok(E.devUnlock(s, "Meadow_12")); t.eq(s.data.highestStage, 12); t.ok(s.data.stages.Meadow_11 and not s.data.stages.Meadow_13)
	t.ok(E.devUnlock(s, "Crystal")); t.eq(s.data.highestStage, 41); t.ok(s.data.islands.Candy and s.data.islands.Crystal and not s.data.islands.Storm)
	t.ok(not E.devUnlock(s, "Nowhere"))
end)

t.test("a v2 save round trips through JSON with stage progress, pets and pen stage orders", function()
	local serde = require("@lune/serde")
	local s, ctx = newSession(), ctxAt(NOW)
	Env.openStages(s, 12)
	local uid = tame(s, ctx, "Mossloth", "Prism", { stageOrder = 9 }).uid
	s.data.pets.slots = 1; E.setPetEquipped(s, ctx, { uid }); E.addPetXp(s, ctx, 5)
	s.data.chests.Meadow_02 = true; s.data.stageVisited.Meadow_03 = true
	local back = PlayerData.migrate(serde.decode("json", serde.encode("json", s.data :: any)), NOW + 1)
	t.eq(back.highestStage, 12); t.ok(back.chests.Meadow_02 and back.stageVisited.Meadow_03)
	t.eq(back.pen[1].stageOrder, 9); t.eq(back.pen[1].petXp, 5); t.eq(back.pets.equipped[1], uid)
end)

return t.finish()
