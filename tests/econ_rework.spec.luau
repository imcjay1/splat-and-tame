--!strict
-- Economy rework (12 Dec): progress-priced hub eggs, gate-fraction rewards, Index first catches and milestones,
-- PetXp rewards, late-stage finish bonus, pet island tiers, spawn scaling, the over-capacity rule and the
-- shorter session lock. Every rule the rework adds has a test here (rebirth perks and costs are in
-- econ_engine/econ_logic, the pacing and stage data in contracts_stages).
local t = require("./lib/t")
local Env = require("./lib/econ_env")
local SessionLock = require("../src/Server/Data/SessionLock")
local PlayerData = require("../src/Shared/Contracts/PlayerData")
local Spawning = require("../src/Shared/Logic/Spawning")
local Config, Logic, E, NOW = Env.Config, Env.Logic, Env.E, Env.NOW
local newSession, ctxAt, tame = Env.newSession, Env.ctxAt, Env.tame
local Progress, EggShop, PetMath, Rolls = Logic.Progress, Logic.EggShop, Logic.PetMath, Logic.Rolls
local Stages, Economy = Config.Stages, Config.Economy

local function notified(s: any, key: string): any?
	for _, n in s.queue.notifies do
		if n.key == key then return n end
	end
	return nil
end
local function gate(id: string): number
	return Progress.gateCoins(Config.StageById[id])
