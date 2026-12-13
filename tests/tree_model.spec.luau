--!strict
-- Stat tree screen rules (Client/StatTree): node states, connectors, tooltips, pan and zoom, respec button, the XP
-- bar's fills and place, and that every node and stat has its words.
local t = require("./lib/t")
local M = require("../src/Client/StatTree/TreeModel")
local X = require("../src/Client/StatTree/XpModel")
local Copy = require("../src/Client/StatTree/TreeCopy")
local D = require("../src/Shared/Logic/Design4")
local Tree = require("../src/Shared/Config/StatTree") :: any
local Progression = require("../src/Shared/Config/Progression") :: any
local Layout = require("../src/Client/UI/Layout")

local function ctx(over: { [string]: any }?): any
	local c: any = { ranks = {}, level = 10, highestStage = 5, pointsLeft = 9, featureOpen = true, pending = {} }
	for k, v in over or {} do
		c[k] = v
	end
	return c
end

t.test("every node, stat and branch has its words, and no emoji or 'bot'", function()
	for _, n in Tree.nodes do
		local c = Copy.nodes[n.id]
		t.ok(c and #c.name > 0 and #c.line > 0 and #c.icon > 0, "copy for " .. n.id)
		t.ok(Copy.stats[n.stat], "stat copy for " .. n.stat)
		t.ok(not string.find(string.lower(c.name .. c.line), "bot", 1, true), n.id)
		for _, ch in { string.byte(c.name .. c.line, 1, -1) } do
			t.ok(ch < 128, "plain text in " .. n.id)
		end
	end
	for _, b in Tree.branches do
		t.ok(Copy.branches[b], "branch copy for " .. b)
	end
	t.eq(Copy.render("Rank {rank}/{max}", { rank = 2, max = 5 }), "Rank 2/5")
	t.eq(Copy.render("{missing} stays", {}), "{missing} stays")
end)

t.test("geometry: 9 nodes a branch, capstones bigger, one edge per requirement, nothing overlaps", function()
	for _, b in Tree.branches do
		local nodes = M.branchNodes(Tree, b)
		t.eq(#nodes, 9, b)
		t.eq(nodes[1].row, 1); t.eq(nodes[9].row, 6); t.ok(M.isCapstone(nodes[9]))
		t.eq(M.nodeSize(nodes[9]), M.geo.cap); t.eq(M.nodeSize(nodes[1]), M.geo.node)
		local want = 0
		for _, n in nodes do
			want += #n.requires
		end
		local edges = M.edges(Tree, b)
		t.eq(#edges, want, b .. " edges")
		for _, e in edges do
			t.ok(e.y2 > e.y1, "edges run downwards"); t.ok(e.length >= M.geo.row - 1)
		end
		local w, h = M.canvasSize(Tree, b)
		for i, a in nodes do
			local ax, ay = M.nodePos(a)
			t.ok(ax - M.nodeSize(a) / 2 >= 0 and ax + M.nodeSize(a) / 2 <= w and ay - M.nodeSize(a) / 2 >= 0 and ay + M.nodeSize(a) / 2 <= h, a.id .. " on the canvas")
			for j = i + 1, #nodes do
				local bx, by = M.nodePos(nodes[j])
				local gap = math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) - (M.nodeSize(a) + M.nodeSize(nodes[j])) / 2
				t.ok(gap >= 10, a.id .. " clear of " .. nodes[j].id)
			end
		end
	end
	t.ok(M.geo.node >= 56, "a node is a full touch target at scale 1")
end)

t.test("node states follow the rules the server applies", function()
	local v = M.views(D, Tree, "Blaster", ctx())
	t.eq(v.HeavyPaint.state, "available"); t.ok(v.HeavyPaint.canBuy)
	t.eq(v.QuickTrigger.state, "locked"); t.eq(v.QuickTrigger.reason, "Requires"); t.eq(v.QuickTrigger.needs[1], "HeavyPaint")
	v = M.views(D, Tree, "Blaster", ctx({ ranks = { HeavyPaint = 5, QuickTrigger = 2 }, pointsLeft = 0 }))
	t.eq(v.HeavyPaint.state, "maxed"); t.ok(not v.HeavyPaint.canBuy)
	t.eq(v.QuickTrigger.state, "owned"); t.eq(v.QuickTrigger.reason, "Points"); t.ok(not v.QuickTrigger.canBuy)
	t.eq(v.LongBarrel.state, "noPoints")
	t.eq(v.SplatCrit.state, "noPoints", "level 10 clears the level 8 gate; only points are missing")
	v = M.views(D, Tree, "Blaster", ctx({ ranks = { HeavyPaint = 1, QuickTrigger = 1 }, level = 5 }))
	t.eq(v.SplatCrit.state, "locked"); t.eq(v.SplatCrit.reason, "Level")
	t.eq(M.buyable(v), 3, "Heavy Paint, Quick Trigger, Long Barrel")
	-- the feature lock shuts everything
	v = M.views(D, Tree, "Blaster", ctx({ featureOpen = false }))
	t.eq(v.HeavyPaint.state, "locked"); t.eq(v.HeavyPaint.reason, "Feature"); t.eq(M.buyable(v), 0)
	-- capstone: both parents and the island
	local all = { HeavyPaint = 1, QuickTrigger = 1, LongBarrel = 1, SplatCrit = 1, ThickPaint = 1, BigSplat = 1, Splash = 1, RapidFire = 1 }
	v = M.views(D, Tree, "Blaster", ctx({ ranks = all, level = 60, pointsLeft = 9 }))
	t.eq(v.Overcharge.state, "locked"); t.eq(v.Overcharge.reason, "Stage"); t.ok(v.Overcharge.capstone)
	v = M.views(D, Tree, "Blaster", ctx({ ranks = all, level = 60, pointsLeft = 9, highestStage = 30 }))
	t.ok(v.Overcharge.canBuy)
	-- Companion's first node needs Meadow_03
	t.eq(M.views(D, Tree, "Companion", ctx({ highestStage = 2 })).PackBond.reason, "Stage")
end)

t.test("a held-back stat shows as Coming soon and cannot be bought", function()
	local v = M.views(D, Tree, "Taming", ctx({ pending = { TamePower = true } }))
	t.eq(v.FirmGrip.state, "soon"); t.eq(v.FirmGrip.reason, "Soon"); t.ok(not v.FirmGrip.canBuy)
	t.eq(v.Tracker.state, "soon")
	t.eq(M.views(D, Tree, "Taming", ctx()).FirmGrip.state, "available")
end)

t.test("connectors light when the node above is learned and go live when both are", function()
	local e = M.edges(Tree, "Blaster")[1]
	t.eq(e.from, "HeavyPaint")
	local lit, live = M.edgeState({}, e)
	t.ok(not lit and not live)
	lit, live = M.edgeState({ HeavyPaint = 1 }, e)
	t.ok(lit and not live)
	lit, live = M.edgeState({ HeavyPaint = 1, [e.to] = 1 }, e)
	t.ok(lit and live)
end)

t.test("focus: the first learnable node, else the first not maxed", function()
	local nodes = M.branchNodes(Tree, "Blaster")
	local f = M.focusNode(nodes, M.views(D, Tree, "Blaster", ctx({ ranks = { HeavyPaint = 5 } })))
	t.eq((f :: any).id, "QuickTrigger")
	f = M.focusNode(nodes, M.views(D, Tree, "Blaster", ctx({ ranks = { HeavyPaint = 5 }, pointsLeft = 0 })))
	t.eq((f :: any).id, "QuickTrigger")
end)

t.test("tooltip: before and after for the node and the tree total", function()
	local node = D.treeStats and Tree.nodes[5] -- ThickPaint
	t.eq(node.id, "ThickPaint")
	local tip = M.tip(Tree, { HeavyPaint = 5, ThickPaint = 2 }, node)
	t.near(tip.nodeNow, 0.16, 1e-9); t.near(tip.nodeNext :: number, 0.24, 1e-9)
	t.near(tip.totalNow, 0.36, 1e-9); t.near(tip.totalNext :: number, 0.44, 1e-9)
	local maxed = M.tip(Tree, { ThickPaint = 5 }, node)
	t.eq(maxed.nodeNext, nil); t.eq(maxed.totalNext, nil)
	t.eq(M.valueText("percent", 0.12), "+12%"); t.eq(M.valueText("percent", 0.125), "+12.5%"); t.eq(M.valueText("percent", 0), "+0%")
	t.eq(M.valueText("hours", 2), "+2h"); t.eq(M.valueText("flag", 1), "On"); t.eq(M.valueText("flag", 0, "Yes", "No"), "No")
	local spent, total = M.branchSpent(Tree, "Blaster", { HeavyPaint = 5, ThickPaint = 1, CoinSense = 5 })
	t.eq(spent, 7); t.eq(total, 5 + 5 + 5 + 5 + 10 + 10 + 10 + 10 + 5)
end)

t.test("pan and zoom: clamped, centred when small, and a pinch keeps its point still", function()
	-- canvas wider than the view: no gap on either side
	local x, y = M.clampPan(50, -9999, 1, 300, 400, 500, 800)
	t.eq(x, 0); t.eq(y, -400)
	x, y = M.clampPan(50, -9999, 1, 300, 400, 500, 800, 40)
	t.eq(x, 40); t.eq(y, -440)
	-- canvas smaller than the view: centred
	x, y = M.clampPan(123, 456, 1, 600, 900, 300, 500)
	t.eq(x, 150); t.eq(y, 200)
	local nx, ny, nz = M.zoomAt(-100, -200, 1, 2, 150, 150)
	t.eq(nz, M.zoom.max)
	-- the canvas point under the focus is the same before and after
	t.near((150 - -100) / 1, (150 - nx) / nz, 1e-9); t.near((150 - -200) / 1, (150 - ny) / nz, 1e-9)
	local _, _, low = M.zoomAt(0, 0, 1, 0.01, 0, 0)
	t.eq(low, M.zoom.min)
	local cx, cy = M.centreOn(100, 200, 1.5, 300, 400)
	t.eq(cx, 0); t.eq(cy, -100)
	local gx, gy = M.glide(0, 0, 99999, -100)
	t.near(gx, 198, 1e-9); t.near(gy, -22, 1e-9)
	local w = M.canvasSize(Tree, "Blaster")
	t.ok(M.fitZoom(322, w) >= 0.7 and M.fitZoom(322, w) <= 1.15); t.eq(M.fitZoom(2000, w), 1.15)
end)

t.test("screen layout: a sheet on a phone, a side card when wide, always inside the window", function()
	local phone = M.screen(322, 470, 56)
	t.ok(not phone.side); t.eq(phone.graph.w, 322); t.ok(phone.detail.y + phone.detail.h <= 470); t.ok(phone.detail.h >= 150)
	local land = M.screen(584, 188, 56)
	t.ok(land.side); t.ok(land.graph.w + land.detail.w <= 584); t.ok(land.graph.y + land.graph.h <= 188 + 1 or land.graph.h == 120)
	local desk = M.screen(604, 370, 44)
	t.ok(desk.side); t.ok(desk.graph.w >= 300); t.eq(desk.detail.x + desk.detail.w, 604)
end)

t.test("respec button: free, priced, waiting, nothing to reset, too poor", function()
	t.eq(M.respec(Tree, 0, 0, 1000, 1e6, 0, 0).reason, "Nothing")
	local free = M.respec(Tree, 0, 0, 1000, 1e6, 5, 0)
	t.ok(free.can); t.eq(free.cost, 0)
	local wait = M.respec(Tree, 1, 1000, 1300, 1e6, 5, 1e9)
	t.eq(wait.reason, "Wait"); t.eq(wait.readyIn, 300)
	t.eq(M.respec(Tree, 1, 1000, 1600, 1e6, 5, 99999).reason, "Coins")
	local paid = M.respec(Tree, 1, 1000, 1600, 1e6, 5, 100000)
	t.ok(paid.can); t.eq(paid.cost, 100000)
end)

t.test("XP bar: ratio, the curve and the fills across level-ups", function()
	t.eq(X.ratio(30, 60), 0.5); t.eq(X.ratio(999, 60), 1); t.eq(X.ratio(5, 0), 1); t.eq(X.ratio(0 / 0, 60), 0)
	for _, l in { 1, 2, 9, 50, 99, 100 } do
		t.eq(X.need(Progression, l), D.xpToNext(Progression, l), "level " .. l)
	end
	local one = X.steps(3, 0.2, 3, 0.6)
	t.eq(#one, 1); t.eq(one[1].from, 0.2); t.eq(one[1].to, 0.6); t.ok(not one[1].levelUp)
	local up = X.steps(3, 0.8, 5, 0.25)
	t.eq(#up, 3); t.eq(up[1].from, 0.8); t.eq(up[1].to, 1); t.eq(up[1].level, 4); t.ok(up[1].levelUp)
	t.eq(up[2].from, 0); t.eq(up[2].level, 5); t.eq(up[3].to, 0.25); t.ok(not up[3].levelUp)
	local many = X.steps(1, 0.5, 20, 0.1)
	t.eq(#many, X.MAX_STEPS + 1); t.eq(many[1].from, 0); t.eq(many[#many].level, 20)
	local back = X.steps(9, 0.5, 1, 0)
	t.eq(#back, 1); t.eq(back[1].from, back[1].to)
end)

t.test("XP bar sits on screen, clear of the fire thumb and the side buttons, on phone, tablet and desktop", function()
	for _, dev in { { 390, 844, true }, { 844, 390, true }, { 820, 1180, true }, { 1180, 820, true }, { 1280, 720, false } } do
		local info = Layout.compute(dev[1], dev[2], dev[3], nil)
		for _, count in { 8, 9, 11 } do
			local hud = Layout.hud(info, count, { quest = true })
			local r = X.rect(info.viewW, info.viewH, info.margin, info.form ~= "desktop", hud.side, hud.fireZone.x)
			local name = dev[1] .. "x" .. dev[2] .. " with " .. count
			t.ok(r.x >= info.margin.left - 1 and r.x + r.w <= info.viewW - info.margin.right + 1, name .. " inside")
			t.ok(r.y + r.h <= info.viewH - info.margin.bottom + 1, name .. " above the bottom edge")
			t.ok(r.w >= 150, name .. " wide enough to read: " .. r.w)
			if info.form ~= "desktop" then
				t.ok(r.x + r.w <= hud.fireZone.x, name .. " clear of the fire thumb")
				t.ok(not Layout.overlaps(r, hud.side), name .. " clear of the side buttons")
			end
			t.ok(not Layout.overlaps(r, hud.paint), name .. " clear of the paint meter")
		end
	end
end)

t.test("the tree view never builds a node with Ui.button, and the lock line reads 'Reach level 3'", function()
	-- QA pass 4 B2: Ui.button forwards a face's Size to its holder, so a press squash could resize a node to the
	-- whole canvas. Nodes are surfaces with their own hit button.
	local fs = require("@lune/fs")
	local src = fs.readFile("src/Client/StatTree/TreeView.luau")
	t.eq(string.find(src, "Ui.button(", 1, true), nil)
	t.ok(string.find(src, 'Name = "Node_" .. n.id, Size = UDim2.fromOffset(size, size)', 1, true), "node holders are sized in offset px")
	local LockModel = require("../src/Client/UI/LockModel")
	local UiCopy = require("../src/Client/UI/Copy") :: any
	t.eq(LockModel.text({ kind = "Level", value = 3 }, UiCopy.locks), "Reach level 3 to unlock")
end)

return t.finish()
