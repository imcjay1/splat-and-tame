--!strict
-- HUD spacing (owner, 15 Dec: "UI elements should not be touching ... UI needs to be made much better"). An 8 pt grid:
-- separate HUD elements stay at least 8 pt apart on phones and 12 pt on tablet and PC, tiles of the rail, the utility
-- row and the fan at least 8 pt, and the coin plate at least 12 pt clear of an open panel window. Gaps are measured
-- between what is DRAWN (Layout.drawn: the rect plus its ink outline and block edge, and the coin overhanging the coin
-- plate), at every test size.
local t = require("./lib/t")
local L = require("../src/Client/UI/Layout")
local Theme7 = require("../src/Client/UI/Theme7")
local MoveTiles = require("./lib/movetiles")

local SIZES = {
	{ "phone landscape 844x390", 844, 390, true },
	{ "phone 932x430", 932, 430, true },
	{ "phone SE 667x375", 667, 375, true },
	{ "iPhone 14 HUD frame 750x330", 750, 330, true },
	{ "big phone 1000x500", 1000, 500, true },
	{ "phone portrait 390x844", 390, 844, true },
	{ "tablet 1180x820", 1180, 820, true },
	{ "tablet 1024x768", 1024, 768, true },
	{ "tablet portrait 820x1180", 820, 1180, true },
	{ "pc 1280x720", 1280, 720, false },
	{ "pc Studio 1199x655", 1199, 655, false },
	{ "pc Studio under the top bar 1199x597", 1199, 597, false },
	{ "pc 1920x1080", 1920, 1080, false },
}
local MAIN = 6
local OPTS = { quest = true, utility = 4, players = true }

-- Distance between two rects: positive when apart (the larger of the horizontal and vertical gaps), negative inside.
local function gap(a: any, b: any): number
	return math.max(b.x - (a.x + a.w), a.x - (b.x + b.w), b.y - (a.y + a.h), a.y - (b.y + b.h))
end

local function inside(a: any, b: any): boolean
	return a.x >= b.x - 1e-6 and a.y >= b.y - 1e-6 and a.x + a.w <= b.x + b.w + 1e-6 and a.y + a.h <= b.y + b.h + 1e-6
end

type Item = { name: string, group: string, rect: any }

-- Every HUD element as drawn, with its group (tiles of one group are held to the tile gap among themselves).
local function collect(info: any, hud: any, touch: boolean?): { Item }
	local out: { Item } = {}
	local function add(name: string, group: string, r: any, coin: boolean?)
		if r and r.w > 0 and r.h > 0 then
			table.insert(out, { name = name, group = group, rect = L.drawn(r, coin) })
		end
	end
	add("coins", "coins", hud.coins, true)
	add("objective", "objective", hud.goal)
	if hud.quest.h > 0 then
		add("quest tracker", "quest", hud.quest)
	end
	add("stage", "stage", hud.stage)
	add("gate chip", "gateChip", hud.gateChip)
	add("xp", "xp", hud.xp)
	add("more", "more", hud.more)
	add("toasts", "toasts", hud.toasts)
	add("tip", "tip", hud.tip)
	for i = 1, MAIN do
		local c, r = L.gridCell(i, hud.sideCols)
		add("rail " .. i, "rail", { x = hud.rail.x + c * (hud.sideSize + hud.sideGap), y = hud.rail.y + r * (hud.sideSize + hud.sideGapV), w = hud.sideSize, h = hud.sideSize })
	end
	local u = hud.utility
	local n = if hud.utilDir == "row" then hud.utilCols elseif hud.utilDir == "column" then hud.utilRows else hud.utilCols * hud.utilRows
	for i = 1, n do
		local c, r = 0, 0
		if hud.utilDir == "row" then
			c = i - 1
		elseif hud.utilDir == "column" then
			r = i - 1
		else
			c, r = L.gridCell(i, hud.utilCols)
		end
		add("utility " .. i, "utility", { x = u.x + c * (hud.utilSize + hud.utilGap), y = u.y + r * (hud.utilSize + hud.utilGapV), w = hud.utilSize, h = hud.utilSize })
	end
	if hud.players.w > 0 and not inside(hud.players, u) then
		add("players", "players", hud.players)
	end
	-- 14 Dec movement: the touch sprint and auto-run tiles are HUD tiles of one group (tests/lib/movetiles)
	if touch then
		local p = MoveTiles.place(info, hud)
		add("sprint tile", "move", p.sprint)
		add("auto-run tile", "move", p.autoRun)
	end
	return out
end