end
local function rng(values: { number }): () -> number
	local i = 0
	return function(): number
		i += 1
		return values[((i - 1) % #values) + 1]
	end
end

------------------------------------------------------------------------------ hub eggs
t.test("hub pods: tame stays inside the pod's island, price follows progress", function()
	local ranges = { Meadow = { first = 1, last = 20 }, Candy = { first = 21, last = 40 }, Storm = { first = 61, last = 80 } }
	t.eq(EggShop.podStageOrder("Meadow", 1, 2, ranges), 1)
	t.eq(EggShop.podStageOrder("Meadow", 12, 2, ranges), 10)
	t.eq(EggShop.podStageOrder("Meadow", 75, 2, ranges), 20, "a Meadow pod on Thunderhead is a Meadow_20 creature")
	t.eq(EggShop.podStageOrder("Candy", 21, 2, ranges), 21, "never below the island's first stage")
	t.eq(EggShop.podStageOrder("Storm", 80, 2, ranges), 78)
	t.eq(EggShop.sig2(12345), 12000); t.eq(EggShop.sig2(0), 0)
end)

t.test("the audit exploit: a late player's pods cost a share of the next gate and give their island's creatures", function()
	local s, ctx = newSession(), ctxAt(NOW, 4)
	Env.openStages(s, 75); E.syncIslands(s)
	local state = E.eggShopState(s, ctx)
	local next = Progress.nextGateCoins(Stages, 75, Economy)
	for _, slot in state.slots do
		local isle = Config.IslandById[slot.poolIsland]
		t.ok(isle ~= nil)
		local last = 0
		for _, st in Stages do if st.island == slot.poolIsland then last = math.max(last, st.order) end end
		t.ok(slot.stageOrder <= last, slot.eggId .. " stays inside " .. slot.poolIsland)
		if slot.minRarity ~= nil then
			t.near(slot.price, EggShop.sig2(Config.Eggs.Shop.rareGateFraction * next), 1, "Prism at the next gate")
		elseif slot.poolIsland == "Storm" then
			t.near(slot.price, EggShop.sig2(Config.Eggs.Shop.podGateFraction * next), 1, "top pod at 0.35 x next gate")
		end
		t.ok(slot.price >= Config.EggById[slot.eggId].price, "never below the Eggs price")
	end
	-- buying one records the slot's stage, not highestStage - 2
	s.data.coins = 1e30
	local slot = state.slots[1]
	local r = E.buyEgg(s, ctx, 1)
	t.ok(r.ok)
	local owned = s.data.pen[#s.data.pen]
	t.eq(owned.stageOrder, slot.stageOrder)
end)

t.test("a brand-new player's pods still cost the floor price", function()
	local s, ctx = newSession(), ctxAt(NOW, 4)
	local state = E.eggShopState(s, ctx)
	for _, slot in state.slots do
		if slot.minRarity == nil then
			-- never below the pod's own price, and well under the first gate (pass 4: 640)
			t.ok(slot.price >= Config.EggById[slot.eggId].price, "floor")
			t.ok(slot.price < Config.StageById.Meadow_02.gate[1].amount, "a pod costs less than the first gate")
			t.eq(slot.stageOrder, 1)
		end
	end
end)

t.test("daily pod tames use the same island-capped stage", function()
	local s = newSession()
	Env.openStages(s, 70); E.syncIslands(s)
	local d = 20000
	s.data.daily = { streak = 3, lastClaimDay = d - 1, best = 3, graceDay = 0 } -- next claim is day 4: CandyPod
	local r = E.claimDaily(s, ctxAt(d * 86400 + 10, 7))
	t.ok(r.ok and r.data.reward.tame ~= nil)
	t.eq(r.data.reward.eggId, "CandyPod")
	local o
	for _, owned in s.data.pen do
		if owned.uid == r.data.reward.tame.uid then o = owned end
	end
	t.ok(o ~= nil and o.stageOrder >= 21 and o.stageOrder <= 40, "a Candy pod stays a Candy creature")
	-- pass 4: a player who has not reached Sugar Shelf gets their own island's pod instead
	local early = newSession()
	Env.openStages(early, 6)
	early.data.daily = { streak = 3, lastClaimDay = d - 1, best = 3, graceDay = 0 }
	local re = E.claimDaily(early, ctxAt(d * 86400 + 10, 7))
	t.eq(re.data.reward.eggId, "MeadowPod")
	t.eq(Config.CreatureById[re.data.reward.tame.creatureId].island, "Meadow")
end)

------------------------------------------------------------------------------ rewards
t.test("Progress: next gate, first-entry and chest coins are fractions of the next gate", function()
	local st = Config.StageById.Candy_05
	local next = gate("Candy_06")
	t.eq(Progress.nextGateCoins(Stages, st.order, Economy), next)
	local r: any = nil
	for _, x in st.firstEntry do if x.kind == "Coins" then r = x end end
	t.eq(Progress.firstEntryCoins(st, r, Stages, Economy, 1e30), math.floor(r.gateFraction * next), "income does not matter")
	t.eq(Progress.firstEntryCoins(st, { kind = "Coins", incomeSeconds = 10, min = 5 }, Stages, Economy, 3), 30, "old rows: seconds of income")
	t.eq(Progress.chestCoins(st, Stages, Economy), math.floor(Progress.chestFraction(st.order, 80, Economy) * next))
	-- the last stage scales off its own gate
	t.eq(Progress.nextGateCoins(Stages, 80, Economy), gate("Storm_20") * Economy.rewards.lastStageGrowth)
	-- a cheaper rebirth gate never shrinks the reward before it
	t.ok(Progress.nextGateCoins(Stages, 60, Economy) >= gate("Crystal_20"))
	t.near(Progress.chestFraction(1, 80, Economy), Economy.chest.gateFractionFirst, 1e-12)
	t.near(Progress.chestFraction(80, 80, Economy), Economy.chest.gateFractionLast, 1e-12)
end)

t.test("Engine pays the Progress numbers on first entry and chests", function()
	local s, ctx = newSession(), ctxAt(NOW)
	Env.openStages(s, 33)
	local st = Config.StageById.Candy_13
	local want = 0
	for _, r in st.firstEntry do
		if r.kind == "Coins" then want += Progress.firstEntryCoins(st, r, Stages, Economy, 0) end
	end
	local v = E.markStageVisited(s, ctx, "Candy_13")
	t.eq(v.reward.coins, want)
	t.eq(E.claimChest(s, ctx, "Candy_13").data.coins, Progress.chestCoins(st, Stages, Economy))
end)

t.test("PetXp first-entry reward banks XP on every equipped pet", function()
	local s, ctx = newSession(), ctxAt(NOW)
	s.data.level = Config.Progression.levelCap -- no level-up pods: the pen holds only the two pets
	Env.openStages(s, 23)
	local a = tame(s, ctx, "Glimmerhorn"); local b = tame(s, ctx, "Emberbrush")
	s.data.pets.slots = 2
	E.setPetEquipped(s, ctx, { a.uid, b.uid })
	local v = E.markStageVisited(s, ctx, "Candy_03")
	t.eq(v.reward.petXp, 100)
	for _, o in s.data.pen do
		t.eq(o.petXp, 100, o.creatureId)
	end
	-- pass 4: banked XP only qualifies a level; the level is bought (UpgradePet), so nothing levels up here
	t.eq(notified(s, "PetLevelUp"), nil)
	for _, o in s.data.pen do
		t.eq(o.petLevel, 1, o.creatureId)
	end
end)

t.test("nextRewards and chestCounts for the UI", function()
	local list = Progress.nextRewards(Stages, 30, 3)
	t.eq(#list, 3)
	t.eq(list[1].stagesAway, list[1].order - 30)
	t.ok(#list[1].kinds >= 1)
	local counts = Progress.chestCounts(Stages, { Meadow_01 = true, Meadow_02 = true, Candy_01 = true })
	t.eq(counts.Meadow.found, 2); t.eq(counts.Meadow.opened, 2); t.eq(counts.Meadow.total, 20)
	t.eq(counts.Candy.found, 1); t.eq(counts.all.found, 3); t.eq(counts.all.total, 80)
	t.eq(Progress.chestCounts(Stages, nil).Storm.found, 0)
end)

------------------------------------------------------------------------------ Index
t.test("first catch pays a share of the current gate, once per species", function()
	local s, ctx = newSession(), ctxAt(NOW)
	Env.openStages(s, 30)
	local base = Progress.indexRewardBase(Stages, 30, Economy)
	t.eq(base, gate("Candy_10"))
	local before = s.data.coins
	tame(s, ctx, "Taffycat")
	t.eq(s.data.coins - before, math.floor(Economy.index.firstCatchGateFraction.Epic * base))
	before = s.data.coins
	tame(s, ctx, "Taffycat")
	t.eq(s.data.coins, before, "no bonus for a repeat")
end)

t.test("Index milestones: every 3 species, granted once, cycle through the rewards", function()
	local s, ctx = newSession(), ctxAt(NOW)
	Env.openStages(s, 10)
	local every = Economy.index.milestoneEvery
	local ids = { "PuffBun", "Mudlet", "Emberbrush", "Glimmerhorn", "Hopsprout", "Burrowpup" }
	for i = 1, every - 1 do tame(s, ctx, ids[i]) end
	t.eq(s.data.indexMilestone, 0)
	tame(s, ctx, ids[every])
	t.eq(s.data.indexMilestone, 1)
	local n = notified(s, "IndexMilestone")
	t.ok(n ~= nil and n.params.milestone == 1 and n.params.reward.kind == Economy.index.milestoneRewards[1].kind)
	tame(s, ctx, ids[1]) -- a repeat changes nothing
	t.eq(s.data.indexMilestone, 1)
	for i = every + 1, 2 * every do tame(s, ctx, ids[i]) end
	t.eq(s.data.indexMilestone, 2)
	t.ok(s.data.boosts.luckUntil > NOW, "milestone 2 is a luck boost")
	local status = Progress.indexStatus(Config.Creatures, s.data.index, Economy)
	t.eq(status.species, 6); t.eq(status.reached, 2); t.eq(status.nextAt, 9)
	local list = Progress.milestoneList(Config.Creatures, s.data.index, Economy)
	t.eq(#list, math.floor(#Config.Creatures / every))
	t.ok(list[2].done and not list[3].done)
	t.eq(list[3].need, 9); t.eq(list[3].have, 6)
	-- client state carries the count
	t.eq((E.clientState(s, NOW) :: any).indexMilestone, 2)
end)

t.test("an old save with many species catches up its milestones on the next new species", function()
	local s, ctx = newSession(), ctxAt(NOW)
	for _, id in { "PuffBun", "Mudlet", "Emberbrush", "Glimmerhorn", "Hopsprout", "Burrowpup" } do
		s.data.index[id] = { count = 1, firstAt = 0, finishes = {} }
	end
	tame(s, ctx, "Mossloth")
	t.eq(s.data.indexMilestone, 2)
end)

------------------------------------------------------------------------------ finishes
t.test("Rolls.stageFinishBonus: no bonus at 1, the better finish wins", function()
	local F = Config.Finishes
	t.eq(Rolls.betterFinish(F, "WetPaint", "Prism"), "Prism")
	t.eq(Rolls.betterFinish(F, "Aurora", "None"), "Aurora")
	t.eq(Rolls.stageFinishBonus(F, "None", 1, nil, rng({ 0 })), "None")
	t.eq(Rolls.stageFinishBonus(F, "None", 1, 1, rng({ 0 })), "None")
	t.eq(Rolls.stageFinishBonus(F, "Prism", 1, 3, rng({ 0 })), "Stormglass", "rng 0 hits the rarest")
	t.eq(Rolls.stageFinishBonus(F, "Prism", 1, 3, rng({ 0.99 })), "Prism", "a miss keeps the roll")
end)

t.test("late stages roughly multiply finish chances by finishLuck", function()
	-- pass 4: the live roll is the island's variant roll (Rolls.rollTameVariant); finishLuck adds a second roll
	local T = Config.RarityTables
	local r = require("../src/Shared/Logic/Prng").new(42)
	local base, boosted = 0, 0
	for _ = 1, 400000 do
		if Rolls.rollTameVariant(T, "Storm", 1, nil, false, r) ~= "None" then base += 1 end
		if Rolls.rollTameVariant(T, "Storm", 1, 3, false, r) ~= "None" then boosted += 1 end
	end
	t.ok(boosted > base * 2.4 and boosted < base * 3.4, string.format("%d vs %d", boosted, base))
end)

t.test("grantTame applies the stage bonus to tag tames on late stages only", function()
	local s = newSession()
	local ctx = ctxAt(NOW)
	ctx.rng = rng({ 0 })
	local early = tame(s, ctx, "PuffBun", "None", { stageOrder = 5 })
	t.eq(early.finish, "None", "stage 5 has no bonus")
	local late = tame(s, ctx, "Pebblit", "None", { stageOrder = 19 })
	t.eq(late.finish, "Prism", "Meadow_19 rolls again: Gold is the best variant Puffmeadow has (pass 4)")
	local egg = tame(s, ctx, "Pebblit", "None", { stageOrder = 19, source = "Egg" })
	t.eq(egg.finish, "None", "eggs roll their own bonus")
end)

------------------------------------------------------------------------------ pets
t.test("pet traits scale with the island the creature came from", function()
	local P = Config.Pets
	local meadow = PetMath.traitValue("Epic", "None", 10, P, "Meadow")
	local storm = PetMath.traitValue("Epic", "None", 10, P, "Storm")
	t.near(meadow, 0.12 * 1.36, 1e-9)
	t.near(storm, meadow * P.islandTier.Storm, 1e-9)
	t.near(PetMath.traitValue("Epic", "None", 10, P), meadow, 1e-12, "no island: tier 1")
	t.eq(PetMath.islandTier("Nowhere", P), 1)
	local last = 0
	for _, id in { "Meadow", "Candy", "Crystal", "Storm" } do
		t.ok(P.islandTier[id] > last, id .. " tier rises")
		last = P.islandTier[id]
	end
end)

t.test("Engine pet buffs come from pet power (pass 4); a hand-over can neither raise nor lower them", function()
	local D4 = require("../src/Shared/Logic/Design4")
	local s, ctx = newSession(), ctxAt(NOW)
	local a = tame(s, ctx, "Thunderpaw", "None", { islandId = "Storm", stageOrder = 70 })
	s.data.pets.slots = 1
	E.setPetEquipped(s, ctx, { a.uid })
	local power = D4.petPower(Config.PetPower, Config.RarityTables.variants, { rarity = "Epic", finish = "None", petLevel = 1, star = 0, islandId = "Storm", stageIndex = 10 })
	local want = D4.petBoosts(Config.PetPower, "Paint", power, 0).Paint
	t.near(E.getPetBuffs(s).Paint, want, 1e-9)
	t.ok(want > D4.petBoosts(Config.PetPower, "Paint", D4.petPower(Config.PetPower, Config.RarityTables.variants, { rarity = "Epic", finish = "None", petLevel = 1, star = 0, islandId = "Meadow", stageIndex = 10 }), 0).Paint, "a Thunderhead pet beats the same Puffmeadow one")
	E.setPetBuffs(s, { Paint = 0.01 })
	t.near(E.getPetBuffs(s).Paint, want, 1e-9)
	E.setPetBuffs(s, { Paint = 7.5 })
	t.near(E.getPetBuffs(s).Paint, want, 1e-9)
	-- a bought level and a star raise it; a star also spreads to the other traits
	t.ok(E.setPetProgress(s, a.uid, { petLevel = 10, star = 1 }))
	local buffs = E.getPetBuffs(s)
	t.ok(buffs.Paint > want); t.ok(buffs.Coins > 0 and buffs.Luck > 0)
end)

------------------------------------------------------------------------------ spawns
t.test("Spawning: one player keeps the stage values, more players more creatures, faster", function()
	local cfg = Economy.spawn
	t.eq(Spawning.maxAlive(8, 1, cfg), 8); t.eq(Spawning.respawnSeconds(3, 1, cfg), 3)
	t.eq(Spawning.maxAlive(8, 2, cfg), 12); t.near(Spawning.respawnSeconds(3, 2, cfg), 2, 1e-9)
	t.eq(Spawning.maxAlive(8, 8, cfg), cfg.maxAliveCap); t.eq(Spawning.respawnSeconds(3, 8, cfg), cfg.minRespawnSeconds)
	t.eq(Spawning.maxAlive(12, nil, cfg), 12); t.eq(Spawning.maxAlive(8, 0 / 0, cfg), 8)
	local m, r = Spawning.forStage(Config.StageById.Meadow_20, 4, cfg)
	t.ok(m > Config.StageById.Meadow_20.maxAlive and r < Config.StageById.Meadow_20.respawnSeconds)
	-- per player the creatures on offer stay within a factor ~2 of solo play up to 8 players
	for n = 1, 8 do
		local perPlayer = Spawning.maxAlive(8, n, cfg) / n * (3 / Spawning.respawnSeconds(3, n, cfg))
		t.ok(perPlayer >= 8 * 0.45, n .. " players")
	end
end)

------------------------------------------------------------------------------ pen capacity
t.test("Pen.earningSet: within capacity everyone earns, over it the best earn", function()
	local pen = {
		{ uid = "a", v = 1 }, { uid = "b", v = 5 }, { uid = "c", v = 3 }, { uid = "d", v = 3 },
	} :: any
	local function v(o: any): number return o.v end
	local all = Logic.Pen.earningSet(pen, 4, v)
	t.ok(all.a and all.b and all.c and all.d)
	local two = Logic.Pen.earningSet(pen, 2, v)
	t.ok(two.b and two.c and not two.d and not two.a, "ties keep pen order")
	t.eq(next(Logic.Pen.earningSet(pen, 0, v)), nil)
end)

------------------------------------------------------------------------------ save data
t.test("PlayerData: new fields default, survive normalise and reach the client", function()
	local d = PlayerData.default(NOW)
	t.eq(d.indexMilestone, 0); t.eq(next(d.rebirthPerks), nil)
	local old: any = PlayerData.default(NOW)
	old.rebirthPerks = nil; old.indexMilestone = nil
	local m = PlayerData.migrate(old, NOW)
	t.eq(m.indexMilestone, 0); t.eq(type(m.rebirthPerks), "table")
	local junk: any = PlayerData.default(NOW)
	junk.rebirthPerks = { Income = 2.7, [5] = 3, Luck = -1, Paint = 0 / 0 }
	junk.indexMilestone = -4
	local n = PlayerData.migrate(junk, NOW)
	t.eq(n.rebirthPerks.Income, 2); t.eq(n.rebirthPerks.Luck, nil); t.eq(n.rebirthPerks.Paint, nil)
	t.eq(n.indexMilestone, 0)
	local cs = PlayerData.toClientState(n, 0, 8, {}, nil)
	t.eq(cs.rebirthPerks.Income, 2); t.eq(cs.indexMilestone, 0)
	-- rebirth keeps perks and milestones
	PlayerData.resetForRebirth(n, 0)
	t.eq(n.rebirthPerks.Income, 2)
end)

------------------------------------------------------------------------------ session lock
t.test("session lock: stale after 4 minutes, loaders wait longer than that", function()
	t.eq(SessionLock.STALE_SECONDS, 240)
	t.ok(SessionLock.LOAD_WAIT_SECONDS > SessionLock.STALE_SECONDS)
	t.ok(SessionLock.STALE_SECONDS >= 4 * SessionLock.HEARTBEAT_SECONDS, "4 missed autosaves before a lock is stale")
	local rec = SessionLock.acquire(nil, "A", 1000) :: any
	t.eq(select(2, SessionLock.acquire(rec, "B", 1000 + 239)), "Locked")
	t.ok(SessionLock.acquire(rec, "B", 1000 + 240) ~= nil, "stolen once stale")
	-- retry timing: until stale, between 3 and 15 s
	t.eq(SessionLock.retryAfter(rec, 1000 + 230), 11)
	t.eq(SessionLock.retryAfter(rec, 1000 + 10), 15)
	t.eq(SessionLock.retryAfter(rec, 1000 + 239), 3)
	t.eq(SessionLock.retryAfter(nil, 0), 3)
	-- a heartbeat (autosave) keeps it fresh
	local saved = SessionLock.save(rec, { coins = 1 }, "A", 1000 + 200, false) :: any
	t.eq(select(2, SessionLock.acquire(saved, "B", 1000 + 400)), "Locked")
end)

return t.finish()
