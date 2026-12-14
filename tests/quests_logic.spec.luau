--!strict
-- Rotating quests, pure rules: Logic/Quests (draw, advance, price, rotate), Config/Quests and its Schema checks,
-- and the PlayerData.quests normalise. The session glue is tests/quests_engine.spec.luau.
local t = require("./lib/t")
local Q = require("../src/Shared/Logic/Quests")
local Cfg = require("../src/Shared/Config/Quests") :: any
local Prng = require("../src/Shared/Logic/Prng")
local PlayerData = require("../src/Shared/Contracts/PlayerData")
local Schema = require("../src/Shared/Config/Schema")

local function ctxWith(over: { [string]: any }?): any
	local c: { [string]: any } = {
		position = 0, highestStage = 1, island = "Meadow", nextGate = 1000, equippedCount = 0,
		hasUnopenedChest = true, canEquip = false, hasIncome = true, canVisit = true, hasNewSpecies = true,
		hasLevelablePet = false, hasAlpha = false, rng = Prng.new(7),
	}
	for k, v in over or {} do
		c[k] = v
	end
	return c
end
local function quest(defId: string, target: number?, over: { [string]: any }?): any
	local d: any
	for _, p in Cfg.pool do
		if p.id == defId then
			d = p
		end
	end
	local q: { [string]: any } = {
		id = "q_" .. defId, def = defId, kind = d.kind, tier = d.tier, target = target or 5, progress = 0,
		fraction = Cfg.tiers[d.tier].fraction, island = if d.scope == "island" then "Meadow" else nil,
	}
	for k, v in over or {} do
		q[k] = v
	end
	return q
end
local function state(active: { any }?): any
	return { day = 100, claimedToday = 0, totalClaimed = 0, counter = 0, active = active or {}, drawn = {} }
end

t.test("time helpers: UTC day, countdown to 00:00 and the rounded-up Hh Mm", function()
	t.eq(Q.dayOf(86400 * 5 + 10), 5)
	t.eq(Q.secondsToRotation(86400 * 5), 86400)
	t.eq(Q.secondsToRotation(86400 * 5 + 86399), 1)
	local h, m = Q.hm(5 * 3600 + 12 * 60)
	t.eq(h, 5); t.eq(m, 12)
	h, m = Q.hm(5 * 3600 + 12 * 60 - 1) -- 11 m 59 s reads 12m, never 11m with seconds hidden
	t.eq(h, 5); t.eq(m, 12)
	h, m = Q.hm(1)
	t.eq(h, 0); t.eq(m, 1)
	h, m = Q.hm(0)
	t.eq(h, 0); t.eq(m, 0)
end)

t.test("Config.Quests: three slots, 30 claims a day (pass 9), every tier pays 3 to 15 percent", function()
	t.eq(Cfg.slots, 3); t.eq(Cfg.dailyClaimCap, 30)
	for name, tier in Cfg.tiers do
		t.ok(tier.fraction >= 0.03 and tier.fraction <= 0.15, name)
	end
	t.ok(Cfg.tiers.easy.fraction < Cfg.tiers.medium.fraction and Cfg.tiers.medium.fraction < Cfg.tiers.hard.fraction)
	t.ok(Cfg.earnReasons.PenIncome and Cfg.earnReasons.Flock)
	t.ok(not Cfg.earnReasons.Quest and not Cfg.earnReasons.Chest and not Cfg.earnReasons.IndexReward and not Cfg.earnReasons.Offline)
end)

t.test("Config.Quests: the pool covers every quest kind the brief lists", function()
	local seen: { [string]: boolean } = {}
	for _, d in Cfg.pool do
		seen[d.id] = true
		t.ok(Q.KINDS[d.kind], d.id .. " kind")
	end
	for _, id in { "TameHere", "TameRare", "OpenChest", "EquipPet", "EarnCoins", "VisitStage", "NewSpecies", "LevelPet", "TameAlpha", "JoinFlock" } do
		t.ok(seen[id], id)
	end
end)