-- Pairs that never show together: on a compact phone the gate detail and the fan are one drop-down at a time, and a
-- toast or a tip takes the objective's place while it shows.
local function exclusive(compact: boolean, a: string, b: string): boolean
	local function pair(x: string, y: string): boolean
		return (a == x and b == y) or (a == y and b == x)
	end
	if compact then
		if pair("gateChip", "utility") or pair("gateChip", "players") then
			return true
		end
		-- the tap-only drop-downs are drawn over the movement tiles while open (HUD gui 10 over the tiles' gui 9)
		if pair("move", "gateChip") or pair("move", "utility") or pair("move", "players") then
			return true
		end
		if pair("toasts", "objective") or pair("tip", "objective") or pair("toasts", "tip") then
			return true
		end
	end
	return false
end

local function minGaps(info: any, hud: any, touch: boolean?): (number, number, string)
	local items = collect(info, hud, touch)
	local s = info.scale
	local minEl, minTile, worst = math.huge, math.huge, ""
	for i = 1, #items do
		for j = i + 1, #items do
			local a, b = items[i], items[j]
			if not exclusive(hud.compact, a.group, b.group) then
				local d = gap(a.rect, b.rect) * s -- pt
				if a.group == b.group then
					minTile = math.min(minTile, d)
				elseif d < minEl then
					minEl, worst = d, a.name .. " / " .. b.name
				end
			end
		end
	end
	return minEl, minTile, worst
end

t.test("spacing tokens: Layout mirrors Theme7.spacing on an 8 pt grid", function()
	local S, T = L.SPACING, Theme7.spacing
	t.eq(S.grid, T.grid)
	t.eq(S.grid, 8)
	for _, f in { "phone", "tablet", "desktop" } do
		t.eq(S.hudGap[f], T.hudGap[f])
		t.eq(S.hudGap[f] % S.grid == 0 or S.hudGap[f] % 4 == 0, true)
	end
	t.eq(S.hudGap.phone, 8)
	t.eq(S.hudGap.tablet, 12)
	t.eq(S.hudGap.desktop, 12)
	t.eq(S.tileGap, T.tileGap)
	t.ok(S.tileGap >= 8)
	t.eq(S.panelGap, T.panelGap)
	t.ok(S.panelGap >= 12)
	t.eq(S.hudBleed.top, T.hudBleed.top)
	t.eq(S.hudBleed.side, T.hudBleed.side)
	t.eq(S.hudBleed.bottom, T.hudBleed.bottom)
	t.eq(S.panelBleed, T.panelBleed)
	-- the bleed covers what the kit draws outside a rect: the ink outline and the block edge
	t.ok(S.hudBleed.side >= Theme7.outline.normal)
	t.ok(S.hudBleed.bottom >= Theme7.outline.normal + Theme7.edge.button)
	t.ok(S.panelBleed >= Theme7.outline.panel)
end)

for _, v in SIZES do
	local name, w, h, touch = v[1], v[2], v[3], v[4]
	t.test("spacing " .. name .. ": no two HUD elements closer than the token, tiles 8 pt apart", function()
		local info = L.compute(w, h, touch, nil)
		local hud = L.hud(info, MAIN, OPTS)
		local minEl, minTile, worst = minGaps(info, hud, touch)
		local token = L.SPACING.hudGap[info.form]
		t.ok(minEl >= token - 1e-6, string.format("%s: %s only %.1f pt apart (token %d)", name, worst, minEl, token))
		t.ok(minTile >= L.SPACING.tileGap - 1e-6, string.format("%s: tiles only %.1f pt apart", name, minTile))
	end)
end

t.test("spacing with a panel open: the coin plate floats at least 12 pt clear of the window (tablet and PC)", function()
	local Kit7 = require("../src/Client/UI/Kit7")
	Kit7.use(Theme7)
	local TOP = 58
	for _, v in SIZES do
		local name, w, h, touch = v[1], v[2], v[3], v[4]
		local hinfo = L.compute(w, h - TOP, touch, nil)
		if hinfo.form ~= "phone" then
			local hud = L.hud(hinfo, MAIN, OPTS)
			local s = hinfo.scale
			local pinfo = L.compute(w, h, touch, { top = TOP, left = 0, bottom = 0, right = 0 })
			local ps = pinfo.scale
			local clear = L.panelClearPx(hud, s, TOP, ps)
			local shell = Kit7.shell(pinfo.form, pinfo.viewW, pinfo.viewH, ps, pinfo.margin, clear / ps)
			local plate = L.drawn(hud.coins, true)
			local plateBottom = TOP + (plate.y + plate.h) * s
			local windowTop = (shell.y - L.SPACING.panelBleed) * ps
			t.ok(windowTop - plateBottom >= L.SPACING.panelGap - 1e-6, string.format("%s: plate %.1f pt from the panel", name, windowTop - plateBottom))
			t.ok((shell.y + shell.h) * ps <= h + 1e-6, name .. ": the panel runs off the bottom")
		end
	end
end)

t.test("PC 1280x720: the objective, the quest tracker and the rail are three groups, 12 pt apart", function()
	local info = L.compute(1280, 720, false, nil)
	local hud = L.hud(info, MAIN, OPTS)
	local obj, quest, rail = L.drawn(hud.goal), L.drawn(hud.quest), L.drawn(hud.rail)
	t.ok(gap(obj, quest) >= 12 - 1e-6, "objective to tracker")
	t.ok(gap(quest, rail) >= 12 - 1e-6, "tracker to rail")
end)

return t.finish()
