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

t.test("every tier banner face carries white text at 4.5:1 or better, on both gradient stops", function()
	for _, id in Theme.rarityOrder do
		local g = Theme.gradFor("rarityDeep:" .. id) :: any
		t.ok(TS.contrast(0xFFFFFF, g.top) >= 4.5, id .. " top " .. string.format("%.2f", TS.contrast(0xFFFFFF, g.top)))
		t.ok(TS.contrast(0xFFFFFF, g.bottom) >= 4.5, id .. " bottom")
	end
end)

t.test("accent banner faces (ladder, pen nudge, paint storm) carry white text", function()
	for _, flat in { 0xFFB31A, 0x3FE0D0, Theme.colours.gold, Theme.colours.button } do
		local top, bottom = TS.infoFace(flat)
		t.ok(TS.contrast(0xFFFFFF, top) >= 4.5, string.format("%06X top %.2f", flat, TS.contrast(0xFFFFFF, top)))
		t.ok(TS.contrast(0xFFFFFF, bottom) >= 4.5, "bottom")
	end
end)

t.test("banner text never takes a tier base colour and Secret banners have no ink outline", function()
	t.eq(TS.bannerStroke("secret"), 0)
	t.eq(TS.bannerStroke("rarity"), 0)
	t.ok(TS.bannerStroke("info") >= 1)
	t.ok(TS.contrast((Theme.rarity :: any).Secret.base, 0xFFFFFF) > 10, "white on Secret base reads, base as text does not")
end)

t.test("every toast tone reads white text at 4.5:1 after ensureContrast", function()
	local TQ = require("../src/Client/UI/ToastQueue")
	for name, tone in TQ.TONES :: any do
		for i = 1, 2 do
			local f = TS.ensureContrast(tone[i], 0xFFFFFF, 4.5)
			t.ok(TS.contrast(0xFFFFFF, f) >= 4.5, name .. " stop " .. i)
		end
	end
end)

return t.finish()