t.test("Schema accepts the real quest config and rejects a bad one", function()
	local function load(): any
		return {
			Rarities = require("../src/Shared/Config/Rarities"), Finishes = require("../src/Shared/Config/Finishes"),
			Creatures = require("../src/Shared/Config/Creatures"), Islands = require("../src/Shared/Config/Islands"),
			Upgrades = require("../src/Shared/Config/Upgrades"), Eggs = require("../src/Shared/Config/Eggs"),
			Economy = require("../src/Shared/Config/Economy"), Products = require("../src/Shared/Config/Products"),
			Stages = require("../src/Shared/Config/Stages"), Pets = require("../src/Shared/Config/Pets"),
			Badges = require("../src/Shared/Config/Badges"), Quests = Cfg,
		}
	end
	t.eq(#Schema.validate(load()), 0)
	local bad = load()
	bad.Quests = { slots = 3, dailyClaimCap = 9, repeatCap = 3, petXpBonus = Cfg.petXpBonus, tiers = { easy = { fraction = 0.5 } },
		pool = { { id = "X", kind = "Nope", tier = "easy", weight = 1 } } }
	t.ok(#Schema.validate(bad) >= 2)
end)

t.test("targets scale with progress: tame counts and a share of the next gate", function()
	local here: any
	local earn: any
	for _, d in Cfg.pool do
		if d.id == "TameHere" then here = d elseif d.id == "EarnCoins" then earn = d end
	end
	-- pass 9 targets: TameHere 20 to 25, EarnCoins half the next gate
	t.eq(Q.targetFor(here, ctxWith({ position = 0 })), 20)
	t.eq(Q.targetFor(here, ctxWith({ position = 1 })), 25)
	local mid = Q.targetFor(here, ctxWith({ position = 0.5 }))
	t.ok(mid > 20 and mid < 25)
	t.eq(Q.targetFor(earn, ctxWith({ nextGate = 10000 })), 5000)
	t.eq(Q.targetFor(earn, ctxWith({ nextGate = 1 })), 1, "never below 1")
end)

t.test("eligibility: needs flags and minStage gate the pool", function()
	local byId = Q.defById(Cfg)
	t.ok(not Q.eligible(byId.OpenChest, ctxWith({ hasUnopenedChest = false })))
	t.ok(Q.eligible(byId.OpenChest, ctxWith()))
	t.ok(not Q.eligible(byId.EquipPet, ctxWith({ canEquip = false })))
	t.ok(Q.eligible(byId.EquipPet, ctxWith({ canEquip = true })))
	t.ok(not Q.eligible(byId.EarnCoins, ctxWith({ hasIncome = false })))
	t.ok(not Q.eligible(byId.TameAlpha, ctxWith()))
	t.ok(Q.eligible(byId.TameAlpha, ctxWith({ hasAlpha = true })))
	t.ok(not Q.eligible(byId.LevelPet, ctxWith()))
	t.ok(not Q.eligible(byId.TameEpic, ctxWith({ highestStage = 2 })))
	t.ok(Q.eligible(byId.TameEpic, ctxWith({ highestStage = 6 })))
end)

t.test("draw: tier fraction, island scope, target and no two quests of one group", function()
	local c = ctxWith({ position = 1, highestStage = 30, island = "Candy" })
	local seenGroup: { [string]: boolean } = {}
	local active: { any } = {}
	local drawn: { [string]: number } = {}
	for _ = 1, 3 do
		local q, d = Q.draw(Cfg, c, active, drawn)
		t.ok(q ~= nil and d ~= nil)
		local g = (d :: any).group or (d :: any).id
		t.ok(not seenGroup[g], "group " .. g .. " twice")
		seenGroup[g] = true
		local qq = q :: any
		qq.id = "q" .. (#active + 1)
		t.eq(qq.fraction, Cfg.tiers[qq.tier].fraction)
		t.ok(qq.fraction >= 0.03 and qq.fraction <= 0.15)
		t.eq(qq.progress, 0)
		if (d :: any).scope == "island" then
			t.eq(qq.island, "Candy")
		else
			t.eq(qq.island, nil)
		end
		Q.noteDrawn({ drawn = drawn } :: any, (d :: any).id)
		table.insert(active, qq)
	end
end)

t.test("draw: a non-repeatable def is drawn once a day, a repeatable one repeatCap times", function()
	local c = ctxWith({ hasUnopenedChest = true })
	-- only OpenChest eligible: block everything else with the drawn map
	local drawn: { [string]: number } = {}
	for _, d in Cfg.pool do
		if d.id ~= "OpenChest" and d.id ~= "TameHere" then
			drawn[d.id] = 99
		end
	end
	drawn.OpenChest = 1
	local q, d = Q.draw(Cfg, c, {}, drawn)
	t.eq((d :: any).id, "TameHere", "OpenChest already drawn today")
	drawn.TameHere = Cfg.repeatCap
	q, d = Q.draw(Cfg, c, {}, drawn)
	t.eq(q, nil)
	t.eq(d, nil)
end)

t.test("draw is deterministic for a seed and varies across seeds", function()
	local function firstThree(seed: number): string
		local c = ctxWith({ rng = Prng.new(seed), canEquip = true, hasLevelablePet = true, hasAlpha = true, highestStage = 10 })
		local active, drawn, ids = {}, {}, {}
		for _ = 1, 3 do
			local q, d = Q.draw(Cfg, c, active, drawn)
			local qq: any = q
			qq.id = "x" .. #ids
			Q.noteDrawn({ drawn = drawn } :: any, (d :: any).id)
			table.insert(active, q)
			table.insert(ids, (d :: any).id)
		end
		return table.concat(ids, ",")
	end
	t.eq(firstThree(5), firstThree(5))
	local distinct: { [string]: boolean } = {}
	for seed = 1, 30 do
		distinct[firstThree(seed)] = true
	end
	t.ok(next(distinct) ~= nil)
	local n = 0
	for _ in distinct do n += 1 end
	t.ok(n >= 6, "30 seeds should give at least 6 different sets, got " .. n)
end)

t.test("draw: about a quarter of quests carry a bonus; pet XP only with a pet equipped", function()
	local withBonus, total, xp = 0, 0, 0
	local rng = Prng.new(99)
	for _ = 1, 400 do
		local q = Q.draw(Cfg, ctxWith({ rng = rng, equippedCount = 0 }), {}, {})
		total += 1
		if (q :: any).bonus then
			withBonus += 1
			t.eq((q :: any).bonus.kind, "LuckBoost")
			t.eq((q :: any).bonus.minutes, Cfg.luckBonusMinutes)
		end
	end
	t.ok(withBonus / total > 0.18 and withBonus / total < 0.32, "bonus share " .. withBonus / total)
	for _ = 1, 400 do
		local q = Q.draw(Cfg, ctxWith({ rng = rng, equippedCount = 2 }), {}, {})
		if (q :: any).bonus and (q :: any).bonus.kind == "PetXp" then
			xp += 1
			t.eq((q :: any).bonus.amount, Cfg.petXpBonus[(q :: any).tier])
		end
	end
	t.ok(xp > 20)
end)

t.test("apply Tame: island scope, rank, new species, flock and the Egg exclusion", function()
	local st = state({
		quest("TameHere", 3), quest("TameRare", 2, { id = "r" }), quest("NewSpecies", 1, { id = "n" }), quest("JoinFlock", 2, { id = "f" }),
	})
	local a = Q.apply(st, { kind = "Tame", rank = 1, island = "Meadow", source = "Tag", isNew = false }, Cfg)
	t.eq(st.active[1].progress, 1); t.eq(st.active[2].progress, 0); t.eq(st.active[3].progress, 0); t.eq(st.active[4].progress, 0)
	t.ok(a.changed and a.visible)
	Q.apply(st, { kind = "Tame", rank = 1, island = "Candy", source = "Tag", isNew = false }, Cfg)
	t.eq(st.active[1].progress, 1, "other island does not count")
	Q.apply(st, { kind = "Tame", rank = 3, island = "Meadow", source = "Egg", isNew = true }, Cfg)
	t.eq(st.active[1].progress, 1, "egg tames never count"); t.eq(st.active[2].progress, 0); t.eq(st.active[3].progress, 0)
	Q.apply(st, { kind = "Tame", rank = 3, island = "Meadow", source = "Tag", isNew = true }, Cfg)
	t.eq(st.active[1].progress, 2); t.eq(st.active[2].progress, 1); t.eq(st.active[3].progress, 1)
	Q.apply(st, { kind = "Tame", rank = 4, island = "Meadow", source = "Flock", isNew = false }, Cfg)
	t.eq(st.active[4].progress, 1, "flock tame counts for JoinFlock")
	t.eq(st.active[2].progress, 2)
	t.eq(st.active[1].progress, 3, "the flock tame was a Meadow tame too")
	t.ok(Q.isDone(st.active[1]))
	t.ok(Q.isDone(st.active[2]), "TameRare 2 of 2")
end)

t.test("apply: progress never passes the target and a finished quest stops moving", function()
	local st = state({ quest("OpenChest", 1) })
	local a = Q.apply(st, { kind = "Chest" }, Cfg)
	t.eq(#a.completed, 1); t.eq(st.active[1].progress, 1)
	a = Q.apply(st, { kind = "Chest" }, Cfg)
	t.ok(not a.changed); t.eq(#a.completed, 0); t.eq(st.active[1].progress, 1)
	t.ok(Q.isDone(st.active[1]))
end)

t.test("apply EarnCoins: sanitised amounts, percent steps and completion", function()
	local st = state({ quest("EarnCoins", 1000) })
	for _, bad in { 0, -5, 0 / 0, math.huge, -math.huge } do
		local a = Q.apply(st, { kind = "EarnCoins", amount = bad }, Cfg)
		t.ok(not a.changed, "bad amount " .. tostring(bad))
	end
	t.eq(Q.apply(st, { kind = "EarnCoins", amount = "9" }, Cfg).changed, false, "string amount")
	t.eq(st.active[1].progress, 0)
	local a = Q.apply(st, { kind = "EarnCoins", amount = 4 }, Cfg)
	t.ok(a.changed and not a.visible, "under 1 percent is not worth a patch")
	a = Q.apply(st, { kind = "EarnCoins", amount = 7 }, Cfg)
	t.ok(a.visible, "crossed 1 percent")
	a = Q.apply(st, { kind = "EarnCoins", amount = 5000 }, Cfg)
	t.eq(#a.completed, 1); t.eq(st.active[1].progress, 1000)
end)

t.test("apply PetLevel: counts are whole and capped per event", function()
	local st = state({ quest("LevelPet", 3) })
	Q.apply(st, { kind = "PetLevel", count = 2 }, Cfg)
	t.eq(st.active[1].progress, 2)
	Q.apply(st, { kind = "PetLevel", count = 0 }, Cfg)
	Q.apply(st, { kind = "PetLevel", count = -3 }, Cfg)
	t.eq(st.active[1].progress, 2)
	Q.apply(st, { kind = "PetLevel", count = 1e9 }, Cfg)
	t.eq(st.active[1].progress, 3)
end)

t.test("apply ignores unknown kinds and quests whose def left the pool", function()
	local st = state({ quest("OpenChest", 1), quest("OpenChest", 1, { id = "gone", def = "RemovedLater" }) })
	t.ok(not Q.apply(st, { kind = "Hack" }, Cfg).changed)
	Q.apply(st, { kind = "Chest" }, Cfg)
	t.eq(st.active[1].progress, 1)
	t.eq(st.active[2].progress, 0, "unknown def never advances")
end)

t.test("rotate: unfinished quests drop, finished stay, counters reset", function()
	local done = quest("OpenChest", 1, { progress = 1 })
	local st = state({ done, quest("TameHere", 5, { progress = 3, id = "b" }) })
	st.claimedToday = 6
	st.drawn = { TameHere = 2 }
	t.ok(Q.needsRotation(st, 101 * 86400))
	t.ok(not Q.needsRotation(st, 100 * 86400 + 5))
	local dropped = Q.rotate(st, 101 * 86400 + 30)
	t.eq(dropped, 1); t.eq(#st.active, 1); t.eq(st.active[1], done)
	t.eq(st.day, 101); t.eq(st.claimedToday, 0); t.eq(next(st.drawn), nil)
end)

t.test("open slots obey the slot count and the daily claim cap; allDone at the cap", function()
	local st = state({})
	t.eq(Q.openSlots(st, Cfg), 3)
	st.active = { quest("OpenChest", 1) }
	t.eq(Q.openSlots(st, Cfg), 2)
	st.claimedToday = Cfg.dailyClaimCap - 1
	t.eq(Q.openSlots(st, Cfg), 0, "cap - 1 claimed + 1 held = the cap")
	st.active = {}
	t.eq(Q.openSlots(st, Cfg), 1)
	st.claimedToday = Cfg.dailyClaimCap
	t.eq(Q.openSlots(st, Cfg), 0)
	t.ok(Q.allDone(st, Cfg))
	st.active = { quest("OpenChest", 1) }
	t.ok(not Q.allDone(st, Cfg))
end)

t.test("rewardCoins: tier fraction of the next gate with a floor", function()
	t.eq(Q.rewardCoins(quest("TameHere", 5), 10000, 25), 10000 * Cfg.tiers.easy.fraction)
	t.eq(Q.rewardCoins(quest("TameRare", 1), 10000, 25), 10000 * Cfg.tiers.medium.fraction)
	t.eq(Q.rewardCoins(quest("TameAlpha", 1), 10000, 25), 10000 * Cfg.tiers.hard.fraction)
	t.eq(Q.rewardCoins(quest("TameHere", 5), 100, 25), 25, "floor")
	t.eq(Q.rewardCoins(quest("TameHere", 5), -50, 25), 25)
end)

t.test("step is whole percent 0..100", function()
	t.eq(Q.step(quest("EarnCoins", 200, { progress = 1 })), 0)
	t.eq(Q.step(quest("EarnCoins", 200, { progress = 2 })), 1)
	t.eq(Q.step(quest("EarnCoins", 200, { progress = 200 })), 100)
end)

t.test("PlayerData: default has empty quests and firsts; normalise rebuilds junk", function()
	local d = PlayerData.default(1) :: any
	t.eq(#d.quests.active, 0); t.eq(d.quests.claimedToday, 0); t.eq(next(d.firsts), nil)
	local junk = PlayerData.default(1) :: any
	junk.quests = {
		day = -4, claimedToday = "many", totalClaimed = 2.7, counter = 0 / 0,
		drawn = { TameHere = 2, [3] = 1, Bad = -1, Huge = 1e9 },
		active = {
			{ id = "a", def = "TameHere", kind = "Tame", tier = "easy", target = 5.9, progress = 99, fraction = 0.08, island = "Meadow", bonus = { kind = "LuckBoost", minutes = 5 } },
			{ id = "a", def = "dupe", kind = "Tame", tier = "easy", target = 5, progress = 0, fraction = 0.08 },
			{ id = "b", def = "X", kind = "Tame", tier = "easy", target = 0, progress = 0, fraction = 0.08 },
			{ id = "c", def = "X", kind = "Tame", tier = "easy", target = 5, progress = 0, fraction = 5 },
			{ id = "d", def = "X", kind = "Tame", tier = "easy", target = 5, progress = 0 / 0, fraction = 0.1, bonus = { kind = "Hack", minutes = 1e9 } },
			"junk", 42,
		},
	}
	junk.firsts = { FirstChest = true, Nope = false, [5] = true }
	local n = PlayerData.migrate(junk, 1) :: any
	t.eq(n.quests.day, 0); t.eq(n.quests.claimedToday, 0); t.eq(n.quests.totalClaimed, 2); t.eq(n.quests.counter, 0)
	t.eq(n.quests.drawn.TameHere, 2); t.eq(n.quests.drawn.Bad, nil); t.eq(n.quests.drawn.Huge, nil)
	t.eq(#n.quests.active, 2)
	local a = n.quests.active[1]
	t.eq(a.target, 5); t.eq(a.progress, 5, "clamped to the target"); t.eq(a.bonus.minutes, 5)
	local d2 = n.quests.active[2]
	t.eq(d2.progress, 0); t.eq(d2.bonus, nil)
	t.eq(n.firsts.FirstChest, true); t.eq(n.firsts.Nope, nil)
end)

t.test("PlayerData: an old save without quests migrates to the defaults, the client copy hides nothing it should show", function()
	local old = PlayerData.default(1) :: any
	old.quests = nil
	old.firsts = nil
	local n = PlayerData.migrate(old, 1) :: any
	t.eq(n.quests.day, 0); t.eq(#n.quests.active, 0); t.ok(type(n.firsts) == "table")
	n.quests.active = { quest("OpenChest", 1) }
	local cs = PlayerData.toClientState(n, 0, 8, {}) :: any
	t.eq(#cs.quests.active, 1)
	cs.quests.active[1].progress = 1
	t.eq(n.quests.active[1].progress, 0, "client copy is separate")
	t.eq(cs.firsts, nil)
end)

t.test("rewardCoins: a locked quest ignores the gate it is handed; lockLegacy caps at the draw-time gate", function()
	local q = quest("TameHere", 5, { coins = 800 })
	t.eq(Q.rewardCoins(q, 10000000, 25), 800)
	t.eq(Q.rewardCoins(q, 0, 25), 800)
	t.eq(Q.rewardCoins(quest("TameHere", 5, { coins = 3 }), 100, 25), 25, "still floored")
	local eq = quest("EarnCoins", 500) -- 0.50 x a 1,000 gate
	local def: any
	for _, p in Cfg.pool do
		if p.id == "EarnCoins" then def = p end
	end
	t.eq(Q.lockLegacy(eq, def, 1000000, 25), math.floor(eq.fraction * 1000), "capped at the draw-time gate")
	t.eq(eq.coins, math.floor(eq.fraction * 1000))
	local cheap = quest("EarnCoins", 300000)
	t.eq(Q.lockLegacy(cheap, def, 1000, 25), math.max(25, math.floor(cheap.fraction * 1000)), "never raised above the current price")
end)

return t.finish()
