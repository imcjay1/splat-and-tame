--!strict
local t = require("./lib/t")
local PenFootprint = require("../src/Server/Creatures/PenFootprint")

t.test("small creatures keep their size", function()
	t.eq(PenFootprint.factor(3, 2, 7), 1)
	t.eq(PenFootprint.factor(7, 7, 7), 1, "exactly at the cap is untouched")
end)

t.test("secret whale (20 x 14) shrinks so its longest side is 7", function()
	local f = PenFootprint.factor(20, 14, PenFootprint.MAX_EXTENT)
	t.near(f, 0.35, 1e-9)
	t.near(20 * f, 7, 1e-9)
	t.ok(14 * f <= 7)
end)

t.test("either axis can be the longest, and degenerate sizes are safe", function()
	t.near(PenFootprint.factor(5, 14, 7), 0.5, 1e-9)
	t.eq(PenFootprint.factor(0, 0, 7), 1)
end)

t.test("aura strength is a quarter", function()
	t.near(PenFootprint.AURA_STRENGTH, 0.25, 1e-9)
end)

return t.finish()
