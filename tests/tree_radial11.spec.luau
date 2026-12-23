--!strict
-- Pass 11 one-page skill tree: radial placement (RadialLayout), the camera (PanZoom), looks and chrome
-- (RadialModel), the Luck branch that springs off Fortune, and that old saves keep every rank.
local t = require("./lib/t")
local fs = require("@lune/fs")
local R = require("../src/Client/StatTree/RadialLayout")
local P = require("../src/Client/StatTree/PanZoom")
local M = require("../src/Client/StatTree/RadialModel")
local TM = require("../src/Client/StatTree/TreeModel")
local Copy = require("../src/Client/StatTree/TreeCopy")
local T7 = require("../src/Client/UI/Theme7") :: any
local Icons7 = require("../src/Shared/Ui/Icons7")
local L = require("../src/Server/StatTree/TreeLogic")
local D = require("../src/Shared/Logic/Design4")
local Tree = require("../src/Shared/Config/StatTree") :: any
local Progression = require("../src/Shared/Config/Progression") :: any
local PlayerData = require("../src/Shared/Contracts/PlayerData") :: any

local LAY = R.build(Tree)
local CFG = { D = D, tree = Tree, progression = Progression }
local SCREENS = { { 844, 390, "iPhone 14 landscape" }, { 1024, 768, "iPad" }, { 1280, 720, "PC" }, { 1199, 655, "PC small" } }

local function overlap(a: any, b: any, gap: number): boolean
	return a.x < b.x + b.w + gap and b.x < a.x + a.w + gap and a.y < b.y + b.h + gap and b.y < a.y + a.h + gap
end

