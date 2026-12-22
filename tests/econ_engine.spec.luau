local serde = require("@lune/serde")
local t = require("./lib/t")
local Env = require("./lib/econ_env")
local Engine = Env.Engine
local SessionLock = require("../src/Server/Data/SessionLock")
local MemoryStore = require("../src/Server/Data/MemoryStore")
local Retry = require("../src/Server/Data/Retry")
local PlayerData = require("../src/Shared/Contracts/PlayerData")
local Prng = require("../src/Shared/Logic/Prng")

local Config, Logic, E, NOW = Env.Config, Env.Logic, Env.E, Env.NOW
local EggsCfg = Config.Eggs
local newSession, ctxAt = Env.newSession, Env.ctxAt
local function tame(s: any, ctx: any, id: string, finish: string?, source: string?): any
	return Env.tame(s, ctx, id, finish, { source = source or "Tag" })
end
-- Index first-catch coins (12 Dec) for a rarity at the session's current progress.
local function firstCatch(s: any, rarity: string): number
	local base = Logic.Progress.indexRewardBase(Config.Stages, s.data.highestStage, Config.Economy)
	return Logic.Progress.firstCatchCoins(rarity, base, Config.Economy)
end
local function eventNames(s: any): { string }
	local out = {}
	for _, e in s.queue.events do table.insert(out, e.name) end
	return out
end

