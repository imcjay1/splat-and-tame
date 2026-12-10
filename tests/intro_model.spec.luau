--!strict
local t = require("./lib/t")
local M = require("../src/Client/Intro/IntroModel")
local Copy = require("../src/Client/Intro/IntroCopy")

t.test("skip rules", function()
	t.eq(M.mode({}), "full")
	t.eq(M.mode({ reducedMotion = true }), "reduced")
	t.eq(M.mode({ systemReduced = true }), "reduced")
	t.eq(M.mode({ skipCinematics = true }), "fast")
	t.eq(M.mode({ rejoin = true }), "fast")
	t.eq(M.mode({ skipCinematics = true, reducedMotion = true }), "fast")
	t.ok(M.needsTap("full") and M.needsTap("reduced") and not M.needsTap("fast"))
end)

t.test("ready needs min show, then data or timeout", function()
	t.ok(not M.ready({ elapsed = 0.5, shown = 1, dataReady = true }))
	t.ok(M.ready({ elapsed = 2, shown = 1, dataReady = true }))
	t.ok(not M.ready({ elapsed = 2, shown = 0.5, dataReady = true }))
	t.ok(not M.ready({ elapsed = 2, shown = 1, dataReady = false }))
	t.ok(M.ready({ elapsed = M.TIMEOUT, shown = 0.1, dataReady = false }))
end)

t.test("target weights assets and data", function()
	t.near(M.target(0, false), 0, 1e-9)
	t.near(M.target(1, false), M.PRELOAD_WEIGHT, 1e-9)
	t.near(M.target(1, true), 1, 1e-9)
	t.near(M.target(5, true), 1, 1e-9)
end)

t.test("progress is monotonic, rate limited and fills at the timeout", function()
	local p = M.newProgress()
	local last = 0
	for _ = 1, 600 do
		local v = M.stepProgress(p, 1 / 60, 0.5, 1)
		t.ok(v >= last and v <= 0.5 + 1e-9)
		t.ok(v - last <= 1.6 / 60 + 1e-9)
		last = v
	end
	t.near(last, 0.5, 1e-6)
	M.stepProgress(p, 1 / 60, 0.2, 1) -- target falling never moves it back
	t.near(p.shown, 0.5, 1e-6)
	for _ = 1, 120 do
		M.stepProgress(p, 1 / 60, 0.5, M.TIMEOUT)
	end
	t.near(p.shown, 1, 1e-6)
	local q = M.newProgress()
	M.stepProgress(q, 1 / 60, 1, 0)
	t.ok(q.shown >= 0.18 / 60 - 1e-9, "never crawls")
end)

t.test("tips: first leads, permutation, rotates, deterministic", function()
	local n = #Copy.tips
	local a = M.newTips(n, 42)
	local b = M.newTips(n, 42)
	t.eq(M.currentTip(a), 1)
	local seen: { [number]: boolean } = {}
	for i, v in a.order do
		seen[v] = true
		t.eq(v, b.order[i])
	end
	for i = 1, n do
		t.ok(seen[i], "tip " .. i)
	end
	t.ok(not M.stepTips(a, 1))
	t.ok(M.stepTips(a, M.TIP_SECONDS))
	t.eq(a.i, 2)
	for _ = 1, n do
		M.stepTips(a, 99)
	end
	t.eq(a.i, 2, "wraps after a full lap")
end)

t.test("copy rules: ASCII, no bot, UK words", function()
	local all = { Copy.titleTop, Copy.titleBottom, Copy.studio, Copy.loading, Copy.promptTouch, Copy.promptMouse }
	for _, s in Copy.tips do
		table.insert(all, s)
	end
	for _, s in all do
		t.ok(not string.find(s, "[^\32-\126]"), "ASCII: " .. s)
		t.ok(not string.find(string.lower(s), "bot"), "no bot: " .. s)
		t.ok(not string.find(string.lower(s), "color"), "UK spelling: " .. s)
	end
	t.eq(Copy.tips[1], "Tag creatures with paint to tame them")
	t.ok(table.find(Copy.tips, "Golden Flocks pay out big") ~= nil)
end)

t.test("layout fits phone portrait and landscape, tablet, desktop", function()
	local cases = { { 390, 844, true, "phone" }, { 844, 390, true, "phone" }, { 820, 1180, true, "tablet" }, { 1180, 820, true, "tablet" }, { 1280, 720, false, "desktop" }, { 1920, 1080, false, "desktop" } }
	for _, c in cases do
		local w, h = c[1] :: number, c[2] :: number
		local L = M.layout(w, h, c[3] :: boolean)
		local tag = w .. "x" .. h
		t.eq(L.form, c[4], tag)
		t.ok(L.logoW <= w * 0.9 + 1e-6, "logo fits width " .. tag)
		t.ok(L.logoH * 1.0 <= h * 0.5, "logo height " .. tag)
		t.ok(L.barW <= w, "bar " .. tag)
		t.ok(L.promptW <= w and L.promptH >= 56, "prompt " .. tag)
		t.ok(L.tipSize >= 15 and L.smallSize >= 13, "readable " .. tag)
		t.ok(L.diag >= math.sqrt(w * w + h * h), "iris covers " .. tag)
		-- logo (with the studio line) must stay above the bar block, which starts about 0.94h minus ~70 px
		local logoBottom = L.logoY * h + L.logoH / 2 + 40
		t.ok(logoBottom < h * 0.94 - L.barH - L.smallSize - 20, "no overlap " .. tag)
	end
end)

t.test("scatter is seeded and in range", function()
	local c1, c2 = M.clouds(9, 11), M.clouds(9, 11)
	t.eq(#c1, 9)
	for i, c in c1 do
		t.eq(c.y, c2[i].y)
		t.ok(c.y > 0 and c.y < 0.7 and c.phase >= 0 and c.phase <= 1 and c.alpha > 0.5 and c.alpha <= 1)
		t.ok(M.cloudShapes[c.shape] ~= nil)
	end
	for _, hgt in M.hills(16, 7) do
		t.ok(hgt >= 0.035 and hgt <= 0.13)
	end
	t.eq(#M.splatBlobs(10, 5), 10)
	local r = M.atlasCell(4, 256, 2)
	t.eq(r[1], 256)
	t.eq(r[2], 256)
end)

return t.finish()
