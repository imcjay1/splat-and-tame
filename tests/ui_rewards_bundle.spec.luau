--!strict
-- 16 Dec reward bundling: one combined Rewards card instead of a centre pop-up per stamp, level up and achievement.
-- Batching window and live append, big beats kept apart with followers grouped, the row cap, summed totals, Compact vs
-- Full routing, the card sized to its content on every device, and the new setting's default.
local t = require("./lib/t")
local Spacing = require("./lib/spacing")
local T = require("../src/Client/UI/Theme7")
local K = require("../src/Client/UI/Kit7")
K.use(T)
local L = require("../src/Client/UI/Layout")
local B = require("../src/Client/UI/RewardBatchModel")
local Look = require("../src/Client/UI/RewardLook")
local Copy = require("../src/Client/UI/Copy")
local PlayerData = require("../src/Shared/Contracts/PlayerData")
local PM = require("../src/Client/UI/PanelModels")

local function item(id: string, kind: string, coins: number?, gems: number?): any
	return { id = id, kind = kind, icon = "medal", title = id, coins = coins, gems = gems }
end

t.test("batching: moments within 1.5 s of each other are one batch, a quiet gap closes it", function()
	local s = B.new()
	t.eq(B.submit(s, item("stamp:a", "stamp"), 10), "pending")
	t.ok(not B.due(s, 10.5))
	t.eq(B.submit(s, item("ach:x", "achievement"), 11.2), "pending")
	t.ok(not B.due(s, 12.4), "the window restarts from the last moment")
	t.ok(B.due(s, 12.7))
	local how, items = B.flush(s, "Full")
	t.eq(how, "card"); t.eq(#items, 2)
	t.ok(not B.due(s, 99), "nothing left to show")
	t.near(B.waitLeft(s, 0) or -1, -1, 0) -- nothing waiting: nil
end)

t.test("batching: a steady trickle still shows after MAX_HOLD", function()
	local s = B.new()
	local now = 0
	for i = 1, 6 do
		B.submit(s, item("m" .. i, "stamp"), now)
		now += 1
	end
	t.ok(B.due(s, now), "held no longer than MAX_HOLD")
end)

t.test("live append: a moment arriving while the card is open joins it, a repeat id is ignored", function()
	local s = B.new()
	B.submit(s, item("level:7", "level"), 0)
	local how = B.flush(s, "Compact")
	t.eq(how, "card")
	t.eq(B.submit(s, item("stamp:a", "stamp"), 30), "append")
	t.eq(B.submit(s, item("stamp:a", "stamp"), 31), "dup")
	t.eq(#s.items, 2)
	t.ok(not B.due(s, 40), "no second card opens")
	B.close(s)
	t.eq(B.submit(s, item("ach:y", "achievement"), 50), "pending")
end)

t.test("big beats stay separate and are never a row; whatever lands with them groups into one card", function()
	local s = B.new()
	t.eq(B.submit(s, item("stamp:a", "stamp"), 0), "pending")
	t.eq(B.submit(s, { id = "island:Candy", kind = "unlock", title = "x", separate = true }, 1), "separate")
	t.eq(B.submit(s, item("level:9", "level"), 2), "pending")
	t.eq(B.submit(s, item("ach:z", "achievement"), 2.4), "pending")
	t.ok(not B.due(s, 3.0))
	local how, items = B.flush(s, "Compact")
	t.eq(how, "card"); t.eq(#items, 3, "the beat is not a row; the three followers share one card")
	for _, it in items do
		t.ok(it.id ~= "island:Candy")
	end
end)

t.test("row cap: five rows, then +N more, expandable", function()
	local s = B.new()
	for i = 1, 8 do
		B.submit(s, item("r" .. i, "stamp", 100), 0)
	end
	B.flush(s, "Full")
	local v = B.view(s)
	t.eq(#v.rows, 5); t.eq(v.more, 3); t.eq(v.total, 8)
	t.eq(v.totals.coins, 800, "the folded rows still count in the totals")
	s.expanded = true
	local all = B.view(s)
	t.eq(#all.rows, 8); t.eq(all.more, 0)
	t.eq(#B.view(s, 3).rows, 8, "expanded shows everything")
	s.expanded = false
	t.eq(#B.view(s, 3).rows, 3)
end)

t.test("totals: coins and gems are summed across rows", function()
	local tot = B.totals({ item("a", "stamp", 10000), item("b", "quest", 800, 40), item("c", "level", nil, 22), item("d", "achievement") })
	t.eq(tot.coins, 10800); t.eq(tot.gems, 62)
	t.eq(B.totals({}).coins, 0)
	t.eq(Copy.render(Copy.rewards.totalGems, { gems = "62" }), "+62 gems")
end)

t.test("Compact: only level ups, unlocks and rare drops use the card; minor items are chips unless they batch with one", function()
	t.eq(B.route("Compact", { item("a", "stamp") }), "chip")
	t.eq(B.route("Compact", { item("a", "achievement"), item("b", "quest"), item("c", "milestone") }), "chip")
	t.eq(B.route("Compact", { item("a", "stamp"), item("b", "level") }), "card")
	t.eq(B.route("Compact", { item("a", "unlock") }), "card")
	t.eq(B.route("Compact", { item("a", "rare") }), "card")
	t.eq(B.route("Full", { item("a", "stamp") }), "card")
	local s = B.new()
	B.submit(s, item("a", "stamp"), 0)
	local how = B.flush(s, "Compact")
	t.eq(how, "chip")
	t.ok(not s.open, "a chip opens no card")
	t.eq(B.CHIP_SECONDS, 2.5)
end)

t.test("setting: Reward pop-ups defaults to Compact, old saves gain it, the row is in Settings", function()
	t.eq(B.mode(nil), "Compact"); t.eq(B.mode({}), "Compact"); t.eq(B.mode({ rewardsFull = false }), "Compact"); t.eq(B.mode({ rewardsFull = true }), "Full")
	local d: any = PlayerData.default(1700000000)
	t.eq(d.settings.rewardsFull, false)
	d.settings.rewardsFull = nil
	local m: any = PlayerData.migrate(d)
	t.eq(m.settings.rewardsFull, false, "an old save gains the default")
	local found = false
	for _, r in PM.settingsRows(nil) do
		if r.key == "rewardsFull" then
			found = true
			t.ok(not r.on, "off = Compact")
		end
	end
	t.ok(found)
end)

local SIZES = table.clone(Spacing.SIZES)
table.insert(SIZES, { name = "PC 1199x655", w = 1199, h = 655, touch = false })
table.insert(SIZES, { name = "iPad 1366x1024", w = 1366, h = 1024, touch = true })
table.insert(SIZES, { name = "phone 844x390", w = 844, h = 390, touch = true })

t.test("card layout: sized to its content, inside the view, clear of the HUD, nothing touching, on every device", function()
	for _, size in SIZES do
		local info = L.compute(size.w, size.h, size.touch, nil)
		local maxH = math.floor(info.viewH * 0.72)
		for _, shape in { { 1, 0, false }, { 2, 0, true }, { 5, 0, true }, { 5, 7, true }, { 12, 0, true } } do
			local lay = Look.layout(info.viewW, maxH, info.form, shape[1], shape[2], shape[3])
			local where = string.format("%s rows=%d more=%d", size.name, shape[1], shape[2])
			t.ok(lay.card.h <= maxH + 0.01 or lay.visibleRows == 1, where .. ": card fits the space clear of the HUD (" .. lay.card.h .. " of " .. maxH .. ")")
			t.ok(lay.card.w <= info.viewW - 24 and lay.card.w >= 300 - 0.01, where .. ": width " .. lay.card.w)
			-- no empty paper: the last control sits one padding above the card's bottom edge, rows start under the header
			t.eq(lay.card.h, lay.button.y + lay.button.h + Look.PAD, where .. ": no empty space under Continue")
			t.eq(lay.rows.y, lay.head.y + lay.head.h + Look.GAP)
			t.ok(lay.visibleRows <= math.max(1, shape[1]))
			if shape[1] >= 5 and shape[2] == 0 and lay.visibleRows < shape[1] then
				t.ok(lay.scrolls, where .. ": rows that do not fit scroll inside the card")
			end
			local B7 = Look.BLEED
			local items: { any } = {
				{ name = "head", rect = lay.head, bleed = B7.text },
				{ name = "rows", rect = lay.rows, bleed = B7.text },
				{ name = "button", rect = lay.button, bleed = B7.button },
			}
			if lay.more then
				table.insert(items, { name = "more", rect = lay.more, bleed = B7.well })
				t.ok(lay.more.h * info.scale >= 44 - 0.01 or lay.more.h >= 44, where .. ": +N more is a touch target")
			end
			if lay.totals then
				table.insert(items, { name = "totals", rect = lay.totals, bleed = B7.text })
			end
			Spacing.check(t, where, items, 8)
			t.ok(lay.button.h * info.scale >= 44 - 0.01 or lay.button.h >= 44, where .. ": Continue is a touch target")
			-- the card is centred: its drawn bounds are inside the view
			t.ok(lay.card.h + 2 * 8 <= info.viewH, where .. ": inside the view vertically")
		end
	end
end)

return t.finish()
