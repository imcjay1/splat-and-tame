--!strict
local t = require("./lib/t")
local MeterMath = require("../src/Client/Blaster/MeterMath")
local GoldMath = require("../src/Client/Blaster/GoldMath")
local VfxMath = require("../src/Client/Blaster/VfxMath")

---------------------------------------------------------------- meter placement (QA test 2 fix)
t.test("meter margin grows with height and stays clamped", function()
	t.near(MeterMath.margin(0), 0.5, 1e-9)
	t.ok(MeterMath.margin(13) > MeterMath.margin(1))
	t.near(MeterMath.margin(100), 2.2, 1e-9)
end)

t.test("meter sits above the bounding box top for tiny and 13-stud creatures", function()
	-- tiny: 1.2 studs tall, root at its middle (0.6), box centred on it
	local tiny = MeterMath.worldOffsetY(0.6, 1.2, 0.6)
	t.ok(tiny > 0.6, "above the top")
	-- big: 13 studs tall, root near the feet (y 0), box centre at 6.5
	local big = MeterMath.worldOffsetY(6.5, 13, 0)
	t.ok(big > 13, "above the 13-stud top")
	t.near(big, 13 + MeterMath.margin(13), 1e-9)
end)

t.test("meter size grows for big creatures within bounds", function()
	local w1 = MeterMath.pixelSize(1)
	local w2 = MeterMath.pixelSize(13)
	local w3 = MeterMath.pixelSize(500)
	t.eq(w1, 77)
	t.ok(w2 > w1)
	t.eq(w3, 140)
end)

---------------------------------------------------------------- gold flock
t.test("gold tint multiplies towards warm and keeps texture detail", function()
	local r, g, b = GoldMath.tint(1, 1, 1, 1)
	t.near(r, 1, 1e-9); t.near(g, 0.86, 1e-9); t.near(b, 0.42, 1e-9)
	local r0, g0, b0 = GoldMath.tint(0.5, 0.5, 0.5, 0)
	t.near(r0, 0.5, 1e-9); t.near(g0, 0.5, 1e-9); t.near(b0, 0.5, 1e-9)
	local rh, gh, bh = GoldMath.tint(1, 1, 1, 0.5)
	t.ok(gh < 1 and gh > 0.86 and bh < 1 and bh > 0.42)
	t.ok(r > b and g > b, "reads warm")
end)

t.test("gold highlights go to the nearest, capped", function()
	local cands = {}
	for i = 1, 20 do
		table.insert(cands, { id = "c" .. i, dist = 50 - i })
	end
	local picked = GoldMath.pickHighlights(cands, GoldMath.MAX_HIGHLIGHTS)
	local n = 0
	for _ in picked do n += 1 end
	t.eq(n, GoldMath.MAX_HIGHLIGHTS)
	t.ok(picked.c20 and not picked.c1)
end)

t.test("sky weight eases in and out over the fade time", function()
	local w = 0
	for _ = 1, 6 do
		w = GoldMath.stepWeight(w, 1, 0.2, 1.2)
	end
	t.near(w, 1, 1e-9)
	t.near(GoldMath.sine(0), 0, 1e-9); t.near(GoldMath.sine(0.5), 0.5, 1e-9); t.near(GoldMath.sine(1), 1, 1e-9)
	w = GoldMath.stepWeight(1, 0, 0.6, 1.2)
	t.near(w, 0.5, 1e-9)
end)

t.test("sparkle rate scales with height and drops in low effects", function()
	t.ok(GoldMath.sparkleRate(13, false) <= 20)
	t.ok(GoldMath.sparkleRate(1, false) >= 6)
	t.ok(GoldMath.sparkleRate(5, true) < GoldMath.sparkleRate(5, false))
end)

return t.finish()
