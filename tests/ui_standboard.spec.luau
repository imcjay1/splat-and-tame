--!strict
local t = require("./lib/t")
local SB = require("../src/Client/UI/StandBoard")
local Copy = require("../src/Client/UI/Copy")

t.test("boards are narrower than the stand spacing so neighbours never overlap", function()
	t.ok(SB.FULL.w < SB.SPACING, "full board")
	t.ok(SB.COMPACT.w < SB.SPACING)
	-- a full board beside a compact one still leaves a gap
	t.ok(SB.FULL.w / 2 + SB.COMPACT.w / 2 < SB.SPACING)
	t.ok(SB.COMPACT.h < SB.FULL.h)
	t.ok(SB.MAX_DISTANCE <= 40, "far stands do not show")
end)

t.test("only the nearest stand within range gets the full board", function()
	t.eq(SB.pickFocus({ a = 5, b = 14, c = 23 }), "a")
	t.eq(SB.pickFocus({ a = 12, b = 4 }), "b")
	t.eq(SB.pickFocus({ a = 40, b = 30 }), nil)
	t.eq(SB.pickFocus({}), nil)
end)

t.test("prompt wording: verbs for actions, no empty objects", function()
	t.eq(Copy.prompts.daily.action, "Claim")
	t.eq(Copy.prompts.rebirth.action, "Rebirth")
	t.eq(Copy.prompts.index.action, "Open")
	t.eq(Copy.prompts.stand.action, "Buy")
	t.eq(Copy.prompts.daily.object, "Daily Gift")
	t.eq(Copy.prompts.index.object, "Creature Index")
	for name, p in Copy.prompts do
		t.ok(p.action ~= "", name .. " action")
		if name ~= "unlock" then
			t.ok((p :: any).object ~= "", name .. " object")
		end
	end
	t.eq(Copy.render(Copy.prompts.stand.object, { upgrade = "Fire Rate", level = 3 }), "Fire Rate Lv 3")
	t.eq(Copy.render(Copy.stand.cost, { cost = "40" }), "40 coins")
end)

t.test("the card sits wholly above the stand so the price is never hidden (QA test 2 issue 5)", function()
	for _, h in { 4, 8, 10, 12 } do
		for _, full in { true, false } do
			local centre = SB.centreOffset(h, full)
			local bottom = centre - (if full then SB.FULL.h else SB.COMPACT.h) / 2
			t.ok(bottom >= h / 2 + SB.GAP - 1e-9, "card bottom clears the stand top for height " .. h)
		end
	end
	-- full and compact share the same bottom edge, so switching mode never slides the card into the stand
	local fb = SB.centreOffset(8, true) - SB.FULL.h / 2
	local cb = SB.centreOffset(8, false) - SB.COMPACT.h / 2
	t.near(fb, cb, 1e-9)
end)

t.test("card rows stack without overlap and the price row is the last", function()
	local order = { "name", "level", "stat", "price" }
	local prevEnd = 0
	for _, k in order do
		local row = (SB.ROWS :: any)[k]
		t.ok(row[1] >= prevEnd - 1e-9, k .. " starts below the previous row")
		t.ok(row[2] > 0.1, k .. " tall enough to read")
		prevEnd = row[1] + row[2]
	end
	t.ok(prevEnd <= 0.98, "price row ends inside the card")
end)

t.test("adjacent cards at the stand spacing never overlap", function()
	t.ok(SB.FULL.w < SB.SPACING, "even two full cards (centres one spacing apart) do not overlap")
	t.ok(SB.FULL.w / 2 + SB.COMPACT.w / 2 < SB.SPACING - 1, "focus card beside a compact neighbour leaves a gap")
end)

t.test("QA round 3: boards stay out of the first view (range, compact range, side edges)", function()
	t.ok(SB.MAX_DISTANCE <= 30, "show only within about 30 studs")
	t.ok(SB.COMPACT.w <= 4.4 and SB.COMPACT.h <= 1.15, "compact board is smaller than before (5.4 x 1.4)")
	t.ok(SB.shown(10, true, nil), "the nearest stand shows")
	t.ok(not SB.shown(31, true, 0.5), "nothing past 30 studs")
	t.ok(SB.shown(15, false, 0.5), "a close compact board shows")
	t.ok(not SB.shown(25, false, 0.5), "a far compact board is hidden")
	t.ok(not SB.shown(15, false, 0.03), "a compact board at the left edge is hidden, not clipped")
	t.ok(not SB.shown(15, false, 0.97), "a compact board at the right edge is hidden, not clipped")
	t.ok(not SB.shown(15, false, nil), "off screen")
end)

return t.finish()
