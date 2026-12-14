--!strict
-- Pure panel logic for the overhaul: window sizes, header bands, index cells and NEW, shop cards and ribbons,
-- daily track and path, rebirth hold and layout, settings rows.
local t = require("./lib/t")
local PM = require("../src/Client/UI/PanelModels")
local Layout = require("../src/Client/UI/Layout")
local Creatures = require("../src/Shared/Config/Creatures")
local Islands = require("../src/Shared/Config/Islands")
local Rarities = require("../src/Shared/Config/Rarities")
local Economy = require("../src/Shared/Config/Economy")
local Products = require("../src/Shared/Config/Products")

local rarityById: any = {}
for _, r in Rarities do rarityById[r.id] = r end

local DEVICES = {
	{ "iPhone 14 portrait", 390, 844, true },
	{ "iPhone 14 landscape", 844, 390, true },
	{ "iPhone SE landscape", 667, 375, true },
	{ "iPad portrait", 820, 1180, true },
	{ "iPad landscape", 1180, 820, true },
	{ "desktop 1280x720", 1280, 720, false },
	{ "desktop 1199x655", 1199, 655, false },
}

local function window(info: any)
	local sideW = math.max(info.minTouch, 56)
	return PM.windowSize(info.form, info.landscape, info.viewW, info.viewH, info.margin, sideW)
end

t.test("window fits the safe area, close overhang stays on screen, at every device", function()
	for _, d in DEVICES do
		local info = Layout.compute(d[2], d[3], d[4], nil)
		local w, h = window(info)
		local m = info.margin
		t.ok(w <= info.viewW - m.left - m.right, d[1] .. " window wider than the safe area")
		t.ok(h <= info.viewH - m.top - m.bottom, d[1] .. " window taller than the safe area")
		-- centred in the safe area; the close button reaches PM.OVERHANG past the top-right corner
		local bands = PM.frame(w, h, info.minTouch, true)
		local x0, y0 = PM.windowOrigin(info.viewW, info.viewH, m, w, h, bands.closeSize)
		t.ok(x0 >= 0 and x0 + w <= info.viewW - m.right + 1e-6 or x0 + w <= info.viewW, d[1] .. " window off screen")
		local cx, cy = x0 + bands.closeX, y0 + bands.closeY
		t.ok(cx + bands.closeSize <= info.viewW + 1e-6, d[1] .. " close button off the right edge")
		t.ok(cy >= -1e-6, d[1] .. " close button off the top edge")
		t.ok(bands.closeSize >= info.minTouch, d[1] .. " close button below the touch minimum")
	end
end)

t.test("window sizes follow the spec table", function()
	local m = { top = 8, left = 8, bottom = 8, right = 8 }
	local w, h = PM.windowSize("phone", false, 390, 844, m, 56)
	t.eq(w, 390 - 16 - 8); t.eq(h, 640)
	w, h = PM.windowSize("phone", true, 844, 390, m, 56)
	t.eq(w, 620); t.eq(h, 390 - 16 - 8)
	w, h = PM.windowSize("tablet", false, 820, 1180, m, 68)
	t.eq(w, 620); t.eq(h, 600)
	w, h = PM.windowSize("desktop", true, 1280, 720, m, 68)
	t.eq(w, 640); t.eq(h, 540 - 0 > 720 - 16 - 40 and 720 - 16 - 40 or 540)
end)

t.test("header band keeps the title clear of the close button and content below tabs", function()
	for _, d in DEVICES do
		local info = Layout.compute(d[2], d[3], d[4], nil)
		local w, h = window(info)
		for _, tabs in { true, false } do
			local b = PM.frame(w, h, info.minTouch, tabs)
			t.ok(18 + b.titleW <= b.closeX, d[1] .. " title runs under the close button")
			t.ok(b.header >= info.minTouch + 18)
			t.ok(b.contentTop > b.header, "content starts under the header")
			if tabs then
				t.ok(b.tabsTop >= b.header and b.tabs >= info.minTouch, "tab row is a touch target below the header")
				t.ok(b.contentTop >= b.tabsTop + b.tabs)
			end
			t.ok(b.contentH >= 120, d[1] .. " content area is too short: " .. b.contentH)
		end
	end
end)

