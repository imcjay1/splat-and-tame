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

return t.finish()
