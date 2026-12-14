--!strict
-- Polish pass 8, screens A (docs/ui_polish8.md): Quests cards (A5), the Index collection header and cells, the gate
-- moment's stage; plus QA ui7d round 4: one announcement per unlock for the session (M2), hero text upper case, and
-- the phone gate tiles that cut their labels (M5).
local fs = require("@lune/fs")
local t = require("./lib/t")
local T = require("../src/Client/UI/Theme7")
local K = require("../src/Client/UI/Kit7")
local L = require("../src/Client/UI/Layout")
local QuestModel = require("../src/Client/UI/QuestModel")
local IndexLook = require("../src/Client/UI/IndexLook")
local GateMoment = require("../src/Client/UI/GateMoment")
local UA = require("../src/Client/UI/UnlockAnnounceModel")
K.use(T)

local SCREENS = { { 844, 390, true }, { 667, 375, true }, { 932, 430, true }, { 1024, 768, true }, { 1280, 720, false }, { 1920, 1080, false } }

type Rect = { x: number, y: number, w: number, h: number }
local function overlap(a: Rect, b: Rect): boolean
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end
local function inside(r: Rect, w: number, h: number): boolean
	return r.x >= 0 and r.y >= 0 and r.x + r.w <= w + 0.01 and r.y + r.h <= h + 0.01
end

local function eachBody(fn: (string, number, any) -> ())
	for _, s in SCREENS do
		local info = L.compute(s[1], s[2], s[3], nil)
		local shell = K.shell(info.form, info.viewW, info.viewH, info.scale, info.margin)
		fn(s[1] .. "x" .. s[2], K.bands(shell, true, false, 0).contentW - 8, info)
	end
end

------------------------------------------------------------------------ Quests
t.test("quest card (A5): nothing wider than 45 percent, bar at most 320, Claim at most 200, nothing touches", function()
	eachBody(function(name: string, w: number, info: any)
		local r = QuestModel.cardRects(w, info.form, info.minTouch)
		local want = ({ phone = 84, tablet = 92, desktop = 100 } :: any)[info.form]
		t.eq(r.h, want, name .. " row card height")
		for key, rect in { tile = r.tile, title = r.title, bar = r.bar, reward = r.reward, claim = r.claim } :: any do
			t.ok(inside(rect, w, r.h), name .. ": " .. key .. " inside the card")
			t.ok(rect.w <= w * 0.45 + 0.01, name .. ": " .. key .. " is " .. rect.w .. " of " .. w)
		end
		t.ok(r.bar.w <= 320 and r.claim.w <= 200, name .. ": bar and Claim caps")
		t.ok(r.tile.w == ({ phone = 48, tablet = 56, desktop = 64 } :: any)[info.form], name .. ": icon tile size")
		for _, pair in { { r.tile, r.title }, { r.tile, r.bar }, { r.title, r.bar }, { r.title, r.reward }, { r.bar, r.reward }, { r.bar, r.claim }, { r.title, r.claim } } do
			t.ok(not overlap(pair[1], pair[2]), name .. ": no overlap")
		end
		t.ok(r.reward.x - (r.bar.x + r.bar.w) >= 12, name .. ": the reward column stands clear of the bar")
		t.ok(r.claim.h * info.scale >= 35.5, name .. ": Claim is a touch target")
	end)
end)

local function row(id: string, ratio: number, done: boolean, expired: boolean?): any
	return { id = id, ratio = ratio, done = done, expired = expired == true, coins = 25, bonus = nil }
end

t.test("quest order: claimables first, then closest to done, expired last; one Claim breathes", function()
	local rows = { row("a", 0.2, false), row("b", 1, true), row("c", 0.7, false), row("d", 0.1, false, true), row("e", 1, true) }
	local out = QuestModel.sorted(rows)
	local ids = {}
	for _, r in out do
		table.insert(ids, r.id)
	end
	t.eq(table.concat(ids, ","), "b,e,c,a,d")
	t.eq(QuestModel.heroClaim(out), "b", "exactly one breathes: the first claimable")
	t.eq(QuestModel.heroClaim({ row("x", 0.5, false) }), nil)
	t.eq(rows[1].id, "a", "the server's list is not reordered in place")
end)

