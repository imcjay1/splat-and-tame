--!strict
local t = require("./lib/t")
local L = require("../src/Client/UI/Layout")

local VIEWPORTS = {
	{ name = "iPhone 14 portrait", w = 390, h = 844, touch = true },
	{ name = "iPhone 14 landscape", w = 844, h = 390, touch = true },
	{ name = "small Android landscape", w = 640, h = 360, touch = true },
	{ name = "iPad portrait", w = 820, h = 1180, touch = true },
	{ name = "iPad landscape", w = 1180, h = 820, touch = true },
	{ name = "desktop 720p", w = 1280, h = 720, touch = false },
	{ name = "iPhone SE landscape", w = 667, h = 375, touch = true },
	{ name = "desktop 1080p", w = 1920, h = 1080, touch = false },
}

t.test("form factor classification", function()
	t.eq(L.classify(390, 844, true), "phone")
	t.eq(L.classify(844, 390, true), "phone")
	t.eq(L.classify(820, 1180, true), "tablet")
	t.eq(L.classify(1280, 720, false), "desktop")
end)

t.test("reference sizes give scale 1", function()
	t.near(L.compute(390, 844, true).scale, 1, 1e-9)
	t.near(L.compute(844, 390, true).scale, 1, 1e-9)
	t.near(L.compute(820, 1180, true).scale, 1, 1e-9)
end)

t.test("touch targets are at least 56 screen px at every viewport", function()
	for _, v in VIEWPORTS do
		local info = L.compute(v.w, v.h, v.touch)
		t.ok(info.minTouch * info.scale >= 56 - 1e-9, v.name)
	end
	-- tiny viewport hits the scale clamp: the design size grows to compensate
	local small = L.compute(360, 640, true)
	t.ok(small.scale < 1)
	t.ok(small.minTouch > 56)
end)

t.test("margins respect notch insets and a floor", function()
	local m = L.margins({ top = 0, left = 0, bottom = 0, right = 0 }, 1)
	t.eq(m.top, L.TOP_CLEAR) -- pass 7: a visible gap under the Roblox top bar buttons
	t.eq(m.left, 8)
	local n = L.margins({ top = 47, left = 0, bottom = 34, right = 0 }, 1)
	t.eq(n.top, 51)
	t.eq(n.bottom, 38)
end)

t.test("card width stays inside the 9:16 crop", function()
	t.near(L.cardWidth(1280, 720), 405, 1e-9)
	t.eq(L.cardWidth(844, 390), 240) -- crop is 219, floor keeps it readable
	t.near(L.cardWidth(390, 844), 358.8, 1e-9)
end)

