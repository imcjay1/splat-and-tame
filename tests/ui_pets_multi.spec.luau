--!strict
-- Pass 10 Pets panel (Cameron, 16 Dec): the grid must not jump to the top when a pet is tapped or a state patch lands,
-- and pets can be multi-selected for Release, Fuse, Level up, Equip / Unequip and Lock. Selection logic, protected
-- pets, the plans behind each button, the scroll position kept across a rebuild, and the select bar's layout at
-- phone, iPad and PC sizes (nothing closer than 8 pt, 44 pt targets, clear of the grid).
local fs = require("@lune/fs")
local t = require("./lib/t")
local T = require("../src/Client/UI/Theme7")
local K = require("../src/Client/UI/Kit7")
local L = require("../src/Client/UI/Layout")
local PL = require("../src/Client/UI/PetsUi/PageLayout")
local MS = require("../src/Client/UI/PetsUi/MultiSelect")
local SK = require("../src/Client/UI/PetsUi/ScrollKeep")
local Spacing = require("./lib/spacing")
K.use(T)

------------------------------------------------------------------------ selection logic
t.test("toggle picks and drops one pet; exit clears the selection", function()
	local sel = MS.new()
	t.eq(sel.on, false)
	MS.enter(sel)
	t.eq(MS.toggle(sel, "a"), true); t.eq(MS.toggle(sel, "b"), true)
	t.eq(MS.count(sel), 2)
	t.eq(MS.toggle(sel, "a"), false)
	t.eq(MS.count(sel), 1); t.ok(MS.has(sel, "b")); t.ok(not MS.has(sel, "a"))
	MS.exit(sel)
	t.eq(sel.on, false); t.eq(MS.count(sel), 0)
end)

t.test("select all takes exactly the filtered list; clear empties; prune drops pets that left the pen", function()
	local sel = MS.new()
	MS.enter(sel)
	local filtered = { "a", "b", "c" } -- what the grid shows after Show: Equipped, say; "d" and "e" are filtered out
	MS.selectAll(sel, filtered)
	t.eq(MS.count(sel), 3); t.ok(not MS.has(sel, "d")); t.ok(not MS.has(sel, "e"))
	t.ok(MS.allSelected(sel, filtered)); t.ok(not MS.allSelected(sel, { "a", "d" })); t.ok(not MS.allSelected(sel, {}))
	MS.prune(sel, { a = true, c = true })
	t.eq(MS.count(sel), 2); t.ok(not MS.has(sel, "b"))
	MS.clear(sel)
	t.eq(MS.count(sel), 0); t.eq(sel.on, true, "Clear keeps the mode")
end)

------------------------------------------------------------------------ protected pets
local function card(uid: string, o: any?): any
	local c = { uid = uid, creatureId = "Puff", equipped = false, atCap = false, xpReady = true, upgradeCost = 100 }
	for k, v in o or {} do
		(c :: any)[k] = v
	end
	return c
end

