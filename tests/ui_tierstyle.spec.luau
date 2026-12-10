--!strict
local t = require("./lib/t")
local TS = require("../src/Client/UI/TierStyle")
local Theme = require("../src/Client/UI/Theme")

t.test("every tier word clears 4.5:1 against its plate, Secret included", function()
	for _, id in Theme.rarityOrder do
		local row = (Theme.rarity :: any)[id]
		t.ok(TS.worstContrast(row) >= 4.5, id .. " contrast " .. string.format("%.2f", TS.worstContrast(row)))
	end
end)

t.test("Secret's old look (its own dark base on a dark card) really was unreadable", function()
	local row = (Theme.rarity :: any).Secret
	t.ok(TS.contrast(row.base, 0x1B1B2F) < 1.2, "base on the ink card")
	t.ok(TS.contrast(row.text, (TS.plate(row)).top) > 8, "the new text on the plate")
end)

t.test("ink stroke thickens with the glyph size", function()
	t.eq(TS.strokeFor(14), 2)
	t.eq(TS.strokeFor(26), 3)
	t.eq(TS.strokeFor(64), 4)
end)

t.test("animated tiers keep a multi-stop gradient", function()
	t.eq(#TS.textStops((Theme.rarity :: any).Mythic), 3)
	t.eq(#TS.textStops((Theme.rarity :: any).Secret), 4)
	t.eq(#TS.textStops((Theme.rarity :: any).Epic), 2)
end)

return t.finish()