t.test("quest reward is icon plus number, never words; the bonus is a second pair", function()
	local fmt = function(n: number): string
		return tostring(n)
	end
	local r = row("a", 1, true)
	local p = QuestModel.rewardParts(r, fmt, "{minutes}m")
	t.eq(#p, 1); t.eq(p[1].icon, "coin"); t.eq(p[1].text, "25")
	r.bonus = { kind = "LuckBoost", minutes = 15 }
	p = QuestModel.rewardParts(r, fmt, "{minutes}m")
	t.eq(#p, 2); t.eq(p[2].icon, "stat_luck"); t.eq(p[2].text, "15m")
	r.bonus = { kind = "PetXp", amount = 40 }
	t.eq(QuestModel.rewardParts(r, fmt, "{minutes}m")[2].text, "40")
	for _, part in p do
		t.ok(string.find(string.lower(part.text), "coin", 1, true) == nil, "no word 'coins'")
	end
end)

t.test("quest tile wash and locked tab labels name what opens them", function()
	t.eq(QuestModel.wash(T.accent.gold.base, 0.25), 0xFFF2C9, "coin gold at 25 percent (A5 gives #FFF1C4)")
	t.eq(QuestModel.wash(0xFFFFFF, 0.25), 0xFFFFFF)
	t.eq(QuestModel.tabLabel("Rush", true, { stage = 6, lock = "Stage" }, "Stage {n}", "Lv {n}"), "Rush, Stage 6")
	t.eq(QuestModel.tabLabel("Weekly", true, { level = 5, lock = "Level" }, "Stage {n}", "Lv {n}"), "Weekly, Lv 5")
	t.eq(QuestModel.tabLabel("Rush", false, { stage = 6, lock = "Stage" }, "Stage {n}", "Lv {n}"), "Rush", "an open tab keeps its name")
	t.eq(QuestModel.tabLabel("Rush", true, nil, "Stage {n}", "Lv {n}"), "Rush")
	local unlocks = require("../src/Shared/Config/Unlocks") :: any
	for _, f in unlocks do
		if f.id == "RushQuests" or f.id == "WeeklyQuests" then
			t.ok(QuestModel.tabLabel("X", true, f, "Stage {n}", "Lv {n}") ~= "X", f.id .. " has a requirement to name")
		end
	end
	local src = fs.readFile("src/Client/UI/Panels/Quests.luau")
	t.ok(string.find(src, "QuestModel.tabLabel(", 1, true) ~= nil, "the panel uses it")
	t.ok(string.find(src, "QuestModel.sorted(", 1, true) ~= nil and string.find(src, "QuestModel.heroClaim(", 1, true) ~= nil)
	t.ok(string.find(src, "stroke = T7.outline.thin", 1, true) ~= nil, "bars and tiles inside a card take the 2 px line (A3)")
end)

------------------------------------------------------------------------ Index
t.test("Index cell: undiscovered is a silhouette, not a padlock; the padlock is for unopened islands only", function()
	local open = IndexLook.cell(false, true, nil, "?")
	t.eq(open.padlock, false); t.eq(open.silhouette, true); t.eq(open.band, "paperEdge"); t.eq(open.chip, "?")
	local closed = IndexLook.cell(false, false, nil)
	t.eq(closed.padlock, true)
	local found = IndexLook.cell(true, true, "x3")
	t.eq(found.padlock, false); t.eq(found.silhouette, false); t.eq(found.band, "rarity"); t.eq(found.chip, "x3")
	t.eq(IndexLook.islandOpen({ Meadow = true }, "Meadow"), true)
	t.eq(IndexLook.islandOpen({ Meadow = true }, "Candy"), false)
	t.eq(IndexLook.islandOpen({ Meadow = true }, nil), true, "Mythic and Secret belong to no island")
	t.eq(IndexLook.islandOpen(nil, "Candy"), true, "no snapshot yet: never a grid of padlocks")
	-- a Puffmeadow grid with the island open shows no padlocks
	local n = 0
	for _ = 1, 23 do
		if IndexLook.cell(false, IndexLook.islandOpen({ Meadow = true }, "Meadow"), nil).padlock then
			n += 1
		end
	end
	t.eq(n, 0)
	t.ok(T.rarity.Legendary.frame > T.rarity.Common.frame, "found frames still differ by rarity (greyscale cue)")
	-- QA ui8 #12: the bands were the block edge's own colour and vanished into it. Never the edge colour below.
	for _, id in T.rarityOrder do
		local r = T.rarity[id]
		local fill = IndexLook.bandFill(true, r, T.colours.paperEdge)
		t.ok(fill ~= r.edge, id .. ": band is not the edge colour under it")
		t.eq(fill, r.base, id)
	end
	t.eq(IndexLook.bandFill(false, T.rarity.Epic, T.colours.paperEdge), T.colours.paperEdge, "unknown: paperEdge")
	t.ok(IndexLook.BAND == 6 and IndexLook.BAND_LINE == 2, "6 px band with a 2 px ink line")
	local idx = fs.readFile("src/Client/UI/Panels/Index.luau")
	t.ok(string.find(idx, "band(b.face, rl.edge", 1, true) == nil and string.find(idx, "IndexLook.bandFill(true, rl", 1, true) ~= nil, "found cells use bandFill")
	local copy = fs.readFile("src/Client/UI/Copy.luau")
	t.ok(string.find(copy, 'indexFindNext = "Find {n}"', 1, true) ~= nil and string.find(copy, 'indexUnknownChip = "?"', 1, true) ~= nil, "Index words live in Copy")
	t.ok(string.find(fs.readFile("src/Client/UI/IndexLook.luau"), '"Find', 1, true) == nil, "and not in the pure module")
end)

t.test("Index header: one band above the grid, bar at most 280, chips clear, nothing over 45 percent", function()
	eachBody(function(name: string, w: number, info: any)
		for _, hasGoal in { true, false } do
			local r = IndexLook.header(w, info.form, hasGoal)
			local list: { any } = { r.name, r.bar, r.next }
			if r.goal then
				table.insert(list, r.goal)
			end
			for i, a in list do
				t.ok(inside(a, w, r.h), name .. ": rect " .. i .. " inside")
				t.ok(a.w <= w * 0.45 + 0.01, name .. ": rect " .. i .. " under 45 percent")
				for j = i + 1, #list do
					if not (i == 1 and j == 2) then
						t.ok(not overlap(a, list[j]), name .. ": rects " .. i .. " and " .. j .. " apart")
					end
				end
			end
			t.ok(r.bar.w <= 280, name .. ": bar " .. r.bar.w)
			t.ok(r.name.y + r.name.h <= r.bar.y, name .. ": the name sits over the bar")
			t.ok(r.h <= 76, name .. ": the header leaves room for the grid")
		end
	end)
	t.eq(IndexLook.nextMilestone({ { done = true, need = 3 }, { done = false, need = 6 } }).need, 6)
	t.eq(IndexLook.nextMilestone({ { done = true, need = 3 } }), nil)
	local fmt = function(n: number): string
		return tostring(n)
	end
	t.eq(IndexLook.rewardPart("Coins", {}, 380, fmt, "{minutes}m").text, "380")
	t.eq(IndexLook.rewardPart("LuckBoost", { minutes = 15 }, 0, fmt, "{minutes}m").icon, "stat_luck")
end)

------------------------------------------------------------------------ gate moment
t.test("gate moment: sub-line 12 px under the title, equal reward tiles, the card fits the screen", function()
	for _, s in SCREENS do
		local info = L.compute(s[1], s[2], s[3], nil)
		local lay = GateMoment.stageLayout(info.form, info.viewW)
		local name = s[1] .. "x" .. s[2]
		t.eq(lay.sub.y - (lay.title.y + lay.title.h), 12, name .. ": title to sub-line")
		t.ok(lay.tiles.y >= lay.sub.y + lay.sub.h + 10, name .. ": tiles below the sub-line")
		t.eq(lay.cardH, lay.tiles.y + lay.tiles.h + lay.pad, name .. ": no empty band under the tiles")
		t.eq(lay.tiles.h, if info.form == "phone" then 64 else 72, name)
		t.eq(lay.tileIcon, if info.form == "phone" then 44 else 52, name)
		t.ok(lay.cardW <= info.viewW - 24, name .. ": card inside the screen")
		t.ok(lay.cardH + 52 + 24 <= info.viewH, name .. ": card and pips fit the height")
		-- QA ui7d M5: three tiles on a phone leave room for "New pet slot" or "Paint Power" at the label size
		local w = GateMoment.tileWidth(lay.cardW, lay.pad, 3)
		local cols = GateMoment.tileColumns(w, lay.tileIcon)
		t.ok(cols.textW >= 120, name .. ": tile text column " .. cols.textW)
		t.ok(3 * w + 16 <= lay.cardW - 2 * lay.pad, name .. ": three tiles fit across")
	end
	t.eq(GateMoment.STAGE.scrim, 0.45)
	local sb = fs.readFile("src/Client/UI/StageBanner.luau")
	t.ok(string.find(sb, "local dimTarget = 1 - GateMoment.STAGE.scrim", 1, true) ~= nil, "the scrim")
	-- QA ui7d: no scrim on screen. It now sits on the ScreenGui itself under Root (not inside the UIScaled Root) and
	-- its final value is written outright after the fade
	t.ok(string.find(sb, 'Size = UDim2.fromScale(1, 1), ZIndex = 0, BorderSizePixel = 0,\n\t}, g)', 1, true) ~= nil, "scrim parented to the ScreenGui")
	t.ok(string.find(sb, "dim.BackgroundTransparency = dimTarget", 1, true) ~= nil, "scrim value pinned")
	t.ok(string.find(sb, 'IgnoreGuiInset = true, DisplayOrder = 27', 1, true) ~= nil, "same ScreenGui as the card, inset ignored")
	t.ok(string.find(sb, "SplatGateBlur", 1, true) ~= nil, "the world blur")
	t.ok(string.find(sb, "RayClip", 1, true) ~= nil, "rays inside the card")
	t.ok(string.find(sb, 'type = "bodyL", colour = C7.white', 1, true) ~= nil, "the sub-line in bodyL, white (stroked)")
	t.ok(string.find(sb, "TextTruncate = Enum.TextTruncate.AtEnd", 1, true) == nil, "no tile label ends in dots")
end)

------------------------------------------------------------------------ hero case
t.test("hero text is always upper case (Luckiest Guy lowercase reads as mixed case)", function()
	t.eq(K.heroCase("Pets", "hero"), "PETS")
	t.eq(K.heroCase("Away earnings", "hero"), "AWAY EARNINGS")
	t.eq(K.heroCase("+1.9K", "hero"), "+1.9K")
	t.eq(K.heroCase("Pets", "display"), "Pets", "other faces keep their case")
	t.eq(K.heroCase("15m", "hero", true), "15m", "a unit can keep its case")
	t.eq(T.typeFont("hero"), "hero"); t.eq(T.typeFont("mega"), "hero")
	local kit = fs.readFile("src/Client/UI/UiKit.luau")
	t.ok(string.find(kit, "Kit7.heroCase(props.text", 1, true) ~= nil, "Ui.text upper-cases the hero face")
	t.ok(string.find(kit, 'if fontToken == "hero" and not props.keepCase then', 1, true) ~= nil, "and text written later")
end)

------------------------------------------------------------------------ one announcement per unlock
-- Replays a card run (DevHooks `unlock Meadow_12`, QA ui7d M2) through the same rules the runtime wires: every unlock
-- raises its padlock toast path (Locks), its FeatureUnlocked card path (Retention > UnlockCards), and, for the ones a
-- gate collected, the gate beat (StageBanner); intro features also have the onboarding card (Director), and away
-- earnings has its side notice (Retention). Cards queue, so later ones show seconds after their toast would.
t.test("a card run announces every feature exactly once", function()
	local reg = UA.new()
	local count: { [string]: number } = {}
	local function said(id: string)
		count[id] = (count[id] or 0) + 1
	end
	-- features: has a card? an intro? collected by a gate beat?
	local run = {
		{ id = "PenSpace", card = true }, { id = "Rebirth", card = true }, { id = "DailyGift", card = true },
		{ id = "TravelMap", card = true }, { id = "Fusion", card = true }, { id = "MakeGold", card = true },
		{ id = "PetUpgrade", intro = true }, { id = "Quests", intro = true, gate = true }, { id = "OfflineEarnings", card = true, gate = true, side = true },
		{ id = "StandPaint", gate = true }, { id = "Leaderboard" }, -- no card: its toast is its one announcement
	}
	local weak: { { id: string, at: number } } = {}
	local now = 0
	for i, f in run do
		now = i * 0.1
		-- StageBanner: a gate's collection window claims first when it took the unlock
		if f.gate and UA.claimStrong(reg, f.id, "beat", now) then
			said(f.id)
		end
		-- Locks: features with their own card or intro never toast; the rest ask and wait
		if not (f.card or f.intro) then
			table.insert(weak, { id = f.id, at = now })
		end
		-- Retention side notice for away earnings
		if f.side then
			table.insert(weak, { id = f.id, at = now })
		end
	end
	-- pet slot grants (QA ui8 #21): the server's PetSlotGained lands between the cards, the same slot more than once
	for _, at in { 0.3, 3.4, 4.9 } do
		table.insert(weak, { id = UA.slotKey(1), at = at })
	end
	table.insert(weak, { id = UA.slotKey(2), at = 6.4 })
	-- the cards come out of the queue one by one, 1.5 s apart, long after the toasts asked
	local cardAt = 2
	for _, f in run do
		if f.card then
			cardAt += 1.5
			if UA.claimStrong(reg, f.id, "card", cardAt) then
				said(f.id)
			end
		end
		if f.intro and UA.claimStrong(reg, f.id, "intro", cardAt) then
			said(f.id)
		end
	end
	-- toasts retry until they go or are refused
	for _, w in weak do
		local clock = w.at
		for _ = 1, 10 do
			local v, left = UA.claimWeak(reg, w.id, "toast", w.at, clock)
			if v == "go" then
				said(w.id)
				break
			elseif v == "skip" then
				break
			end
			clock += left + 0.02
		end
	end
	for _, f in run do
		t.eq(count[f.id], 1, f.id .. " announced once")
	end
	t.eq(count["PetSlot:1"], 1, "pet slot 1 announced once")
	t.eq(count["PetSlot:2"], 1, "pet slot 2 announced once")
	t.eq(UA.owner(reg, "Quests"), "beat", "the gate beat owns what it showed")
	t.eq(UA.owner(reg, "Leaderboard"), "toast")
	t.eq(UA.owner(reg, "OfflineEarnings"), "beat", "no away-earnings card or side notice after the beat")
end)

t.test("a toast that asked first still yields to a card inside the hold", function()
	local reg = UA.new(2.5)
	local v = UA.claimWeak(reg, "X", "toast", 0, 0)
	t.eq(v, "wait")
	t.eq(UA.claimStrong(reg, "X", "card", 1.0), true)
	t.eq((UA.claimWeak(reg, "X", "toast", 0, 2.6)), "skip")
	t.eq(UA.claimStrong(reg, "X", "card", 9), false, "a second card for it is refused")
end)

t.test("every unlock announcement path goes through UnlockAnnounce", function()
	local locks = fs.readFile("src/Client/UI/Locks.luau")
	local a = string.find(locks, "Announce.weak(featureId", 1, true)
	local b = string.find(locks, 'Toasts.showText("Unlocked:"', 1, true)
	t.ok(a ~= nil and b ~= nil and a < b, "Locks' unlocked toast is inside Announce.weak")
	t.ok(string.find(locks, "UC.hasAnnouncer(featureId)", 1, true) ~= nil, "a feature with a card never toasts")
	local uc = fs.readFile("src/Client/Onboarding/UnlockCards.luau")
	t.ok(string.find(uc, 'if not UnlockCards.claim(featureId, "card") then', 1, true) ~= nil, "unlock cards claim")
	t.ok(string.find(fs.readFile("src/Client/Onboarding/Director.luau"), 'UnlockCards.claim(feature, "intro")', 1, true) ~= nil, "intro cards claim")
	t.ok(string.find(fs.readFile("src/Client/UI/StageBanner.luau"), 'Announce.strong(featureId, "beat")', 1, true) ~= nil, "gate beats claim")
	local ret = fs.readFile("src/Client/Retention/Retention.client.luau")
	local c = string.find(ret, 'Announce.weak("OfflineEarnings"', 1, true)
	local d = string.find(ret, 'key = "offlineOn"', 1, true)
	t.ok(c ~= nil and d ~= nil and c < d, "the away-earnings side notice is that unlock's toast")
	local ui = fs.readFile("src/Client/UI/UI.client.luau")
	local e = string.find(ui, "UnlockAnnounceModel.slotKey(n)", 1, true)
	local f = string.find(ui, 'UnlockAnnounce.weak(key, "toast"', 1, true)
	t.ok(e ~= nil and f ~= nil and e < f, "pet slot toasts go through the registry, keyed by slot")
	-- nothing else renders "<feature> unlocked"
	local function walk(dir: string, out: { string })
		for _, name in fs.readDir(dir) do
			local path = dir .. "/" .. name
			if fs.isDir(path) then
				walk(path, out)
			elseif string.sub(name, -5) == ".luau" then
				table.insert(out, path)
			end
		end
	end
	local files: { string } = {}
	walk("src/Client", files)
	for _, path in files do
		local src = fs.readFile(path)
		if string.find(src, "Copy.locks.unlocked", 1, true) or string.find(src, "unlockedSide", 1, true) then
			t.ok(path == "src/Client/UI/Locks.luau" or path == "src/Client/Retention/RetentionCopy.luau", "unlock wording only in Locks: " .. path)
		end
	end
end)

return t.finish()
