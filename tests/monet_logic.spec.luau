--!strict
local t = require("./lib/t")
local A = require("../src/Server/Analytics/AnalyticsLogic")
local R = require("../src/Server/Commerce/ReceiptLogic")
local L = require("../src/Server/Commerce/LuckTime")
local O = require("../src/Server/Commerce/OfferLogic")
local Contract = require("../src/Shared/Contracts/Analytics")
local Products = require("../src/Shared/Config/Products")

local function newB()
	return A.newBatcher(Contract.Economy.batchedSources, Contract.Economy.batchSeconds)
end

-------------------------------------------------------------------- batching
t.test("PenIncome is summed and released once per 60s", function()
	local b = newB()
	local released = 0
	local total = 0
	for sec = 0, 59 do
		for _, e in A.add(b, 1, "PenIncome", 10, 100 + sec, sec) do
			released += 1
			total += e.amount
		end
	end
	t.eq(released, 0, "nothing before the window ends")
	local out = A.add(b, 1, "PenIncome", 10, 999, 60)
	t.eq(#out, 1)
	t.eq(out[1].amount, 610, "61 ticks of 10")
	t.eq(out[1].balance, 999)
	t.eq(out[1].flow, "Source")
	t.eq(total, 0)
end)

t.test("batch window restarts after a release", function()
	local b = newB()
	A.add(b, 1, "PenIncome", 5, 5, 0)
	t.eq(#A.add(b, 1, "PenIncome", 5, 10, 60), 1)
	t.eq(#A.add(b, 1, "PenIncome", 5, 15, 61), 0)
	t.eq(#A.add(b, 1, "PenIncome", 5, 20, 121), 1)
end)

t.test("batches are per player and per reason", function()
	local b = newB()
	A.add(b, 1, "PenIncome", 5, 5, 0)
	A.add(b, 2, "PenIncome", 7, 7, 30)
	local due = A.due(b, 61)
	t.eq(#due, 1)
	t.eq(due[1].key, 1)
	t.eq(due[1].event.amount, 5)
	t.eq(#A.due(b, 91), 1, "player 2 window ends later")
end)

t.test("Offline and sinks go straight through", function()
	local b = newB()
	local o = A.add(b, 1, "Offline", 500, 500, 0)
	t.eq(#o, 1)
	t.eq(o[1].flow, "Source")
	local s = A.add(b, 1, "Upgrade", -40, 460, 1)
	t.eq(#s, 1)
	t.eq(s[1].flow, "Sink")
	t.eq(s[1].amount, 40)
	-- a negative PenIncome delta is not batched
	t.eq(#A.add(b, 1, "PenIncome", -3, 1, 2), 1)
end)

t.test("zero, NaN and infinite deltas are ignored", function()
	local b = newB()
	t.eq(#A.add(b, 1, "Upgrade", 0, 1, 0), 0)
	t.eq(#A.add(b, 1, "Upgrade", 0 / 0, 1, 0), 0)
	t.eq(#A.add(b, 1, "Upgrade", -math.huge, 1, 0), 0)
	t.eq(#A.add(b, 1, "Upgrade", -1, 0 / 0, 0), 0)
end)

t.test("flush releases a leaving player's held income", function()
	local b = newB()
	A.add(b, 1, "PenIncome", 5, 5, 0)
	A.add(b, 1, "PenIncome", 5, 10, 1)
	local f = A.flush(b, 1)
	t.eq(#f, 1)
	t.eq(f[1].amount, 10)
	t.eq(#A.flush(b, 1), 0)
	A.add(b, 3, "PenIncome", 2, 2, 0)
	t.eq(#A.flushAll(b), 1)
end)

-------------------------------------------------------------------- funnel gate
t.test("funnel step logs once per player", function()
	local g = A.newFunnelGate()
	t.ok(A.firstTime(g, 1, 5))
	t.ok(not A.firstTime(g, 1, 5))
	t.ok(A.firstTime(g, 2, 5), "other player")
	t.ok(A.firstTime(g, 1, 6), "other step")
	A.forgetFunnel(g, 1)
	t.ok(A.firstTime(g, 1, 5), "after leaving")
end)

-------------------------------------------------------------------- limiter
t.test("limiter allows a burst then refills", function()
	local l = A.newLimiter(1, 3)
	t.ok(A.take(l, "a", 0))
	t.ok(A.take(l, "a", 0))
	t.ok(A.take(l, "a", 0))
	t.ok(not A.take(l, "a", 0))
	t.ok(not A.take(l, "a", 0.5))
	t.ok(A.take(l, "a", 1.1))
	t.ok(A.take(l, "b", 1.1), "separate key")
end)

-------------------------------------------------------------------- fields
t.test("custom events carry at most 3 fields of at most 32 chars", function()
	local f = A.shapeFields({ "a", "b", "c", "d", "e" })
	t.eq(#f, 3)
	local long = A.shapeFields({ string.rep("x", 100) })
	t.eq(#long[1], 32)
	t.eq(#A.shapeFields(nil), 0)
	t.eq(#A.shapeFields({}), 0)
	t.eq(A.shapeFields({ 5 })[1], "5")
end)

t.test("every contract custom event fits in 3 fields", function()
	for name, spec in Contract.Custom do
		t.ok(#spec.fields <= 3, name)
	end
end)

t.test("value and time helpers", function()
	t.eq(A.cleanValue(0 / 0), nil)
	t.eq(A.cleanValue(math.huge), nil)
	t.eq(A.cleanValue("5"), nil)
	t.eq(A.cleanValue(4.5), 4.5)
	t.eq(A.minutes(90), 1.5)
	t.eq(A.hoursAway(5400), "1.5")
end)

-------------------------------------------------------------------- client events through the contract parser
t.test("client events: whitelist and parse", function()
	local v, f = Contract.parseClientValue("OfferShown", "9.5|DoubleCoins|PenFull")
	t.eq(v, 9.5)
	t.eq((f :: { string })[2], "PenFull")
	t.eq((Contract.parseClientValue("Tame", "1|a|b|c")), nil, "server-only event is rejected")
	t.eq((Contract.parseClientValue("OfferShown", "nan|a|b")), nil)
	t.eq((Contract.parseClientValue("OfferShown", string.rep("1", 80))), nil)
	t.eq((Contract.parseClientValue("OfferShown", "1|a")), nil, "missing field")
end)

-------------------------------------------------------------------- receipts
t.test("receipt: first call grants, repeat does not", function()
	local tr = R.new()
	t.eq(R.begin(tr, "p1", false), "Grant")
	t.eq(R.begin(tr, "p1", false), "InFlight", "concurrent call")
	R.finish(tr, "p1", true)
	t.eq(R.begin(tr, "p1", false), "AlreadyGranted", "memory fallback")
end)

t.test("receipt: persisted id is never granted again", function()
	local tr = R.new()
	t.eq(R.begin(tr, "p2", true), "AlreadyGranted")
end)

t.test("receipt: failed grant can be retried", function()
	local tr = R.new()
	t.eq(R.begin(tr, "p3", false), "Grant")
	R.finish(tr, "p3", false)
	t.eq(R.begin(tr, "p3", false), "Grant")
end)

t.test("receipt memory is bounded", function()
	local tr = R.new(3)
	for i = 1, 5 do
		R.begin(tr, "id" .. i, false)
		R.finish(tr, "id" .. i, true)
	end
	t.eq(#tr.order, 3)
	t.eq(R.begin(tr, "id1", false), "Grant", "oldest forgotten")
	t.eq(R.begin(tr, "id5", false), "AlreadyGranted")
end)

-------------------------------------------------------------------- luck time
t.test("luck boost stacks time not multiplier", function()
	local now = 1000
	local first = L.stack(0, now, 1800)
	t.eq(first, 2800, "expired boost restarts from now")
	local second = L.stack(first, now + 600, 1800)
	t.eq(second, 4600, "running boost extends")
	t.eq(L.remaining(second, now + 600), 3000)
	t.eq(L.remaining(second, 99999), 0)
	t.ok(L.matches(first, now + 600, 1800, second + 1, 2))
	t.ok(not L.matches(first, now + 600, 1800, second + 100, 2))
end)

-------------------------------------------------------------------- offers
local cfg = O.defaultConfig
local allSale = { BiggerPen = true, DoubleCoins = true, LuckBoost30 = true, LuckyLure = true }

t.test("no offer in the first 5 minutes", function()
	local s = O.newState(0)
	O.notePenFull(s)
	t.eq(O.tryOffer(s, cfg, 299, "PenFull", {}, allSale), nil)
	t.eq(O.tryOffer(s, cfg, 300, "PenFull", {}, allSale), "BiggerPen")
end)

t.test("one offer per 10 minutes", function()
	local s = O.newState(0)
	O.notePenFull(s)
	t.eq(O.tryOffer(s, cfg, 400, "PenFull", {}, allSale), "BiggerPen")
	t.eq(O.tryOffer(s, cfg, 999, "PenFull", {}, allSale), nil)
	t.eq(O.tryOffer(s, cfg, 1000, "PenFull", {}, allSale), "BiggerPen")
end)

t.test("a refused attempt does not start the cooldown", function()
	local s = O.newState(0)
	O.notePenFull(s)
	t.eq(O.tryOffer(s, cfg, 400, "PenFull", {}, {}), nil, "nothing for sale")
	t.eq(O.tryOffer(s, cfg, 401, "PenFull", {}, allSale), "BiggerPen")
end)

t.test("no offer before the pen has been full", function()
	local s = O.newState(0)
	t.eq(O.tryOffer(s, cfg, 5000, "LuckDry", {}, allSale), nil)
end)

t.test("owned passes are skipped, products repeat", function()
	local s = O.newState(0)
	O.notePenFull(s)
	t.eq(O.tryOffer(s, cfg, 400, "PenFull", { BiggerPen = true }, allSale), "DoubleCoins")
	local s2 = O.newState(0)
	O.notePenFull(s2)
	t.eq(O.pickOffer("PenFull", { BiggerPen = true, DoubleCoins = true }, allSale), nil)
	t.eq(O.pickOffer("LuckDry", { LuckBoost30 = true }, allSale), "LuckBoost30")
end)

t.test("robloxId 0 products are never offered", function()
	local forSale: { [string]: boolean } = {}
	for _, p in Products :: any do
		if p.robloxId > 0 then
			forSale[p.id] = true
		end
	end
	forSale = {} -- every product as if its robloxId were still 0
	local s = O.newState(0)
	O.notePenFull(s)
	t.eq(O.tryOffer(s, cfg, 400, "PenFull", {}, forSale), nil)
end)

t.test("near miss: full-pen Rare and dry streak reasons", function()
	local s = O.newState(0)
	t.eq(O.noteTame(s, cfg, 3, true), "FullPenRare")
	t.ok(s.penWasFull)
	t.eq(O.noteTame(s, cfg, 3, false), nil)
	local d = O.newState(0)
	local reason: string? = nil
	for _ = 1, cfg.dryStreakTames do
		reason = O.noteTame(d, cfg, 1, false)
	end
	t.eq(reason, "LuckDry")
	t.eq(d.dryStreak, 0)
	t.eq(O.noteTame(d, cfg, 2, false), nil)
end)

t.test("offer config comes from Config.Economy.offers", function()
	local Economy = require("../src/Shared/Config/Economy")
	local c = O.fromEconomy((Economy :: any).offers)
	t.eq(c.minSecondsPlayed, (Economy :: any).offers.minMinutesPlayed * 60)
	t.eq(c.cooldownSeconds, (Economy :: any).offers.cooldownMinutes * 60)
	t.eq(c.requirePenFull, (Economy :: any).offers.requirePenFull)
	local custom = O.fromEconomy({ minMinutesPlayed = 8, requirePenFull = true, cooldownMinutes = 10 })
	local s = O.newState(0)
	O.notePenFull(s)
	t.eq(O.tryOffer(s, custom, 479, "PenFull", {}, allSale), nil)
	t.eq(O.tryOffer(s, custom, 480, "PenFull", {}, allSale), "BiggerPen")
	t.eq(O.tryOffer(s, custom, 1079, "PenFull", {}, allSale), nil)
	t.eq(O.tryOffer(s, custom, 1080, "PenFull", {}, allSale), "BiggerPen")
end)

return t.finish()
