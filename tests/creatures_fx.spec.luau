--!strict
local t = require("./lib/t")
local FxMath = require("../src/Client/Blaster/FxMath")

local function seeded(seed: number): () -> number
	local s = seed
	return function()
		s = (s * 1103515245 + 12345) % 2147483648
		return s / 2147483648
	end
end

t.test("drift: rises amount, shrinks to 0, fades, then resets", function()
	local rise, size, tr = FxMath.drift(0, 2, 0, 3)
	t.near(rise, 0, 1e-9); t.near(size, 1, 1e-9); t.near(tr, 0, 1e-9)
	rise, size, tr = FxMath.drift(1, 2, 0, 3)
	t.near(rise, 1.5, 1e-9); t.near(size, 0.5, 1e-9); t.near(tr, 0.5, 1e-9)
	rise = FxMath.drift(2.0001, 2, 0, 3)
	t.ok(rise < 0.01, "reset after a full cycle")
	rise = FxMath.drift(0, 2, 1, 3)
	t.near(rise, 1.5, 1e-9, "offset staggers the phase")
end)

t.test("pulse: swells to peak mid-cycle and returns", function()
	local m = FxMath.pulse(0, 2, 0, 1.25)
	t.near(m, 1, 1e-9)
	local mid, w = FxMath.pulse(1, 2, 0, 1.25)
	t.near(mid, 1.25, 1e-9); t.near(w, 1, 1e-9)
	t.near(FxMath.pulse(2, 2, 0, 1.25), 1, 1e-9)
end)

t.test("stretch: up in 0.6 s, hold 0.2 s, snap back, rest", function()
	t.near(FxMath.stretch(0, 3, 0, 1.7), 1, 1e-9)
	t.near(FxMath.stretch(0.6, 3, 0, 1.7), 1.7 - 0, 0.05)
	t.near(FxMath.stretch(0.7, 3, 0, 1.7), 1.7, 1e-9, "hold")
	t.near(FxMath.stretch(2.5, 3, 0, 1.7), 1, 1e-9, "resting until the period ends")
	for i = 0, 300 do
		local v = FxMath.stretch(i * 0.01, 3, 0, 1.7)
		t.ok(v >= 1 - 1e-9 and v <= 1.7 + 1e-9, "stays between rest and peak")
	end
	t.ok(FxMath.stretch(0.95, 3, 0, 1.7) < 1.7, "snapping back")
end)

t.test("spark: flickers and jitters within amount, at random times", function()
	local rng = seeded(9)
	local s = FxMath.newSpark()
	local hidden, shown, changes, last = 0, 0, 0, 0
	for i = 0, 400 do
		FxMath.sparkStep(s, i * 0.02, 0.4, 0.3, rng)
		t.ok(math.abs(s.jx) <= 0.3 and math.abs(s.jy) <= 0.3 and math.abs(s.jz) <= 0.3)
		if s.visible then shown += 1 else hidden += 1 end
		if s.nextAt ~= last then changes += 1; last = s.nextAt end
	end
	t.ok(hidden > 0 and shown > hidden, "mostly visible, sometimes dark")
	t.ok(changes > 10, "changes over time")
end)

t.test("aura rate hits the tier budget and halves in low effects", function()
	t.near(FxMath.auraRate("Legendary", 2, false) * 2, 60, 1e-9)
	t.near(FxMath.auraRate("Mythic", 2, false) * 2, 200, 1e-9)
	t.near(FxMath.auraRate("Secret", 2, false) * 2, 200, 1e-9)
	t.near(FxMath.auraRate("Mythic", 2, true) * 2, 100, 1e-9)
	t.near(FxMath.auraRate(nil, 2, false) * 2, 60, 1e-9, "default tier is Legendary")
end)

t.test("aura selection: nearest first, max 6, 120 stud limit, sticky", function()
	local cands = {}
	for i = 1, 10 do
		table.insert(cands, { id = "m" .. i, dist = i * 10 })
	end
	table.insert(cands, { id = "far", dist = 200 })
	local pick = FxMath.selectAuras(cands, 6, 120, {})
	local n = 0
	for id in pick do
		n += 1
		t.ok(id ~= "far")
	end
	t.eq(n, 6)
	t.ok(pick.m1 and pick.m6 and not pick.m7)
	-- an active aura at 62 keeps its slot against a newcomer at 58 (15% bonus)
	local c2 = { { id = "a", dist = 62 }, { id = "b", dist = 58 } }
	t.ok(FxMath.selectAuras(c2, 1, 120, { a = true }).a, "sticky")
	t.ok(FxMath.selectAuras(c2, 1, 120, {}).b, "without stickiness the nearer wins")
	t.eq(next(FxMath.selectAuras({}, 6, 120, {})), nil)
end)

t.test("takeover phases add up to the duration", function()
	for _, d in { 3, 8, 10, 12 } do
		local a, h, b = FxMath.takeoverPhases(d)
		t.near(a + h + b, d, 1e-9)
		t.ok(h >= 0)
	end
	local r, g, b = FxMath.hexToRGB(0x3FE0D0)
	t.eq(r, 0x3F); t.eq(g, 0xE0); t.eq(b, 0xD0)
end)

return t.finish()
