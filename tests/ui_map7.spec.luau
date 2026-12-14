--!strict
-- Travel map (polish pass 8 #13) and the level-up celebration (#8): pure layout and looks.
local t = require("./lib/t")
local M = require("../src/Client/UI/MapModel7")
local L = require("../src/Client/UI/LevelUpModel")
local T7 = require("../src/Client/UI/Theme7")
local Kit7 = require("../src/Client/UI/Kit7")
local Layout = require("../src/Client/UI/Layout")
local Copy = require("../src/Client/UI/Copy") :: any
Kit7.use(T7)

-- the Map panel's content area on the pass 7 shell: a tab row on tablet and PC, the tab rail on phones
local function content(w: number, h: number, touch: boolean): (number, number, string, number)
	local info = Layout.compute(w, h, touch, nil)
	local shell = Kit7.shell(info.form, info.viewW, info.viewH, info.scale, { top = T7.keepOut.topBar + 4, bottom = 8 })
	local b = Kit7.bands(shell, true, true)
	return b.contentW - 8, math.max(180, b.contentH - 14), info.form, info.scale
end

local SCREENS = {
	{ "iPhone 14 landscape", 844, 390, true }, { "iPad landscape", 1180, 820, true }, { "iPad portrait", 820, 1180, true },
	{ "PC 1280 x 720", 1280, 720, false }, { "PC 1199 x 655", 1199, 655, false }, { "PC 1920 x 1080", 1920, 1080, false },
}

local function overlap(a: any, b: any): boolean
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

t.test("map screen: the board and the detail card share the content area and never overlap", function()
	for _, s in SCREENS do
		local w, h, form = content(s[2], s[3], s[4])
		local scr = M.screen(w, h, form)
		t.eq(scr.mode, "side", s[1])
		for _, r in { scr.board, scr.detail } do
			t.ok(r.x >= 0 and r.y >= 0 and r.x + r.w <= w and r.y + r.h <= h, s[1] .. " inside")
		end
		t.ok(not overlap(scr.board, scr.detail), s[1])
		t.ok(scr.detail.x - (scr.board.x + scr.board.w) >= 8, s[1] .. ": nothing touches")
		t.ok(scr.board.w > scr.detail.w, s[1] .. ": the board is the bigger half")
		t.eq(scr.detail.x + scr.detail.w, w)
	end
	t.eq(M.screen(330, 560, "phone").mode, "stack")
end)

t.test("map board: all 20 stages on screen with no scroll, as a snake that reads 1 to 20", function()
	for _, s in SCREENS do
		local w, h, form, scale = content(s[2], s[3], s[4])
		local scr = M.screen(w, h, form)
		local b = M.board(scr.board.w, scr.board.h, 20, form)
		t.eq(#b.nodes, 20, s[1]); t.eq(#b.legs, 19, s[1])
		t.ok(b.cols * b.rows >= 20, s[1])
		t.ok(b.node >= 40, s[1] .. ": node " .. b.node)
		t.ok(math.min(b.pitchX, b.pitchY) * scale >= T7.touch.min, s[1] .. ": tap cell " .. math.floor(math.min(b.pitchX, b.pitchY)))
		t.ok(b.big >= b.node and b.big <= b.node + 8, s[1])
		for i, n in b.nodes do
			-- every node, at its biggest (YOU or summit), inside the board with room above the first row for the YOU plate
			local half = b.big / 2
			t.ok(n.x - half >= 0 and n.x + half <= b.w, s[1] .. ": node " .. i .. " across")
			t.ok(n.y - half - (if n.row == 1 then b.top else 0) >= 0 and n.y + half <= b.h, s[1] .. ": node " .. i .. " down")
			for j = i + 1, #b.nodes do
				local o = b.nodes[j]
				t.ok(math.abs(n.x - o.x) >= b.big + 8 or math.abs(n.y - o.y) >= b.big + 8, s[1] .. ": nodes " .. i .. " and " .. j .. " apart")
			end
		end
		for _, leg in b.legs do
			-- consecutive stages are neighbours: one straight leg, never diagonal, exactly one pitch long
			t.ok(leg.x1 == leg.x2 or leg.y1 == leg.y2, s[1] .. ": leg " .. leg.from .. " is straight")
			local a, z = b.nodes[leg.from], b.nodes[leg.to]
			t.ok(math.abs(a.row - z.row) + math.abs(a.col - z.col) == 1, s[1] .. ": " .. leg.from .. " and " .. leg.to .. " are neighbours")
		end
		-- the snake: odd rows run left to right, even rows right to left, rows go down
		t.eq(b.nodes[1].row, 1); t.eq(b.nodes[1].col, 1)
		t.eq(b.nodes[b.cols].col, b.cols); t.eq(b.nodes[b.cols + 1].col, b.cols); t.eq(b.nodes[b.cols + 1].row, 2)
		t.ok(b.nodes[2].x > b.nodes[1].x and b.nodes[b.cols + 2].x < b.nodes[b.cols + 1].x)
	end
	local pc = M.board(580, 326, 20, "desktop")
	t.eq(pc.cols, 5); t.eq(pc.rows, 4); t.ok(pc.node >= 52) -- the mock's 5 by 4
end)

t.test("map nodes: five looks, and the card's one action for each", function()
	local you = M.look("here", false, 6, 20)
	t.eq(you.look, "you"); t.ok(you.big and you.number and not you.padlock)
	t.eq(M.look("travel", false, 3, 20).look, "reached"); t.eq(M.look("walk", false, 12, 20).look, "reached")
	local nextGate = M.look("locked", true, 13, 20)
	t.eq(nextGate.look, "next"); t.ok(not nextGate.number and not nextGate.padlock)
	local locked = M.look("locked", false, 14, 20)
	t.eq(locked.look, "locked"); t.ok(locked.padlock and locked.number and not locked.big)
	local summit = M.look("locked", false, 20, 20)
	t.ok(summit.summit and summit.big and not summit.number)
	t.ok(M.look("travel", false, 20, 20).summit)
	t.eq(M.action("travel", false), "travel"); t.eq(M.action("here", false), "here")
	t.eq(M.action("walk", false), "continue"); t.eq(M.action("locked", true), "continue"); t.eq(M.action("locked", false), "locked")
	t.eq(M.defaultPick(6, 12, 20), 6); t.eq(M.defaultPick(nil, 12, 20), 12); t.eq(M.defaultPick(nil, 0, 20), 1); t.eq(M.defaultPick(25, 3, 20), 3)
end)

t.test("map detail card: everything fits above the button on phone, tablet and PC", function()
	for _, s in SCREENS do
		local w, h, form = content(s[2], s[3], s[4])
		local scr = M.screen(w, h, form)
		local c = M.card(scr.detail.h - T7.component.card.edge, form)
		t.ok(c.art >= 32, s[1] .. ": art " .. c.art)
		t.ok(c.ys.name >= c.pad + c.art, s[1])
		t.ok(c.ys.sub == c.ys.name + c.nameH, s[1])
		if c.chips then
			t.ok(c.ys.chips >= c.ys.sub + c.subH and c.ys.gate >= c.ys.chips + c.chipH, s[1] .. ": chips row clear")
		end
		t.ok(c.ys.gate >= c.ys.sub + c.subH, s[1])
		t.ok(c.ys.bar + c.barH <= c.btnY - 4, s[1] .. ": bar ends at " .. (c.ys.bar + c.barH) .. ", button at " .. c.btnY)
		t.ok(c.btnY + c.btnH + c.pad <= scr.detail.h - T7.component.card.edge + 0.5, s[1])
		t.ok(c.btnH >= T7.touch.min, s[1])
	end
	t.ok(M.card(321, "desktop").chips, "PC shows the state chips")
end)

t.test("map and level-up copy: plain text, no emoji", function()
	for _, group in { Copy.ui8map, Copy.ui7skills } do
		for key, text in group do
			for _, ch in { string.byte(text, 1, -1) } do
				t.ok(ch < 128, "plain text in " .. key)
			end
		end
	end
	t.eq(Copy.render(Copy.ui8map.stageOf, { island = "Puffmeadow", n = 12, total = 20 }), "Puffmeadow, stage 12 of 20")
	t.eq(Copy.ui8map.travel, "Travel here"); t.eq(Copy.ui7skills.nice, "Nice!")
end)

t.test("level-up celebration: fits the screen, the level number is the biggest text, the button is not full width", function()
	for _, s in SCREENS do
		local info = Layout.compute(s[2], s[3], s[4], nil)
		for rewards = 0, 3 do
			local l = L.layout(T7, info.viewW, info.viewH, info.form, rewards)
			local name = s[1] .. " with " .. rewards .. " rewards"
			t.ok(l.w <= info.viewW - 16 and l.h <= info.viewH - T7.keepOut.topBar, name .. ": " .. l.w .. " x " .. l.h .. " in " .. math.floor(info.viewW) .. " x " .. math.floor(info.viewH))
			t.eq(l.numberSize, T7.type("mega", info.form), name)
			t.ok(l.numberSize > T7.type("hero", info.form), name .. ": the number outranks LEVEL UP")
			t.ok(l.badge >= 96 and l.badge > l.tile, name)
			t.eq(l.out, math.floor(l.badge / 4))
			t.ok(l.heroY >= l.out + l.slab, name .. ": hero under the slab")
			t.ok(l.tilesY >= l.heroY + l.heroH, name)
			t.ok(l.btnY >= l.tilesY + (if rewards > 0 then l.tile + l.captionH else 0), name .. ": button under the tiles")
			t.ok(l.btnY + l.btnH <= l.h - l.pad, name)
			t.ok(l.btnW <= 240 and l.btnW < l.w - 2 * l.pad, name .. ": a medium button, never full width")
			t.ok(l.btnH >= T7.touch.min, name)
			if rewards > 0 then
				t.eq(l.tile, T7.pick(L.rewardTile, info.form)); t.eq(l.tileIcon, T7.pick(L.rewardIcon, info.form))
				local right = l.tilesX + rewards * l.tileW + (rewards - 1) * l.tileGap
				t.ok(l.tilesX >= l.pad - 0.5 and right <= l.w - l.pad + 0.5, name .. ": tiles inside the card")
			end
		end
	end
end)

return t.finish()
