--!strict
local t = require("./lib/t")
local K = require("../src/Client/Intro/KaizenModel")

t.test("every piece has a real asset id and a flash twin for each block", function()
	for name, p in K.pieces do
		t.ok(string.match(p.id, "^rbxassetid://%d+$") ~= nil, "id " .. name)
		t.ok(p.w > 0 and p.h > 0, "size " .. name)
	end
	for _, n in K.blocks do
		t.ok(K.pieces[n] ~= nil and K.pieces[n .. "_w"] ~= nil, "block + flash " .. n)
		t.eq(K.pieces[n .. "_w"].x, K.pieces[n].x)
		t.eq(K.pieces[n .. "_w"].w, K.pieces[n].w)
	end
	t.eq(#K.letters, 6)
	for _, n in K.letters do
		t.ok(K.pieces[n] ~= nil, n)
	end
	t.eq(K.studioName, "Kaizen Games")
	t.eq(K.pieces.stem.id, "rbxassetid://84050188656475")
	t.eq(K.pieces.L6_N.id, "rbxassetid://81727819951021")
end)

t.test("asset list is unique and covers pieces and fx", function()
	local ids = K.assetIds()
	local seen: { [string]: boolean } = {}
	for _, id in ids do
		t.ok(not seen[id], "duplicate " .. id)
		seen[id] = true
	end
	for _, p in K.pieces do
		t.ok(seen[p.id], p.id)
	end
	for _, id in K.fx do
		t.ok(seen[id], id)
	end
end)

t.test("copy has no Sky Splat wording", function()
	local all = { K.studioName, K.brandLabel, K.readyLabel }
	for _, s in K.stageNames do
		table.insert(all, s)
	end
	for _, s in all do
		t.ok(not string.find(string.lower(s), "sky"), s)
		t.ok(not string.find(string.lower(s), "splat"), s)
		t.ok(not string.find(string.lower(s), "paint"), s)
		t.ok(not string.find(string.lower(s), "island"), s)
		t.ok(not string.find(s, "[^\32-\126]"), "ASCII " .. s)
	end
end)

t.test("build order is ascending and ends on the spark", function()
	local last = 0
	for _, step in K.build do
		t.ok((step[1] :: number) > last)
		last = step[1] :: number
	end
	t.ok(last < 1)
	t.eq(K.build[#K.build][2], "spark")
	t.eq(K.build[1][2], "stem")
	local steps: { [string]: boolean } = {}
	for _, step in K.build do
		steps[step[2] :: string] = true
	end
	for _, n in K.blocks do
		t.ok(steps[n], "block built " .. n)
	end
	t.ok(steps.word and steps.games)
end)

t.test("the bar cannot finish before MIN_TIME and never exceeds the real progress", function()
	t.near(K.goal(1, 0), 0, 1e-9)
	t.near(K.goal(1, 0.35), 0, 1e-9)
	t.ok(K.goal(1, 1) < 1)
	t.ok(K.goal(1, K.MIN_TIME - 0.25) >= 0.999999)
	t.near(K.goal(0.3, 10), 0.3, 1e-9)
	t.near(K.goal(5, 10), 1, 1e-9)
	t.near(K.goal(-1, 10), 0, 1e-9)
end)

t.test("shown eases up, snaps the last sliver and never goes back", function()
	local s = 0
	local last = 0
	for _ = 1, 600 do
		s = K.easeShown(s, 0.6, 1 / 60)
		t.ok(s >= last and s <= 0.6 + 1e-9)
		last = s
	end
	t.near(s, 0.6, 1e-9)
	t.eq(K.easeShown(0.8, 0.5, 1 / 60), 0.8)
end)

t.test("next build respects the gap, the marks and the end", function()
	t.eq(K.nextBuild(0, 0.03, 10), nil)
	t.eq(K.nextBuild(0, 0.04, 10), 1)
	t.eq(K.nextBuild(0, 0.5, 0.1), nil)
	t.eq(K.nextBuild(0, 0.5, K.BUILD_GAP + 0.01), 1)
	t.eq(K.nextBuild(#K.build, 1, 10), nil)
	t.eq(K.nextBuild(#K.build - 1, 0.93, 10), nil)
	t.eq(K.nextBuild(#K.build - 1, 0.94, 10), #K.build)
end)

t.test("stage progress is weighted and names the first unfinished stage", function()
	local wsum = 0
	for _, w in K.stageWeights do
		wsum += w
	end
	t.near(wsum, 1, 1e-9)
	t.eq(#K.stageNames, #K.stageWeights)
	t.near(K.realProgress({ 0, 0 }), 0, 1e-9)
	t.near(K.realProgress({ 1, 0 }), 0.2, 1e-9)
	t.near(K.realProgress({ 1, 0.5 }), 0.6, 1e-9)
	t.near(K.realProgress({ 1, 1 }), 1, 1e-9)
	t.eq(K.activeStage({ 0, 0 }), 1)
	t.eq(K.activeStage({ 1, 0.2 }), 2)
	t.eq(K.activeStage({ 1, 1 }), 2)
	-- the crawl lifts a stalled stage a little but never past the next stage's weight, and never backwards
	local c0 = K.crawlProgress({ 1, 0 }, 2, 0)
	local c5 = K.crawlProgress({ 1, 0 }, 2, 5)
	local c60 = K.crawlProgress({ 1, 0 }, 2, 60)
	t.near(c0, 0.2, 1e-9)
	t.ok(c5 > c0 and c60 >= c5 and c60 < 0.2 + 0.8 * 0.55 + 1e-9)
	t.near(K.crawlProgress({ 1, 1 }, 2, 0), 1, 1e-9)
end)

t.test("ready needs MIN_TIME, a settled logo or the cap, and no debug hold", function()
	t.ok(not K.ready(1, 1, true, false))
	t.ok(K.ready(K.MIN_TIME, 1, true, false))
	t.ok(not K.ready(K.MIN_TIME, 1, false, false))
	t.ok(not K.ready(K.MIN_TIME, 0.5, true, false))
	t.ok(K.ready(K.MAX_TIME, 0.2, false, false))
	t.ok(not K.ready(K.MAX_TIME, 1, true, true))
	t.ok(K.MIN_TIME < K.MAX_TIME)
end)

t.test("stage fit and dock text stay in range", function()
	t.near(K.fit(1280, 720), 1, 1e-9)
	t.near(K.fit(100, 100), 0.42, 1e-9)
	t.near(K.fit(8000, 8000), 2, 1e-9)
	t.ok(K.fit(844, 390) < 1 and K.fit(844, 390) >= 0.42)
	t.ok(K.dockTextSizes(1).status == 15 and K.dockTextSizes(1).brand == 13)
	local phone = K.dockTextSizes(0.54)
	t.ok(phone.status * 0.54 >= 13 - 1e-9 and phone.brand * 0.54 >= 12 - 1e-9)
	t.eq(K.dockTextSizes(0).status, 15)
end)

t.test("tile grid covers the screen and the wave fits inside TILE_WAIT", function()
	for _, c in { { 1280, 720 }, { 1920, 1080 }, { 844, 390 }, { 390, 844 }, { 820, 1180 } } do
		local w, h = c[1], c[2]
		local g = K.tileGrid(w, h)
		t.ok(g.tile >= 48)
		t.ok(g.cols * g.tile >= w and g.rows * g.tile >= h, "covers " .. w .. "x" .. h)
		t.ok(g.ox <= 0 and g.oy <= 0, "centred overhang")
		local far = K.tileDelay(g.maxD, g.maxD, 1)
		t.ok(far + 0.42 <= K.TILE_WAIT, "wave ends in time " .. w .. "x" .. h)
		t.ok(K.tileDelay(0, g.maxD, 0) >= 0.08)
		t.ok(K.tileDelay(g.maxD * 0.5, g.maxD, 0) > K.tileDelay(0, g.maxD, 0))
	end
	t.ok(K.tileWaveEnd() <= K.TILE_WAIT)
end)

t.test("plan follows the mode and skips for a rejoin or skipCinematics", function()
	t.eq(K.plan("full"), "full")
	t.eq(K.plan("reduced"), "reduced")
	t.eq(K.plan("fast"), "skip")
end)

t.test("timings keep the original values", function()
	t.eq(K.MIN_TIME, 2.5)
	t.eq(K.MAX_TIME, 7)
	t.eq(K.COMPLETE_DELAY, 1.1)
	t.eq(K.READY_WAIT, 0.35)
	t.eq(K.TUCK_WAIT, 0.2)
	t.eq(K.TILE_WAIT, 1.3)
	t.ok(K.REDUCED_HOLD + K.REDUCED_FADE <= 1.5, "reduced stays short")
	t.ok(K.CUT_FADE <= 0.3)
end)

return t.finish()