t.test("HUD blocks fit inside the margins, never overlap each other or the fire zone", function()
	for _, v in VIEWPORTS do
		local info = L.compute(v.w, v.h, v.touch, { top = 0, left = 0, bottom = 0, right = 0 })
		local hud = L.hud(info, 5)
		local blocks = { coins = hud.coins, goal = hud.goal, flock = hud.flock, pen = hud.pen, side = hud.side, toasts = hud.toasts, paint = hud.paint }
		for name, r in blocks do
			t.ok(L.inside(r, info.viewW, info.viewH, info.margin), v.name .. ": " .. name .. " off screen")
		end
		local names = { "coins", "goal", "flock", "pen", "side", "toasts", "paint" }
		for i = 1, #names do
			for j = i + 1, #names do
				-- compact phones: a toast takes the objective's row while it shows (Layout.hudCompact)
				local shared = hud.compact and ((names[i] == "goal" and names[j] == "toasts") or (names[i] == "toasts" and names[j] == "goal"))
				t.ok(shared or not L.overlaps(blocks[names[i]], blocks[names[j]]), v.name .. ": " .. names[i] .. " overlaps " .. names[j])
			end
		end
		if v.touch then
			for _, name in { "coins", "goal", "flock", "pen", "side", "toasts", "paint" } do
				t.ok(not L.overlaps(blocks[name], hud.fireZone), v.name .. ": " .. name .. " in fire zone")
			end
		end
		-- compact phones: 44 pt tiles (the owner's brief, 14 Dec); 56 elsewhere
		t.ok(hud.sideSize * info.scale >= (if hud.compact then 44 else 56) - 1e-9, v.name .. " side button size")
	end
end)

t.test("side buttons wrap to a second column on short screens", function()
	local land = L.hud(L.compute(844, 390, true), 5)
	t.ok(land.sideCols >= 2, "landscape phone needs two columns for five buttons")
	local port = L.hud(L.compute(390, 844, true), 5)
	t.eq(port.sideCols, 1)
	t.eq(L.fitInColumn(130, 56, 8), 2)
	t.eq(L.fitInColumn(10, 56, 8), 1)
end)

t.test("stand boards stay readable at 30 studs and never balloon up close", function()
	local near, far = L.standBoardScale(6, true), L.standBoardScale(30, true)
	t.ok(far >= 0.6 * 1.15 - 1e-9)
	t.ok(near <= 1.15 * 1.15 + 1e-9)
	t.ok(234 * far >= 140, "board still at least 140 px wide at 30 studs")
	t.ok(L.standBoardScale(12, false) == 1)
	t.ok(L.standBoardScale(0, false) <= 1.15)
end)

t.test("side button rows and columns at PC, iPhone 14 and iPad", function()
	-- sideRows used to come back as the toast row count (a shadowed local); pin the real values
	local cases = {
		-- pass 7 main rail: PC and tablet landscape 2 columns, phone landscape 3 x 2, portrait one column
		{ "PC", 1280, 720, false, 3, 2 },
		{ "iPhone 14 portrait", 390, 844, true, 5, 1 },
		{ "iPhone 14 landscape", 844, 390, true, 3, 2 }, -- compact phone: two columns of 44 pt icon tiles
		{ "iPad portrait", 820, 1180, true, 5, 1 },
		{ "iPad landscape", 1180, 820, true, 3, 2 },
	}
	for _, c in cases do
		local hud = L.hud(L.compute(c[2], c[3], c[4]), 5)
		t.eq(hud.sideRows, c[5], c[1] .. " rows")
		t.eq(hud.sideCols, c[6], c[1] .. " cols")
		t.ok(hud.sideRows * hud.sideCols >= 5, c[1] .. " holds every button")
		t.eq(hud.toastRows >= 1 and hud.toastRows <= 3, true, c[1] .. " toast rows")
	end
	local pc = L.hud(L.compute(1280, 720, false), 5)
	t.eq(pc.sideCols, 2, "PC rail is two columns (pass 7)")
	t.eq(pc.sideRows, 3, "PC rows are not the toast row count")
end)

t.test("paint meter never overlaps the fire thumb zone or other HUD blocks on touch", function()
	for _, v in VIEWPORTS do
		local info = L.compute(v.w, v.h, v.touch, { top = 0, left = 0, bottom = 0, right = 0 })
		local hud = L.hud(info, 5)
		t.ok(L.inside(hud.paint, info.viewW, info.viewH, info.margin), v.name .. ": paint off screen")
		t.ok(not L.overlaps(hud.paint, hud.side), v.name .. ": paint overlaps side buttons")
		t.ok(not L.overlaps(hud.paint, hud.toasts), v.name .. ": paint overlaps toasts")
		if v.touch then
			t.ok(not L.overlaps(hud.paint, hud.fireZone), v.name .. ": paint overlaps fire zone")
		end
	end
end)

t.test("two-column side buttons fill row-first with Rebirth last, bottom-right", function()
	for _, v in VIEWPORTS do
		local info = L.compute(v.w, v.h, v.touch)
		local hud = L.hud(info, 5)
		local seen: { [string]: boolean } = {}
		local lastCol, lastRow, firstCol, firstRow = 0, 0, 0, 0
		local maxRow, maxCol = 0, 0
		for i = 1, 5 do
			local col, row = L.sideCell(i, 5, hud.sideCols)
			t.ok(col >= 0 and col < hud.sideCols, v.name .. ": col in range")
			t.ok(row >= 0 and row < hud.sideRows, v.name .. ": row in range")
			t.ok(not seen[col .. "," .. row], v.name .. ": cell reused")
			seen[col .. "," .. row] = true
			maxRow, maxCol = math.max(maxRow, row), math.max(maxCol, col)
			if i == 1 then
				firstCol, firstRow = col, row
			end
			if i == 5 then
				lastCol, lastRow = col, row
			end
		end
		t.eq(lastRow, maxRow, v.name .. ": Rebirth on the bottom row")
		t.eq(lastCol, maxCol, v.name .. ": Rebirth in the right-most column")
		t.ok(not (lastRow == firstRow and lastCol ~= firstCol), v.name .. ": Rebirth not beside Index")
	end
	-- explicit two-column case
	local c1, r1 = L.sideCell(1, 5, 2)
	local c5, r5 = L.sideCell(5, 5, 2)
	t.eq(c1 .. "," .. r1, "0,0")
	t.eq(c5 .. "," .. r5, "1,2")
	-- Settings comes before Rebirth in reading order
	local c4, r4 = L.sideCell(4, 5, 2)
	t.eq(c4 .. "," .. r4, "1,1")
end)

t.test("HUD sizes follow the device class table", function()
	local function sizes(w: number, h: number, touch: boolean)
		return L.hudSizes(L.compute(w, h, touch))
	end
	local pp = sizes(390, 844, true)
	t.eq(pp.pillW, 236)
	t.eq(pp.pillH, 64)
	t.eq(pp.incW, 104)
	t.eq(pp.goalH, 72)
	t.eq(pp.chipW, 176)
	t.eq(pp.btn, 60)
	t.eq(pp.paintW, 260)
	local pl = sizes(844, 390, true)
	t.eq(pl.pillH, 60)
	t.eq(pl.goalMaxW, 280)
	t.eq(pl.btn, 56)
	t.eq(pl.gap, 8)
	local tab = sizes(820, 1180, true)
	t.eq(tab.pillW, 280)
	t.eq(tab.btn, 68)
	t.eq(tab.paintH, 60)
	local desk = sizes(1280, 720, false)
	t.eq(desk.pillW, 300)
	t.eq(desk.pillH, 76)
	t.eq(desk.chipW, 196)
end)

t.test("pass 7: the +n/s chip sits inside the coin plate, right of centre", function()
	for _, v in VIEWPORTS do
		local info = L.compute(v.w, v.h, v.touch)
		local hud = L.hud(info, 5)
		t.ok(hud.income.x >= hud.coins.x and hud.income.x + hud.income.w <= hud.coins.x + hud.coins.w, v.name .. ": inside horizontally")
		t.ok(hud.income.y >= hud.coins.y and hud.income.y + hud.income.h <= hud.coins.y + hud.coins.h + 1e-9, v.name .. ": inside vertically")
		t.ok(hud.income.x > hud.coins.x + hud.coins.w / 2, v.name .. ": right of centre")
		t.eq(hud.pill, hud.coins, v.name)
	end
end)

t.test("every side button is at least the touch minimum on screen", function()
	for _, v in VIEWPORTS do
		local info = L.compute(v.w, v.h, v.touch)
		local hud = L.hud(info, 5)
		if hud.compact then
			t.ok(hud.sideSize * info.scale >= 44 - 1e-9, v.name) -- compact phones: 44 pt (owner's brief, 14 Dec)
		else
			t.ok(hud.sideSize * info.scale >= 56 - 1e-9, v.name)
			t.ok(hud.sideSize >= info.minTouch, v.name)
		end
	end
end)

t.test("celebrations clear the coins pill, its income sub-pill and the first two toast rows", function()
	for _, v in { { 1482, 655, false }, { 844, 390, true }, { 390, 844, true } } do
		local info = L.compute(v[1], v[2], v[3])
		local h = L.hud(info, 5)
		local top = L.celebrationTop(h, 2)
		t.ok(top >= h.coins.y + h.coins.h, "below the coins block")
		t.ok(top >= h.toasts.y + math.min(2, h.toastRows) * 52, "below the first toast rows")
	end
end)

return t.finish()
