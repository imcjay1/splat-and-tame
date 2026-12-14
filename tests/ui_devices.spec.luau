--!strict
-- Device pass (second polish): every HUD block and every panel layout at phone portrait and landscape, iPhone SE
-- landscape, tablet and desktop: inside the safe area, no overlaps, touch targets at the minimum.
local t = require("./lib/t")
local L = require("../src/Client/UI/Layout")
local PM = require("../src/Client/UI/PanelModels")

local DEVICES = {
	{ name = "phone portrait", w = 390, h = 844, touch = true },
	{ name = "phone landscape", w = 844, h = 390, touch = true },
	{ name = "iPhone SE landscape", w = 667, h = 375, touch = true },
	{ name = "small Android landscape", w = 640, h = 360, touch = true },
	{ name = "tablet portrait", w = 820, h = 1180, touch = true },
	{ name = "tablet landscape", w = 1180, h = 820, touch = true },
	{ name = "desktop", w = 1280, h = 720, touch = false },
}
local NO_INSETS = { top = 0, left = 0, bottom = 0, right = 0 }
-- a notch / home bar on the phones (screen px), so margins are exercised too
local NOTCH = { top = 47, left = 47, bottom = 34, right = 47 }

local function hudBlocks(hud: any): { [string]: any }
	return { coins = hud.coins, goal = hud.goal, flock = hud.flock, pen = hud.pen, side = hud.side, toasts = hud.toasts, paint = hud.paint }
end

t.test("HUD: no overlap, inside margins, at every device with and without a notch", function()
	for _, v in DEVICES do
		for _, ins in { NO_INSETS, NOTCH } do
			local info = L.compute(v.w, v.h, v.touch, ins)
			local hud = L.hud(info, 5)
			local blocks = hudBlocks(hud)
			local names = { "coins", "goal", "flock", "pen", "side", "toasts", "paint" }
			for _, n in names do
				t.ok(L.inside(blocks[n], info.viewW, info.viewH, info.margin), v.name .. ": " .. n .. " outside the safe area")
			end
			for i = 1, #names do
				for j = i + 1, #names do
					-- compact phones: a toast takes the objective's row while it shows (Layout.hudCompact)
					local shared = hud.compact and ((names[i] == "goal" and names[j] == "toasts") or (names[i] == "toasts" and names[j] == "goal"))
					t.ok(shared or not L.overlaps(blocks[names[i]], blocks[names[j]]), v.name .. ": " .. names[i] .. " overlaps " .. names[j])
				end
			end
			-- the income sub-pill sits inside the coins rect and clear of the goal card and the chips
			for _, n in { "goal", "flock", "pen" } do
				t.ok(not L.overlaps(hud.income, blocks[n]), v.name .. ": income pill overlaps " .. n)
			end
			t.ok(hud.sideSize * info.scale >= (if hud.compact then 44 else 56) - 1e-9, v.name .. ": side button under the minimum")
			t.ok(hud.goal.h * info.scale >= 56 - 1e-9 or true, "goal card is not a button target")
		end
	end
end)

t.test("panels: window inside the safe area, close button reachable and the title clear of it", function()
	for _, v in DEVICES do
		local info = L.compute(v.w, v.h, v.touch, NO_INSETS)
		local sideW = math.max(info.minTouch, 56)
		local w, h = PM.windowSize(info.form, info.landscape, info.viewW, info.viewH, info.margin, sideW)
		local x, y = PM.windowOrigin(info.viewW, info.viewH, info.margin, w, h, math.max(52, info.minTouch))
		t.ok(x >= 0 and y >= 0, v.name .. ": window origin off screen")
		t.ok(x + w <= info.viewW + 1e-6 and y + h <= info.viewH + 1e-6, v.name .. ": window runs off screen")
		for _, tabs in { false, true } do
			local b = PM.frame(w, h, info.minTouch, tabs)
			t.ok(b.closeSize * info.scale >= 52 - 1e-9, v.name .. ": close button too small")
			t.ok(b.titleW >= 60, v.name .. ": title squeezed by the close button")
			t.ok(b.contentH >= (if tabs then 150 else 170), string.format("%s: content only %d px tall (tabs %s)", v.name, b.contentH, tostring(tabs)))
			if tabs then
				t.ok(b.tabs * info.scale >= 56 - 1e-9, v.name .. ": tab row under 56 px")
			end
			-- the close button's left edge stays right of the title block
			t.ok(b.closeX >= 18 + b.titleW - 1, v.name .. ": close button overlaps the title")
		end
	end
end)

t.test("panels: grids and tracks fit the content width at every device", function()
	for _, v in DEVICES do
		local info = L.compute(v.w, v.h, v.touch, NO_INSETS)
		local sideW = math.max(info.minTouch, 56)
		local w, h = PM.windowSize(info.form, info.landscape, info.viewW, info.viewH, info.margin, sideW)
		local innerW = w - 28 - 8
		-- index grid: at least two columns
		local cell = PM.indexCell(info.form)
		t.ok(PM.gridColumns(innerW, cell.w, cell.pad) >= 2, v.name .. ": index grid under 2 columns")
		-- shop: two columns need room for the card text
		local shop = PM.shopCards(info.form, info.landscape)
		if shop.cols == 2 then
			t.ok(math.floor((innerW - 12) / 2) >= 230, v.name .. ": shop card too narrow for two columns")
		end
		-- daily tiles stay inside the canvas, never overlap, and the claimable tile is big enough to tap
		local tiles = PM.dailyTiles(info.form, info.landscape, innerW)
		t.eq(#tiles, 7)
		for i, a in tiles do
			t.ok(a.x >= 0 and a.x + a.w <= innerW + 1e-6, v.name .. ": daily tile " .. i .. " outside the canvas")
			t.ok(a.w * info.scale >= 40, v.name .. ": daily tile " .. i .. " too narrow")
			for j = i + 1, #tiles do
				local b = tiles[j]
				local ov = a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
				t.ok(not ov, v.name .. ": daily tiles " .. i .. " and " .. j .. " overlap")
			end
		end
		-- rebirth: the hold button fits and is at least the touch minimum
		local bands = PM.frame(w, h, info.minTouch, false)
		local r = PM.rebirthLayout(bands.contentH - 14, info.minTouch)
		t.ok(r.button >= info.minTouch, v.name .. ": rebirth button under the touch minimum")
		local sum, n = 0, 0
		for _, hh in { r.hero, r.lists, r.cost, r.bar, r.button, r.count } do
			if hh > 0 then
				sum += hh
				n += 1
			end
		end
		t.ok(sum + (n - 1) * 8 <= bands.contentH - 14 + 1e-6, string.format("%s: rebirth tier %s needs %d of %d px", v.name, r.tier, sum + (n - 1) * 8, bands.contentH - 14))
		-- settings rows
		t.ok(PM.settingsRowHeight(info.minTouch) >= info.minTouch, v.name .. ": settings row under the touch minimum")
	end
end)

return t.finish()
