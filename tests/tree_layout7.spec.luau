--!strict
-- Skill tree, pass 7 "Paintbox" layout (Client/StatTree/TreeModel; docs/ui_brand.md section 9): six tiers across and
-- three lanes down, every node of a branch on the board at once with no pan and no zoom, right-angled connectors,
-- and a screen split (rail, board, detail card) that fits a phone at 844 x 390.
local t = require("./lib/t")
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local M = require("../src/Client/StatTree/TreeModel")
local Copy = require("../src/Client/StatTree/TreeCopy")
local T7 = require("../src/Client/UI/Theme7")
local Layout = require("../src/Client/UI/Layout")
local Icons7 = require("../src/Shared/Ui/Icons7")
local D = require("../src/Shared/Logic/Design4")
local Tree = require("../src/Shared/Config/StatTree") :: any
-- The pass 7 tabbed board (legacy, retired by the pass 11 one-page tree) only ever drew the four classic branches.
local CLASSIC = { "Blaster", "Taming", "Fortune", "Companion" }

-- The content area of the pass 7 panel shell (Kit7.shell and Kit7.bands, as Panels/init applies them): the scroll
-- area minus its right padding across, and minus the list's 4 + 10 px padding down. Margins are a phone's top bar
-- row above and the base margin below.
local Kit7 = require("../src/Client/UI/Kit7")
Kit7.use(T7)
local function shell7(screenW: number, screenH: number, touch: boolean): (number, number, string, number)
	local info = Layout.compute(screenW, screenH, touch, nil)
	local shell = Kit7.shell(info.form, info.viewW, info.viewH, info.scale, { top = T7.keepOut.topBar + 4, bottom = 8 })
	local b = Kit7.bands(shell, false, false)
	return b.contentW - 8, math.max(200, b.contentH - 14), info.form, info.scale
end

local SCREENS = {
	{ name = "iPhone 14 landscape, pass 7 shell", fn = shell7, w = 844, h = 390, touch = true, mode = "rail" },
	{ name = "iPad landscape, pass 7 shell", fn = shell7, w = 1180, h = 820, touch = true, mode = "row" },
	{ name = "PC 1280 x 720, pass 7 shell", fn = shell7, w = 1280, h = 720, touch = false, mode = "row" },
	{ name = "PC 1920 x 1080, pass 7 shell", fn = shell7, w = 1920, h = 1080, touch = false, mode = "row" },
	{ name = "iPhone 14 portrait, pass 7 shell", fn = shell7, w = 390, h = 844, touch = true, mode = "stack" },
	{ name = "iPad portrait, pass 7 shell", fn = shell7, w = 820, h = 1180, touch = true, mode = "row" },
}

local function inside(r: any, w: number, h: number): boolean
	return r.x >= 0 and r.y >= 0 and r.x + r.w <= w + 0.001 and r.y + r.h <= h + 0.001 and r.w > 0 and r.h > 0
end

local function overlap(a: any, b: any): boolean
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

