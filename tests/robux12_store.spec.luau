--!strict
-- robux12: what a receipt and a pass do to a save (Server/Data/StoreRules through the real Engine). A purchase is granted
-- once, never lost and never silent; a trial is never ownership; bought animals never touch free progress.
local t = require("./lib/t")
local S = require("./lib/store_env") :: any
local E, Config = S.E, S.Config
local StorePod = S.Logic.StorePod

local function start(restricted: boolean?): (any, any)
	return S.newSession(restricted), S.ctxAt(S.NOW, 7)
end

------------------------------------------------------------------------ receipts
t.test("the same receipt twice grants once", function()
	local s, ctx = start()
	t.eq(S.receipt(s, ctx, "LuckySplat5", { purchaseId = "A" }).code, "Ok")
	t.eq(S.receipt(s, ctx, "LuckySplat5", { purchaseId = "A" }).code, "Already")
	t.eq(E.store(s).tokens.LuckySplat, 5)
	t.eq(S.receipt(s, ctx, "LuckySplat5", { purchaseId = "B" }).code, "Ok")
	t.eq(E.store(s).tokens.LuckySplat, 10, "a second purchase is a second grant")
end)

t.test("every product on sale has a grant that works on a brand new save", function()
	for _, p in Config.Products do
		if p.kind == "Product" then
			local s, ctx = start()
			local r = S.receipt(s, ctx, p.id)
			t.ok(r.ok and r.code == "Ok", p.id .. " gave " .. tostring(r.code))
			local kept = S.PlayerData.migrate(s.data, S.NOW)
			t.ok(kept.receipts[next(s.data.receipts)] ~= nil, p.id .. ": the receipt survives a save")
		end
	end
	local s, ctx = start()
	t.eq(S.receipt(s, ctx, "NoSuchThing").code, "Invalid")
	t.eq(next(s.data.receipts), nil, "an unknown product is not marked as delivered")
end)

t.test("banked things survive the save", function()
	local s, ctx = start()
	S.receipt(s, ctx, "PaintStorm15")
	S.receipt(s, ctx, "GateTicketMeadow")
	S.receipt(s, ctx, "Gift_VIP") -- no friend on record
	local d = S.PlayerData.migrate(s.data, S.NOW)
	t.eq(d.store.tokens.PaintStorm, 15)
	t.eq(d.store.tokens.GateMeadow, 1)
	t.eq(d.store.tokens.Gift_VIP, 1, "a gift without a friend is kept, not lost")
	t.eq(d.store.tickets.GateTicketMeadow, 1)
end)

t.test("the daily count is of repeatables only", function()
	local s, ctx = start()
	S.receipt(s, ctx, "LuckySplat1", { robux = 15 })
	S.receipt(s, ctx, "Gift_VIP", { robux = 299 })
	t.eq(E.store(s).day.robux, 15)
	t.eq(E.storeDay(s, S.NOW + 86400).robux, 0, "a new UTC day starts at 0")
end)

------------------------------------------------------------------------ passes
t.test("a trial runs the benefits, gives nothing permanent, and its end is told once", function()
	local s, ctx = start()
	local cap = E.penCapacity(s)
	E.setPassState(s, "BiggerPen", false, true, ctx)
	t.eq(E.penCapacity(s), cap + 10, "the benefit runs")
	t.ok(s.passOwned.BiggerPen ~= true, "never owned")
	t.eq(S.view(s).owned.BiggerPen, nil)
	t.eq(S.view(s).trial.BiggerPen, true)
	E.setPassState(s, "BiggerPen", false, false, ctx)
	E.setPassState(s, "BiggerPen", false, false, ctx)
	t.eq(E.penCapacity(s), cap)
	t.eq(S.notified(s, "StoreTrialEnded"), 1)
	E.setPassState(s, "Rollodillo", false, true, ctx)
	t.eq(S.penHas(s, "Rollodillo"), nil, "a trial never hands out an animal")
end)

t.test("a pass on trial that is then bought does not say the trial ended", function()
	local s, ctx = start()
	E.setPassState(s, "DoubleCoins", false, true, ctx)
	E.setPassState(s, "DoubleCoins", true, true, ctx)
	t.eq(S.notified(s, "StoreTrialEnded"), 0)
	t.eq(S.view(s).owned.DoubleCoins, true)
end)

