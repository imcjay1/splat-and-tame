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
	t.eq(m.top, 8)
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
		local blocks = { coins = hud.coins, goal = hud.goal, flock = hud.flock, pen = hud.pen, side = hud.side, toasts = hud.toasts }
		for name, r in blocks do
			t.ok(L.inside(r, info.viewW, info.viewH, info.margin), v.name .. ": " .. name .. " off screen")
		end
		local names = { "coins", "goal", "flock", "pen", "side", "toasts" }
		for i = 1, #names do
			for j = i + 1, #names do
				t.ok(not L.overlaps(blocks[names[i]], blocks[names[j]]), v.name .. ": " .. names[i] .. " overlaps " .. names[j])
			end
		end
		if v.touch then
			for _, name in { "coins", "goal", "flock", "pen", "side", "toasts" } do
				t.ok(not L.overlaps(blocks[name], hud.fireZone), v.name .. ": " .. name .. " in fire zone")
			end
		end
		t.ok(hud.sideSize * info.scale >= 56 - 1e-9, v.name .. " side button size")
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

return t.finish()
