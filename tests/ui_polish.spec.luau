--!strict
local t = require("./lib/t")
local Theme = require("../src/Client/UI/Theme")
local Assets = require("../src/Client/UI/Assets")
local IconShapes = require("../src/Client/UI/IconShapes")

t.test("fitSize shrinks long text to one line and never leaves the range", function()
	t.eq(Theme.fitSize("Hi", 400, 10, 16), 16)
	local long = Theme.fitSize("Golden Flock in 12:34", 200, 10, 16, "heavy")
	t.ok(long >= 10 and long <= 16, "in range")
	t.ok(long * 0.62 * 21 <= 200, "fits the width")
	t.eq(Theme.fitSize("Golden Flock in 12:34", 20, 10, 16), 10)
	t.eq(Theme.fitSize("", 0, 10, 16), 10)
end)

t.test("every atlas glyph has an intentional shape fallback", function()
	for _, name in Assets.glyphNames do
		t.ok(IconShapes.get(name) ~= nil, "no shape for " .. name)
	end
	for _, key in { "coin", "coin_stack", "chest_daily", "chest_daily_open", "clover", "chest" } do
		t.ok(IconShapes.get(key) ~= nil, "no shape for " .. key)
	end
end)

t.test("shape parts stay inside the unit square", function()
	for name, parts in IconShapes.shapes do
		t.ok(#parts >= 1, name .. " is empty")
		for _, p in parts do
			t.ok(p.x - p.w / 2 >= -0.1 and p.x + p.w / 2 <= 1.1 and p.y - p.h / 2 >= -0.1 and p.y + p.h / 2 <= 1.1, name .. " part leaves the box")
		end
	end
end)

t.test("full-colour art is flagged so it is never tinted", function()
	for _, k in { "coin", "coin_stack", "chest_daily", "chest_daily_open", "shop_VIP", "shop_DoubleCoins" } do
		t.eq((Assets.images[k] :: any).colour, true)
	end
	t.eq((Assets.get("index") :: any).colour, nil)
end)

t.test("shop key falls back to the glyph until art exists", function()
	t.eq(Assets.shopKey("VIP"), "crown")
end)

return t.finish()
