--!strict
local t = require("./lib/t")
local AmbientModel = require("../src/Client/Ambient/AmbientModel")

local function seeded(seed: number): () -> number
	local s = seed
	return function()
		s = (s * 1103515245 + 12345) % 2147483648
		return s / 2147483648
	end
end

local boxes = {
	{ id = "Meadow", cx = 0, cy = 0, cz = 0, hx = 50, hy = 20, hz = 50 },
	{ id = "Candy", cx = 150, cy = 0, cz = 0, hx = 50, hy = 20, hz = 50 },
}

t.test("island detection uses the expanded box and falls back to Home", function()
	t.eq(AmbientModel.islandAt(10, 5, 10, boxes, 40), "Meadow")
	t.eq(AmbientModel.islandAt(70, 5, 0, boxes, 40), "Meadow", "inside the padding, nearer Meadow")
	t.eq(AmbientModel.islandAt(100, 5, 0, boxes, 40), "Candy", "overlap: nearest centre wins")
	t.eq(AmbientModel.islandAt(0, 500, 0, boxes, 40), "Home", "far above")
	t.eq(AmbientModel.islandAt(-500, 0, 0, boxes, 40), "Home")
	t.eq(AmbientModel.islandAt(0, 0, 0, {}, 40), "Home")
end)

t.test("island rates follow the spec table per device", function()
	t.eq(AmbientModel.islandRates("Home", "phone", false).pollen, 4)
	t.eq(AmbientModel.islandRates("Home", "desktop", false).pollen, 8)
	local m = AmbientModel.islandRates("Meadow", "tablet", false)
	t.near(m.petal1 + m.petal2 + m.petal3, 10, 1e-9)
	t.eq(m.pollen, 6)
	local c = AmbientModel.islandRates("Candy", "desktop", false)
	t.near(c.sprinkle1 + c.sprinkle2 + c.sprinkle3 + c.sprinkle4, 22, 1e-9)
	t.eq(c.twinkle, 4)
	local cr = AmbientModel.islandRates("Crystal", "phone", false)
	t.eq(cr.snow, 14); t.eq(cr.glint, 2)
	t.eq(AmbientModel.islandRates("Storm", "phone", false).rain, 60)
	t.eq(AmbientModel.islandRates("Storm", "desktop", false).rain, 160)
end)

t.test("lowEffects scales by 0.4 and caps rain at 25", function()
	t.near(AmbientModel.islandRates("Home", "desktop", true).pollen, 3.2, 1e-9)
	t.eq(AmbientModel.islandRates("Storm", "desktop", true).rain, 25)
	t.near(AmbientModel.islandRates("Storm", "phone", true).rain, 24, 1e-9)
end)

t.test("crossfade takes 2 s and blends rates", function()
	local w: { [string]: number } = { Home = 1 }
	for _ = 1, 10 do
		AmbientModel.stepWeights(w, "Storm", 0.1, 2.0)
	end
	t.near(w.Storm, 0.5, 1e-9); t.near(w.Home, 0.5, 1e-9)
	local r = AmbientModel.blend(w, "phone", false)
	t.near(r.rain, 30, 1e-9); t.near(r.pollen, 2, 1e-9)
	for _ = 1, 10 do
		AmbientModel.stepWeights(w, "Storm", 0.1, 2.0)
	end
	t.eq(w.Storm, 1); t.eq(w.Home, 0)
end)

t.test("ambient budget clamps live particles and never scales up", function()
	local all = AmbientModel.islandRates("Crystal", "phone", false)
	local fit = AmbientModel.fitBudget(all, 70)
	local live = 0
	for k, v in fit do
		live += v * (AmbientModel.Life :: any)[k]
	end
	t.ok(live <= 70 + 1e-6, "within the phone ambient budget")
	local small = AmbientModel.islandRates("Home", "phone", false)
	local same = AmbientModel.fitBudget(small, 70)
	t.eq(same.pollen, 4)
	-- every island on every device fits its budget once clamped
	local budgets = { phone = 70, tablet = 120, desktop = 200 }
	for _, form in { "phone", "tablet", "desktop" } do
		for _, isl in { "Home", "Meadow", "Candy", "Crystal", "Storm" } do
			local f = AmbientModel.fitBudget(AmbientModel.islandRates(isl, form, false), budgets[form])
			local l = 0
			for k, v in f do
				l += v * (AmbientModel.Life :: any)[k]
			end
			t.ok(l <= budgets[form] + 1e-6, isl .. " " .. form)
		end
	end
end)

t.test("coin glints speed up with income and slow in low effects", function()
	t.near(AmbientModel.coinGlintInterval(0, false), 2.5, 1e-9)
	t.ok(AmbientModel.coinGlintInterval(1e6, false) < AmbientModel.coinGlintInterval(10, false))
	t.ok(AmbientModel.coinGlintInterval(1e12, false) >= 0.5)
	t.ok(AmbientModel.coinGlintInterval(100, true) > AmbientModel.coinGlintInterval(100, false))
	t.eq(AmbientModel.coinGlintCount(true), 1)
	t.ok(AmbientModel.penSparkleRate("phone", true) >= 1)
	t.ok(AmbientModel.penSparkleRate("desktop", false) > AmbientModel.penSparkleRate("phone", false))
end)

t.test("lightning interval is 6 to 14 s and strikes are at least 4 s apart", function()
	local rng = seeded(3)
	for _ = 1, 200 do
		local n = AmbientModel.nextStrike(rng)
		t.ok(n >= 6 and n <= 14)
	end
	t.ok(AmbientModel.canStrike(10, 5.9) == true)
	t.ok(AmbientModel.canStrike(10, 6.5) == false)
end)

t.test("lightning flash curve: +0.35 at 0.03 s, zero by 0.09 s, second flicker +0.2", function()
	t.near(AmbientModel.lightningBrightness(0.03, false), 0.35, 1e-9)
	t.near(AmbientModel.lightningBrightness(0.09, false), 0, 1e-9)
	t.near(AmbientModel.lightningBrightness(0.17, false), 0.2, 1e-9)
	t.eq(AmbientModel.lightningBrightness(0.25, false), 0)
	t.eq(AmbientModel.lightningBrightness(-1, false), 0)
	for i = 0, 40 do
		local b = AmbientModel.lightningBrightness(i * 0.005, false)
		t.ok(b >= 0 and b <= 0.35 + 1e-9)
	end
end)

t.test("reduced motion caps the flash at 0.12 and drops the flicker", function()
	t.near(AmbientModel.lightningBrightness(0.03, true), 0.12, 1e-9)
	for i = 0, 60 do
		t.ok(AmbientModel.lightningBrightness(i * 0.005, true) <= 0.12 + 1e-9)
	end
	t.eq(AmbientModel.lightningBrightness(0.17, true), 0)
end)

t.test("thunder delay is 0.4 to 1.2 s; bolt points are 300 to 450 studs out; bolt only on bigger screens", function()
	local rng = seeded(11)
	for _ = 1, 100 do
		local d = AmbientModel.thunderDelay(rng)
		t.ok(d >= 0.4 and d <= 1.2)
		local x, y, z = AmbientModel.boltPoint(10, 20, 30, rng)
		local dist = math.sqrt((x - 10) ^ 2 + (z - 30) ^ 2)
		t.ok(dist >= 300 - 1e-6 and dist <= 450 + 1e-6)
		t.ok(y > 20)
	end
	t.ok(AmbientModel.allowBolt("desktop", false) and AmbientModel.allowBolt("tablet", false))
	t.ok(not AmbientModel.allowBolt("phone", false) and not AmbientModel.allowBolt("desktop", true))
end)

return t.finish()
