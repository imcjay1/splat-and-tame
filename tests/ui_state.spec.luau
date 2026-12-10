--!strict
local t = require("./lib/t")
local S = require("../src/Client/UI/StateStore")

local function snapshot()
	return {
		coins = 10,
		upgrades = { FireRate = 1, BlasterRange = 1 },
		pen = { { uid = "a" }, { uid = "b" }, { uid = "c" } },
		stats = { tames = 0 },
		incomePerSecond = 0,
	}
end

t.test("split and join dotted paths", function()
	local p = S.split("upgrades.FireRate")
	t.eq(#p, 2)
	t.eq(p[1], "upgrades")
	t.eq(S.join(p), "upgrades.FireRate")
	t.eq(#S.split(""), 0)
end)

t.test("patches apply in order", function()
	local st = S.new()
	S.setSnapshot(st, snapshot())
	S.applyPatches(st, {
		{ path = { "coins" }, value = 50 },
		{ path = { "coins" }, value = 5 },
		{ path = { "upgrades", "FireRate" }, value = 2 },
	})
	t.eq(st.state.coins, 5)
	t.eq(st.state.upgrades.FireRate, 2)
end)

t.test("patches before the snapshot are replayed after it", function()
	local st = S.new()
	S.applyPatches(st, { { path = { "coins" }, value = 99 } })
	t.eq(st.state, nil)
	S.setSnapshot(st, snapshot())
	t.eq(st.state.coins, 99)
end)

t.test("listeners fire by dotted path, parent and child", function()
	local st = S.new()
	S.setSnapshot(st, snapshot())
	local fireRate, upgrades, coins = 0, 0, 0
	local last: any = nil
	S.onChanged(st, "upgrades.FireRate", function(v) fireRate += 1; last = v end)
	S.onChanged(st, "upgrades", function() upgrades += 1 end)
	S.onChanged(st, "coins", function() coins += 1 end)
	S.applyPatches(st, { { path = { "upgrades", "FireRate" }, value = 3 } })
	t.eq(fireRate, 1)
	t.eq(upgrades, 1)
	t.eq(coins, 0)
	t.eq(last, 3)
	-- replacing the parent table notifies the child listener with the new child value
	S.applyPatches(st, { { path = { "upgrades" }, value = { FireRate = 7 } } })
	t.eq(fireRate, 2)
	t.eq(last, 7)
end)

t.test("disconnect stops a listener", function()
	local st = S.new()
	S.setSnapshot(st, snapshot())
	local n = 0
	local off = S.onChanged(st, "coins", function() n += 1 end)
	S.applyPatches(st, { { path = { "coins" }, value = 1 } })
	off()
	S.applyPatches(st, { { path = { "coins" }, value = 2 } })
	t.eq(n, 1)
end)

t.test("array index set, append and remove", function()
	local st = S.new()
	S.setSnapshot(st, snapshot())
	S.applyPatches(st, { { path = { "pen", "2" }, value = { uid = "B" } } })
	t.eq(st.state.pen[2].uid, "B")
	S.applyPatches(st, { { path = { "pen", "4" }, value = { uid = "d" } } })
	t.eq(#st.state.pen, 4)
	S.applyPatches(st, { { path = { "pen", "1" }, value = nil } })
	t.eq(#st.state.pen, 3)
	t.eq(st.state.pen[1].uid, "B")
end)

t.test("new map keys and nested creation", function()
	local st = S.new()
	S.setSnapshot(st, snapshot())
	S.applyPatches(st, { { path = { "index", "PuffBun" }, value = { count = 1 } } })
	t.eq(st.state.index.PuffBun.count, 1)
	S.applyPatches(st, { { path = { "upgrades", "PenSpace" }, value = 2 } })
	t.eq(st.state.upgrades.PenSpace, 2)
end)

t.test("malformed patches are ignored", function()
	local st = S.new()
	S.setSnapshot(st, snapshot())
	S.applyPatches(st, { "x", { path = {} }, { path = { 5 }, value = 1 }, { value = 1 } })
	S.applyPatches(st, nil)
	t.eq(st.state.coins, 10)
	t.ok(not st.desync)
end)

t.test("a patch under a missing non-table parent flags desync", function()
	local st = S.new()
	S.setSnapshot(st, snapshot())
	S.applyPatches(st, { { path = { "coins", "x" }, value = 1 } })
	t.ok(st.desync)
	S.setSnapshot(st, snapshot())
	t.ok(not st.desync)
end)

t.test("a failing listener does not block the rest", function()
	local st = S.new()
	S.setSnapshot(st, snapshot())
	local ran = false
	S.onChanged(st, "coins", function() error("boom") end)
	S.onChanged(st, "coins", function() ran = true end)
	S.applyPatches(st, { { path = { "coins" }, value = 1 } })
	t.ok(ran)
end)

t.test("setLocal fires listeners", function()
	local st = S.new()
	S.setSnapshot(st, snapshot())
	st.state.settings = { lowEffects = false }
	local v: any = nil
	S.onChanged(st, "settings.lowEffects", function(x) v = x end)
	S.setLocal(st, "settings.lowEffects", true)
	t.eq(v, true)
end)

t.test("coins interpolate between syncs", function()
	local m = S.newCoins()
	t.ok(S.coinsSync(m, 100, 10, 5, 0))
	t.near(S.coinsNow(m, 0.5), 105, 1e-9)
	t.near(S.coinsNow(m, 1), 110, 1e-9)
end)

t.test("coins extrapolation is capped", function()
	local m = S.newCoins()
	S.coinsSync(m, 100, 10, 5, 0)
	t.near(S.coinsNow(m, 60), 125, 1e-9)
end)

t.test("stale CoinsSync is ignored", function()
	local m = S.newCoins()
	S.coinsSync(m, 200, 10, 10, 0)
	t.ok(not S.coinsSync(m, 100, 10, 9, 0.1))
	t.near(S.coinsNow(m, 0), 200, 1e-9)
end)

t.test("an authoritative spend wins over an in-flight older sync", function()
	local m = S.newCoins()
	S.coinsSync(m, 500, 10, 10, 0)
	S.coinsSet(m, 100, 0.5, 10.5) -- spend
	t.ok(not S.coinsSync(m, 520, 10, 10.1, 0.6), "sync sent before the spend")
	t.ok(S.coinsSync(m, 112, 10, 11.5, 1.6), "sync after the spend")
	t.near(S.coinsNow(m, 1.6), 112, 1e-9)
end)

t.test("changing income re-anchors without a jump", function()
	local m = S.newCoins()
	S.coinsSync(m, 100, 10, 1, 0)
	S.coinsRate(m, 20, 1)
	t.near(S.coinsNow(m, 1), 110, 1e-9)
	t.near(S.coinsNow(m, 2), 130, 1e-9)
end)

return t.finish()