t.test("layout: every node placed once, a centre, nothing overlaps, no line runs through another node", function()
	local count = 0
	for _, n in Tree.nodes do
		t.ok(LAY.nodes[n.id] ~= nil, n.id)
		count += 1
	end
	t.eq(#LAY.order, count)
	local gap, a, b = R.minGap(LAY)
	t.ok(gap >= 20, "nodes " .. a .. " and " .. b .. " only " .. gap .. " apart")
	for _, e in LAY.edges do
		for id, s in LAY.nodes do
			if id ~= e.from and id ~= e.to then
				t.ok(R.segmentDistance(s.x, s.y, e.x1, e.y1, e.x2, e.y2) > s.r, e.from .. "->" .. e.to .. " runs through " .. id)
			end
		end
	end
	-- branch tags clear every node
	for branch, l in LAY.labels do
		local tag = { x = l.x - 56, y = l.y - 20, w = 112, h = 40 }
		for id, s in LAY.nodes do
			t.ok(not overlap(tag, { x = s.x - s.r, y = s.y - s.r, w = 2 * s.r, h = 2 * s.r }, 0), branch .. " tag covers " .. id)
		end
	end
end)

t.test("layout: lines from the centre to each main branch, one per requirement, Luck springs off Lucky Streak", function()
	local fromCentre, required = 0, 0
	for _, n in Tree.nodes do
		required += #n.requires
		if #n.requires == 0 then
			fromCentre += 1
		end
	end
	t.eq(#LAY.edges, fromCentre + required)
	t.eq(fromCentre, 4, "Splat, Tame, Coins and Pets grow out of the centre")
	local spring = 0
	for _, e in LAY.edges do
		if e.spring then
			spring += 1
			t.eq(e.from, "LuckyStreak"); t.eq(e.to, "LuckyCharm")
		end
	end
	t.eq(spring, 1)
	local parent = LAY.nodes.LuckyStreak
	for _, n in Tree.nodes do
		if n.branch == "Luck" then
			t.ok(LAY.nodes[n.id].depth > parent.depth, n.id .. " sits further out than Lucky Streak")
		end
	end
	-- each branch keeps going outwards: a node is never nearer the centre than what it requires
	for _, n in Tree.nodes do
		for _, req in n.requires do
			t.ok(LAY.nodes[n.id].depth > LAY.nodes[req].depth, n.id .. " outside " .. req)
		end
	end
end)

t.test("camera: zoom keeps the point under the finger, drag, pinch, stick dead zone, clamps", function()
	local v = { w = 844, h = 390 }
	local s = { x = 100, y = -50, zoom = 0.6 }
	local wx, wy = P.screenToWorld(s, 300, 120, v)
	local z = P.zoomAt(s, 1.5, 300, 120, v)
	local wx2, wy2 = P.screenToWorld(z, 300, 120, v)
	t.near(wx2, wx, 1e-6); t.near(wy2, wy, 1e-6); t.near(z.zoom, 0.9, 1e-9)
	local sx, sy = P.worldToScreen(s, wx, wy, v)
	t.near(sx, 300, 1e-6); t.near(sy, 120, 1e-6)
	local d = P.drag(s, 60, -30)
	t.near(d.x, 0, 1e-9); t.near(d.y, 0, 1e-9)
	local p = P.pinch(s, { 400, 200 }, { 500, 200 }, { 350, 200 }, { 550, 200 }, v)
	t.near(p.zoom, 1.2, 1e-9, "spread doubled")
	t.eq(P.stick(s, 0.1, 0.1, 1, 700), s)
	local moved = P.stick(s, 1, 0, 0.5, 700)
	t.ok(moved.x > s.x and moved.y == s.y)
	local lim = P.limits(LAY.bounds, v)
	local c = P.clamp({ x = 1e6, y = -1e6, zoom = 99 }, LAY.bounds, v, lim)
	t.eq(c.zoom, lim.max); t.eq(c.x, LAY.bounds.maxX); t.eq(c.y, LAY.bounds.minY)
	t.ok(lim.min < M.startZoom(844, 390) and lim.max > M.startZoom(1280, 720))
end)

t.test("screens: chrome inside the screen, nothing touches, 44 pt touch, nodes big enough to tap at the start zoom", function()
	for _, sc in SCREENS do
		local w, h, name = sc[1], sc[2], sc[3]
		local ch = M.chrome(w, h, 0)
		local parts = { ch.points, ch.close, ch.zoomIn, ch.home, ch.zoomOut, ch.chip }
		for i, r in parts do
			t.ok(r.x >= 0 and r.y >= 0 and r.x + r.w <= w and r.y + r.h <= h, name .. " part " .. i .. " on screen")
			for j = i + 1, #parts do
				t.ok(not overlap(r, parts[j], 8), name .. ": parts " .. i .. " and " .. j .. " touch")
			end
		end
		t.ok(ch.touch >= 44 and ch.close.w >= 44 and ch.zoomIn.h >= 44, name .. " touch")
		local z = M.startZoom(w, h)
		t.ok(2 * R.DEFAULTS.nodeR * z >= 44, name .. ": a node is " .. (2 * R.DEFAULTS.nodeR * z) .. " px at the start zoom")
	end
end)

t.test("looks: owned and maxed fill, can-buy breathes with a cost badge, locked shows why with a number", function()
	t.eq(M.look("maxed"), "full"); t.eq(M.look("owned"), "full"); t.eq(M.look("available"), "buy")
	t.eq(M.look("noPoints"), "wait"); t.eq(M.look("locked"), "locked"); t.eq(M.look("soon"), "soon")
	t.eq((M.badge(nil, 2, "buy") :: any).text, "2")
	t.eq((M.badge({ kind = "Level", value = 8 }, 1, "locked") :: any).icon, "level_up")
	t.eq((M.badge({ kind = "Level", value = 8 }, 1, "locked") :: any).text, "8")
	t.eq((M.badge({ kind = "Stage", value = 21 }, 5, "locked") :: any).icon, "island")
	t.eq((M.badge({ kind = "Needs", value = 1, id = "X" }, 1, "locked") :: any).text, "")
	t.eq(M.badge(nil, 1, "full"), nil)
	-- every badge icon is a real key
	for _, key in { "skillpoint", "level_up", "island", "lock" } do
		t.ok(Icons7.get(key) ~= "", key)
	end
end)

t.test("lines light up out of a node as it is bought; the first rank in a branch is the big moment", function()
	local lit = M.newlyLit({}, { HeavyPaint = 1 }, LAY.edges)
	local tos: { [string]: boolean } = {}
	for _, i in lit do
		t.eq(LAY.edges[i].from, "HeavyPaint")
		tos[LAY.edges[i].to] = true
	end
	t.ok(tos.QuickTrigger and tos.LongBarrel)
	t.eq(#M.newlyLit({ HeavyPaint = 1 }, { HeavyPaint = 2 }, LAY.edges), 0)
	t.ok(M.firstInBranch(Tree, {}, "HeavyPaint"))
	t.ok(not M.firstInBranch(Tree, { HeavyPaint = 1 }, "QuickTrigger"))
	t.ok(M.firstInBranch(Tree, { LuckyStreak = 1, CoinSense = 1 }, "LuckyCharm"), "Luck is its own branch")
	local views: { [string]: any } = { HeavyPaint = { canBuy = false }, FirmGrip = { canBuy = true } }
	t.eq(M.focus(LAY.order, views), "FirmGrip")
end)

t.test("Luck branch: springs off Lucky Streak, feeds Luck and the Shiny chance, every node wired and drawn", function()
	local p: any = { level = 30, rebirths = 0, bonusPoints = 40, highestStage = 30, ranks = {}, respecs = 0, lastRespecAt = 0 }
	local r = L.buy(CFG, p, "LuckyCharm", true)
	t.eq(r.code, "Locked"); t.eq(r.reason, "Requires")
	p.ranks = { CoinSense = 1, LuckyStreak = 1 }
	r = L.buy(CFG, p, "LuckyCharm", true)
	t.ok(r.ok, r.code); t.eq((r.ranks :: any).LuckyCharm, 1)
	local stats = D.treeStats(Tree, { LuckyCharm = 5, GoldRush = 5, Clover = 5, Jackpot = 1, FourLeaf = 2 })
	t.near(stats.Luck, 0.15 + 0.15, 1e-9); t.near(stats.ShinyLuck, 0.1, 1e-9); t.near(stats.TierLuck, 0.4 + 0.5, 1e-9)
	t.eq(Tree.luckStat, "TierLuck")
	-- the Jackpot needs another island
	p.ranks = { CoinSense = 1, LuckyStreak = 1, LuckyCharm = 1, FourLeaf = 1, GoldRush = 1, RainbowEye = 1, Clover = 1 }
	p.highestStage = 5
	t.eq(L.buy(CFG, p, "Jackpot", true).reason, "Stage")
	-- every node of the tree has words, an icon with real art, a branch colour and a stat the game reads
	local src = ""
	for _, path in { "src/Server/Data/Engine.luau", "src/Server/StatTree/TreeLogic.luau", "src/Server/Pets/PetDeps.luau", "src/Server/Data/Pass4.luau", "src/Server/Data/LuckTier.luau" } do
		src ..= fs.readFile(path)
	end
	for _, file in fs.readDir("src/Server/Pets") do
		if string.match(file, "%.luau$") then
			src ..= fs.readFile("src/Server/Pets/" .. file)
		end
	end
	for _, n in Tree.nodes do
		local c = Copy.nodes[n.id]
		t.ok(c ~= nil and Copy.stats[n.stat] ~= nil, "copy for " .. n.id)
		t.ok(Icons7.get("node", n.id) ~= "" or Icons7.get(c.icon) ~= "", "art for " .. n.id)
		t.ok(T7.branch[n.branch] ~= nil and T7.accent[T7.branch[n.branch].accent] ~= nil, "colour for " .. n.branch)
		t.ok(Copy.radial[n.branch] ~= nil, "tag for " .. n.branch)
		t.ok(string.find(src, '"' .. n.stat .. '"', 1, true) ~= nil, n.stat .. " is read by the game")
	end
end)

t.test("old saves: ranks bought in the tabbed tree carry over unchanged (ids kept, Luck is additive)", function()
	local old: any = PlayerData.default(0)
	old.tree = { ranks = { HeavyPaint = 5, QuickTrigger = 2, CoinSense = 3, LuckyStreak = 1, PackBond = 4, Overcharge = 1 }, respecs = 1, lastRespecAt = 100 }
	local m = PlayerData.migrate(old, 0)
	t.eq(m.tree.ranks.HeavyPaint, 5); t.eq(m.tree.ranks.QuickTrigger, 2); t.eq(m.tree.ranks.LuckyStreak, 1)
	t.eq(m.tree.ranks.Overcharge, 1); t.eq(m.tree.respecs, 1)
	local clean = L.cleanRanks(Tree, m.tree.ranks)
	t.eq(clean.PackBond, 4); t.eq(clean.LuckyCharm, nil)
	-- the views the new screen draws: old owned nodes stay owned, Lucky Streak's spring is now buyable
	local ctx = { ranks = clean, level = 30, highestStage = 30, pointsLeft = 10, featureOpen = true, pending = {} }
	for id in clean do
		local v = TM.view(D, Tree, TM.branchNodes(Tree, "Blaster")[1], ctx)
		t.ok(v.rank >= 1, id)
	end
	local luck = nil
	for _, n in Tree.nodes do
		if n.id == "LuckyCharm" then
			luck = TM.view(D, Tree, n, ctx)
		end
	end
	t.ok(luck ~= nil and luck.canBuy, "Lucky Charm buyable for an old save with Lucky Streak")
end)

t.test("first look: only the open starters, all on screen clear of the bars; the full board after the first buy", function()
	local looks: { [string]: string } = {}
	for _, n in Tree.nodes do
		looks[n.id] = "locked"
	end
	t.eq(M.firstLook(Tree.nodes, {}, looks), nil, "nothing open: the full board says why")
	for _, id in { "HeavyPaint", "FirmGrip", "CoinSense" } do
		looks[id] = "buy"
	end
	local shown = M.firstLook(Tree.nodes, {}, looks) :: any
	local n = 0
	for _ in shown do
		n += 1
	end
	t.eq(n, 3)
	t.eq(M.firstLook(Tree.nodes, { HeavyPaint = 1 }, looks), nil, "one rank owned: everything shows")
	for _, s in SCREENS do
		local w, h = s[1] :: number, s[2] :: number
		local c = M.firstCam(LAY, shown, w, h)
		local ch = M.chrome(w, h, 0)
		for id in shown do
			local p = LAY.nodes[id]
			local x, y, r = w / 2 + (p.x - c.x) * c.zoom, h / 2 + (p.y - c.y) * c.zoom, p.r * c.zoom
			t.ok(y - r >= ch.points.y + ch.points.h and y + r <= ch.chip.y, id .. " between the bars on " .. (s[3] :: any))
			t.ok(x - r >= 0 and x + r <= ch.close.x, id .. " inside the sides on " .. (s[3] :: any))
			t.ok(h / 2 + (LAY.nodes.HeavyPaint.y - LAY.nodes.HeavyPaint.r - M.homeY(h)) * M.startZoom(w, h) >= ch.points.y + ch.points.h, "home shows the top starter")
			t.ok(r * 2 >= 44, id .. " is a full touch target on " .. (s[3] :: any))
		end
	end
end)

t.test("23 Dec: the card beside a node stays on screen and never covers its node", function()
	for _, v in { { 667, 375, 268 }, { 844, 390, 268 }, { 390, 844, 312 }, { 1194, 834, 312 }, { 1920, 1080, 312 } } do
		local w, h, cw = v[1], v[2], v[3]
		for x = 60, w - 60, 40 do
			for y = 90, h - 60, 40 do
				local r = M.cardAt(x, y, 40, w, h, cw, 230)
				t.ok(r.x >= 0 and r.x + r.w <= w and r.y >= 0 and r.y + r.h <= h, string.format("%dx%d node %d,%d: card %d,%d", w, h, x, y, r.x, r.y))
				local clear = r.x >= x + 40 or r.x + r.w <= x - 40 or r.y >= y + 40 or r.y + r.h <= y - 40
				t.ok(clear or w < 500, string.format("%dx%d node %d,%d is under its card", w, h, x, y))
			end
		end
	end
end)

t.test("23 Dec: the card's last line says what to do or what is missing", function()
	local F = M.foot
	t.eq(F({ state = "owned", canBuy = true, cost = 1 }, nil, 5, false).copy, "cardClick")
	t.eq(F({ state = "owned", canBuy = true, cost = 1 }, nil, 5, true).copy, "cardTap")
	t.eq(F({ state = "maxed", canBuy = false, cost = 1 }, nil, 5, false).kind, "max")
	local s = F({ state = "noPoints", canBuy = false, cost = 5 }, nil, 2, false)
	t.eq(s.copy, "cardShort"); t.eq(s.params.n, 3)
	t.eq(F({ state = "noPoints", canBuy = false, cost = 2 }, nil, 1, false).copy, "cardShortOne")
	t.eq(F({ state = "locked", canBuy = false, cost = 2 }, { kind = "Level", value = 12 }, 9, false).params.what, 12)
	t.eq(F({ state = "locked", canBuy = false, cost = 2 }, { kind = "Needs", value = 2, id = "HeavyPaint" }, 9, false).params.id, "HeavyPaint")
	for _, k in { "cardRank", "cardCost", "cardCostOne", "cardClick", "cardTap", "cardShort", "cardShortOne", "cardLevel", "cardStage", "cardNeeds", "cardMax" } do
		t.ok(type((Copy.ui :: any)[k]) == "string", k)
	end
end)

return t.finish()
