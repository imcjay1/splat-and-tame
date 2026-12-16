--!strict
-- Pass 9: the Stage Stamp strip, stamp book and stamp moment (StampLook), the Legendary pity meter (R3) and its toast
-- nudges, and the words and analytics they use.
local fs = require("@lune/fs")
local t = require("./lib/t")
local Spacing = require("./lib/spacing")
local T = require("../src/Client/UI/Theme7")
local K = require("../src/Client/UI/Kit7")
K.use(T)
local L = require("../src/Client/UI/Layout")
local StampLook = require("../src/Client/UI/StampLook")
local Copy = require("../src/Client/UI/Copy")
local ClientEvents = require("../src/Client/UI/ClientEvents")
local Analytics = require("../src/Shared/Contracts/Analytics")
local Rolls = require("../src/Shared/Logic/Rolls")
local Rarities = require("../src/Shared/Config/Rarities")
local RarityTables = require("../src/Shared/Config/RarityTables")

local SIZES = table.clone(Spacing.SIZES)
table.insert(SIZES, { name = "PC 1199x655", w = 1199, h = 655, touch = false })

local function bandsFor(size: any): (any, any, any)
	local info = L.compute(size.w, size.h, size.touch, nil)
	local shell = K.shell(info.form, info.viewW, info.viewH, info.scale, info.margin, nil, false)
	return info, shell, K.bands(shell, true, false, 0)
end

t.test("header fold: stamp row and meter pill 8 px clear of everything, and two full rows still fit on a PC", function()
	local IndexLook = require("../src/Client/UI/IndexLook")
	local PanelModels = require("../src/Client/UI/PanelModels")
	for _, size in SIZES do
		local info, _, b = bandsFor(size)
		local w = b.contentW - 12 -- the list's side padding
		for _, n in { 1, 3, 5, 9, 12 } do
			for _, hasGoal in { true, false } do
				local plain = IndexLook.header(w, info.form, hasGoal)
				local r = IndexLook.header(w, info.form, hasGoal, n)
				local st = r.stamp :: any
				local where = string.format("Index header + stamp (%d pips) @ %s", n, size.name)
				t.ok(st ~= nil, where)
				t.eq(r.h, plain.h, where .. ": no extra height")
				local items = {
					{ name = "medal", rect = st.icon }, { name = "stamp words", rect = st.text }, { name = "pips", rect = st.pips },
					{ name = "set bar", rect = r.bar, bleed = K.bleedOf(T.outline.normal, 0) },
					{ name = "meter pill", rect = st.meter, bleed = K.bleedOf(T.outline.thin, 0) },
					{ name = "next chip", rect = r.next, bleed = K.bleedOf(T.outline.thin, 0) },
				}
				if r.goal then
					table.insert(items, { name = "goal", rect = r.goal, bleed = K.bleed("button") })
				end
				Spacing.check(t, where, items, 8)
				Spacing.inside(t, where, items, { x = 0, y = 0, w = w, h = r.h }, 8, { "left", "right" })
				t.ok(st.pip >= 6 and st.pip <= 12, where .. ": pip " .. st.pip)
				t.ok(st.text.w >= 90, where .. ": words keep 90 px (" .. st.text.w .. ")")
				t.ok(r.bar.w >= 100 and r.bar.w <= 280, where .. ": bar " .. r.bar.w)
				t.ok(st.meter.w >= 120, where .. ": meter pill " .. st.meter.w)
				t.ok(st.text.x + st.text.w <= r.name.x + r.name.w and st.meter.x + st.meter.w <= r.name.x + r.name.w + 0.01, where .. ": inside the left column")
			end
		end
	end
	-- the plain header too: name, bar, next chip and the gold Claim button, every pair 8 px apart on drawn edges
	for _, size in SIZES do
		local info, _, b = bandsFor(size)
		local w = b.contentW - 12
		local r = IndexLook.header(w, info.form, true)
		Spacing.check(t, "Index header @ " .. size.name, {
			{ name = "name", rect = r.name },
			{ name = "bar", rect = r.bar, bleed = K.bleedOf(T.outline.normal, 0) },
			{ name = "next chip", rect = r.next, bleed = K.bleedOf(T.outline.thin, 0) },
			{ name = "Claim button", rect = r.goal :: any, bleed = K.bleed("button") },
		}, 8)
	end
	-- the coordinator's rule: a 720p (and 1080p) PC still shows the header and two full rows of cells on the focus tab
	for _, s in { { 1280, 720 }, { 1199, 655 }, { 1920, 1080 } } do
		local info = L.compute(s[1], s[2], false, nil)
		local shell = K.shell(info.form, info.viewW, info.viewH, info.scale, info.margin)
		local b = K.bands(shell, true, false, 0)
		local cell = PanelModels.indexCell(info.form)
		local head = IndexLook.header(b.contentW, info.form, true, 12)
		local used = 4 + K.slot(head.h, K.bleed("card")).h + K.space("card") + cell.h * 2 + cell.pad
		t.ok(used <= b.contentH, s[1] .. "x" .. s[2] .. ": header with the stamp and two rows (" .. used .. ") in " .. b.contentH)
	end
end)

