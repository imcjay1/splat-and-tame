--!strict
-- Gameplay fix round 1, client side: tame reveal policy, toast placement, tutorial stand guidance.
local fs = require("@lune/fs")
local t = require("./lib/t")
local Policy = require("../src/Client/UI/RevealPolicy")
local L = require("../src/Client/UI/Layout")
local PM = require("../src/Client/UI/PanelModels")
local GM = require("../src/Client/UI/GuideModel")

-- 5. Reveals -----------------------------------------------------------------------------------------------------
t.test("a run of Commons plays one card per window and counts the rest", function()
	local s = Policy.new()
	t.eq(Policy.decide(s, 1, false, 0, true), "play")
	for i = 1, 3 do
		t.eq(Policy.decide(s, 1, false, i * 3.5, true), "count")
	end
	t.eq(Policy.decide(s, 1, false, 12, true), "play", "next window")
	t.eq(Policy.decide(s, 2, false, 12.1, true), "play", "Uncommon is not collapsed")
end)

t.test("an open panel never gets a card for Common or Uncommon", function()
	local s = Policy.new()
	t.eq(Policy.decide(s, 1, true, 0, true), "count")
	t.eq(Policy.decide(s, 2, true, 1, true), "count")
	t.eq(Policy.decide(s, 3, true, 2, true), "defer")
	t.eq(Policy.decide(s, 7, true, 3, true), "defer")
end)

t.test("news is never counted away: new species, finishes, eggs, full pen", function()
	local s = Policy.new()
	t.ok(Policy.isPlain({ source = "Tag", finish = "None", isNewToIndex = false, penFull = false }))
	t.ok(not Policy.isPlain({ source = "Tag", finish = "None", isNewToIndex = true }))
	t.ok(not Policy.isPlain({ source = "Tag", finish = "Prism" }))
	t.ok(not Policy.isPlain({ source = "Egg", finish = "None" }))
	t.ok(not Policy.isPlain({ source = "Tag", finish = "None", penFull = true }))
	t.eq(Policy.decide(s, 1, true, 0, false), "defer")
	t.eq(Policy.decide(s, 1, false, 0, false), "play")
	t.eq(Policy.decide(s, 1, false, 1, false), "play", "does not start the Common window")
end)

t.test("counter toast waits for a quiet moment, then reports once", function()
	local s = Policy.new()
	Policy.addCount(s, 10)
	Policy.addCount(s, 12)
	t.eq(Policy.flush(s, 13), 0)
	t.eq(Policy.flush(s, 13.5), 2)
	t.eq(Policy.flush(s, 30), 0, "reset")
	for i = 0, 7 do
		Policy.addCount(s, 100 + i)
	end
	t.eq(Policy.flush(s, 107), 8, "never held past the max wait")
end)

t.test("deferred queue is capped; overflow comes back to be counted", function()
	local list: { any } = {}
	for i = 1, Policy.DEFER_CAP do
		t.eq(Policy.defer(list, i), nil)
	end
	t.eq(Policy.defer(list, 99), 1)
	t.eq(#list, Policy.DEFER_CAP)
end)

-- 5. Toast placement at every viewport ---------------------------------------------------------------------------
local VIEWPORTS = {
	{ name = "iPhone 14 portrait", w = 390, h = 844, touch = true },
	{ name = "iPhone 14 landscape", w = 844, h = 390, touch = true },
	{ name = "iPhone SE landscape", w = 667, h = 375, touch = true },
	{ name = "small Android landscape", w = 640, h = 360, touch = true },
	{ name = "iPad portrait", w = 820, h = 1180, touch = true },
	{ name = "iPad landscape", w = 1180, h = 820, touch = true },
	{ name = "desktop 720p", w = 1280, h = 720, touch = false },
}

t.test("with a panel open the toasts sit inside the screen and below the header and tab bands", function()
	for _, v in VIEWPORTS do
		for _, tabs in { false, true } do
			local info = L.compute(v.w, v.h, v.touch, { top = 0, left = 0, bottom = 0, right = 0 })
			local hud = L.hud(info, 5)
			local sideW = math.max(info.minTouch, 56)
			local ww, wh = PM.windowSize(info.form, info.landscape, info.viewW, info.viewH, info.margin, sideW)
			local b = PM.frame(ww, wh, info.minTouch, tabs)
			local _, wy = PM.windowOrigin(info.viewW, info.viewH, info.margin, ww, wh, b.closeSize)
			local bandsBottom = wy + b.contentTop
			local r, rows = L.toastsOverPanel(info, hud, bandsBottom)
			local label = v.name .. (if tabs then " tabs" else " no tabs")
			t.ok(rows >= 1 and rows <= 3, label .. " rows")
			t.ok(L.inside(r, info.viewW, info.viewH, info.margin), label .. " inside the safe area")
			t.ok(r.y >= bandsBottom, label .. " clear of the header and tabs: " .. r.y .. " vs " .. bandsBottom)
			local header: L.Rect = { x = 0, y = wy, w = info.viewW, h = b.contentTop }
			t.ok(not L.overlaps(r, header), label .. " overlaps the header")
		end
	end
end)

t.test("toast rows take no input", function()
	local s = fs.readFile("src/Client/UI/Toasts.luau")
	t.ok(string.find(s, "d.Interactable = false", 1, true) ~= nil)
	t.ok(string.find(s, "d.Active = false", 1, true) ~= nil)
end)

-- 6. Tutorial stand ---------------------------------------------------------------------------------------------
t.test("the Buy goal points at the hub plot stand unless an outpost stand is closer", function()
	local hub = { key = "hub", x = 0, z = 0, outpost = false }
	local out = { key = "out", x = 300, z = 40, outpost = true }
	local pick, where = GM.pickStand({ hub, out }, 10, 10)
	t.eq((pick :: any).key, "hub")
	t.eq(where, "hub")
	pick, where = GM.pickStand({ hub, out }, 280, 30)
	t.eq((pick :: any).key, "out")
	t.eq(where, "outpost")
	pick, where = GM.pickStand({}, 0, 0)
	t.eq(pick, nil)
	t.eq(where, "hub")
	pick = GM.pickStand({ { key = "o", x = 5, z = 0, outpost = true }, { key = "h", x = -5, z = 0, outpost = false } }, 0, 0)
	t.eq((pick :: any).key, "h", "a tie goes to the hub")
end)

t.test("goal copy names where the stand is instead of 'the glowing stand'", function()
	local s = fs.readFile("src/Client/UI/Copy.luau")
	t.ok(string.find(s, 'BuyUpgrade = "Buy {upgrade} {where}"', 1, true) ~= nil)
	t.ok(string.find(s, "hub plot stand", 1, true) ~= nil and string.find(s, "outpost stand", 1, true) ~= nil)
	t.ok(string.find(s, "at the glowing stand", 1, true) == nil)
	local ui = fs.readFile("src/Client/UI/UI.client.luau")
	t.ok(string.find(ui, 'Guide.set("stand"', 1, true) ~= nil)
end)

return t.finish()