t.test("an unsure answer runs the benefit, sells nothing twice and takes nothing away", function()
	local s, ctx = start()
	E.setPassState(s, "Rollodillo", true, true, ctx)
	t.ok(S.penHas(s, "Rollodillo") ~= nil)
	E.setPassState(s, "Rollodillo", false, true, ctx, true)
	t.ok(S.penHas(s, "Rollodillo") ~= nil, "a failed check never takes an animal")
	t.eq(S.view(s).owned.Rollodillo, true, "shown as theirs")
	E.setPassState(s, "Rollodillo", false, false, ctx)
	t.eq(S.penHas(s, "Rollodillo"), nil, "a real no (a refund) does")
end)

t.test("Starter Splash: Dribbles, three slots, and 2x coins once for ever", function()
	local s, ctx = start()
	local cap = E.penCapacity(s)
	E.setPassState(s, "StarterSplash", true, true, ctx)
	t.ok(S.penHas(s, "Dribbles") ~= nil)
	t.eq(E.penCapacity(s) - E.exclusiveCount(s), cap + Config.Store.starter.penSlots, "slots; Dribbles takes none")
	local untilT = s.data.boosts.doubleCoinsUntil
	t.eq(untilT, S.NOW + Config.Store.starter.doubleCoinsMinutes * 60)
	E.setPassState(s, "StarterSplash", false, false, ctx)
	E.setPassState(s, "StarterSplash", true, true, ctx)
	t.eq(s.data.boosts.doubleCoinsUntil, untilT, "not again")
	local pens = 0
	for _, o in s.data.pen do
		pens += if o.creatureId == "Dribbles" then 1 else 0
	end
	t.eq(pens, 1)
end)

t.test("The Full Paintbox is its five passes", function()
	local s, ctx = start()
	E.setPassState(s, "FullPaintbox", true, true, ctx)
	for _, id in Config.Store.paintbox do
		t.eq(s.passes[id], true, id)
		t.eq(s.passOwned[id], true, id)
	end
	t.eq(S.view(s).paidIds, nil)
end)

------------------------------------------------------------------------ exclusive animals
t.test("exclusive animals are in no free pool", function()
	for _, c in Config.Creatures do
		t.ok(c.exclusive ~= true, c.id)
		for _, a in Config.StoreAnimals do
			t.ok(c.id ~= a.id, a.id)
		end
	end
end)

t.test("together they add at most the cap, and the free pen is untouched", function()
	local s, ctx = start()
	S.openStages(s, 20)
	for _ = 1, 6 do
		S.tame(s, ctx, "PuffBun", { stageOrder = 20 })
	end
	local before = E.incomePerSecond(s, ctx.now)
	local count = #s.data.pen
	t.ok(before > 0)
	for _ = 1, 6 do
		S.receipt(s, ctx, "MasterpiecePod")
	end
	for _, p in { "StarterSplash", "Rollodillo", "Sledgehog" } do
		E.setPassState(s, p, true, true, ctx)
	end
	t.eq(E.exclusiveCount(s), 6)
	s.data.boosts.doubleCoinsUntil = 0
	local after = E.incomePerSecond(s, ctx.now)
	t.ok(after > before, "they earn")
	t.ok(after <= before * (1 + Config.Store.exclusives.penShareCap) * 1.02, string.format("%.3f of the free pen", after / before))
	local ordinary = 0
	for _, o in s.data.pen do
		ordinary += if o.exclusive then 0 else 1
	end
	t.eq(ordinary, count, "nothing was pushed out")
end)

t.test("an exclusive animal cannot be released or lost", function()
	local s, ctx = start()
	E.setPassState(s, "Rollodillo", true, true, ctx)
	local o = S.penHas(s, "Rollodillo")
	t.eq(E.release(s, ctx, o.uid).code, "Exclusive")
	t.ok(S.penHas(s, "Rollodillo") ~= nil)
end)