t.test("book: inside the window, head row clear, tiles fit the scroll width", function()
	for _, size in SIZES do
		local info, shell = bandsFor(size)
		local r = StampLook.book(shell.w, shell.h, info.form, 4, 20)
		local where = "stamp book @ " .. size.name
		t.ok(r.card.x >= 12 and r.card.y >= 12 and r.card.x + r.card.w <= shell.w - 12 and r.card.y + r.card.h <= shell.h - 12, where .. ": card inside the window")
		local btn = K.bleed("button")
		Spacing.check(t, where, {
			{ name = "title", rect = r.title }, { name = "close", rect = r.close, bleed = btn },
			{ name = "sections", rect = r.scroll },
		}, 8)
		t.ok(r.close.w * info.scale >= 44 or r.close.w >= 44, where .. ": close is a touch target")
		local row = r.cols * r.tile + (r.cols - 1) * r.gap
		t.ok(row <= r.scroll.w - 8, where .. ": a row of " .. r.cols .. " tiles fits (" .. row .. " of " .. r.scroll.w .. ")")
		t.ok(r.tile >= 40, where .. ": tiles at least 40 px (" .. r.tile .. ")")
		t.ok(r.gap >= 8 + 2 * T.outline.normal, where .. ": 8 px between drawn tiles")
		t.ok(r.scroll.h >= 120, where .. ": the sections get room (" .. r.scroll.h .. ")")
		t.eq(r.contentH, 4 * r.sectionH)
	end
	t.eq(StampLook.tileState(true, false), "stamped")
	t.eq(StampLook.tileState(false, true), "open")
	t.eq(StampLook.tileState(false, false), "locked")
end)

t.test("moment: popup proportions, never under 300 x 220, a tap guard and a longer first hold", function()
	for _, size in SIZES do
		local info = L.compute(size.w, size.h, size.touch, nil)
		local w, h = StampLook.momentSize(info.viewW, info.viewH, info.form)
		t.ok(w >= 300 and h >= 220 and w <= info.viewW - 24 and h <= info.viewH - 24, size.name .. ": " .. w .. "x" .. h)
	end
	local M = StampLook.MOMENT
	t.ok(M.tapGuard >= 0.6, "a firing thumb cannot skip it")
	t.ok(M.hold >= 2.5 and M.holdFirst > M.hold, "minimum read, the intro reads longer")
	t.ok(M.slamAt + M.slamSeconds < 1, "the stamp lands inside the first second")
end)

t.test("pity meter: hidden where pity is off, counts down honestly, due at the threshold", function()
	local off = StampLook.pity(120, 0)
	t.eq(off.show, false)
	-- early Puffmeadow (bands A and B) has no Legendary pity; band C does
	t.eq(Rolls.pityThreshold(Rarities, RarityTables, "Meadow", 3, "Legendary"), 0)
	t.eq(Rolls.pityThreshold(Rarities, RarityTables, "Meadow", 8, "Legendary"), 0)
	local th = Rolls.pityThreshold(Rarities, RarityTables, "Meadow", 15, "Legendary")
	t.eq(th, RarityTables.pity.Meadow.legendaryEvery)
	local m = StampLook.pity(377, th)
	t.eq(m.show, true); t.eq(m.left, th - 377); t.eq(m.due, false)
	t.near(m.ratio, 377 / th, 1e-9)
	local due = StampLook.pity(th + 5, th)
	t.eq(due.left, 0); t.eq(due.due, true); t.eq(due.ratio, 1)
	t.eq(StampLook.pity(nil, th).left, th, "no counter yet reads as none")
end)