t.test("screen split: tabs, board, detail and reset sit inside the content area and never overlap", function()
	for _, s in SCREENS do
		local w, h, form = s.fn(s.w, s.h, s.touch)
		local scr = M.screen7(T7, w, h, form, #CLASSIC)
		t.eq(scr.mode, s.mode, s.name)
		local rects: { any } = { scr.board, scr.detail }
		if scr.mode == "rail" then
			-- Reset sits in the board's lower left corner, in the one cell no branch uses, clear of blocks and paths
			local r = scr.reset
			t.ok(r.x >= scr.board.x and r.x + r.w <= scr.board.x + scr.board.w and r.y >= scr.board.y and r.y + r.h <= scr.board.y + scr.board.h, s.name .. ": reset on the board")
			for _, b in CLASSIC do
				local board = M.board7(T7, Tree, b, scr.board.w, scr.board.h, form)
				local rb = { x = r.x - scr.board.x, y = r.y - scr.board.y, w = r.w, h = r.h }
				for id, p in board.nodes do
					t.ok(not overlap(rb, { x = p.x - p.size / 2, y = p.y - p.size / 2, w = p.size, h = p.size + board.under }), s.name .. ": reset clear of " .. id)
				end
				for _, c in M.connectors7(Tree, b, board) do
					for i = 2, #c.points do
						local p, q = c.points[i - 1], c.points[i]
						local half = board.connector.width / 2 + board.connector.outline
						local leg = { x = math.min(p[1], q[1]) - half, y = math.min(p[2], q[2]) - half, w = math.abs(p[1] - q[1]) + 2 * half, h = math.abs(p[2] - q[2]) + 2 * half }
						t.ok(not overlap(rb, leg), s.name .. ": reset clear of the path " .. c.from .. " to " .. c.to)
					end
				end
			end
		else
			table.insert(rects, scr.reset)
		end
		t.eq(#scr.tabs, 4, s.name)
		for _, r in scr.tabs do
			table.insert(rects, r)
		end
		for i, a in rects do
			t.ok(inside(a, w, h), s.name .. " rect " .. i .. " inside")
			for j = i + 1, #rects do
				t.ok(not overlap(a, rects[j]), s.name .. " rects " .. i .. " and " .. j .. " apart")
			end
		end
		t.ok(scr.board.w >= scr.detail.w or scr.mode == "stack", s.name .. ": the board is the biggest thing on screen")
	end
end)

t.test("phone at 844 x 390: a rail of full touch tiles wide enough for every branch name, the card on the right", function()
	local w, h, form, scale = shell7(844, 390, true)
	t.eq(form, "phone"); t.eq(scale, 1)
	local names: { string } = {}
	for i, b in CLASSIC do
		names[i] = Copy.branches[b].name
	end
	local cfg = M.screen7Config
	-- QA N10: "Companion" was cut to "Compa..." on the 62 px rail. The rail now fits the longest name on one line.
	local railW = M.railWidth(names)
	t.eq(M.railWidth(nil), cfg.railW); t.eq(M.railWidth({ "Ab" }), cfg.railW)
	t.ok(railW <= 80, "the rail stays a rail: " .. railW)
	t.ok(cfg.railText >= T7.READABLE_FLOOR_PX, "rail names are readable")
	for _, nm in names do
		t.ok(railW - 2 * cfg.railPad >= #nm * cfg.railText * M.tabRow7Config.glyph, nm .. " fits the rail tile whole")
	end
	local scr = M.screen7(T7, w, h, form, 4, names)
	t.eq(scr.mode, "rail")
	for i, r in scr.tabs do
		t.eq(r.w, railW); t.eq(r.x, 0)
		-- 8 px between drawn edges comes first: a tile may be a little under 48 px, and takes taps into its gaps
		t.ok((r.h + 2 * scr.tabHit) * scale >= T7.touch.min, "rail tile " .. i .. " is a full touch target: " .. r.h .. " + 2 x " .. scr.tabHit)
		t.ok(r.h >= 40 and r.h - T7.edge.card >= 32, "room for the icon over its label: " .. r.h)
		if i > 1 then
			local gap = r.y - (scr.tabs[i - 1].y + scr.tabs[i - 1].h)
			t.eq(gap - 2 * T7.outline.normal, T7.spacing.panel.sibling, "8 px between the drawn edges of rail tiles")
			t.ok(2 * scr.tabHit < gap, "tap pads do not meet")
		end
	end
	t.eq(scr.board.x, railW + scr.gap)
	t.eq(scr.detail.w, 206); t.eq(scr.detail.x + scr.detail.w, w)
	t.ok(scr.tabs[4].y + scr.tabs[4].h <= h, "the rail fits")
	t.ok(scr.reset.h >= 40 and scr.reset.w >= 48, "reset is tappable")
	t.ok(scr.board.w >= 400, "board width " .. scr.board.w)
	t.eq(scr.board.x - (scr.tabs[1].x + scr.tabs[1].w) - 2 * T7.outline.normal, T7.spacing.panel.sibling, "rail to board: 8 px drawn")
	t.eq(scr.detail.x - (scr.board.x + scr.board.w) - 2 * T7.outline.normal, T7.spacing.panel.sibling, "board to card: 8 px drawn")
	t.eq(scr.board.h, h)
	-- the wider rail costs the board nothing that matters: nodes are still full size and nothing overlaps
	for _, b in CLASSIC do
		local board = M.board7(T7, Tree, b, scr.board.w, scr.board.h, form)
		t.eq(board.node, 48); t.eq(board.cap, 60)
		for id, p in board.nodes do
			t.ok(p.x - p.size / 2 >= 0 and p.x + p.size / 2 <= board.w, id .. " on the board")
		end
		local rb = { x = scr.reset.x - scr.board.x, y = scr.reset.y - scr.board.y, w = scr.reset.w, h = scr.reset.h }
		for id, p in board.nodes do
			t.ok(not overlap(rb, { x = p.x - p.size / 2, y = p.y - p.size / 2, w = p.size, h = p.size + board.under }), "reset clear of " .. id)
		end
	end
end)

t.test("PC: four tabs across the board, the card 256 wide with Reset under it", function()
	local w, h, form = shell7(1280, 720, false)
	local scr = M.screen7(T7, w, h, form, 4)
	t.eq(scr.detail.w, 256)
	t.eq(scr.reset.x, scr.detail.x); t.eq(scr.reset.w, scr.detail.w); t.eq(scr.reset.y + scr.reset.h, h)
	t.ok(scr.reset.y >= scr.detail.y + scr.detail.h)
	t.eq(scr.tabs[1].x, 0); t.ok(scr.tabs[4].x + scr.tabs[4].w <= scr.board.w)
	t.eq(scr.tabs[1].h, T7.pick(T7.component.panel.tabs.height, form))
	t.eq(scr.board.y, scr.tabs[1].h + scr.gap)
end)

t.test("PC and tablet tabs: full branch names, sized to their content, inside the board and clear of the card", function()
	local names: { string } = {}
	for i, b in CLASSIC do
		names[i] = Copy.branches[b].name
	end
	local cfg = M.tabRow7Config
	-- QA's failing capture was a 1199 x 655 pt PC window; plus the standard sizes and a small PC window
	for _, s in { { 1199, 655, false }, { 1280, 720, false }, { 1920, 1080, false }, { 1024, 600, false }, { 1180, 820, true }, { 820, 1180, true } } do
		local name = s[1] .. " x " .. s[2]
		local w, h, form = shell7(s[1], s[2], s[3])
		local scr = M.screen7(T7, w, h, form, #names, names)
		t.eq(scr.mode, "row", name)
		local row = scr.tabRow
		t.ok(row ~= nil, name)
		t.ok(row.text >= 12, name .. ": tab text " .. row.text .. " px is readable")
		t.ok(row.count <= 24, name .. ": the count chip is small")
		if s[1] > s[2] then
			t.ok(row.count > 0, name .. ": landscape shows points spent")
		end
		local right = 0
		for i, r in scr.tabs do
			-- the label box holds the whole name at the chosen size (no truncation, no shrink)
			t.ok(row.nameW[i] >= #names[i] * row.text * cfg.glyph, name .. ": " .. names[i] .. " fits its label")
			t.eq(r.w, row.pad + row.icon + row.inner + row.nameW[i] + (if row.count > 0 then row.inner + row.count else 0) + row.pad, name .. ": tab " .. i .. " is its content")
			t.ok(r.x >= right, name .. ": tab " .. i .. " does not overlap the one before")
			if i > 1 then
				t.ok(r.x - right - 2 * T7.outline.normal >= T7.spacing.panel.sibling, name .. ": 8 px between the drawn edges of tabs " .. (i - 1) .. " and " .. i)
			end
			right = r.x + r.w
			t.eq(r.y, 0); t.ok(r.y + r.h <= scr.board.y, name .. ": tabs sit above the board")
		end
		-- the row ends inside the board's width with room for a hovered tab's lift: never near the detail card
		t.ok(right <= scr.board.w - cfg.clear, name .. ": row ends at " .. right .. " of board " .. scr.board.w)
		t.ok(scr.detail.x - right >= scr.gap + cfg.clear, name .. ": clear of the detail card")
		t.ok(scr.tabs[4].w > scr.tabs[2].w, name .. ": Companion is wider than Taming")
	end
	-- a board far too narrow still keeps every name whole
	local tight = M.tabRow7(names, 300, 48, 8)
	t.eq(tight.text, cfg.minText); t.eq(tight.count, 0)
	for i, nm in names do
		t.ok(tight.nameW[i] >= #nm * tight.text * cfg.glyph)
	end
end)

t.test("node positions: tier is the column and lane is the row, on every branch", function()
	local w, h, form = shell7(1280, 720, false)
	local scr = M.screen7(T7, w, h, form, 4)
	for _, b in CLASSIC do
		local board = M.board7(T7, Tree, b, scr.board.w, scr.board.h, form)
		t.eq(#board.columns, 6)
		for tier = 2, 6 do
			t.near(board.columns[tier] - board.columns[tier - 1], board.pitch, 1)
		end
		local count = 0
		for _, n in Tree.nodes do
			if n.branch == b then
				count += 1
				local p = board.nodes[n.id]
				t.eq(p.tier, n.row, n.id); t.eq(p.lane, n.col, n.id)
				t.eq(p.x, board.columns[n.row], n.id .. " x")
				t.near(p.y, board.ruler + (n.col - 0.5) * board.lanePitch - board.under / 2, 1)
				t.eq(p.capstone, M.isCapstone(n))
				t.eq(p.size, if p.capstone then board.cap else board.node)
			end
		end
		t.eq(count, 9, b)
		-- same lane, same y; a deeper tier is always further right
		local nodes = M.branchNodes(Tree, b)
		for _, a in nodes do
			for _, c in nodes do
				local pa, pc = board.nodes[a.id], board.nodes[c.id]
				if a.col == c.col then
					t.eq(pa.y, pc.y)
				end
				if a.row < c.row then
					t.ok(pa.x < pc.x)
				end
				if a.col < c.col then
					t.ok(pa.y < pc.y)
				end
			end
		end
	end
	local board = M.board7(T7, Tree, "Blaster", scr.board.w, scr.board.h, form)
	local token = T7.pick(T7.component.treeNode.size, form)
	t.ok(board.node == token, "PC nodes are close to the full token size: " .. board.node)
	t.ok(board.cap > board.node and board.cap <= T7.pick(T7.component.treeNode.capstone, form))
end)

t.test("all nine nodes of every branch fit the board with no overlap, with their pips or lock chip under them", function()
	for _, s in SCREENS do
		local w, h, form, scale = s.fn(s.w, s.h, s.touch)
		local scr = M.screen7(T7, w, h, form, 4)
		for _, b in CLASSIC do
			local board = M.board7(T7, Tree, b, scr.board.w, scr.board.h, form)
			local nodes = M.branchNodes(Tree, b)
			local boxes: { any } = {}
			for _, n in nodes do
				local p = board.nodes[n.id]
				-- the block plus the strip under it (pips or the lock chip)
				local box = { x = p.x - p.size / 2, y = p.y - p.size / 2, w = p.size, h = p.size + board.under, id = n.id }
				t.ok(box.x >= 0 and box.x + box.w <= board.w, s.name .. ": " .. n.id .. " inside the board across")
				t.ok(box.y >= board.ruler - 1 and box.y + box.h <= board.h, s.name .. ": " .. n.id .. " inside the board down (" .. box.y .. " to " .. (box.y + box.h) .. " of " .. board.h .. ")")
				table.insert(boxes, box)
			end
			for i, a in boxes do
				for j = i + 1, #boxes do
					t.ok(not overlap(a, boxes[j]), s.name .. ": " .. a.id .. " clear of " .. boxes[j].id)
				end
			end
			t.ok(board.cap >= board.node, "a capstone is never smaller than a node")
			-- a thumb can always hit a node: the tap cell around it is 48 screen px or more
			t.ok(math.min(board.cell.w, board.cell.h) * scale >= T7.touch.min, s.name .. ": tap cell " .. board.cell.w .. " x " .. board.cell.h)
		end
	end
end)

t.test("on the pass 7 shell every node is 48 px or more on screen (phone, tablet, PC)", function()
	for _, s in SCREENS do
		if s.mode ~= "stack" then
			local w, h, form, scale = s.fn(s.w, s.h, s.touch)
			local scr = M.screen7(T7, w, h, form, 4)
			local board = M.board7(T7, Tree, "Blaster", scr.board.w, scr.board.h, form)
			t.ok(board.node * scale >= T7.touch.min, s.name .. ": node " .. board.node .. " at scale " .. scale)
			t.ok(board.cap >= board.node, s.name)
			if s.w > s.h then
				t.ok(board.cap > board.node, s.name .. ": the capstone is the biggest block")
			end
			if form == "phone" then
				t.eq(board.node, 48); t.eq(board.cap, 60)
			end
		end
	end
end)

t.test("connectors: one per requirement, right-angled, never through another node", function()
	for _, s in SCREENS do
		local w, h, form = s.fn(s.w, s.h, s.touch)
		local scr = M.screen7(T7, w, h, form, 4)
		for _, b in CLASSIC do
			local board = M.board7(T7, Tree, b, scr.board.w, scr.board.h, form)
			local conns = M.connectors7(Tree, b, board)
			local want: { [string]: boolean } = {}
			local wantCount = 0
			for _, n in M.branchNodes(Tree, b) do
				for _, req in n.requires do
					want[req .. ">" .. n.id] = true
					wantCount += 1
				end
			end
			t.eq(#conns, wantCount, b)
			for _, c in conns do
				t.ok(want[c.from .. ">" .. c.to], c.from .. " to " .. c.to)
				local a, z = board.nodes[c.from], board.nodes[c.to]
				t.eq(c.points[1][1], a.x); t.eq(c.points[1][2], a.y)
				t.eq(c.points[#c.points][1], z.x); t.eq(c.points[#c.points][2], z.y)
				local length = 0
				for i = 2, #c.points do
					local p, q = c.points[i - 1], c.points[i]
					t.ok(p[1] == q[1] or p[2] == q[2], "leg " .. i .. " of " .. c.from .. " to " .. c.to .. " is not diagonal")
					t.ok(q[1] >= 0 and q[1] <= board.w and q[2] >= board.ruler and q[2] <= board.h, "on the board")
					length += math.abs(p[1] - q[1]) + math.abs(p[2] - q[2])
					-- the centre line of a leg never crosses a third node's block
					for id, o in board.nodes do
						if id ~= c.from and id ~= c.to then
							local hit = math.max(p[1], q[1]) > o.x - o.size / 2 and math.min(p[1], q[1]) < o.x + o.size / 2
								and math.max(p[2], q[2]) > o.y - o.size / 2 and math.min(p[2], q[2]) < o.y + o.size / 2
							t.ok(not hit, s.name .. ": " .. c.from .. " to " .. c.to .. " runs through " .. id)
						end
					end
				end
				t.eq(c.length, length)
			end
		end
	end
end)

t.test("a lane 1 or lane 3 skill reaches the capstone from above or below, never through tier 5", function()
	local w, h, form = shell7(844, 390, true)
	local scr = M.screen7(T7, w, h, form, 4)
	for _, b in CLASSIC do
		local board = M.board7(T7, Tree, b, scr.board.w, scr.board.h, form)
		local seen = 0
		for _, c in M.connectors7(Tree, b, board) do
			local a, z = board.nodes[c.from], board.nodes[c.to]
			if z.capstone and a.lane ~= z.lane then
				seen += 1
				local last, before = c.points[#c.points], c.points[#c.points - 1]
				t.eq(before[1], last[1], "the last leg into the capstone is vertical")
				t.eq(#c.points, 3)
			elseif z.capstone then
				t.eq(#c.points, 2, "tier 5 runs straight into the capstone")
			end
		end
		t.eq(seen, 1, b)
	end
end)

t.test("paint runs down a connector one leg after another", function()
	local times = M.legTimes({ { 0, 0 }, { 30, 0 }, { 30, 60 }, { 40, 60 } }, 1)
	t.eq(#times, 3)
	t.near(times[1].delay, 0, 1e-9); t.near(times[1].dur, 0.3, 1e-9)
	t.near(times[2].delay, 0.3, 1e-9); t.near(times[2].dur, 0.6, 1e-9)
	t.near(times[3].delay, 0.9, 1e-9); t.near(times[3].dur, 0.1, 1e-9)
	t.eq(#M.legTimes({ { 5, 5 }, { 5, 5 } }, 1), 1)
end)

t.test("lock chips name the real gate: stage, then level, then the skill that must be bought first", function()
	local byId: { [string]: any } = {}
	for _, n in Tree.nodes do
		byId[n.id] = n
	end
	local g = M.gate(Tree, byId.Overcharge, {}, 50, 5, true, 0)
	t.eq(g.kind, "Stage"); t.eq(g.value, 30)
	g = M.gate(Tree, byId.BigSplat, {}, 10, 5, true, 0)
	t.eq(g.kind, "Level"); t.eq(g.value, 16)
	g = M.gate(Tree, byId.BigSplat, {}, 16, 5, true, 0)
	t.eq(g.kind, "Needs"); t.eq(g.value, 3); t.eq(g.id, "SplatCrit")
	g = M.gate(Tree, byId.QuickTrigger, {}, 1, 1, true, 0)
	t.eq(g.kind, "Needs"); t.eq(g.value, 1); t.eq(g.id, "HeavyPaint")
	t.eq(M.gate(Tree, byId.QuickTrigger, { HeavyPaint = 1 }, 1, 1, true, 0), nil)
	g = M.gate(Tree, byId.HeavyPaint, {}, 1, 1, false, 5)
	t.eq(g.kind, "Feature"); t.eq(g.value, 5)
	-- every node the rules call locked has a gate to show (acceptance: every locked node names its gate)
	for _, level in { 1, 9, 20, 50 } do
		for _, stage in { 1, 30, 80 } do
			local ranks = { HeavyPaint = 1, FirmGrip = 2 }
			local ctx: any = { ranks = ranks, level = level, highestStage = stage, pointsLeft = 3, featureOpen = true, pending = {} }
			for _, n in Tree.nodes do
				local v = M.view(D, Tree, n, ctx)
				if M.look(v) == "locked" then
					t.ok(M.gate(Tree, n, ranks, level, stage, true, 0) ~= nil, n.id .. " at level " .. level .. ", stage " .. stage)
				end
			end
		end
	end
end)

t.test("node looks: owned, maxed, available, ready (short of points) and locked", function()
	local function look(over: any, id: string): string
		local ctx: any = { ranks = {}, level = 10, highestStage = 5, pointsLeft = 9, featureOpen = true, pending = {} }
		for k, v in over do
			ctx[k] = v
		end
		for _, n in Tree.nodes do
			if n.id == id then
				return M.look(M.view(D, Tree, n, ctx))
			end
		end
		return "?"
	end
	t.eq(look({}, "HeavyPaint"), "available")
	t.eq(look({ pointsLeft = 0 }, "HeavyPaint"), "ready")
	t.eq(look({ ranks = { HeavyPaint = 2 } }, "HeavyPaint"), "owned")
	t.eq(look({ ranks = { HeavyPaint = 2 }, pointsLeft = 0 }, "HeavyPaint"), "owned")
	t.eq(look({ ranks = { HeavyPaint = 5 } }, "HeavyPaint"), "maxed")
	t.eq(look({}, "QuickTrigger"), "locked")
	t.eq(look({ ranks = { HeavyPaint = 1 } }, "QuickTrigger"), "available")
	t.eq(look({ ranks = { HeavyPaint = 1, QuickTrigger = 1 }, level = 5 }, "SplatCrit"), "locked")
end)

t.test("detail card values: 0% before the first rank, the next rank, and the value at max rank", function()
	t.eq(M.nowText("percent", 0), "0%"); t.eq(M.nowText("hours", 0), "0h"); t.eq(M.nowText("percent", 0.03), "+3%")
	t.eq(M.nowText("flag", 0, "On", "Off"), "Off")
	local crit: any
	for _, n in Tree.nodes do
		if n.id == "SplatCrit" then
			crit = n
		end
	end
	local tip = M.tip(Tree, {}, crit)
	t.near(tip.nodeNow, 0, 1e-9); t.near(tip.nodeNext, 0.03, 1e-9); t.near(tip.nodeMax, 0.15, 1e-9)
	t.eq(M.valueText("percent", tip.nodeMax), "+15%")
end)

t.test("detail card stat names show whole on phone, tablet and PC: one line, or two broken between words", function()
	local cfg = M.statRow7Config
	-- QA round 3: on the phone card "Paint damage" was clipped to "Paint"
	for _, s in { { 844, 390, true }, { 1180, 820, true }, { 1280, 720, false } } do
		local w, h, form = shell7(s[1], s[2], s[3])
		local scr = M.screen7(T7, w, h, form, 4)
		local colW = scr.detail.w - 2 * T7.pick(T7.component.card.padding, form)
		local nowSize, nextSize = T7.type("label", form), T7.type("bodyL", form)
		for _, n in Tree.nodes do
			local sc = Copy.stats[n.stat]
			local where = s[1] .. " x " .. s[2] .. " " .. n.id .. " (" .. sc.label .. ")"
			-- the widest pair of values this node ever shows: the rank before last to the last
			local from = M.nowText(sc.kind, n.perRank * math.max(0, n.maxRank - 1), "On", "Off")
			local to = M.valueText(sc.kind, n.perRank * n.maxRank, "On", "Off")
			local row = M.statRow7(sc.label, from, to, colW, nowSize, nextSize)
			local valuesW = row.valuesW
			t.ok(row.nowSize >= 12 and row.nextSize >= 14 and row.nextSize >= row.nowSize, where .. ": values stay readable")
			t.ok(valuesW <= colW * 0.6 + 1 and valuesW >= #to * row.nextSize * 0.5, where .. ": values width " .. valuesW)
			local boxW = colW - valuesW - 4
			local fit = row.label
			t.ok(fit.fits, where .. ": fits " .. boxW .. " px")
			t.ok(fit.size >= cfg.minSize and fit.size <= nowSize, where .. ": size " .. fit.size)
			t.ok(#fit.lines >= 1 and #fit.lines <= 2, where)
			t.eq(table.concat(fit.lines, " "), sc.label, where .. ": every word kept, in order")
			for _, line in fit.lines do
				t.ok(#line * fit.size * cfg.glyph <= boxW, where .. ": line '" .. line .. "' inside the box")
			end
			t.ok(fit.height >= #fit.lines * fit.size * cfg.line - 1, where .. ": row is tall enough for its lines")
			-- a phone card (213 px inside) still holds the tile, two lines of description, the row, the chip and the button
			if form == "phone" then
				local statH = math.max(24, fit.height + 2)
				local tile = math.max(36, 44 - (statH - 24))
				local used = 10 + tile + 4 + 24 + 2 + 4 + statH + 6 + 28 + 6 + 48 + 10
				t.ok(used <= scr.detail.h - T7.component.card.edge, where .. ": card content " .. used .. " of " .. (scr.detail.h - T7.component.card.edge))
			end
		end
	end
	local one = M.statLabel7("Paint damage", 109, 14)
	t.eq(#one.lines, 1); t.eq(one.lines[1], "Paint damage"); t.eq(one.size, 14)
	local two = M.statLabel7("Damage to Rare and above", 100, 14)
	t.eq(#two.lines, 2); t.eq(two.lines[1], "Damage to"); t.eq(two.lines[2], "Rare and above"); t.ok(two.size <= cfg.twoLineMax); t.ok(two.fits)
	local word = M.statLabel7("Supercalifragilistic", 40, 14)
	t.eq(#word.lines, 1); t.eq(word.size, cfg.minSize); t.ok(not word.fits)
end)

t.test("polish pass 8 Skills: short copy, needs in words, chips only on branches with points, a small Reset", function()
	-- one line of copy per skill, 40 characters or fewer
	for _, n in Tree.nodes do
		local line = Copy.nodes[n.id].line
		t.ok(#line <= 40, n.id .. " line is " .. #line .. " characters: " .. line)
		t.ok(string.sub(line, 1, 8) ~= "Capstone", n.id .. ": the board already shows the crown")
	end
	-- no locked chip says "Tier N": a missing skill is named in words on the card
	t.eq(Copy.render(Copy.ui.needs, { what = "Heavy Paint" }), "Needs Heavy Paint")
	t.eq(Copy.render(Copy.ui.rankChip, { rank = 0, max = 5 }), "Rank 0 / 5")
	local names: { string } = {}
	for i, b in CLASSIC do
		names[i] = Copy.branches[b].name
	end
	-- an untouched branch's tab is icon and name only; a branch with points gets the small chip
	local none = M.tabRow7(names, 580, 52, 8, { 0, 0, 0, 0 })
	local some = M.tabRow7(names, 580, 52, 8, { 3, 0, 0, 1 })
	for i in names do
		t.eq(none.chips[i], 0)
		t.eq(none.widths[i], none.pad + none.icon + none.inner + none.nameW[i] + none.pad)
	end
	t.ok(some.chips[1] > 0 and some.chips[4] > 0); t.eq(some.chips[2], 0); t.eq(some.chips[3], 0)
	t.eq(some.widths[1], some.pad + some.icon + some.inner + some.nameW[1] + some.inner + some.chips[1] + some.pad)
	t.ok(none.total <= some.total or none.text > some.text, "no chips never makes the row longer at the same text size")
	local w, h, form = shell7(1280, 720, false)
	local scr = M.screen7(T7, w, h, form, 4, names, { 0, 0, 0, 0 })
	t.ok(scr.tabs[4].x + scr.tabs[4].w <= scr.board.w - M.tabRow7Config.clear)
	-- Reset: a 44 px small button under the card, and the card gets the height back
	t.eq(scr.reset.h, 44); t.eq(scr.reset.y + scr.reset.h, h)
	t.ok(scr.detail.h == h - 44 - scr.gap)
end)

t.test("every node, branch and the point token has an uploaded pass 7 icon, matching the manifest", function()
	local manifest = serde.decode("json", fs.readFile("assets/ui7/icons/manifest.json"))
	for _, n in Tree.nodes do
		if not table.find(CLASSIC, n.branch) then
			-- pass 11 Luck nodes reuse uploaded icons by key (TreeCopy icon), drawn by the one-page tree
			t.ok(string.match(Icons7.get(Copy.nodes[n.id].icon), "^rbxassetid://%d+$") ~= nil, "icon id for " .. n.id)
			continue
		end
		t.eq(Icons7.node[n.id], manifest.node[n.id], n.id)
		t.ok(string.match(Icons7.get("node", n.id), "^rbxassetid://%d+$") ~= nil, "icon id for " .. n.id)
		t.ok(#Copy.nodes[n.id].icon > 0, "fallback glyph for " .. n.id)
	end
	for _, b in CLASSIC do
		t.ok(string.match(Icons7.get("branch", b), "^rbxassetid://%d+$") ~= nil, "branch icon " .. b)
		t.ok(Copy.branchFallback[b] ~= nil, "branch fallback " .. b)
		t.ok(T7.branch[b] ~= nil and T7.accent[T7.branch[b].accent] ~= nil, "branch ramp " .. b)
	end
	t.ok(Icons7.get(Copy.pointIcon.key) ~= "", "skill point token")
	t.ok(Icons7.get("tiles", "dot_grid") ~= "", "dot grid tile")
end)

t.test("pass 7 copy: no drag or zoom hint left, UK English strings present, no emoji", function()
	for key, text in Copy.ui do
		local low = string.lower(text)
		t.ok(not string.find(low, "drag", 1, true) and not string.find(low, "pinch", 1, true) and not string.find(low, "zoom", 1, true), key)
		for _, ch in { string.byte(text, 1, -1) } do
			t.ok(ch < 128, "plain text in ui." .. key)
		end
	end
	t.eq(Copy.ui.upgrade, "Upgrade")
	t.eq(Copy.render(Copy.ui.gateLevel, { n = 16 }), "Lv 16")
	t.eq(Copy.render(Copy.ui.gateStage, { n = 30 }), "Stage 30")
	t.eq(Copy.render(Copy.ui.rankOf, { rank = 0, max = 5 }), "Rank 0 of 5")
end)

return t.finish()