------------------------------------------------------------------------ the pod
t.test("the pod: three animals in three, then their Gold versions, then nothing is lost", function()
	for seed = 1, 20 do
		local s = S.newSession(false)
		local ctx = S.ctxAt(S.NOW, seed)
		local got: { [string]: number } = {}
		for i = 1, 3 do
			local r = S.receipt(s, ctx, "MasterpiecePod")
			local pull = r.data.pulls[1]
			t.eq(pull.gold, false); t.eq(pull.number, i)
			got[pull.creatureId] = (got[pull.creatureId] or 0) + 1
		end
		for _, id in Config.Store.pod.fixedOrder do
			t.eq(got[id], 1, "seed " .. seed .. " " .. id)
		end
		for _ = 1, 3 do
			t.eq(S.receipt(s, ctx, "MasterpiecePod").data.pulls[1].gold, true)
		end
		local r = S.receipt(s, ctx, "MasterpiecePod")
		t.eq(#r.data.pulls, 0)
		t.eq(E.store(s).tokens.MasterpiecePod, 1, "a seventh is kept, never swallowed")
	end
end)

t.test("a player who may not buy random items gets the order they were shown", function()
	local s, ctx = start(true)
	local odds = E.storeOdds(s, ctx, "MasterpiecePod")
	t.eq(odds.fixed, true)
	for i = 1, 3 do
		t.eq(S.receipt(s, ctx, "MasterpiecePod", { fixedOrder = true }).data.pulls[1].creatureId, odds.rows[i].id)
	end
end)

t.test("the odds shown are the odds rolled", function()
	local cfg = Config.Store.pod
	local first = StorePod.odds(cfg, {})
	local sum = 0
	for _, r in first do
		t.near(r.p, cfg.weights[r.id] / 100, 1e-9)
		sum += r.p
	end
	t.near(sum, 1, 1e-9)
	local n, hits = 20000, {} :: { [string]: number }
	local ctx = S.ctxAt(S.NOW, 99)
	for _ = 1, n do
		local id = StorePod.draw(cfg, {}, ctx.rng)
		hits[id] = (hits[id] or 0) + 1
	end
	for _, r in first do
		t.near(hits[r.id] / n, r.p, 0.015, r.id)
	end
	local after = StorePod.odds(cfg, { "Blendle" })
	t.near(after[1].p + after[2].p, 1, 1e-9)
	t.near(StorePod.odds(cfg, { "Blendle", "Swatchtail" })[1].p, 1, 1e-9, "the last is certain")
end)

------------------------------------------------------------------------ luck
t.test("Lucky Splat: one per wild tag, Gold or better, and its odds add up", function()
	local s, ctx = start()
	S.receipt(s, ctx, "LuckySplat5")
	local odds = E.storeOdds(s, ctx, "LuckySplat1")
	local sum = 0
	for _, r in odds.rows do
		t.ok(r.id ~= "Normal")
		sum += r.p
	end
	t.near(sum, 1, 1e-6)
	for left = 4, 0, -1 do
		S.tame(s, ctx, "PuffBun", { rollBand = true })
		t.eq(E.store(s).tokens.LuckySplat or 0, left)
		local newest = s.data.pen[#s.data.pen]
		t.ok(newest.tier ~= nil and newest.tier ~= "Normal", "tag " .. (5 - left) .. " landed " .. tostring(newest.tier))
	end
	S.tame(s, ctx, "PuffBun", { rollBand = true })
	t.eq(E.store(s).tokens.LuckySplat, nil, "never below zero")
end)

t.test("Lucky Splat waits for a wild tag: pods and assists do not use it", function()
	local s, ctx = start()
	S.receipt(s, ctx, "LuckySplat1")
	S.tame(s, ctx, "PuffBun", { source = "Egg" })
	S.tame(s, ctx, "PuffBun", { rollBand = true, assist = true })
	t.eq(E.store(s).tokens.LuckySplat, 1)
end)

t.test("a boost's page shows better odds than now", function()
	local s, ctx = start()
	for _, id in { "LuckBoost30", "LuckBoost120", "PaintStorm15" } do
		local o = E.storeOdds(s, ctx, id)
		t.ok(o.luck > o.luckNow, id)
		local a, b = 0, 0
		for _, r in o.rows do
			a += r.p; b += r.now
		end
		t.near(a, 1, 1e-6); t.near(b, 1, 1e-6)
	end
	t.eq(s.data.boosts.luckUntil, 0, "looking changes nothing")
	t.eq(E.storeOdds(s, ctx, "VIP"), nil)
end)

------------------------------------------------------------------------ gate tickets
t.test("a gate ticket pays the coins and nothing else", function()
	local s, ctx = start()
	S.receipt(s, ctx, "GateTicketMeadow")
	local r = E.useGateTicket(s, ctx, "Meadow_05")
	t.eq(r.code, "Locked", "not past the gate before it")
	t.eq(E.store(s).tokens.GateMeadow, 1, "and the ticket is kept")
	S.openStages(s, 4)
	s.data.level, s.data.stats.tames = 60, 500
	for _, c in Config.Creatures do
		s.data.index[c.id] = { count = 1 }
	end
	local coins = s.data.coins
	r = E.useGateTicket(s, ctx, "Meadow_05")
	t.ok(r.ok, tostring(r.code))
	t.ok(s.data.stages.Meadow_05 == true)
	t.ok(s.data.coins >= coins, "no coins taken")
	t.eq(E.store(s).tokens.GateMeadow, nil)
	t.eq(E.useGateTicket(s, ctx, "Meadow_06").code, "NoTicket")
end)

------------------------------------------------------------------------ gifts
t.test("a gift reaches the friend once; one they have goes back", function()
	local s, ctx = start()
	E.store(s).giftIntent = { productId = "Gift_VIP", toUserId = 5, toName = "Ari", at = S.NOW }
	local r = S.receipt(s, ctx, "Gift_VIP", { purchaseId = "G1" })
	t.eq(r.data.toName, "Ari")
	t.eq(E.store(s).giftsOut.G1.toUserId, 5)
	local f, fctx = start()
	t.eq(E.receiveGift(f, fctx, "G1", "VIP", "Sam").code, "Ok")
	t.eq(E.receiveGift(f, fctx, "G1", "VIP", "Sam").code, "Seen")
	t.eq(f.passOwned.VIP, true)
	t.eq(S.notified(f, "StoreGiftIn"), 1)
	t.eq(E.receiveGift(f, fctx, "G2", "VIP", "Jo").code, "Owned", "already theirs")
	E.returnGift(s, ctx, "G2_back", "VIP", "Ari")
	E.returnGift(s, ctx, "G2_back", "VIP", "Ari")
	t.eq(E.store(s).tokens.Gift_VIP, 1, "back with the buyer, once")
	t.ok(E.sendBankedGift(s, ctx, "VIP", 6, "Bo", "banked_1").ok)
	t.eq(E.store(s).tokens.Gift_VIP, nil)
	t.eq(E.store(s).giftsOut.banked_1.toUserId, 6)
end)

------------------------------------------------------------------------ coins and random-item rules
t.test("coin pods close only for a restricted player who bought coins", function()
	for _, restricted in { true, false } do
		local s, ctx = start(restricted)
		t.eq(E.coinPodsBlocked(s), false)
		S.receipt(s, ctx, "CoinHaulS")
		t.eq(E.coinPodsBlocked(s), restricted)
		if restricted then
			t.eq(E.buyEgg(s, ctx, 1).code, "PodsBlocked")
			t.eq(E.buyStageEgg(s, ctx, "Meadow_05").code, "PodsBlocked")
		end
	end
end)

t.test("no policy answer counts as restricted", function()
	local s = S.newSession()
	s.storeRestricted = nil
	t.eq(E.storeRestricted(s), true)
	t.eq(E.storeLive(s).policyKnown, false)
end)

t.test("a Coin Haul is time or gates, whichever is less, and never nothing", function()
	local Haul, Budget = S.Logic.StoreHaul, S.Logic.EconBudget
	for _, order in { 1, 5, 20, 40, 60, 79, 80 } do
		local small, mid, large = Haul.amount(Config, Budget, "S", order), Haul.amount(Config, Budget, "M", order), Haul.amount(Config, Budget, "L", order)
		t.ok(small >= 1 and small <= mid and mid <= large, "stage " .. order)
		t.ok(large <= Config.Store.hauls.L.gates * Budget.nextGate(Config.Stages, Config.Economy, order) + 1, "stage " .. order)
	end
	t.eq(Haul.offline(Config, Budget, 5000, 60, 5), 0, "nothing to double after a minute away")
end)

t.test("the dev reset leaves an empty store", function()
	local s, ctx = start()
	E.setPassState(s, "Rollodillo", true, true, ctx)
	S.receipt(s, ctx, "LuckySplat5")
	E.storeReset(s, ctx)
	t.eq(S.penHas(s, "Rollodillo"), nil)
	t.eq(next(E.store(s).tokens), nil)
	t.eq(next(s.passes), nil)
end)

return t.finish()