t.test("pity nudges: crossing 50 and 10, and due; nothing on a threshold change or on every tame", function()
	local th = 400
	local function at(c: number): any
		return StampLook.pity(c, th)
	end
	t.eq(StampLook.pityNudge(nil, at(360)), nil, "first reading is silent")
	t.eq(StampLook.pityNudge(at(349), at(350)), "near", "50 left")
	t.eq(StampLook.pityNudge(at(350), at(351)), nil)
	t.eq(StampLook.pityNudge(at(389), at(390)), "near", "10 left")
	t.eq(StampLook.pityNudge(at(399), at(400)), "due")
	t.eq(StampLook.pityNudge(at(400), at(401)), nil, "due once")
	t.eq(StampLook.pityNudge(StampLook.pity(349, 300), at(350)), nil, "another island's threshold is not progress")
	local quiet = 0
	for c = 1, 340 do
		if StampLook.pityNudge(at(c - 1), at(c)) ~= nil then
			quiet += 1
		end
	end
	t.eq(quiet, 0, "no toast for ordinary tames")
end)

t.test("words: every stamp and pity string is in Copy, plain, no emoji; toasts for the server's keys", function()
	for _, key in { "StageStamp", "StageStampBackfill", "StageStampBackfillPoints", "PityNear", "PityDue" } do
		t.ok(Copy.toast(key) ~= nil, key .. " toast")
	end
	for k, v in Copy.stamps do
		t.ok(type(v) == "string" and #v > 0, "stamps." .. k)
		t.ok(not string.find(v, "[\240-\244]"), "stamps." .. k .. " has no emoji")
	end
	for k, v in Copy.pity do
		t.ok(not string.find(v, "[\240-\244]"), "pity." .. k .. " has no emoji")
	end
	t.eq(Copy.render(Copy.stamps.headerLine, { stage = "Clover Steps", have = 2, total = 3 }), "Clover Steps: 2 of 3")
	t.eq(Copy.render(Copy.pity.meter, { n = 23 }), "Legendary in 23 tames")
	t.ok(string.find(fs.readFile("src/Client/UI/StampLook.luau"), "Legendary in", 1, true) == nil, "no words in the pure module")
end)

t.test("analytics: client events parse; server events declared", function()
	local v, f = Analytics.parseClientValue("StampBookOpened", ClientEvents.stampBookOpened(12, "header"))
	t.eq(v, 12); t.eq((f :: any)[1], "header")
	v, f = Analytics.parseClientValue("PityMeterSeen", ClientEvents.pityMeterSeen(23, "Meadow"))
	t.eq(v, 23); t.eq((f :: any)[1], "Meadow")
	t.eq(Analytics.Custom.StampEarned.clientReported, false)
	t.eq(Analytics.Custom.StampsBackfilled.clientReported, false)
	local svc = fs.readFile("src/Server/Analytics/AnalyticsService.luau")
	t.ok(string.find(svc, "N.StageStampEarned", 1, true) ~= nil, "AnalyticsService listens")
end)

t.test("wiring: the stamp only on the island the player is on; book, moment and nudges hooked up; HUD untouched", function()
	local idx = fs.readFile("src/Client/UI/Panels/Index.luau")
	t.ok(string.find(idx, "stage.island ~= g.id", 1, true) ~= nil, "the stamp folds in on the focus island's tab only")
	t.ok(string.find(idx, "stampStrip", 1, true) == nil, "no separate strip band")
	t.ok(string.find(idx, "stampButton(api)", 1, true) ~= nil, "Stamps header button")
	t.ok(string.find(idx, '"stamps", "pity"', 1, true) ~= nil, "the panel re-renders on stamps and pity")
	local ui = fs.readFile("src/Client/UI/UI.client.luau")
	t.ok(string.find(ui, 'key == "StageStamp"', 1, true) ~= nil and string.find(ui, "StampMoment.play(params)", 1, true) ~= nil)
	t.ok(string.find(ui, "StageStamps.start()", 1, true) ~= nil)
	local moment = fs.readFile("src/Client/UI/StampMoment.luau")
	t.ok(string.find(moment, "RewardCard.submit", 1, true) ~= nil, "the stamp is a reward item (16 Dec bundling)")
	t.ok(string.find(fs.readFile("src/Client/UI/RewardCard.luau"), "Present.enqueue", 1, true) ~= nil, "the combined card goes through Present")
	t.ok(string.find(moment, "onboardingRunning()", 1, true) ~= nil, "a toast while onboarding runs (R1)")
	for _, f in { "src/Client/UI/Hud.luau", "src/Client/UI/Layout.luau", "src/Client/UI/StageStrip.luau" } do
		t.ok(string.find(fs.readFile(f), "StageStamps", 1, true) == nil, f .. " has no new HUD piece")
	end
end)

return t.finish()
