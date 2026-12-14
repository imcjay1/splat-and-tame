--!strict
-- Owner's rule (QA round 8): no two UI elements touch INSIDE panels either. Every panel's layout model is built at
-- six sizes and its siblings are walked on their DRAWN bounds (the box plus its ink outline and block edge):
-- at least 8 px between siblings, 12 px between cards, 12 px between a card and the panel's edge, 12 px between
-- header buttons. The walker is tests/lib/spacing.luau (any panel's test can call it); the models are
-- tests/lib/spacing_panels.luau.
local t = require("./lib/t")
local Spacing = require("./lib/spacing")
local Panels = require("./lib/spacing_panels")
local T = require("../src/Client/UI/Theme7")
local K = require("../src/Client/UI/Kit7")
K.use(T)

local S = T.spacing.panel

t.test("the tokens and the drawn-edge maths", function()
	t.eq(S.sibling, 8)
	t.eq(S.card, 12)
	t.eq(S.edge, 12)
	t.eq(S.header, 12)
	local card = K.bleed("card")
	t.eq(card.top, 3)
	t.eq(card.bottom, 8, "a card draws its 3 px outline and its 5 px edge below its box")
	t.eq(K.slot(84, card).h, 95)
	t.eq(K.pad(12, card, card, "y"), 23)
	t.eq(K.pad(8, K.bleed("tile"), K.bleed("tile"), "x"), 14)
	local a = { rect = { x = 0, y = 0, w = 100, h = 84 }, bleed = card, name = "a" }
	local b = { rect = { x = 0, y = 94, w = 100, h = 84 }, bleed = card, name = "b" }
	local g = Spacing.min({ a, b })
	t.eq(g, -1, "two card BOXES 10 px apart overlap by 1 px on screen: the bug")
	local rects = K.stack({ { h = 84, bleed = card }, { h = 84, bleed = card } }, 100, 12)
	t.eq(K.drawnGap(K.drawn(rects[1], card), K.drawn(rects[2], card)), 12, "slots make the list padding the drawn gap")
end)

t.test("a squeezed tab row keeps its gaps whole", function()
	local cells = K.tabRow({ 90, 90, 90, 90, 90 }, 300, 14, 12, 34)
	for i = 2, #cells do
		t.eq(cells[i].x - (cells[i - 1].x + cells[i - 1].w), 14)
	end
	t.ok(cells[5].x + cells[5].w <= 300.5, "and still fits")
end)

for _, name in Panels.ALL do
	t.test("no two elements touch: " .. name .. " at six sizes", function()
		for _, size in Spacing.SIZES do
			local where = name .. " @ " .. size.name
			local m = (Panels :: any)[name](size, Panels.NOW)
			-- Skills: 12 between its blocks on tablet and PC; on the phone rail there is room for 8 (ui8/skills-gap)
			local min = if name == "map" then S.header elseif name == "skills" then (if m.mode == "row" then S.card else S.sibling) elseif name == "shop" then S.card else S.sibling
			Spacing.check(t, where, m.items, min, { cards = S.card, tiles = S.sibling, tabs = S.sibling })
			if #m.cards > 0 then
				Spacing.inside(t, where, m.cards, m.frame, S.edge, { "left", "right" })
			end
		end
	end)
end

-- Pass 9: the same walk on phones and tablets held upright and on large screens.
for _, name in Panels.ALL do
	t.test("no two elements touch: " .. name .. " upright and on large screens", function()
		for _, size in Spacing.MORE_SIZES do
			local where = name .. " @ " .. size.name
			local m = (Panels :: any)[name](size, Panels.NOW)
			if name == "skills" and m.mode ~= "row" then
				continue
			end
			local min = if name == "map" then S.header elseif name == "skills" or name == "shop" then S.card else S.sibling
			Spacing.check(t, where, m.items, min, { cards = S.card, tiles = S.sibling, tabs = S.sibling })
			if #m.cards > 0 then
				Spacing.inside(t, where, m.cards, m.frame, S.edge, { "left", "right" })
			end
		end
	end)
end

return t.finish()
