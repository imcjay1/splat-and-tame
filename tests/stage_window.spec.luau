--!strict
-- The working parts a player keeps loaded: their own few stages, never all 80 (22 Dec, the iPhone 13 load).
local t = require("./lib/t")
local W = require("../src/Shared/Logic/StageWindow")

t.test("a new player gets the first stages and the island's summit", function()
	t.eq(table.concat(W.orders(1, 80), ","), "1,2,3,20")
end)

t.test("it moves with the player, over an island's edge too, and never past the last stage", function()
	t.eq(table.concat(W.orders(12, 80), ","), "11,12,13,14,20")
	t.eq(table.concat(W.orders(20, 80), ","), "19,20,21,22")
	t.eq(table.concat(W.orders(21, 80), ","), "20,21,22,23,40")
	t.eq(table.concat(W.orders(80, 80), ","), "79,80")
	for h = 1, 80 do
		local o = W.orders(h, 80)
		t.ok(#o <= 5 and table.find(o, h) ~= nil and (h == 80 or table.find(o, h + 1) ~= nil), "stage " .. h)
	end
end)

return t.finish()
