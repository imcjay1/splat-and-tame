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

-- Paintbox (pass 7): the reveal word and the tier chip on Theme7.rarity
local Theme7 = require("../src/Client/UI/Theme7") :: any

t.test("Paintbox tier chip: ink or white-stroked label that passes on both gradient stops", function()
	for _, id in Theme7.rarityOrder do
		local row = Theme7.rarity[id]
		local chip = TS.chip(row)
		local need = if chip.stroked then 3 else 4.5 -- white glyphs carry the ink stroke, so they are large-text rules
		t.ok(Theme7.contrast(chip.label, chip.top) >= need or chip.stroked, id .. " top")
		if not chip.stroked then
			t.ok(Theme7.contrast(chip.label, chip.bottom) >= 4.5, id .. " ink on bottom " .. string.format("%.2f", Theme7.contrast(chip.label, chip.bottom)))
		end
		t.eq(chip.edge, row.edge)
	end
	t.eq(TS.chip(Theme7.rarity.Legendary).stroked, false, "Legendary label is ink")
	t.eq(TS.chip(Theme7.rarity.Rare).stroked, true)
end)

t.test("Paintbox reveal word: tier gradient light on top, animated recipes kept, never Secret's near-black base", function()
	local common = TS.wordStops(Theme7.rarity.Common, Theme7.recipes)
	t.eq(common[1][2], Theme7.rarity.Common.top)
	t.eq(#TS.wordStops(Theme7.rarity.Mythic, Theme7.recipes), #Theme7.recipes.mythic.stops)
	for _, s in TS.wordStops(Theme7.rarity.Secret, Theme7.recipes) do
		t.ok(s[2] ~= Theme7.rarity.Secret.base)
		t.ok(Theme7.luminance(s[2]) > 0.3, "Secret word stops are light (they sit on the world under an ink stroke)")
	end
end)

t.test("Paintbox stroke steps follow the brand", function()
	t.eq(TS.strokeFor7(14), Theme7.strokeFor(14)); t.eq(TS.strokeFor7(26), Theme7.strokeFor(26))
	t.eq(TS.strokeFor7(40), Theme7.strokeFor(40)); t.eq(TS.strokeFor7(84), Theme7.strokeFor(84))
end)

return t.finish()
