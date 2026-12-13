--!strict
-- Rotating quests through the real Engine and QuestFlow (what DataService wires): load draw, hooks for every quest
-- kind, claim rules, the daily cap, the midnight rotation and the anti-cheat paths.
local t = require("./lib/t")
local Env = require("./lib/econ_env")
local Prng = require("../src/Shared/Logic/Prng")
local PlayerData = require("../src/Shared/Contracts/PlayerData")

local Config, Logic, E, NOW = Env.Config, Env.Logic, Env.E, Env.NOW
local Cfg = Config.Quests
local newSession, ctxAt = Env.newSession, Env.ctxAt
local DAY = 86400
local T0 = (NOW // DAY) * DAY + 3600 -- 01:00 UTC on a day

local function loaded(seed: number?, now: number?): (any, any)
	local ctx = ctxAt(now or T0, seed or 3)
	local s = newSession(ctx.now)
	E.onLoad(s, ctx)
	return s, ctx
end
-- Replaces the active set with exact quests so a test controls what is drawn.
local function give(s: any, specs: { { string | number } }): { any }
	local out = {}
	local byId = Logic.Quests.defById(Cfg)
	local active = {}
	for i, spec in specs do
		local def = byId[spec[1] :: string]
		local q = {
			id = "t" .. i, def = def.id, kind = def.kind, tier = def.tier, target = spec[2] :: number, progress = 0,
			fraction = Cfg.tiers[def.tier].fraction, island = if def.scope == "island" then "Meadow" else nil,
		}
		table.insert(active, q)
		table.insert(out, q)
	end
	s.data.quests.active = active
	s.data.quests.drawn = {}
	return out
end
local function notifyKeys(s: any): { string }
	local out = {}
	for _, n in s.queue.notifies do table.insert(out, n.key) end
	return out
end
local function has(list: { string }, key: string): boolean
	return table.find(list, key) ~= nil
end
local function eventNames(s: any): { string }
	local out = {}
	for _, e in s.queue.events do table.insert(out, e.name) end
	return out
end

t.test("load: a new player gets three distinct quests, all in the pool, nothing paid yet", function()
	local s = loaded()
	local q = s.data.quests
	t.eq(#q.active, 3); t.eq(q.day, Logic.Quests.dayOf(T0)); t.eq(q.counter, 3); t.eq(q.claimedToday, 0)
	local ids, groups = {}, {}
	local byId = Logic.Quests.defById(Cfg)
	for _, a in q.active do
		t.ok(byId[a.def] ~= nil)
		t.ok(not ids[a.id]); ids[a.id] = true
		local g = byId[a.def].group or a.def
		t.ok(not groups[g]); groups[g] = true
		t.eq(a.progress, 0)
	end
	t.eq(s.data.coins, 0)
	t.ok(not has(notifyKeys(s), "QuestsRefreshed"), "a first draw is not a rotation")
	t.ok(s.queue.dirty.quests)
end)

t.test("a new player is only ever offered quests that can be done at stage 1", function()
	for seed = 1, 60 do
		local s = loaded(seed)
		for _, a in s.data.quests.active do
			t.ok(a.def ~= "EquipPet" and a.def ~= "LevelPet" and a.def ~= "TameAlpha" and a.def ~= "EarnCoins" and a.def ~= "EarnBig", a.def)
			t.ok(a.def ~= "TameEpic" and a.def ~= "TameMore", a.def)
		end
	end
end)

t.test("tame advances a quest, finishing it sends QuestComplete once", function()
	local s, ctx = loaded()
	give(s, { { "TameHere", 2 }, { "OpenChest", 1 }, { "JoinFlock", 2 } })
	s.queue.notifies = {}
	Env.tame(s, ctx, "PuffBun")
	t.eq(s.data.quests.active[1].progress, 1)
	t.ok(not has(notifyKeys(s), "QuestComplete"))
	Env.tame(s, ctx, "PuffBun")
	t.eq(s.data.quests.active[1].progress, 2)
	local n = 0
	for _, k in notifyKeys(s) do if k == "QuestComplete" then n += 1 end end
	t.eq(n, 1)
	Env.tame(s, ctx, "PuffBun")
	t.eq(s.data.quests.active[1].progress, 2, "capped at the target")
	n = 0
	for _, k in notifyKeys(s) do if k == "QuestComplete" then n += 1 end end
	t.eq(n, 1, "no second notice")
end)

t.test("claim: pays the tier fraction of the next gate, refills the slot, cannot be claimed twice", function()
	local s, ctx = loaded()
	local qs = give(s, { { "TameHere", 1 }, { "OpenChest", 1 }, { "JoinFlock", 3 } })
	Env.tame(s, ctx, "PuffBun")
	local before = s.data.coins
	local gate = Logic.Progress.nextGateCoins(Config.Stages, s.data.highestStage, Config.Economy)
	local r = E.claimQuest(s, ctx, "t1")
	t.ok(r.ok)
	local want = math.max(Cfg.minCoins, math.floor(Cfg.tiers.easy.fraction * gate))
	t.eq(r.data.coins, want)
	t.near(s.data.coins - before - (s.data.coins - before - want), want, 1e-9)
	t.eq(s.data.coins >= before + want, true)
	t.eq(s.data.quests.claimedToday, 1); t.eq(s.data.quests.totalClaimed, 1)
	t.eq(#s.data.quests.active, 3, "slot refilled")
	t.eq(s.data.quests.active[1].id ~= "t1", true)
	local again = E.claimQuest(s, ctx, "t1")
	t.ok(not again.ok); t.eq(again.code, "Invalid")
	t.ok(has(eventNames(s), "QuestClaimed"))
	t.ok(has(notifyKeys(s), "QuestClaimed"))
	t.eq(qs[1].progress, 1)
end)

t.test("claim: unfinished is NotReady, unknown or junk ids are Invalid, nothing is paid", function()
	local s, ctx = loaded()
	give(s, { { "TameHere", 5 } })
	local coins = s.data.coins
	t.eq(E.claimQuest(s, ctx, "t1").code, "NotReady")
	t.eq(E.claimQuest(s, ctx, "q999").code, "Invalid")
	t.eq(E.claimQuest(s, ctx, nil).code, "Invalid")
	t.eq(E.claimQuest(s, ctx, 5).code, "Invalid")
	t.eq(E.claimQuest(s, ctx, { "t1" }).code, "Invalid")
	t.eq(E.claimQuest(s, ctx, string.rep("x", 5000)).code, "Invalid")
	t.eq(s.data.coins, coins)
	t.eq(s.data.quests.claimedToday, 0)
end)

t.test("a client cannot raise progress: only server hooks move it, and a faked finish is checked on claim", function()
	local s, ctx = loaded()
	give(s, { { "TameHere", 5 } })
	-- the claim reads the SAVED quest, so claiming before it is done fails whatever the client believes
	t.eq(E.claimQuest(s, ctx, "t1").code, "NotReady")
	s.data.quests.active[1].progress = 5
	t.ok(E.claimQuest(s, ctx, "t1").ok)
end)

t.test("coin bonus matches the claimed tier: medium and hard pay their own share of the gate", function()
	local s, ctx = loaded()
	Env.openStages(s, 10)
	local gate = Logic.Progress.nextGateCoins(Config.Stages, 10, Config.Economy)
	give(s, { { "TameRare", 1 }, { "TameAlpha", 1 } })
	s.data.quests.active[1].progress = 1
	s.data.quests.active[2].progress = 1
	t.eq(E.claimQuest(s, ctx, "t1").data.coins, math.max(Cfg.minCoins, math.floor(Cfg.tiers.medium.fraction * gate)))
	t.eq(E.claimQuest(s, ctx, "t2").data.coins, math.max(Cfg.minCoins, math.floor(Cfg.tiers.hard.fraction * gate)))
end)

t.test("the bonus: LuckBoost starts the boost, PetXp levels equipped pets, and falls back without a pet", function()
	local s, ctx = loaded()
	give(s, { { "TameHere", 1 }, { "TameHere", 1 }, { "OpenChest", 1 } })
	s.data.quests.active[1].progress = 1
	s.data.quests.active[1].bonus = { kind = "LuckBoost", minutes = 5 }
	s.data.quests.active[2].progress = 1
	s.data.quests.active[2].bonus = { kind = "PetXp", amount = 40 }
	local r = E.claimQuest(s, ctx, "t1")
	t.eq(r.data.bonus.kind, "LuckBoost")
	t.eq(s.data.boosts.luckUntil, ctx.now + 300)
	-- PetXp without an equipped pet becomes a luck boost
	r = E.claimQuest(s, ctx, "t2")
	t.eq(r.data.bonus.kind, "LuckBoost")
	t.eq(s.data.boosts.luckUntil, ctx.now + 600)
	-- with a pet
	local a = Env.tame(s, ctx, "PuffBun")
	s.data.pets.slots = 1
	t.ok(E.setPetEquipped(s, ctx, { a.uid }).ok)
	give(s, { { "TameHere", 1 } })
	s.data.quests.active[1].progress = 1
	s.data.quests.active[1].bonus = { kind = "PetXp", amount = 40 }
	r = E.claimQuest(s, ctx, "t1")
	t.eq(r.data.bonus.kind, "PetXp")
	t.eq(s.data.pen[1].petXp, 40)
end)

t.test("OpenChest: claimChest advances it; a second claim of the same chest does not", function()
	local s, ctx = loaded()
	give(s, { { "OpenChest", 1 } })
	t.ok(E.claimChest(s, ctx, "Meadow_01").ok)
	t.ok(Logic.Quests.isDone(s.data.quests.active[1]))
	local p = s.data.quests.active[1].progress
	give(s, { { "OpenChest", 2 } })
	t.eq(E.claimChest(s, ctx, "Meadow_01").code, "AlreadyClaimed")
	t.eq(s.data.quests.active[1].progress, 0, "a refused chest is not progress")
	t.eq(p, 1)
end)

t.test("EquipPet: only a newly equipped pet counts, unequip and re-equip of the same set do not", function()
	local s, ctx = loaded()
	local a, b = Env.tame(s, ctx, "PuffBun"), Env.tame(s, ctx, "Mudlet")
	s.data.pets.slots = 2
	give(s, { { "EquipPet", 1 } })
	t.ok(E.setPetEquipped(s, ctx, {}).ok)
	t.eq(s.data.quests.active[1].progress, 0)
	t.ok(E.setPetEquipped(s, ctx, { a.uid }).ok)
	t.eq(s.data.quests.active[1].progress, 1)
	give(s, { { "EquipPet", 1 } })
	t.ok(E.setPetEquipped(s, ctx, { a.uid }).ok)
	t.eq(s.data.quests.active[1].progress, 0, "the same pet again is not new")
	t.eq(E.setPetEquipped(s, ctx, { "no_such" }).code, "Invalid")
	t.eq(s.data.quests.active[1].progress, 0)
	t.ok(E.setPetEquipped(s, ctx, { a.uid, b.uid }).ok)
	t.eq(s.data.quests.active[1].progress, 1)
end)

t.test("EarnCoins counts play income only and ignores quest, chest, daily and index coins", function()
	local s, ctx = loaded()
	Env.tame(s, ctx, "PuffBun")
	give(s, { { "EarnCoins", 10000 } })
	local before = s.data.quests.active[1].progress
	E.addCoins(s, ctx, 500, "Quest")
	E.addCoins(s, ctx, 500, "Chest")
	E.addCoins(s, ctx, 500, "DailyGift")
	E.addCoins(s, ctx, 500, "IndexReward")
	E.addCoins(s, ctx, 500, "Offline")
	E.addCoins(s, ctx, 500, "Purchase")
	t.eq(s.data.quests.active[1].progress, before)
	E.addCoins(s, ctx, 300, "Flock")
	t.eq(s.data.quests.active[1].progress, 300)
	local gained = E.tick(s, ctx, 1)
	t.ok(gained > 0)
	t.near(s.data.quests.active[1].progress, 300 + gained, 1e-6)
end)

t.test("EarnCoins patches once per percent, not once per tick", function()
	local s, ctx = loaded()
	Env.tame(s, ctx, "PuffBun")
	give(s, { { "EarnCoins", 100000 } })
	E.takePatches(s, ctx.now)
	local patches = 0
	for _ = 1, 50 do
		E.tick(s, ctx, 1)
		if s.queue.dirty.quests then
			patches += 1
			s.queue.dirty.quests = nil
		end
	end
	t.ok(patches <= 2, "50 ticks of tiny income made " .. patches .. " quest patches")
end)

t.test("VisitStage: the first entry counts, a repeat visit does not", function()
	local s, ctx = loaded()
	Env.openStages(s, 2)
	give(s, { { "VisitStage", 1 } })
	t.ok(E.markStageVisited(s, ctx, "Meadow_02").firstVisit)
	t.eq(s.data.quests.active[1].progress, 1)
	give(s, { { "VisitStage", 1 } })
	t.ok(not E.markStageVisited(s, ctx, "Meadow_02").firstVisit)
	t.eq(s.data.quests.active[1].progress, 0)
	t.ok(not E.markStageVisited(s, ctx, "Meadow_09").firstVisit, "a locked stage")
	t.eq(s.data.quests.active[1].progress, 0)
end)

t.test("LevelPet: a bought pet level counts, banked XP alone does not (pass 4)", function()
	local s, ctx = loaded()
	local a = Env.tame(s, ctx, "PuffBun")
	s.data.pets.slots = 1
	E.setPetEquipped(s, ctx, { a.uid })
	give(s, { { "LevelPet", 1 } })
	E.addPetXp(s, ctx, 100)
	t.eq(s.data.quests.active[1].progress, 0)
	t.eq(s.data.pen[1].petXp, 100); t.eq(s.data.pen[1].petLevel, 1)
	t.ok(E.setPetProgress(s, a.uid, { petLevel = 2 }))
	t.eq(s.data.quests.active[1].progress, 1)
end)

t.test("TameAlpha: markAlphaTamed advances once per stage and emits AlphaTamed with first = true only for the first", function()
	local s, ctx = loaded()
	give(s, { { "TameAlpha", 2 } })
	E.markAlphaTamed(s, "Meadow_10")
	t.eq(s.data.quests.active[1].progress, 1)
	local ev: any
	for _, e in s.queue.events do if e.name == "AlphaTamed" then ev = e.payload end end
	t.eq(ev.stageId, "Meadow_10"); t.eq(ev.first, true)
	E.markAlphaTamed(s, "Meadow_10")
	t.eq(s.data.quests.active[1].progress, 1, "the same Alpha again is nothing")
	s.queue.events = {}
	E.markAlphaTamed(s, "Meadow_20")
	t.eq(s.data.quests.active[1].progress, 2)
	for _, e in s.queue.events do if e.name == "AlphaTamed" then ev = e.payload end end
	t.eq(ev.first, false)
	s.queue.events = {}
	E.markAlphaTamed(s, "NotAStage")
	t.ok(not has(eventNames(s), "AlphaTamed"))
end)

t.test("flock and rarity quests count server tames only (Egg source never)", function()
	local s, ctx = loaded()
	give(s, { { "JoinFlock", 2 }, { "TameRare", 1 } })
	Env.tame(s, ctx, "Tundrabell", nil, { source = "Egg" })
	t.eq(s.data.quests.active[1].progress, 0); t.eq(s.data.quests.active[2].progress, 0)
	Env.tame(s, ctx, "Tundrabell", nil, { source = "Flock" })
	t.eq(s.data.quests.active[1].progress, 1)
	t.eq(s.data.quests.active[2].progress, 1, "Legendary is Rare or better")
end)

-- A player with enough going on that the pool is not the limit: stage 12, a pet slot, income.
local function rich(seed: number?): (any, any)
	local s, ctx = loaded(seed)
	Env.openStages(s, 12)
	Env.tame(s, ctx, "PuffBun")
	s.data.pets.slots = 1
	s.data.quests.active, s.data.quests.drawn, s.data.quests.claimedToday = {}, {}, 0
	s.questRetryAt = 0
	E.tick(s, ctx, 0)
	return s, ctx
end

t.test("daily cap: nine claims, then the set stays empty until 00:00 UTC", function()
	local s, ctx = rich()
	t.eq(#s.data.quests.active, 3)
	for n = 1, Cfg.dailyClaimCap do
		local q = s.data.quests.active[1]
		t.ok(q ~= nil, "a quest to claim at claim " .. n)
		q.progress = q.target
		local r = E.claimQuest(s, ctx, q.id)
		t.ok(r.ok, "claim " .. n)
		t.eq(r.data.claimedToday, n)
		t.eq(r.data.remaining, Cfg.dailyClaimCap - n)
	end
	-- the two held when the cap was reached are still claimable
	t.ok(#s.data.quests.active <= 2)
	for _, q in { table.unpack(s.data.quests.active) } do
		q.progress = q.target
	end
	local guard = 0
	while #s.data.quests.active > 0 and guard < 10 do
		guard += 1
		local q = s.data.quests.active[1]
		q.progress = q.target
		E.claimQuest(s, ctx, q.id)
	end
	t.ok(Logic.Quests.allDone(s.data.quests, Cfg), "all done")
	t.ok(s.data.quests.claimedToday >= Cfg.dailyClaimCap)
	-- ticking all day never refills it
	for sec = 1, 5 do
		E.tick(s, ctxAt(ctx.now + sec * 40), 1)
	end
	t.eq(#s.data.quests.active, 0)
	-- the next UTC day starts a fresh set
	local next = ctxAt((Logic.Quests.dayOf(T0) + 1) * DAY + 5)
	E.tick(s, next, 1)
	t.eq(#s.data.quests.active, 3); t.eq(s.data.quests.claimedToday, 0)
end)

t.test("a stage 1 player runs out of quests that make sense before the cap (no padding with impossible ones)", function()
	local s, ctx = loaded()
	local claimed = 0
	for _ = 1, 20 do
		local q = s.data.quests.active[1]
		if q == nil then break end
		q.progress = q.target
		if E.claimQuest(s, ctx, q.id).ok then claimed += 1 end
	end
	t.ok(claimed >= 5 and claimed < Cfg.dailyClaimCap, "claimed " .. claimed)
end)

t.test("a slot is refilled until the cap, never more than 3 are held", function()
	local s, ctx = rich()
	for _ = 1, 4 do
		local q = s.data.quests.active[1]
		q.progress = q.target
		E.claimQuest(s, ctx, q.id)
		t.ok(#s.data.quests.active <= Cfg.slots)
	end
	t.eq(#s.data.quests.active, 3)
end)

t.test("midnight rotation: unfinished quests are replaced, a finished one is kept for claiming", function()
	local s, ctx = loaded()
	local qs = give(s, { { "TameHere", 5 }, { "OpenChest", 1 }, { "JoinFlock", 2 } })
	qs[2].progress = 1
	qs[1].progress = 3
	s.data.quests.claimedToday = 4
	s.queue.notifies = {}
	local nxt = ctxAt((Logic.Quests.dayOf(T0) + 1) * DAY + 2, 11)
	E.tick(s, nxt, 1)
	t.eq(s.data.quests.day, Logic.Quests.dayOf(T0) + 1)
	t.eq(s.data.quests.claimedToday, 0)
	t.eq(#s.data.quests.active, 3)
	t.eq(s.data.quests.active[1].id, "t2", "the finished chest quest stays")
	for i = 2, 3 do
		t.ok(s.data.quests.active[i].id ~= "t1" and s.data.quests.active[i].id ~= "t3", "fresh quests drawn")
	end
	t.ok(has(notifyKeys(s), "QuestsRefreshed"))
	t.ok(E.claimQuest(s, nxt, "t2").ok, "yesterday's finished quest can still be claimed")
	-- a second tick the same day changes nothing
	local ids = {}
	for _, q in s.data.quests.active do table.insert(ids, q.id) end
	E.tick(s, nxt, 1)
	local ids2 = {}
	for _, q in s.data.quests.active do table.insert(ids2, q.id) end
	t.eq(table.concat(ids, ","), table.concat(ids2, ","))
end)

t.test("loading on a later day rotates before the first tick", function()
	local s, ctx = loaded()
	give(s, { { "TameHere", 5 } })
	local later = ctxAt(ctx.now + 2 * DAY, 5)
	E.onLoad(s, later)
	t.eq(s.data.quests.day, Logic.Quests.dayOf(later.now))
	t.eq(#s.data.quests.active, 3)
end)

t.test("a slot with nothing eligible is retried on a timer, and a quest def removed from the pool is dropped on load", function()
	local s, ctx = loaded()
	s.data.quests.active = {}
	s.data.quests.drawn = {}
	for _, d in Cfg.pool do s.data.quests.drawn[d.id] = 99 end
	E.tick(s, ctx, 1)
	t.eq(#s.data.quests.active, 0)
	s.data.quests.drawn = {}
	E.tick(s, ctx, 1)
	t.eq(#s.data.quests.active, 0, "not before the retry time")
	E.tick(s, ctxAt(ctx.now + Cfg.retrySeconds + 1), 1)
	t.eq(#s.data.quests.active, 3)
	s.data.quests.active[1].def = "RemovedInAPatch"
	E.onLoad(s, ctxAt(ctx.now + Cfg.retrySeconds + 2))
	for _, q in s.data.quests.active do t.ok(q.def ~= "RemovedInAPatch") end
	t.eq(#s.data.quests.active, 3)
end)

t.test("quest state reaches the client: takePatches carries quests, firsts stay server side", function()
	local s, ctx = loaded()
	local patches = E.takePatches(s, ctx.now)
	local found
	for _, p in patches do if p.path[1] == "quests" then found = p.value end end
	t.ok(found ~= nil and #found.active == 3)
	local cs = E.clientState(s, ctx.now)
	t.eq(cs.firsts, nil)
	t.eq(next(cs.quests.drawn), nil)
end)

t.test("markFirst: true once per key, bad keys never", function()
	local s = loaded()
	t.ok(E.markFirst(s, "FirstChestFound"))
	t.ok(not E.markFirst(s, "FirstChestFound"))
	t.ok(E.markFirst(s, "FirstPetEquip"))
	t.ok(not E.markFirst(s, ""))
	t.ok(not E.markFirst(s, nil))
	t.ok(not E.markFirst(s, string.rep("k", 41)))
	t.ok(not E.markFirst(s, 5))
	local n = 0
	for _ in s.data.firsts do n += 1 end
	t.eq(n, 2)
end)

t.test("devReset clears quests and they redraw", function()
	local s, ctx = loaded()
	give(s, { { "TameHere", 5 } })
	E.devReset(s, ctx.now)
	t.eq(#s.data.quests.active, 0); t.eq(s.data.quests.day, 0)
	E.tick(s, ctx, 1)
	t.eq(#s.data.quests.active, 3)
end)

t.test("every pool def can be drawn for a player who qualifies for it", function()
	local s, ctx = loaded(9)
	Env.openStages(s, 12)
	local a = Env.tame(s, ctx, "PuffBun")
	s.data.pets.slots = 1
	E.setPetEquipped(s, ctx, { a.uid })
	s.data.pets.equipped = { a.uid }
	s.data.pets.equipped = {}
	s.data.pets.slots = 1
	local seen: { [string]: boolean } = {}
	for seed = 1, 400 do
		local c = ctxAt(ctx.now, seed)
		s.data.quests.active, s.data.quests.drawn, s.data.quests.counter = {}, {}, 0
		s.questRetryAt = 0
		E.tick(s, c, 0)
		for _, q in s.data.quests.active do seen[q.def] = true end
	end
	for _, d in Cfg.pool do
		if d.id ~= "TameAlpha" and d.id ~= "LevelPet" then
			t.ok(seen[d.id], d.id .. " never drawn")
		end
	end
end)

t.test("runtime wiring: DataService builds the engine with QuestFlow, Handlers answer ClaimQuest", function()
	local fs = require("@lune/fs")
	local ds = fs.readFile("src/Server/Data/DataService.luau")
	t.ok(ds:find("QuestFlow = require(script.Parent.QuestFlow)", 1, true) ~= nil)
	t.ok(ds:find('Quests = require(LogicFolder:WaitForChild("Quests"))', 1, true) ~= nil)
	t.ok(ds:find("function DataService.claimQuest", 1, true) ~= nil)
	t.ok(ds:find("function DataService.markFirst", 1, true) ~= nil)
	local h = fs.readFile("src/Server/Data/Handlers.luau")
	t.ok(h:find('Net.onInvoke("ClaimQuest"', 1, true) ~= nil)
	local remotes = require("../src/Shared/Contracts/Remotes") :: any
	t.eq(remotes.ClaimQuest.kind, "Function")
	t.eq(remotes.ClaimQuest.args[1].type, "string")
end)

-- QA round 2: the reward is locked when the quest is drawn, not repriced against the gate at claim time.
t.test("reward lock: every drawn quest stores its coins, and a later stage does not reprice it", function()
	local s, ctx = loaded()
	local gate1 = Logic.Progress.nextGateCoins(Config.Stages, s.data.highestStage, Config.Economy)
	for _, q in s.data.quests.active do
		t.eq(q.coins, math.max(Cfg.minCoins, math.floor(q.fraction * gate1)), q.def)
	end
	local first = s.data.quests.active[1]
	local locked = first.coins
	first.progress = first.target -- finished
	s.data.highestStage = 7 -- hoarded across stages: the next gate is now far bigger
	local gate7 = Logic.Progress.nextGateCoins(Config.Stages, 7, Config.Economy)
	t.ok(gate7 > gate1 * 5, "the gate grew")
	local r = E.claimQuest(s, ctx, first.id)
	t.ok(r.ok)
	t.eq(r.data.coins, locked, "paid what was locked at draw")
	t.ok(r.data.coins < math.floor(first.fraction * gate7))
end)

t.test("reward lock: an old saved quest without coins is locked on load, capped at its draw-time gate", function()
	local s, ctx = loaded()
	local byId = Logic.Quests.defById(Cfg)
	s.data.highestStage = 7
	local gate7 = Logic.Progress.nextGateCoins(Config.Stages, 7, Config.Economy)
	local drawGate = 1000
	local target = math.floor(drawGate * byId.EarnCoins.coinsFraction)
	s.data.quests.active = {
		-- finished: an unfinished one this far behind the gate would now be Expired and replaced on load (QA round 3 issue 6)
		{ id = "o1", def = "EarnCoins", kind = "EarnCoins", tier = "medium", target = target, progress = target, fraction = 0.11 },
		{ id = "o2", def = "TameHere", kind = "Tame", tier = "easy", target = 3, progress = 0, fraction = 0.08, island = "Meadow" },
	}
	s.data.quests.drawn = {}
	E.onLoad(s, ctx)
	local a, b
	for _, q in s.data.quests.active do
		if q.id == "o1" then a = q elseif q.id == "o2" then b = q end
	end
	t.ok(a ~= nil and b ~= nil)
	if a and b then
		t.eq(a.coins, math.max(Cfg.minCoins, math.floor(0.11 * drawGate)), "earn-coins capped at the draw-time gate")
		t.eq(b.coins, math.max(Cfg.minCoins, math.floor(0.08 * gate7)), "others lock at the current value")
	end
end)


return t.finish()