t.test("index tabs: islands then Rares, with found counts", function()
	local state: any = { index = { PuffBun = { count = 1, firstAt = 100, finishes = {} } }, indexRewards = {} }
	local groups = PM.index(state, Creatures :: any, Islands :: any, rarityById)
	local tabs = PM.indexTabs(groups, "Rares")
	t.eq(#tabs, #groups)
	t.eq(tabs[1].label, "Puffmeadow")
	t.eq(tabs[#tabs].label, "Rares"); t.eq(tabs[#tabs].id, "Special")
	t.eq(tabs[1].found, 1)
	for _, tb in tabs do t.ok(tb.total > 0, tb.id .. " has no creatures") end
end)

t.test("index cell sizes and grid columns", function()
	local phone, big = PM.indexCell("phone"), PM.indexCell("desktop")
	t.eq(phone.w, 92); t.eq(phone.h, 112); t.eq(phone.icon, 74)
	t.eq(big.w, 104); t.eq(big.h, 116); t.eq(big.icon, 84) -- 116: header and two rows fit a 720p body on drawn-edge gaps
	t.ok(PM.gridColumns(338, phone.w, 10) >= 3, "phone portrait fits three columns")
	t.eq(PM.gridColumns(10, 104, 10), 1)
end)

t.test("NEW pill: only creatures first found this session and not yet seen", function()
	local state: any = { index = {
		PuffBun = { count = 1, firstAt = 500, finishes = {} },
		Old = { count = 1, firstAt = 10, finishes = {} },
	}, indexRewards = {} }
	local creatures: any = {
		{ id = "PuffBun", displayName = "Puff Bun", rarity = "Common", island = "Meadow" },
		{ id = "Old", displayName = "Old", rarity = "Common", island = "Meadow" },
		{ id = "Nope", displayName = "Nope", rarity = "Common", island = "Meadow" },
	}
	local groups = PM.index(state, creatures, Islands :: any, rarityById)
	local g = groups[1]
	local fresh = PM.newlyFound(nil, g, 400)
	t.ok(fresh.PuffBun); t.ok(not fresh.Old, "found before this session"); t.ok(not fresh.Nope, "not found")
	local seen: { [string]: boolean } = {}
	PM.markSeen(seen, groups)
	t.ok(next(PM.newlyFound(seen, g, 400)) == nil, "nothing is new after it has been seen")
end)

t.test("set progress card states", function()
	local state: any = { index = {}, indexRewards = {} }
	local groups = PM.index(state, Creatures :: any, Islands :: any, rarityById)
	local p = PM.setProgress(groups[1])
	t.eq(p.state, "locked"); t.eq(p.ratio, 0); t.ok(p.needed > 0)
	t.eq(PM.setProgress(groups[#groups]).state, "none", "Rares has no set bonus")
	for _, c in Creatures do
		if c.island == "Meadow" then state.index[c.id] = { count = 1, firstAt = 1, finishes = {} } end
	end
	groups = PM.index(state, Creatures :: any, Islands :: any, rarityById)
	t.eq(PM.setProgress(groups[1]).state, "claimable")
	state.indexRewards.Meadow = true
	groups = PM.index(state, Creatures :: any, Islands :: any, rarityById)
	t.eq(PM.setProgress(groups[1]).state, "claimed")
end)

t.test("shop ribbons: VIP is best value, 2x Coins most popular", function()
	local rows = PM.shop(Products :: any, {}, nil)
	local byId: any = {}
	for _, r in rows do byId[r.id] = r end
	t.eq(byId.VIP.ribbon, "best"); t.eq(byId.DoubleCoins.ribbon, "popular")
	t.eq(byId.AutoTag.ribbon, nil)
	t.ok(byId.VIP.premium and not byId.LuckBoost30.premium)
end)

t.test("shop states: robloxId 0 is Coming soon, owned wins, live is buy", function()
	local unset: any = {}
	for _, p in Products :: any do table.insert(unset, table.clone(p)); unset[#unset].robloxId = 0 end
	local rows = PM.shop(unset, { DoubleCoins = true }, nil)
	t.eq(rows[1].state, "owned")
	t.eq(rows[2].state, "soon")
	t.eq(PM.shop(Products :: any, {}, nil)[2].state, "buy", "real ids are live")
	local live: any = { { id = "X", kind = "Product", displayName = "X", priceRobux = 5, robloxId = 123, grants = "" } }
	t.eq(PM.shop(live, {})[1].state, "buy")
	local ownedLive: any = { { id = "Y", kind = "Pass", displayName = "Y", priceRobux = 5, robloxId = 9, grants = "" } }
	t.eq(PM.shop(ownedLive, { Y = true })[1].state, "owned")
end)

t.test("shop tabs split passes from boosts and the card grid follows the device", function()
	local rows = PM.shop(Products :: any, {}, nil)
	local passes, boosts = PM.shopFilter(rows, 1), PM.shopFilter(rows, 2)
	t.eq(#passes + #boosts, #rows)
	for _, r in passes do t.eq(r.kind, "Pass") end
	for _, r in boosts do t.eq(r.kind, "Product") end
	t.eq(PM.shopCards("phone", false).cols, 1); t.eq(PM.shopCards("phone", false).h, 140)
	t.eq(PM.shopCards("phone", true).cols, 2); t.eq(PM.shopCards("tablet", false).h, 196)
	t.eq(PM.shopCards("desktop", true).cols, 2)
end)

t.test("daily tiles: 7 tiles, none overlapping, all inside the canvas, at every device", function()
	for _, d in DEVICES do
		local info = Layout.compute(d[2], d[3], d[4], nil)
		local w, h = window(info)
		local innerW = w - 28 - 5
		local tiles, canvasH = PM.dailyTiles(info.form, info.landscape, innerW)
		t.eq(#tiles, 7)
		for i, a in tiles do
			t.ok(a.x >= 0 and a.x + a.w <= innerW + 1e-6, d[1] .. " tile " .. i .. " outside the width")
			t.ok(a.y >= 0 and a.y + a.h <= canvasH + 1e-6, d[1] .. " tile " .. i .. " outside the height")
			t.ok(a.w >= 56, d[1] .. " tile too narrow: " .. a.w)
			for j = i + 1, 7 do
				local b = tiles[j]
				t.ok(not Layout.overlaps({ x = a.x, y = a.y, w = a.w, h = a.h }, { x = b.x, y = b.y, w = b.w, h = b.h }), d[1] .. " tiles overlap " .. i .. "," .. j)
			end
		end
		t.ok(tiles[7].w > tiles[6].w and tiles[7].h > tiles[6].h, d[1] .. " day 7 is the big one")
	end
end)

t.test("daily path: dots only inside a row, segments fill once the day is claimed", function()
	local tiles = PM.dailyTiles("phone", false, 338)
	local dots = PM.pathDots(tiles)
	local seg: any = {}
	for _, dot in dots do seg[dot.segment] = true end
	t.ok(seg[1] and seg[2] and seg[3], "row one is linked")
	t.ok(not seg[4], "no dots across the row wrap")
	t.ok(seg[5] and seg[6], "row two is linked")
	local one = PM.dailyTiles("desktop", true, 592)
	local n = 0
	for _, dot in PM.pathDots(one) do n = math.max(n, dot.segment) end
	t.eq(n, 6)
	local day = PM.daily({ daily = { streak = 2, lastClaimDay = 19999 } }, Economy.dailyGift, 20000 * 86400, 0)
	t.ok(PM.segmentFilled(day.days, 1)); t.ok(PM.segmentFilled(day.days, 2)); t.ok(not PM.segmentFilled(day.days, 3))
end)

t.test("daily countdown runs to the next UTC midnight", function()
	t.eq(PM.dailyCountdown(20000 * 86400), 86400)
	t.eq(PM.dailyCountdown(20000 * 86400 + 86399), 1)
	t.eq(PM.dailyCountdown(20000 * 86400 + 3600), 82800)
end)

t.test("daily celebration beats are ordered and finish inside the total", function()
	local c = PM.DAILY_CELEBRATION
	local prev = -1
	for _, b in c.beats do
		t.ok(b.at > prev - 1e-9 and b.at < c.total, b.id .. " out of order")
		prev = b.at
	end
	t.eq(c.beats[1].id, "pop"); t.eq(c.beats[#c.beats].id, "path")
end)

t.test("hold to rebirth: 1.2 s, linear, early release never completes", function()
	t.eq(PM.HOLD_SECONDS, 1.2)
	local r, done = PM.holdProgress(nil, 5)
	t.eq(r, 0); t.ok(not done)
	r, done = PM.holdProgress(10, 10.6)
	t.near(r, 0.5, 1e-9); t.ok(not done)
	r, done = PM.holdProgress(10, 11.19)
	t.ok(not done)
	r, done = PM.holdProgress(10, 11.2)
	t.eq(r, 1); t.ok(done)
	r, done = PM.holdProgress(10, 99)
	t.eq(r, 1)
	local ticks = PM.holdTicks()
	t.eq(#ticks, 6)
	t.near(ticks[1].at, 0.2, 1e-9)
	for i = 2, #ticks do t.ok(ticks[i].volume > ticks[i - 1].volume, "ticks rise") end
	t.ok(ticks[#ticks].volume <= 1)
end)

t.test("rebirth need and layout tiers", function()
	t.eq(PM.rebirthNeed(3000000, 600000), 2400000)
	t.eq(PM.rebirthNeed(100, 500), 0)
	local full = PM.rebirthLayout(400, 56)
	t.eq(full.tier, "full"); t.ok(full.hero >= 120, "hero is at least 120 in the full tier")
	for _, d in DEVICES do
		local info = Layout.compute(d[2], d[3], d[4], nil)
		local w, h = window(info)
		local b = PM.frame(w, h, info.minTouch, false)
		local r = PM.rebirthLayout(b.contentH - 8, info.minTouch)
		local n, sum = 0, 0
		for _, v in { r.hero, r.lists, r.cost, r.bar, r.button, r.count } do
			if v > 0 then n += 1; sum += v end
		end
		if r.tier ~= "tight" then
			t.ok(sum + (n - 1) * 8 <= b.contentH - 8, d[1] .. " rebirth rows overflow")
		end
		t.ok(r.button >= info.minTouch, d[1] .. " hold button under the touch minimum")
	end
end)

t.test("settings rows: Reduce motion is there, defaults match PlayerData, only real keys", function()
	local rows = PM.settingsRows(nil)
	local keys: any = {}
	for _, r in rows do keys[r.key] = r end
	t.ok(keys.reducedMotion and keys.lowEffects and keys.music and keys.sfx and keys.skipCinematics)
	t.ok(keys.music.on and keys.sfx.on, "music and sfx default on")
	t.ok(not keys.lowEffects.on and not keys.reducedMotion.on)
	local on = PM.settingsRows({ reducedMotion = true, music = false })
	local m: any = {}
	for _, r in on do m[r.key] = r end
	t.ok(m.reducedMotion.on); t.ok(not m.music.on)
	t.eq(PM.settingsRowHeight(56), 64); t.eq(PM.settingsRowHeight(80), 88)
	t.eq(PM.knobX(false), 3); t.eq(PM.knobX(true), 33)
	t.eq(PM.TOGGLE.onX + PM.TOGGLE.knob + 3, PM.TOGGLE.w)
end)

t.test("island header uses the first two palette colours", function()
	local a, b = PM.islandHeader(Islands[2] :: any)
	t.eq(a, (Islands[2] :: any).palette[1]); t.eq(b, (Islands[2] :: any).palette[2])
	t.eq((PM.islandHeader(nil)), nil)
end)

t.test("short labels: shop titles drop the bracket, pods drop the word Pod", function()
	t.eq(PM.shortTitle("Luck Boost (30 min)"), "Luck Boost")
	t.eq(PM.shortTitle("2x Coins"), "2x Coins")
	t.eq(PM.podShort("Candy Pod"), "Candy")
	t.eq(PM.podShort("Prism Pod"), "Prism")
	t.eq(PM.podShort("Pod"), "Pod")
end)

t.test("pod icons take their island's colour, never plain white", function()
	local isl = { Candy = { palette = { 0xFF8FC7, 0x8FF0D0 } } }
	t.eq(PM.podTint("Candy", isl, 0x123456), 0xFF8FC7)
	t.eq(PM.podTint("Nowhere", isl, 0x123456), 0x123456)
	t.eq(PM.podTint(nil, isl, 0x123456), 0x123456)
end)

return t.finish()
