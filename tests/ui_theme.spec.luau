--!strict
local t = require("./lib/t")
local Theme = require("../src/Client/UI/Theme")
local Assets = require("../src/Client/UI/Assets")
local Rarities = require("../src/Shared/Config/Rarities")
local Copy = require("../src/Client/UI/Copy")

t.test("rarity base colours equal Config.Rarities", function()
	local n = 0
	for _, r in Rarities.list or Rarities do
		if type(r) == "table" and r.id then
			n += 1
			local th = (Theme.rarity :: any)[r.id]
			t.ok(th ~= nil, r.id .. " missing")
			t.eq(th.base, r.colour, r.id)
		end
	end
	t.eq(n, 7)
end)

t.test("every rarity has the full gradient set and Secret text avoids base", function()
	for _, id in Theme.rarityOrder do
		local r = (Theme.rarity :: any)[id]
		for _, k in { "base", "top", "bottom", "glow", "text" } do
			t.ok(type(r[k]) == "number", id .. "." .. k)
		end
	end
	t.ok(Theme.rarityText("Secret") ~= Theme.rarity.Secret.base)
	t.eq(Theme.rarityText("Epic"), 0xD49BFF)
	t.eq(Theme.rarityText("nope"), Theme.colours.text)
end)

t.test("gradient tokens match the spec table", function()
	t.eq(Theme.grad.good.top, 0x86EE92)
	t.eq(Theme.grad.gold.shadow, 0xC27A00)
	t.eq(Theme.grad.pink.bottom, 0xF266AE)
	for _, k in { "button", "good", "gold", "coin", "bad", "warn", "buttonAlt", "pink", "neutral", "disabled", "flock", "surface", "card" } do
		local g = (Theme.grad :: any)[k]
		t.ok(g and g.top and g.bottom and g.shadow, k)
	end
end)

t.test("gradFor resolves keys, rarity and deep rarity", function()
	t.eq((Theme.gradFor("good") :: any).top, 0x86EE92)
	t.eq((Theme.gradFor("rarity:Epic") :: any).top, 0xD9A3FF)
	local deep = Theme.gradFor("rarityDeep:Epic") :: any
	t.ok(deep.top < 0xD9A3FF)
	t.eq(Theme.gradFor("nonsense"), nil)
end)

t.test("type scale per form with the readable floor", function()
	t.eq(Theme.type("display", "phone"), 40)
	t.eq(Theme.type("display", "tablet"), 44)
	t.eq(Theme.type("display", "desktop"), 46)
	t.eq(Theme.type("micro", "phone", 1), 12)
	-- at scale 0.7 the 11 px floor is 16 design px
	t.eq(Theme.type("micro", "phone", 0.7), 16)
	t.eq(Theme.type("title", "phone", 0.7), 28)
	t.eq(Theme.typeFont("hero"), "display")
	t.eq(Theme.typeFont("bodyL"), "bodyBold")
end)

t.test("text stroke by size and darken", function()
	t.eq(Theme.textStroke(16), 2)
	t.eq(Theme.textStroke(18), 2)
	t.eq(Theme.textStroke(19), 3)
	t.eq(Theme.textStroke(32), 3)
	t.eq(Theme.textStroke(33), 4)
	t.eq(Theme.textStroke(40, Theme.colours.inkText), 0)
	t.eq(Theme.darken(0xFFFFFF, 1), 0)
	t.eq(Theme.darken(0x808080, 0), 0x808080)
	t.eq(Theme.textOn(Theme.colours.gold), Theme.colours.inkText)
	t.eq(Theme.textOn(Theme.colours.button), Theme.colours.white)
end)

t.test("radii, strokes and elevation", function()
	t.eq(Theme.radius.xl, 26)
	t.eq(Theme.stroke.heavy, 5)
	t.eq(Theme.elevation[2].shadowY, 5)
	t.eq(Theme.elevation[3].soft, true)
	t.eq(Theme.elevation[1].press, 2)
end)

t.test("assets: every glyph has an atlas cell, aliases share entries, empty ids are not real", function()
	t.eq(#Assets.glyphNames, 32)
	local idx = Assets.images.index :: any
	t.eq(idx.rect[1], 0)
	local note = Assets.images.note :: any
	t.eq(note.rect[1], 7 * 128)
	t.eq(note.rect[2], 3 * 128)
	t.eq(Assets.images.clover, Assets.images.luck)
	t.eq(Assets.images.arrowRight, Assets.images.arrow_right)
	for _, k in { "index", "daily", "shop", "settings", "rebirth", "pod", "island", "clock", "coin", "clover", "crown", "pen", "paint", "robux", "chest", "check", "close", "lock", "arrowRight" } do
		t.ok(Assets.get(k) ~= nil, k)
		t.eq(Assets.has(k), true, k) -- every image is uploaded (11 Dec): atlas glyphs take the atlas id
	end
	t.eq(Assets.isReal("rbxassetid://0"), false)
	t.eq(Assets.isReal("rbxassetid://123"), true)
	local cell = Assets.cell(Assets.confetti, 6)
	t.eq(cell[1], 64)
	t.eq(cell[2], 64)
end)

t.test("copy: overhaul strings exist, no emojis, Rebirth never says Pen space resets", function()
	t.eq(Copy.panels.bestValue, "BEST VALUE")
	t.eq(Copy.panels.dailyClaimDay, "Claim day {day}")
	t.eq(Copy.panels.rebirthKeep[1], "Creatures and pets")
	t.eq(#Copy.panels.rebirthLose, 2)
	for _, s in Copy.panels.rebirthLose do
		t.ok(not string.find(string.lower(s), "pen"), s)
	end
	t.eq(Copy.celebrate.rebirth, "REBIRTH")
	t.eq(Copy.hud.incomeShort, "+{rate}/s")
	for _, s in Copy.all() do
		t.ok(not string.find(s, "[\128-\255]"), "non-ASCII in: " .. s)
		t.ok(not string.find(string.lower(s), "bot"), "bot wording: " .. s)
	end
end)

return t.finish()
