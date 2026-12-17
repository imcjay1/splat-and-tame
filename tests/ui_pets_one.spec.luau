--!strict
-- The one-page Pets panel (owner request 14 Dec 2026): no tabs, team strip on top, grid left, detail right, the
-- upgrade actions in the detail column, an 8 pt grid with nothing closer than 8 pt and cards 12 pt apart.
local fs = require("@lune/fs")
local t = require("./lib/t")
local T = require("../src/Client/UI/Theme7")
local K = require("../src/Client/UI/Kit7")
local L = require("../src/Client/UI/Layout")
local PL = require("../src/Client/UI/PetsUi/PageLayout")
local Spacing = require("./lib/spacing") -- the shared drawn-edge walker (Kit7.drawn / drawnGap): one rule for every panel
K.use(T)

-- Walks the page's rect tree with the shared walker: every group of siblings as Spacing items (bleed = the outline
-- drawn outside the rect; the rects already hold their block edges), 8 pt apart, cards 12, two lines of copy 4.
-- Containment (a child inside its parent or its scroller's content) comes from PageLayout.violations.
local function walk(where: string, node: any)
	local kids = node.children or {}
	local items = {}
	for _, k in kids do
		local line = k.line or PL.LINE[k.kind] or 0
		table.insert(items, { name = k.name, rect = k.rect, bleed = K.bleedOf(line, 0),
			group = if k.kind == "card" then "card" elseif k.kind == "text" then "text" else nil })
	end
	if #items > 1 then
		Spacing.check(t, where .. " / " .. node.name, items, 8, { card = 12, text = 4 })
	end
	for _, k in kids do
		walk(where, k)
	end
end

local DEVICES = {
	{ name = "phone landscape", w = 844, h = 390, touch = true },
	{ name = "iPhone SE landscape", w = 667, h = 375, touch = true },
	{ name = "phone portrait", w = 390, h = 844, touch = true },
	{ name = "tablet landscape", w = 1180, h = 820, touch = true },
	{ name = "desktop 720p", w = 1280, h = 720, touch = false },
	{ name = "Studio viewport 1199 x 655", w = 1199, h = 655, touch = false }, -- QA ui8's real window
	{ name = "desktop 1080p", w = 1920, h = 1080, touch = false },
}
local INSET = { top = 58, left = 0, bottom = 0, right = 0 }

-- the body the LARGE shell (Pets has module.large) gives a panel with no tabs and no side column, and the device's
-- form and touch size
local function bodyFor(v: any): (number, number, any)
	local info = L.compute(v.w, v.h, v.touch, INSET)
	local s = K.shell(info.form, info.viewW, info.viewH, info.scale, info.margin, nil, false, nil, true)
	local b = K.bands(s, false, false, 0)
	return b.contentW, b.contentH, info
end

local function pageFor(v: any, pets: number, slots: number): (any, number, number, any)
	local w, h, info = bodyFor(v)
	return PL.page(w, h, info.form, info.minTouch, pets + 2, slots, T.edge.button, T.edge.card), w, h, info
end

t.test("no two sibling cards, buttons, chips or text blocks closer than 8 pt, at every size", function()
	for _, v in DEVICES do
		for _, pets in { 0, 3, 11, 40 } do
			for _, slots in { 1, 3, 5 } do
				local p = pageFor(v, pets, slots)
				local tree = PL.tree(p, T.edge.button, T.edge.card, pets)
				walk(string.format("%s, %d pets, %d slots", v.name, pets, slots), tree)
				local bad = PL.violations(tree, PL.GAP) -- the same drawn rule, plus containment
				t.eq(#bad, 0, string.format("%s, %d pets, %d slots: %s", v.name, pets, slots, table.concat(bad, "; ")))
			end
		end
	end
end)

-- a node for a drawn-edge check (PageLayout.drawnGap): its rect and the outline drawn outside it
local function nd(rect: any, kind: string, line: number?): any
	return { name = kind, kind = kind, rect = rect, line = line }
end

t.test("drawn edges: tiles at least 8 pt apart, cards 12; Get more pets is the first tile; the ladder is in order", function()
	for _, v in DEVICES do
		local p, w, h = pageFor(v, 11, 4)
		local g = p.grid
		-- the thickest rarity frame (5) on both tiles still leaves 8 pt of drawn gap
		t.ok(PL.drawnGap(nd(PL.cell(g, 1), "tile"), nd(PL.cell(g, 2), "tile")) >= 8, v.name .. ": tiles side by side")
		t.ok(PL.drawnGap(nd(PL.cell(g, 1), "tile"), nd(PL.cell(g, g.cols + 1), "tile")) >= 8, v.name .. ": tiles row to row")
		t.ok(PL.cell(g, 1).y == g.pad and PL.cell(g, 1).x == g.pad, v.name .. ": Get more pets is the first cell, top left")
		local steps = if p.upgrade then p.upgrade.steps else (p.detail.ladder :: any).steps
		t.eq(#steps, 3, v.name .. ": three steps")
		t.ok(steps[1].x < steps[2].x and steps[2].x < steps[3].x, v.name .. ": a ladder, left to right")
		if p.upgrade then
			t.ok(p.upgrade.links[1].w > 0 and p.upgrade.links[2].w > 0, v.name .. ": the steps are joined")
			t.ok(p.upgrade.button.w <= 320, v.name .. ": the progress button is never a runaway bar")
		end
		t.ok(PL.drawnGap(nd(p.grid.well, "card"), nd(p.detailCol, "card")) >= 12, v.name .. ": grid well and detail card")
		if p.upgradeCol then
			t.ok(PL.drawnGap(nd(p.detailCol, "card"), nd(p.upgradeCol, "card")) >= 12, v.name .. ": detail and upgrade cards")
		end
		t.ok(PL.drawnGap(nd(p.strip.rect, "card"), nd(p.gridCol, "card")) >= 12 and PL.drawnGap(nd(p.strip.rect, "card"), nd(p.detailCol, "card")) >= 12, v.name .. ": strip apart")
		for _, c in p.chips do
			t.ok(PL.drawnGap(nd(c, "button"), nd(p.grid.well, "card")) >= 8, v.name .. ": Sort and Show clear of the grid well")
		end
		local right = if p.upgradeCol then p.upgradeCol.x + p.upgradeCol.w else p.detailCol.x + p.detailCol.w
		t.ok(right <= w and p.detailCol.y + p.detailCol.h <= h and p.gridCol.y + p.gridCol.h <= h, v.name .. ": inside")
	end
end)

t.test("no truncation: the name has the card's width; the step's result line and the Substitutes line have room", function()
	for _, v in DEVICES do
		local p, _w, _h, info = pageFor(v, 11, 4)
		local d = p.detail
		-- "Glimmerhorn" (11 letters) at the heading size: about 0.6 em a letter
		local headingPx = T.type("heading", info.form)
		t.ok(d.name.w >= math.floor(11 * headingPx * 0.6) or d.compact, string.format("%s: the name line is %d wide", v.name, d.name.w))
		t.ok(d.name.h >= headingPx or d.compact, v.name .. ": the name line is a heading tall")
		t.ok(d.level.h >= T.type("label", info.form), v.name .. ": the level line")
		local u = p.upgrade
		if u then
			t.ok(u.switchLabel.h >= 2 * T.type("label", info.form), v.name .. ": two lines for Use other ... copies, 3 for 1")
			t.ok(u.result.h >= T.type("label", info.form), v.name .. ": the result line")
		end
	end
end)

t.test("everything at once: PC and tablet get three columns that never scroll; phones see Equip, Level up and the ladder", function()
	for _, v in DEVICES do
		local p, _w, _h, info = pageFor(v, 11, 4)
		local d = p.detail
		if v.w <= v.h then
			t.eq(p.mode, "stacked", v.name)
		elseif info.form == "phone" then
			t.eq(p.mode, "phone", v.name)
			t.ok(d.compact and d.ladder ~= nil, v.name .. ": the compact card with the ladder strip")
			t.ok(d.art.w >= 60 and d.art.w <= 64, v.name .. ": a 64 pt class render")
			t.ok(d.name.y < d.art.y + d.art.h and d.rarity.y < d.art.y + d.art.h and d.power.y == d.rarity.y, v.name .. ": name, rarity and power beside the render")
			local ladderBottom = (d.ladder :: any).button.y + (d.ladder :: any).button.h + 6
			t.ok(ladderBottom <= p.detailCol.h and d.first <= p.detailCol.h,
				string.format("%s: Equip, Level up and the ladder strip on the first screen (%d of %d)", v.name, ladderBottom, p.detailCol.h))
			-- QA pass 9: Equip, Level up and the fuse button in one row; Release (the rarest action) under the fold, so the
			-- ladder's step title and line are on the first screen too
			local lb = (d.ladder :: any).button
			t.ok(d.equip.y == d.levelUp.y and d.levelUp.y == lb.y, v.name .. ": the three actions in one row")
			local ex = d.extra :: any
			t.ok(ex.result.y + ex.result.h <= d.first and d.first <= p.detailCol.h, v.name .. ": the step title and line on the first screen")
			-- the strip heads the grid column only, so the detail column has the full height
			t.ok(p.strip.rect.w <= p.gridCol.w and p.detailCol.y == 0, v.name)
			-- QA ui8: Sort and Show left the strip for one filter button, so the team slots are touch targets
			t.eq(#p.strip.chips, 0, v.name .. ": no chips in the strip")
			t.ok(p.filter ~= nil and (p.filter :: any).w >= 48 and (p.filter :: any).h >= 48, v.name .. ": one 48 pt filter button")
			t.ok((p.filter :: any).x >= p.strip.rect.w and (p.filter :: any).y < p.gridCol.y, v.name .. ": beside the strip, at the top of the grid column")
			for _, n in { 1, 2, 3, 4, 5 } do
				local q = pageFor(v, 11, n)
				t.ok(q.strip.slotSize >= PL.MIN_SLOT_PHONE, string.format("%s: %d team slots of %d pt", v.name, n, q.strip.slotSize))
			end
		else
			t.eq(p.mode, "three", v.name)
			local total = p.gridCol.w + p.detailCol.w + (p.upgradeCol :: any).w
			t.ok(math.abs(p.gridCol.w / total - 0.44) < 0.02 and math.abs(p.detailCol.w / total - 0.28) < 0.02, v.name .. ": 44 / 28 / 28")
			t.ok(d.h + T.edge.card <= p.detailCol.h, string.format("%s: the detail card fits its column (%d of %d)", v.name, d.h + T.edge.card, p.detailCol.h))
			t.ok((p.upgrade :: any).h + T.edge.card <= (p.upgradeCol :: any).h,
				string.format("%s: the ladder card fits its column (%d of %d)", v.name, (p.upgrade :: any).h + T.edge.card, (p.upgradeCol :: any).h))
			t.ok(d.equip.h + T.edge.button >= PL.buttonH("large", info.form), v.name .. ": Equip is a large button (A4)")
			t.ok(d.release.w < d.levelUp.w and d.levelUp.w < d.equip.w, v.name .. ": Equip largest, Release smallest")
			t.eq(#p.chips, 2, v.name .. ": Sort and Show above the grid")
			t.ok(p.grid.well.h >= p.grid.cellH, v.name .. ": a full row of tiles")
		end
		t.ok(d.equip.h >= info.minTouch and d.levelUp.h >= info.minTouch and d.release.h >= info.minTouch, v.name .. ": touch sizes")
		t.ok(p.grid.cellW * info.scale >= 48, v.name .. ": a tile is a touch target")
	end
	-- the large window: about 80 x 80 percent on PC, the normal one 70 x 72
	local info = L.compute(1280, 720, false, INSET)
	local big = K.shell(info.form, info.viewW, info.viewH, info.scale, info.margin, nil, false, nil, true)
	local normal = K.shell(info.form, info.viewW, info.viewH, info.scale, info.margin)
	t.ok(big.w / info.viewW >= 0.78 and big.h / info.viewH >= 0.78, "PC large window about 80 x 80 percent")
	t.ok(normal.w < big.w and normal.h < big.h)
	t.ok(string.find(fs.readFile("src/Client/UI/Panels/Pets.luau"), "large = true", 1, true) ~= nil, "Pets asks for the large window")
end)

t.test("pet tiles: every badge inside the tile; the action badge picks the most valuable action", function()
	for _, size in { { 84, 99 }, { 100, 117 }, { 140, 162 } } do
		local tile = PL.tile(size[1], size[2], 5)
		for _, k in { "level", "tick", "art", "look", "stars", "name", "badge", "pill" } do
			local rr = (tile :: any)[k]
			t.ok(rr.x >= 0 and rr.y >= 0 and rr.x + rr.w <= size[1] and rr.y + rr.h <= size[2] - 5, size[1] .. ": " .. k .. " inside")
		end
		t.ok(PL.gapBetween(tile.level, tile.tick) >= 4, "level chip and tick apart")
		t.ok(PL.gapBetween(tile.stars, tile.name) >= 4 and PL.gapBetween(tile.art, tile.stars) >= 4, "rows apart")
	end
	t.eq(PL.badge(true, true, true), "fuse")
	t.eq(PL.badge(true, true, false), "star")
	t.eq(PL.badge(true, false, false), "level_up")
	t.eq(PL.badge(false, false, false), nil)
	local Icons7 = require("../src/Shared/Ui/Icons7") :: any
	for _, k in { "fuse", "star", "level_up", "lock", "check", "shiny", "golden", "plus", "egg", "pets", "coin" } do
		t.ok(string.find(Icons7.get(k), "^rbxassetid://%d+$") ~= nil, k .. " is ui7 art")
	end
end)

t.test("the panel is one page: no tabs, the same server calls, Eggs through the shop", function()
	local src = fs.readFile("src/Client/UI/Panels/Pets.luau")
	t.ok(string.find(src, "tabs = function", 1, true) == nil, "no tabs")
	t.ok(string.find(src, "fixed = true", 1, true) ~= nil, "one fixed page")
	t.ok(string.find(src, "PageLayout.page(", 1, true) ~= nil)
	t.ok(string.find(src, 'api.open("shop", { tab = 3 })', 1, true) ~= nil, "Get more pets opens Shop > Eggs")
	local up = fs.readFile("src/Client/UI/PetsUi/UpgradeSection.luau")
	t.ok(string.find(up, "FuseCeremony.play(", 1, true) ~= nil, "fuse goes through the ceremony (FusePet)")
	t.ok(string.find(up, "FuseModel.ladder(", 1, true) ~= nil and string.find(up, "FuseModel.pickStep(", 1, true) ~= nil, "a ladder with a chosen step")
	t.ok(string.find(up, "Ui.toggle(", 1, true) ~= nil and string.find(up, "session.substitute", 1, true) ~= nil, "substitutes switch")
	t.ok(string.find(up, "Locks.text(", 1, true) ~= nil, "a locked tile names its gate")
	local dc = fs.readFile("src/Client/UI/PetsUi/DetailCard.luau")
	t.ok(string.find(dc, "PetsNet.equip(", 1, true) ~= nil and string.find(dc, "PetsNet.upgrade(", 1, true) ~= nil
		and string.find(dc, '"ReleaseCreature"', 1, true) ~= nil, "equip, level and release calls kept")
	t.ok(string.find(dc, "EquipGate.verdict(", 1, true) ~= nil, "honest 0-slot Equip")
	t.ok(string.find(dc, "notice(", 1, true) ~= nil, "refusals through Panels.notice")
	-- no outlined (white, stroked) text on paper in the new modules
	for _, f in { "src/Client/UI/Panels/Pets.luau", "src/Client/UI/PetsUi/UpgradeSection.luau" } do
		local s = fs.readFile(f)
		t.ok(string.find(s, "C.white", 1, true) == nil and string.find(s, "Theme.colours", 1, true) == nil, f .. ": ink on paper")
	end
end)

t.test("the fuse ladder: steps done, open, later or locked, and which one the card shows", function()
	local function act(action: string, possible: boolean, reason: string?, ready: boolean): any
		return { action = action, featureId = ({ Star = "Fusion", Shiny = "MakeShiny", Gold = "MakeGold" } :: any)[action], possible = possible, reason = reason, ready = ready }
	end
	local FM = require("../src/Client/UI/PetsUi/FuseModel")
	local none = function(_: string): boolean
		return false
	end
	-- a fresh pet: star open, shiny open, gold later (needs Shiny)
	local a1 = { act("Star", true, nil, false), act("Shiny", true, nil, true), act("Gold", false, "NeedShiny", false) }
	local s1 = FM.ladder(a1 :: any, none)
	t.eq(s1[1].state, "open"); t.eq(s1[2].state, "open"); t.eq(s1[3].state, "later")
	t.eq(FM.pickStep(s1, a1 :: any, nil), "Shiny", "the ready step first")
	t.eq(FM.pickStep(s1, a1 :: any, "Star"), "Star", "the player's pick while it is open")
	t.eq(FM.pickStep(s1, a1 :: any, "Gold"), "Gold", "a later step can be picked to see what it needs")
	local a4 = { act("Star", false, "MaxStars", false), act("Shiny", true, nil, false), act("Gold", false, "NeedShiny", false) }
	t.eq(FM.pickStep(FM.ladder(a4 :: any, none), a4 :: any, "Star"), "Shiny", "a done pick falls back")
	-- 5 stars and Gold: everything done
	local a2 = { act("Star", false, "MaxStars", false), act("Shiny", false, "AlreadyGold", false), act("Gold", false, "AlreadyGold", false) }
	local s2 = FM.ladder(a2 :: any, none)
	t.ok(s2[1].state == "done" and s2[2].state == "done" and s2[3].state == "done")
	t.eq(FM.pickStep(s2, a2 :: any, nil), nil)
	-- Make Gold behind its gate: locked, and named when it is all that is left
	local s3 = FM.ladder(a2 :: any, function(f: string): boolean
		return f == "MakeGold"
	end)
	t.eq(s3[3].state, "locked")
	t.eq(FM.pickStep(s3, a2 :: any, nil), "Gold")
end)

return t.finish()