t.test("equipped and favourite pets are excluded from Release and counted", function()
	local fav = MS.favouriteSet({ "f" })
	local plan = MS.releasePlan({ card("a"), card("e", { equipped = true }), card("f"), card("b") }, fav)
	t.eq(#plan.uids, 2); t.eq(plan.uids[1], "a"); t.eq(plan.uids[2], "b")
	t.eq(plan.protectedEquipped, 1); t.eq(plan.protectedFavourite, 1)
	t.eq(MS.protectedReason(card("e", { equipped = true }), fav), "Equipped")
	t.eq(MS.protectedReason(card("f"), fav), "Favourite")
	t.eq(MS.protectedReason(card("a"), fav), nil)
	local none = MS.releasePlan({ card("e", { equipped = true }) }, fav)
	t.eq(#none.uids, 0, "a selection of only protected pets has nothing to release")
end)

t.test("selected cards come back in grid order, not pick order", function()
	local sel = MS.new()
	MS.toggle(sel, "c"); MS.toggle(sel, "a")
	local out = MS.selected(sel, { card("a"), card("b"), card("c") })
	t.eq(#out, 2); t.eq(out[1].uid, "a"); t.eq(out[2].uid, "c")
end)

t.test("level up all: total cost, capped and XP-short pets skipped, stops where the coins run out", function()
	local picked = { card("a"), card("cap", { atCap = true }), card("x", { xpReady = false }), card("b", { upgradeCost = 300 }), card("c") }
	local plan = MS.upgradePlan(picked, 450)
	t.eq(#plan.uids, 2); t.eq(plan.cost, 400); t.eq(plan.skippedCap, 1); t.eq(plan.skippedXp, 1); t.eq(plan.skippedCoins, 1)
	local rich = MS.upgradePlan(picked, 10000)
	t.eq(#rich.uids, 3); t.eq(rich.cost, 500)
	t.eq(#MS.upgradePlan(picked, 0).uids, 0)
end)

t.test("fuse plan: valid only when every pet can fuse; one pool of copies per species; says what is missing", function()
	local rows = {
		{ uid = "a", creatureId = "Puff", action = "Star", need = 3, have = 5, coins = 50 },
		{ uid = "b", creatureId = "Puff", action = "Star", need = 3, have = 5, coins = 50 }, -- the pool has 2 left: short
		{ uid = "c", creatureId = "Fox", action = "Shiny", need = 2, have = 2, coins = 80 },
		{ uid = "d", creatureId = "Owl", action = nil, need = 0, have = 0, coins = 0 }, -- fully fused already
	}
	local plan = MS.fusePlan(rows, 1000)
	t.eq(plan.n, 2); t.eq(plan.total, 4); t.eq(plan.valid, false)
	t.eq(plan.short.copies, 1); t.eq(plan.short.nothing, 1); t.eq(plan.short.coins, 0)
	t.eq(#plan.groups.Star, 1); t.eq(#plan.groups.Shiny, 1); t.eq(plan.doneCoins, 130)
	local ok = MS.fusePlan({ rows[1], rows[3] }, 1000)
	t.eq(ok.valid, true); t.eq(ok.n, 2)
	local poor = MS.fusePlan({ rows[1], rows[3] }, 60)
	t.eq(poor.n, 1); t.eq(poor.short.coins, 1); t.eq(poor.valid, false)
	t.eq(MS.fusePlan({}, 100).valid, false)
end)

t.test("equip plan: free slots limit Equip; Unequip counts the ones out", function()
	local picked = { card("a"), card("b"), card("c", { equipped = true }) }
	local plan = MS.equipPlan(picked, 1)
	t.eq(plan.equip, 1); t.eq(plan.unequip, 1)
	t.eq(MS.equipPlan(picked, 0).equip, 0)
	t.eq(MS.equipPlan(picked, 9).equip, 2)
end)

------------------------------------------------------------------------ scroll kept
-- The panel rebuilds the grid on a selection or a state patch: a fresh frame starts at the top, ScrollKeep puts the
-- position back. `Frame` models that: rebuild() = a new frame at 0, then apply.
local function vec2(x: number, y: number): any
	return { X = x, Y = y }
end
local function rebuild(state: any, contentH: number, viewH: number): any
	local frame = { CanvasPosition = vec2(0, 0) } -- what Roblox gives a new ScrollingFrame
	SK.apply(state, frame, contentH, viewH, vec2)
	return frame
end

t.test("selecting a pet or a pets state patch never changes the grid's scroll position", function()
	local state = SK.new()
	local frame = rebuild(state, 2000, 300)
	t.eq(frame.CanvasPosition.Y, 0)
	-- the player scrolls
	frame.CanvasPosition = vec2(0, 640)
	SK.note(state, 640)
	for _ = 1, 5 do
		-- tap a pet (selection changes, body rebuilt), then a pets / copies / coins patch lands (body rebuilt again)
		frame = rebuild(state, 2000, 300)
		t.eq(frame.CanvasPosition.Y, 640, "after selecting a pet")
		frame = rebuild(state, 2000, 300)
		t.eq(frame.CanvasPosition.Y, 640, "after a state patch")
	end
	t.eq(state.y, 640, "applying never overwrites what the player chose")
end)

t.test("the kept position is clamped when the grid shrinks (a release), and a fresh open starts at the top", function()
	local state = SK.new()
	SK.note(state, 900)
	local frame = rebuild(state, 1000, 300) -- only 700 of travel left
	t.eq(frame.CanvasPosition.Y, 700)
	frame = rebuild(state, 200, 300) -- everything fits
	t.eq(frame.CanvasPosition.Y, 0)
	SK.reset(state)
	t.eq(rebuild(state, 2000, 300).CanvasPosition.Y, 0)
	SK.note(state, -5); SK.note(state, 0 / 0)
	t.eq(state.y, 0, "negative and NaN scrolls are ignored")
end)

t.test("Pets.luau routes the grid and the phone detail column through ScrollKeep and never resets CanvasPosition itself", function()
	local src = fs.readFile("src/Client/UI/Panels/Pets.luau")
	t.ok(string.find(src, "ScrollKeep.apply(session.gridScroll", 1, true) ~= nil, "grid scroll restored")
	t.ok(string.find(src, "ScrollKeep.note(session.gridScroll", 1, true) ~= nil, "grid scroll remembered")
	t.ok(string.find(src, "ScrollKeep.apply(session.detailScroll", 1, true) ~= nil, "detail scroll restored")
	-- the only direct CanvasPosition write is the Fusion Forge's deliberate jump to the Upgrade card
	local writes = 0
	for _ in string.gmatch(src, "%.CanvasPosition%s*=") do
		writes += 1
	end
	t.eq(writes, 1, "one deliberate write (focusUpgrade)")
end)

------------------------------------------------------------------------ the select bar's layout
local DEVICES = {
	{ name = "iPhone 14 landscape 844x390", w = 844, h = 390, touch = true },
	{ name = "iPhone SE landscape 667x375", w = 667, h = 375, touch = true },
	{ name = "iPhone 14 portrait 390x844", w = 390, h = 844, touch = true },
	{ name = "iPad 1366x1024", w = 1366, h = 1024, touch = true },
	{ name = "iPad 1180x820", w = 1180, h = 820, touch = true },
	{ name = "PC 1280x720", w = 1280, h = 720, touch = false },
	{ name = "PC 1920x1080", w = 1920, h = 1080, touch = false },
}
local INSET = { top = 58, left = 0, bottom = 0, right = 0 }

local function bodyFor(v: any): (number, number, any)
	local info = L.compute(v.w, v.h, v.touch, INSET)
	local s = K.shell(info.form, info.viewW, info.viewH, info.scale, info.margin, nil, false, nil, true)
	local b = K.bands(s, false, false, 0)
	return b.contentW, b.contentH, info
end

local function walk(where: string, node: any)
	local kids = node.children or {}
	local items = {}
	for _, k in kids do
		local line = k.line or PL.LINE[k.kind] or 0
		table.insert(items, { name = k.name, rect = k.rect, bleed = K.bleedOf(line, 0), group = if k.kind == "card" then "card" elseif k.kind == "text" then "text" else nil })
	end
	if #items > 1 then
		Spacing.check(t, where .. " / " .. node.name, items, 8, { card = 12, text = 4 })
	end
	for _, k in kids do
		walk(where, k)
	end
end

t.test("select mode: nothing closer than 8 pt and nothing outside the page, at phone, iPad and PC sizes", function()
	for _, v in DEVICES do
		for _, pets in { 0, 3, 11, 40 } do
			local w, h, info = bodyFor(v)
			local p = PL.page(w, h, info.form, info.minTouch, pets + 2, 3, T.edge.button, T.edge.card, true)
			t.ok(p.bar ~= nil, v.name .. ": the bar exists in select mode")
			local tree = PL.tree(p, T.edge.button, T.edge.card, pets)
			walk(string.format("%s, %d pets", v.name, pets), tree)
			local bad = PL.violations(tree, PL.GAP)
			t.eq(#bad, 0, string.format("%s, %d pets: %s", v.name, pets, table.concat(bad, "; ")))
		end
	end
end)

t.test("the bar clears the grid, the strip and the detail column, stays inside the body, and its targets are 44 pt", function()
	for _, v in DEVICES do
		local w, h, info = bodyFor(v)
		local p = PL.page(w, h, info.form, info.minTouch, 14, 3, T.edge.button, T.edge.card, true)
		local B = p.bar :: any
		local barTop = B.rect.y
		local function bottomOf(r: any): number
			return r.y + r.h
		end
		t.ok(bottomOf(p.gridCol) + 8 <= barTop, v.name .. ": the grid column ends above the bar")
		t.ok(bottomOf(p.detailCol) + 8 <= barTop, v.name .. ": the detail column ends above the bar")
		t.ok(B.rect.y + B.rect.h + T.edge.button <= h + T.edge.button and B.rect.x >= 0 and B.rect.x + B.rect.w <= w, v.name .. ": the bar is inside the body")
		local buttons = { B.done, B.all, B.clear }
		for _, a in B.actions do
			table.insert(buttons, a)
		end
		t.eq(#B.actions, 6)
		for i, r in buttons do
			t.ok(r.h + T.edge.button >= 44, string.format("%s: button %d is %d pt tall with its edge", v.name, i, r.h + T.edge.button))
			t.ok(r.w >= PL.BAR_MIN_W, string.format("%s: button %d is %d pt wide", v.name, i, r.w))
		end
		local d = p.detail
		t.ok(d.lock.w >= 44 and d.lock.h + T.edge.button >= 44, v.name .. ": the favourite toggle is a 44 pt target")
	end
end)

t.test("without select mode the page is the old page: no bar, the grid keeps its height", function()
	for _, v in DEVICES do
		local w, h, info = bodyFor(v)
		local plain = PL.page(w, h, info.form, info.minTouch, 14, 3, T.edge.button, T.edge.card)
		local sel = PL.page(w, h, info.form, info.minTouch, 14, 3, T.edge.button, T.edge.card, true)
		t.eq(plain.bar, nil)
		t.ok(sel.gridCol.h < plain.gridCol.h or sel.detailCol.h < plain.detailCol.h, v.name .. ": the bar takes its room from above")
	end
end)

return t.finish()