t.test("grantTame: pen, index, pity, stats, result shape, events", function()
	local s, ctx = newSession(), ctxAt(NOW)
	local r = tame(s, ctx, "PuffBun")
	t.eq(r.creatureId, "PuffBun"); t.eq(r.penFull, false); t.eq(r.isNewToIndex, true)
	t.eq(r.incomePerSecond, 1); t.eq(r.source, "Tag"); t.ok(r.uid ~= nil)
	t.eq(#s.data.pen, 1); t.eq(s.data.index.PuffBun.count, 1); t.eq(s.data.stats.tames, 1)
	t.eq(s.data.pity.sinceLegendary, 1)
	t.eq(tame(s, ctx, "PuffBun").isNewToIndex, false)
	t.eq(s.data.index.PuffBun.count, 2)
	tame(s, ctx, "Tundrabell")
	t.eq(s.data.pity.sinceLegendary, 0)
	tame(s, ctx, "HaloRam")
	t.eq(s.data.stats.mythics, 1)
	tame(s, ctx, "AuroraRay")
	t.eq(s.data.stats.secrets, 1)
	local names = table.concat(eventNames(s), ",")
	t.ok(string.find(names, "CreatureTamed") ~= nil)
	t.ok(s.data.funnelStep >= Engine.Funnel.ThirdTame)
end)

t.test("grantTame rejects unknown ids", function()
	local s, ctx = newSession(), ctxAt(NOW)
	t.ok(not pcall(E.grantTame, s, ctx, { creatureId = "Nope", rarity = "Common", finish = "None", islandId = "Meadow", source = "Tag", oddsOneIn = 1, luck = 1 }))
	t.ok(not pcall(E.grantTame, s, ctx, { creatureId = "PuffBun", rarity = "Common", finish = "Rainbow", islandId = "Meadow", source = "Tag", oddsOneIn = 1, luck = 1 }))
	t.eq(#s.data.pen, 0)
end)

t.test("pen full: ReplaceWeakest swaps up, auto-releases down, notifies once on becoming full", Env.hardPen(function()
	local s, ctx = newSession(), ctxAt(NOW)
	for _ = 1, 8 do tame(s, ctx, "PuffBun") end
	t.eq(#s.data.pen, 8)
	local fullNotifies = 0
	for _, n in s.queue.notifies do if n.key == "PenFull" then fullNotifies += 1 end end
	t.eq(fullNotifies, 1)
	local coinsBefore = s.data.coins
	local worse = tame(s, ctx, "PuffBun") -- equal income: new one is released, not kept
	t.eq(worse.penFull, true); t.eq(#s.data.pen, 8); t.eq(worse.incomePerSecond, 0)
	t.eq(s.data.coins - coinsBefore, 30) -- 30 s x 1 coin/s
	local better = tame(s, ctx, "Emberbrush")
	t.eq(better.penFull, false); t.eq(#s.data.pen, 8)
	t.eq(s.data.index.Emberbrush.count, 1, "index counts it either way")
	t.eq(s.data.coins - coinsBefore, 60 + firstCatch(s, "Rare"), "release 30 + 30, plus the first-catch bonus")
	local hasEmber = false
	for _, o in s.data.pen do if o.creatureId == "Emberbrush" then hasEmber = true end end
	t.ok(hasEmber)
end))

t.test("pen over capacity (old save, lost pass) never deletes, never grows", Env.hardPen(function()
	local s, ctx = newSession(), ctxAt(NOW)
	for _ = 1, 8 do tame(s, ctx, "PuffBun") end
	s.data.upgrades.PenSpace = 1
	s.passes.BiggerPen = true
	t.eq(E.penCapacity(s), 18)
	s.passes.BiggerPen = nil
	for i = 1, 3 do s.data.pen[#s.data.pen + 1] = { uid = "x" .. i, creatureId = "PuffBun", rarity = "Common", finish = "None", tamedAt = 0, islandId = "Meadow" } end
	t.eq(#s.data.pen, 11)
	tame(s, ctx, "Emberbrush")
	t.eq(#s.data.pen, 11)
end))

t.test("income: multipliers, passes and boosts", function()
	local s, ctx = newSession(), ctxAt(NOW)
	tame(s, ctx, "Emberbrush", "Prism") -- 6 x 5 (Gold) = 30
	t.eq(E.incomePerSecond(s, NOW), 30)
	E.setPass(s, "DoubleCoins", true)
	t.eq(E.incomePerSecond(s, NOW), 60)
	E.addBoost(s, ctx, "Invite", 1800)
	t.eq(E.incomePerSecond(s, NOW), 120)
	t.eq(E.incomePerSecond(s, NOW + 1801), 60, "invite expires")
	s.data.rebirths = 2 -- 12 Dec: x2 per rebirth
	t.eq(E.incomePerSecond(s, NOW + 1801), 240)
	s.data.rebirthPerks = { Income = 2 } -- +25% per level
	t.near(E.incomePerSecond(s, NOW + 1801), 360, 1e-9)
	s.data.rebirthPerks = {}
	s.data.indexRewards.Meadow = true
	t.near(E.incomePerSecond(s, NOW + 1801), 264, 1e-9) -- 30 x 2 (pass) x 4 (rebirths) x 1.1 (Meadow set)
	E.setPass(s, "Nonsense", true)
	E.setPass(s, "LuckyLure", true) -- a Product, not a pass
	t.eq(s.passes.Nonsense, nil); t.eq(s.passes.LuckyLure, nil)
end)

t.test("luck sources: boost, storm, cap; VIP gives none (robux12: a pass holds nothing random)", function()
	local s, ctx = newSession(), ctxAt(NOW)
	t.eq(E.luck(s, ctx), 1)
	E.setPass(s, "VIP", true)
	E.addBoost(s, ctx, "Luck", 600)
	t.near(E.luck(s, ctx), 2, 1e-9)
	ctx.paintStorm = true
	t.near(E.luck(s, ctx), 4, 1e-9)
	t.eq(E.luck(s, ctx, 100), 10)
	local later = ctxAt(NOW + 601)
	t.near(E.luck(s, later), 1, 1e-9)
end)

t.test("addBoost stacks time and validates", function()
	local s, ctx = newSession(), ctxAt(NOW)
	E.addBoost(s, ctx, "Luck", 100)
	E.addBoost(s, ctx, "Luck", 100)
	t.eq(s.data.boosts.luckUntil, NOW + 200)
	t.ok(not pcall(E.addBoost, s, ctx, "Bogus", 10))
	t.ok(not pcall(E.addBoost, s, ctx, "Luck", -5))
end)

t.test("tick pays pen income silently and moves funnel", function()
	local s, ctx = newSession(), ctxAt(NOW)
	t.eq(E.tick(s, ctx, 1), 0)
	tame(s, ctx, "PuffBun")
	s.data.coins, s.data.lifetimeCoins = 0, 0 -- drop the first-catch bonus
	s.queue.dirty = {}
	t.eq(E.tick(s, ctx, 1), 1)
	t.eq(s.data.coins, 1); t.eq(s.data.lifetimeCoins, 1)
	t.eq(s.queue.dirty.coins, nil, "no per-second coin patch")
	t.eq(s.data.funnelStep, Engine.Funnel.FirstIncome)
	t.eq(s.data.stats.playSeconds, 2)
end)

t.test("buyUpgrade: invalid, coins, success, max level", function()
	local s, ctx = newSession(), ctxAt(NOW)
	t.eq(E.buyUpgrade(s, ctx, "Bogus").code, "Invalid")
	-- pass 4: the Fire Rate stand opens with the first tame, the others with their stage (Config.Unlocks)
	s.data.coins = 1e6
	local locked = E.buyUpgrade(s, ctx, "FireRate")
	t.eq(locked.code, "Locked"); t.eq(locked.data.featureId, "StandFireRate"); t.eq(s.data.coins, 1e6)
	tame(s, ctx, "PuffBun")
	t.eq(E.buyUpgrade(s, ctx, "PaintStrength").code, "Locked", "Paint Power opens at Clover Steps")
	Env.openStages(s, 2)
	s.data.coins = 1e6
	t.ok(E.buyUpgrade(s, ctx, "PaintStrength").ok)
	s.data.coins = 0
	t.eq(E.buyUpgrade(s, ctx, "FireRate").code, "NotEnoughCoins")
	s.data.coins = 40
	local r = E.buyUpgrade(s, ctx, "FireRate")
	t.ok(r.ok); t.eq(r.data.newLevel, 2); t.eq(r.data.coins, 0); t.eq(s.data.upgrades.FireRate, 2)
	t.eq(s.data.funnelStep, Engine.Funnel.FirstUpgrade)
	t.near(E.getUpgradeValue(s, "FireRate"), 2.9, 1e-9)
	s.data.coins = 1e12
	for _ = 1, 20 do E.buyUpgrade(s, ctx, "FireRate") end
	t.eq(s.data.upgrades.FireRate, 12)
	t.eq(E.buyUpgrade(s, ctx, "FireRate").code, "MaxLevel")
end)

t.test("islands no longer unlock by tames, range or coins: only their stage 1 gate does", function()
	local s, ctx = newSession(), ctxAt(NOW)
	for _ = 1, 5 do tame(s, ctx, "PuffBun") end
	t.ok(not E.isIslandUnlocked(s, "Candy"), "3 tames used to open Candy")
	for _, id in { "Candy", "Crystal", "Storm" } do
		t.eq(E.unlockIsland(s, ctx, id).code, "Invalid", "UnlockIsland is retired: " .. id)
		t.eq(next(Config.IslandById[id].unlock), nil, id .. " unlock is empty")
	end
	local st = E.islandStatus(s, "Candy")
	t.ok(st ~= nil and not st.unlocked and not st.requirementsMet and st.coins == Config.StageById.Candy_01.gate[1].amount)
end)

t.test("rebirth: closed below stage 40, then cost, resets coins and upgrades only, keeps everything else", function()
	local s, ctx = newSession(), ctxAt(NOW)
	for _ = 1, 3 do tame(s, ctx, "PuffBun") end
	s.data.upgrades.FireRate = 5
	s.data.upgrades.PenSpace = 4
	s.data.indexRewards.Meadow = true
	s.data.coins = 1e15
	t.eq(E.rebirth(s, ctx).code, "Locked", "stage 40 not reached")
	Env.openStages(s, 40); E.syncIslands(s)
	s.data.stageVisited.Meadow_03 = true; s.data.chests.Meadow_01 = true; s.data.lastStage = "Candy_05"
	local cost1 = Config.Economy.rebirth.costSchedule[1]
	s.data.coins = cost1 - 1
	t.eq(E.rebirth(s, ctx).code, "NotEnoughCoins")
	s.data.coins = cost1
	t.eq(E.rebirth(s, ctx, "Bogus").code, "Invalid", "unknown perk")
	t.eq(s.data.coins, cost1, "nothing spent on a refused rebirth")
	local lifetime = s.data.lifetimeCoins
	E.takePatches(s, NOW)
	local r = E.rebirth(s, ctx)
	t.ok(r.ok); t.eq(r.data.rebirths, 1); t.eq(r.data.multiplier, 2)
	t.eq(r.data.perkId, "Income", "no perk asked: the default"); t.eq(r.data.perkLevel, 1)
	t.eq(s.data.coins, 0); t.eq(#s.data.pen, 3)
	t.eq(s.data.upgrades.FireRate, 5, "pass 4 (design 9.4): a rebirth keeps every stand")
	t.eq(s.data.upgrades.PenSpace, 4, "Pen Space is kept (tester, 12 Dec)")
	-- Cameron, 11 Dec: stage progress survives a rebirth.
	t.ok(s.data.stages.Candy_20, "stages kept"); t.eq(s.data.highestStage, 40); t.ok(s.data.islands.Candy, "islands kept")
	t.ok(s.data.stageVisited.Meadow_03 and s.data.chests.Meadow_01); t.eq(s.data.lastStage, "Candy_05")
	t.ok(s.data.indexRewards.Meadow); t.eq(s.data.index.PuffBun.count, 3)
	t.eq(s.data.lifetimeCoins, lifetime)
	local seen = {}
	for _, p in E.takePatches(s, NOW) do seen[p.path[1]] = true end
	t.ok(seen.coins and seen.upgrades and seen.rebirths and seen.rebirthPerks and seen.incomePerSecond and not seen.stages)
	local cost2 = Config.Economy.rebirth.costSchedule[2]
	s.data.coins = cost2 - 1
	t.eq(E.rebirth(s, ctx, "Luck").code, "NotEnoughCoins")
	s.data.coins = cost2
	local r2 = E.rebirth(s, ctx, "Luck")
	t.ok(r2.ok); t.eq(r2.data.multiplier, 4); t.eq(s.data.rebirthPerks.Luck, 1); t.eq(s.data.rebirthPerks.Income, 1)
	-- a maxed perk cannot be picked; the default falls through to the next perk that is not maxed
	s.data.rebirthPerks.Luck = 10
	s.data.coins = 1e300
	t.eq(E.rebirth(s, ctx, "Luck").code, "MaxLevel")
	s.data.rebirthPerks.Income = 20
	local r3 = E.rebirth(s, ctx)
	t.ok(r3.ok); t.eq(r3.data.perkId, "Paint")
	-- endgame: rebirths repeat for ever, each dearer
	t.ok(E.rebirthInfo(s).cost > Config.Economy.rebirth.costSchedule[3])
end)

t.test("rebirth perks feed income, luck, paint and pen capacity", function()
	local s, ctx = newSession(), ctxAt(NOW)
	tame(s, ctx, "Emberbrush")
	local income, luck, paint, cap = E.incomePerSecond(s, NOW), E.luck(s, ctx), E.getUpgradeValue(s, "PaintStrength"), E.penCapacity(s)
	s.data.rebirthPerks = { Income = 1, Luck = 2, Paint = 3, Pen = 2 }
	t.near(E.incomePerSecond(s, NOW), income * 1.25, 1e-9)
	t.near(E.luck(s, ctx), luck * 1.2, 1e-9)
	t.near(E.luck(s, ctx, 100), 10, 0, "global cap kept")
	-- pass 4: the stand value is the stand alone; the Paint perk reaches the blaster through the Perks stat provider
	t.near(E.getUpgradeValue(s, "PaintStrength"), paint, 1e-9)
	t.near(E.damageBonus(s), 0.3, 1e-9)
	t.eq(E.penCapacity(s), cap + 2)
	local info = E.rebirthInfo(s)
	t.eq(info.open, false); t.eq(info.nextMultiplier, 2); t.eq(#info.perks, #Config.Economy.rebirth.perks)
end)

t.test("over capacity: the best penCapacity creatures earn, the rest rest (shown by restingUids)", function()
	local s, ctx = newSession(), ctxAt(NOW)
	for _ = 1, 8 do tame(s, ctx, "PuffBun") end
	t.eq(#E.restingUids(s), 0)
	-- an old save: 3 extra Emberbrush pushed in over capacity
	for i = 1, 3 do
		table.insert(s.data.pen, { uid = "e" .. i, creatureId = "Emberbrush", rarity = "Rare", finish = "None", tamedAt = 0, islandId = "Meadow", stageOrder = 1, petXp = 0 })
	end
	t.eq(#s.data.pen, 11); t.eq(E.penCapacity(s), 8)
	t.eq(E.incomePerSecond(s, NOW), 3 * 6 + 5 * 1, "the 3 Rares and the 5 best Commons earn")
	t.eq(#E.restingUids(s), 3)
	s.passes.BiggerPen = true
	t.eq(E.incomePerSecond(s, NOW), 3 * 6 + 8, "room again: everyone earns")
	t.eq(#E.restingUids(s), 0)
end)

t.test("release pays 30 s of income and removes from pen, index stays", function()
	local s, ctx = newSession(), ctxAt(NOW)
	local r = tame(s, ctx, "Emberbrush")
	s.data.coins = 0
	local out = E.release(s, ctx, r.uid)
	t.ok(out.ok); t.eq(out.data.coinsGained, 180); t.eq(s.data.coins, 180); t.eq(#s.data.pen, 0)
	t.eq(s.data.index.Emberbrush.count, 1)
	t.eq(E.release(s, ctx, r.uid).code, "Invalid")
end)

t.test("egg shop: deterministic, stock, restock reset, rare slot price", function()
	local s, ctx = newSession(), ctxAt(NOW)
	local a = E.eggShopState(s, ctx)
	local b = E.eggShopState(s, ctx)
	t.eq(#a.slots, 4)
	for i = 1, 4 do t.eq(a.slots[i].eggId, b.slots[i].eggId) end
	t.eq(a.slots[1].eggId, "MeadowPod"); t.eq(a.slots[4].eggId, "PrismPod"); t.eq(a.slots[4].price, 750)
	t.eq(a.slots[1].stock, 3); t.eq(a.slots[4].stock, 1)
	t.eq(a.restockAt, (math.floor(NOW / 900) + 1) * 900)
	s.data.coins = 100000
	t.ok(E.buyEgg(s, ctx, 1).ok)
	t.eq(E.eggShopState(s, ctx).slots[1].stock, 2)
	t.ok(E.buyEgg(s, ctx, 4).ok)
	t.eq(E.buyEgg(s, ctx, 4).code, "OutOfStock")
	t.eq(E.buyEgg(s, ctx, 9).code, "Invalid")
	t.eq(E.buyEgg(s, ctx, 0).code, "Invalid")
	local later = ctxAt(NOW + 901)
	t.eq(E.eggShopState(s, later).slots[4].stock, 1, "restock resets")
	local w = E.eggShopWire(E.eggShopState(s, later))
	-- the wire form is additive: poolIsland and incomeEach ride along (Remotes EggShopState), nothing internal does
	t.eq(w.slots[1].poolIsland, "Meadow")
	t.ok(type(w.slots[1].incomeEach) == "number" and w.slots[1].incomeEach > 0)
	t.eq(w.slots[1].luckBonus, nil)
	t.eq(w.slots[1].stageOrder, nil)
end)

t.test("egg shop: unlocked islands change the pool, rare slot scales", function()
	local s, ctx = newSession(), ctxAt(NOW)
	s.data.islands.Candy = true; s.data.islands.Crystal = true
	local st = E.eggShopState(s, ctx)
	for i = 1, 3 do t.ok(st.slots[i].eggId == "MeadowPod" or st.slots[i].eggId == "CandyPod" or st.slots[i].eggId == "CrystalPod") end
	t.eq(st.slots[4].price, 60000 * 5)
	t.eq(st.slots[4].poolIsland, "Crystal")
end)

t.test("buyEgg: not enough coins leaves everything untouched; rare slot never below Rare", function()
	local s, ctx = newSession(), ctxAt(NOW)
	local price = E.eggShopState(s, ctx).slots[1].price
	s.data.coins = price - 1
	t.eq(E.buyEgg(s, ctx, 1).code, "NotEnoughCoins")
	t.eq(s.data.coins, price - 1); t.eq(#s.data.pen, 0)
	s.data.coins = 1e9
	for seed = 1, 60 do
		local s2 = newSession(NOW, 5000 + seed)
		s2.data.coins = 1e9
		local r = E.buyEgg(s2, ctxAt(NOW, seed), 4)
		t.ok(r.ok)
		local rank = Config.RarityById[r.data.rarity].rank
		t.ok(rank >= 3, "rare slot gave " .. r.data.rarity)
		t.eq(r.data.source, "Egg")
	end
end)

t.test("egg odds: a hub pod rolls the band of the stage it is priced from (pass 4)", function()
	local counts = { Common = 0, Uncommon = 0, Rare = 0, Epic = 0 }
	local n = 6000
	for i = 1, n do
		local s = newSession(NOW, 1)
		Env.openStages(s, 10) -- hub pods roll Meadow_08: band B, 68 / 25 / 6 / 1
		s.data.coins = 1e9
		local r = E.buyEgg(s, ctxAt(NOW, i), 1)
		t.ok(r.ok)
		counts[r.data.rarity] = (counts[r.data.rarity] or 0) + 1
	end
	t.near(counts.Common / n, 0.68, 0.03)
	t.near(counts.Uncommon / n, 0.25, 0.03)
	t.near(counts.Epic / n, 0.01, 0.006)
	t.eq(counts.Legendary, nil, "no Legendary before Meadow_11")
	t.eq(counts.Mythic, nil); t.eq(counts.Secret, nil)
end)

t.test("daily gift: streak, reset, cycle, rewards", function()
	local s = newSession()
	local day0 = 20000
	local c0 = ctxAt(day0 * 86400 + 100)
	local r1 = E.claimDaily(s, c0)
	t.ok(r1.ok); t.eq(r1.data.day, 1); t.eq(r1.data.reward.coins, 100)
	t.eq(r1.data.nextClaimAt, (day0 + 1) * 86400)
	t.eq(E.claimDaily(s, ctxAt(day0 * 86400 + 80000)).code, "AlreadyClaimed")
	local r2 = E.claimDaily(s, ctxAt((day0 + 1) * 86400 + 5))
	t.eq(r2.data.day, 2); t.eq(r2.data.reward.kind, "LuckBoost")
	t.ok(s.data.boosts.luckUntil > 0)
	local r3 = E.claimDaily(s, ctxAt((day0 + 2) * 86400))
	t.eq(r3.data.day, 3)
	local r4 = E.claimDaily(s, ctxAt((day0 + 3) * 86400))
	t.eq(r4.data.reward.kind, "Egg"); t.ok(r4.data.reward.tame ~= nil); t.eq(r4.data.reward.tame.source, "Egg")
	-- pass 4: one missed day is forgiven once a week (the grace), a second miss in the same week resets
	local r5 = E.claimDaily(s, ctxAt((day0 + 5) * 86400))
	t.eq(r5.data.day, 5); t.eq(r5.data.reward.grace, true); t.eq(s.data.daily.graceDay, day0 + 5)
	local r6 = E.claimDaily(s, ctxAt((day0 + 7) * 86400))
	t.eq(r6.data.day, 1, "the grace was used this week"); t.eq(r6.data.reward.grace, false)
	t.eq(s.data.daily.best, 5)
	-- two missed days always reset
	t.eq(E.claimDaily(s, ctxAt((day0 + 10) * 86400)).data.day, 1)
	-- full cycle wraps
	local d = day0 + 10
	for i = 1, 6 do E.claimDaily(s, ctxAt((d + i) * 86400)) end
	t.eq(s.data.daily.streak, 7)
	t.eq(s.data.pods.shiny, 1, "every 7th day banks a Shiny Pod")
	local r8 = E.claimDaily(s, ctxAt((d + 7) * 86400))
	t.eq(r8.data.day, 1); t.eq(s.data.daily.streak, 8, "the streak keeps counting past 7")
end)

t.test("daily gift coins scale with income, min applies", function()
	local s = newSession()
	for _ = 1, 5 do tame(s, ctxAt(NOW), "Emberbrush") end -- 30/s -> 600 s = 18000
	local r = E.claimDaily(s, ctxAt(NOW))
	t.eq(r.data.reward.coins, 18000)
end)

t.test("offline: computed on load, capped, claimable once", function()
	local s, ctx = newSession(), ctxAt(NOW)
	for _ = 1, 4 do tame(s, ctx, "PuffBun") end -- 4/s
	s.data.coins = 0
	s.data.lastOnlineAt = NOW - 3600
	E.onLoad(s, ctx)
	-- Retention.offline: 30% (pass 9; was 40%) for up to 2 hours
	t.eq(s.data.offline.pendingCoins, 4 * 0.3 * 3600)
	t.eq(s.data.offline.pendingSeconds, 3600)
	t.eq(s.data.stats.sessions, 1)
	local c = E.claimOffline(s, ctx)
	t.ok(c.ok); t.eq(c.data.coins, 4320); t.eq(s.data.coins, 4320)
	t.eq(E.claimOffline(s, ctx).code, "NotReady")
	-- cap
	s.data.lastOnlineAt = NOW - 100 * 3600
	E.onLoad(s, ctx)
	t.eq(s.data.offline.pendingSeconds, 2 * 3600)
	t.eq(s.data.offline.pendingCoins, 4 * 0.3 * 2 * 3600)
	-- under two minutes away: nothing
	local quick = newSession(); tame(quick, ctx, "PuffBun"); quick.data.lastOnlineAt = NOW - 119
	E.onLoad(quick, ctx)
	t.eq(quick.data.offline.pendingCoins, 0)
	-- brand new player: nothing
	local fresh = newSession()
	E.onLoad(fresh, ctx)
	t.eq(fresh.data.offline.pendingCoins, 0)
	-- clock going backwards never pays
	local back = newSession(); back.data.lastOnlineAt = NOW + 5000
	tame(back, ctx, "PuffBun"); E.onLoad(back, ctx)
	t.eq(back.data.offline.pendingCoins, 0)
end)

t.test("index reward: needs full set, once, boosts income", function()
	local s, ctx = newSession(), ctxAt(NOW)
	t.eq(E.claimIndexReward(s, ctx, "Meadow").code, "NotReady")
	t.eq(E.claimIndexReward(s, ctx, "Home").code, "Invalid")
	t.eq(E.claimIndexReward(s, ctx, "Narnia").code, "Invalid")
	-- The Meadow set is every Common..Legendary Meadow species (23 since the pass 4 pets).
	for _, c in Config.Creatures do
		if c.island == "Meadow" and c.id ~= "Bloomtrunk" then tame(s, ctx, c.id) end
	end
	t.eq(E.claimIndexReward(s, ctx, "Meadow").code, "NotReady", "Bloomtrunk still missing")
	tame(s, ctx, "Bloomtrunk")
	local before = E.incomePerSecond(s, NOW)
	local r = E.claimIndexReward(s, ctx, "Meadow")
	t.ok(r.ok); t.eq(r.data.boost, 0.1)
	t.near(E.incomePerSecond(s, NOW), before * 1.1, 1e-9)
	t.eq(E.claimIndexReward(s, ctx, "Meadow").code, "AlreadyClaimed")
end)

t.test("settings whitelist", function()
	local s = newSession()
	E.setSetting(s, "music", false)
	t.eq(s.data.settings.music, false)
	E.setSetting(s, "coins", true)
	t.eq((s.data.settings :: any).coins, nil)
	E.setSetting(s, "sfx", "yes" :: any)
	t.eq(s.data.settings.sfx, true)
end)

t.test("receipts: dedupe and prune to PlayerData.RECEIPTS_KEPT", function()
	local s = newSession()
	t.ok(E.markReceipt(s, ctxAt(NOW), "a"))
	t.ok(not E.markReceipt(s, ctxAt(NOW + 1), "a"))
	for i = 1, 320 do E.markReceipt(s, ctxAt(NOW + 10 + i), "r" .. i) end
	local n = 0
	for _ in s.data.receipts do n += 1 end
	t.eq(n, 300)
	t.ok(s.data.receipts.r320 ~= nil and s.data.receipts.a == nil)
end)

t.test("funnel only moves forward; recordShot", function()
	local s = newSession()
	E.recordShot(s, false)
	t.eq(s.data.funnelStep, 3)
	E.recordShot(s, true)
	t.eq(s.data.funnelStep, 4); t.eq(s.data.stats.shots, 2); t.eq(s.data.stats.hits, 1)
	t.ok(E.funnel(s, 9)); t.ok(not E.funnel(s, 5))
	t.eq(#s.queue.funnel, 3)
end)

t.test("takePatches: dirty paths become client state patches, derived fields follow", function()
	local s, ctx = newSession(), ctxAt(NOW)
	tame(s, ctx, "PuffBun")
	local patches = E.takePatches(s, NOW)
	local seen = {}
	for _, p in patches do seen[p.path[1]] = p.value end
	t.eq(#seen.pen, 1); t.eq(seen.incomePerSecond, 1); t.eq(seen.penCapacity, 8); t.eq(seen.stats.tames, 1)
	t.eq(#E.takePatches(s, NOW), 0, "cleared")
	E.setSetting(s, "music", false)
	t.eq(E.takePatches(s, NOW)[1].path[1], "settings")
end)

t.test("save round trip through JSON and migrate keeps everything", function()
	local s, ctx = newSession(), ctxAt(NOW)
	for _, id in { "PuffBun", "Emberbrush", "Tundrabell" } do tame(s, ctx, id, "Aurora") end
	s.data.coins = 1234.5
	local json = serde.encode("json", s.data :: any)
	local back = PlayerData.migrate(serde.decode("json", json), NOW + 5)
	local s2 = Engine.newSession(back :: any, 1001)
	t.eq(#s2.data.pen, #s.data.pen); t.eq(s2.data.coins, 1234.5) -- 3 tames (plus a level pod since pass 9 levels); t.eq(s2.data.index.Emberbrush.finishes.Aurora, true)
	t.eq(E.incomePerSecond(s2, NOW), E.incomePerSecond(s, NOW))
	t.ok(not pcall(PlayerData.migrate, { version = 99 }, NOW))
end)

t.test("session lock: acquire, steal stale, refuse live, lost lock", function()
	local rec, why = SessionLock.acquire(nil, "A", 1000)
	t.ok(rec ~= nil and rec.lockJobId == "A", tostring(why))
	local r2, w2 = SessionLock.acquire(rec, "B", 1000 + 60)
	t.eq(r2, nil); t.eq(w2, "Locked")
	local r3 = SessionLock.acquire(rec, "B", 1000 + 15 * 60)
	t.ok(r3 ~= nil and (r3 :: any).lockJobId == "B", "stale lock stolen at 15 min")
	local same = SessionLock.acquire(rec, "A", 1100)
	t.ok(same ~= nil, "own lock reacquired")
	local saved, w4 = SessionLock.save(r3, { coins = 1 }, "A", 2000, false)
	t.eq(saved, nil); t.eq(w4, "LockLost")
	local ok1 = SessionLock.save(r3, { coins = 1 }, "B", 2000, true)
	t.ok(ok1 ~= nil and (ok1 :: any).lockJobId == nil and (ok1 :: any).data.coins == 1)
	t.ok(SessionLock.acquire(ok1, "C", 2001) ~= nil, "released lock free at once")
end)

t.test("memory store + lock end to end across two servers", function()
	local store = MemoryStore.new()
	local function acquire(job: string, now: number): (any, string?)
		local why: string? = nil
		local res = store:update("u_1", function(old)
			local rec, reason = SessionLock.acquire(old, job, now)
			why = reason
			return rec
		end)
		return res, why
	end
	local _, w1 = acquire("A", 100); t.eq(w1, nil)
	local _, w2 = acquire("B", 200); t.eq(w2, "Locked")
	store:update("u_1", function(old) return SessionLock.save(old, { coins = 7 }, "A", 300, true) end)
	local res, w3 = acquire("B", 301)
	t.eq(w3, nil); t.eq(res.data.coins, 7); t.eq(res.lockJobId, "B")
end)

t.test("retry backs off exponentially and stops on Fatal", function()
	local waits: { number } = {}
	local n = 0
	local ok1, v = Retry.run(4, 1, function(s) table.insert(waits, s) end, function()
		n += 1
		return n == 3, "v" .. n
	end)
	t.ok(ok1); t.eq(v, "v3"); t.eq(table.concat(waits, ","), "1,2")
	waits = {}
	local ok2, e = Retry.run(3, 1, function(s) table.insert(waits, s) end, function() return false, "boom" end)
	t.ok(not ok2); t.eq(e, "boom"); t.eq(#waits, 2)
	local calls = 0
	Retry.run(5, 1, function() end, function() calls += 1; return false, "Fatal: bad" end)
	t.eq(calls, 1)
end)

t.test("devReset returns a profile to brand new and marks everything dirty", function()
	local s, ctx = newSession(), ctxAt(NOW)
	for _ = 1, 3 do tame(s, ctx, "PuffBun") end
	s.data.coins = 500
	local ref = s.data
	E.devReset(s, NOW)
	t.ok(ref == s.data, "same table")
	t.eq(#s.data.pen, 0); t.eq(s.data.coins, 0); t.eq(s.data.islands.Candy, nil); t.eq(s.data.stats.tames, 0)
	t.ok(s.queue.dirty.pen and s.queue.dirty.islands)
end)

t.test("devUnlock opens an island (through its stage 1) or a stage, and all earlier ones", function()
	local s = newSession()
	t.ok(E.devUnlock(s, "Storm"))
	t.ok(s.data.islands.Candy and s.data.islands.Crystal and s.data.islands.Storm)
	t.ok(not E.devUnlock(s, "Nowhere"))
end)

t.test("index boost comes from Config.Economy.indexSetBoost", function()
	t.eq(Config.Economy.indexSetBoost, 0.1)
	t.eq(Logic.IndexSets.totalBoost({ Meadow = true, Candy = true, Crystal = false }, 0.25), 0.5)
end)

return t.finish()
