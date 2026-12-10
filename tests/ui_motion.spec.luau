--!strict
local t = require("./lib/t")
local M = require("../src/Client/UI/MotionCurves")

t.test("easing endpoints", function()
	for _, name in M.easeNames do
		t.near(M.ease(name, 0), 0, 1e-9, name .. " at 0")
		t.near(M.ease(name, 1), 1, 1e-9, name .. " at 1")
	end
end)

t.test("back overshoots, quint decelerates, exit accelerates", function()
	local peak = 0
	for i = 1, 100 do
		peak = math.max(peak, M.backOut(i / 100))
	end
	t.ok(peak > 1.05 and peak < 1.15, "back out overshoot " .. peak)
	t.ok(M.quintOut(0.2) > M.quadOut(0.2))
	t.ok(M.quadIn(0.5) < 0.5)
	t.ok(M.backIn(0.2) < 0, "back in dips below zero first")
	t.ok(M.elasticOut(0.1) > 1, "elastic overshoots")
end)

t.test("reduced motion removes overshoot", function()
	t.eq(M.reducedEase("back"), "standard")
	t.eq(M.reducedEase("elastic"), "standard")
	t.eq(M.reducedEase("backIn"), "exit")
	t.eq(M.reducedEase("decel"), "decel")
end)

t.test("countTo duration and value", function()
	t.near(M.countDuration(0, 5), 0.35 + 0.12 * math.log10(6), 1e-9)
	t.eq(M.countDuration(0, 0), 0.35)
	t.eq(M.countDuration(0, 1e30), 1.2)
	t.eq(M.countDuration(1000, 10), 0.35, "spend is 0.35")
	t.near(M.countValue(10, 110, 0), 10, 1e-9)
	t.near(M.countValue(10, 110, 1), 110, 1e-9)
	t.near(M.countValue(10, 110, 0.5), 10 + 100 * M.quintOut(0.5), 1e-9)
	t.near(M.countValue(10, 110, 2), 110, 1e-9, "clamped")
end)

t.test("bezier hits the end points and bows toward the control point", function()
	local x0, y0 = M.bezier(0, 0, 50, 100, 100, 0, 0)
	t.near(x0, 0, 1e-9)
	t.near(y0, 0, 1e-9)
	local x1, y1 = M.bezier(0, 0, 50, 100, 100, 0, 1)
	t.near(x1, 100, 1e-9)
	t.near(y1, 0, 1e-9)
	local _, ym = M.bezier(0, 0, 50, 100, 100, 0, 0.5)
	t.near(ym, 50, 1e-9)
	local cx, cy = M.controlPoint(0, 0, 100, 0, 100, 1)
	t.near(cx, 50, 1e-9)
	t.near(math.abs(cy), 100, 1e-9)
	local _, cy2 = M.controlPoint(0, 0, 100, 0, 100, -1)
	t.ok(cy2 * cy < 0, "opposite sides")
	local sx, sy = M.controlPoint(5, 5, 5, 5, 100, 1)
	t.eq(sx, 5)
	t.eq(sy, 5)
end)

t.test("stagger delays cap at the 12th item (0.44 s)", function()
	t.eq(M.staggerDelay(1), 0)
	t.near(M.staggerDelay(2), 0.04, 1e-9)
	t.near(M.staggerDelay(12), 0.44, 1e-9)
	t.near(M.staggerDelay(40), 0.44, 1e-9)
	t.near(M.staggerDelay(3, 0.1, 5), 0.2, 1e-9)
	t.eq(M.staggerDelay(0), 0)
end)

t.test("shake offsets: +10 -9 +7 -5 +3 0, scaled, 0.21 s total", function()
	local o = M.shakeOffsets()
	t.eq(#o, 6)
	t.eq(o[1], 10)
	t.eq(o[2], -9)
	t.eq(o[6], 0)
	t.near(#o * M.SHAKE_STEP, 0.21, 1e-9)
	t.eq(M.shakeOffsets(4)[1], 4)
	t.near(M.shakeOffsets(5)[2], -4.5, 1e-9)
end)

t.test("springs converge and the wobble preset overshoots", function()
	for name, cfg in M.springs do
		local x, v = 0, 0
		for _ = 1, 600 do
			x, v = M.springStep(x, v, 1, cfg.f, cfg.z, 1 / 60)
		end
		t.ok(M.springSettled(x, v, 1, 1e-2), name .. " settles")
	end
	local x, v, peak = 0, 0, 0
	for _ = 1, 120 do
		x, v = M.springStep(x, v, 1, M.springs.wobble.f, M.springs.wobble.z, 1 / 60)
		peak = math.max(peak, x)
	end
	t.ok(peak > 1.1, "wobble overshoot " .. peak)
	-- critically damped does not overshoot
	x, v, peak = 0, 0, 0
	for _ = 1, 240 do
		x, v = M.springStep(x, v, 1, 4, 1, 1 / 60)
		peak = math.max(peak, x)
	end
	t.ok(peak <= 1.001)
	-- dt clamps to 1/30: a huge dt cannot explode
	local bx, bv = M.springStep(0, 0, 1, 6, 0.55, 5)
	local cx, cv = M.springStep(0, 0, 1, 6, 0.55, 1 / 30)
	t.eq(bx, cx)
	t.eq(bv, cv)
end)

t.test("confetti: cone, speed, life, gravity and fade", function()
	local seed = 7
	local function rnd(): number
		seed = (seed * 1103515245 + 12345) % 2147483648
		return seed / 2147483648
	end
	for _ = 1, 200 do
		local p = M.confettiSpawn(100, 200, { 0xFF0000, 0x00FF00 }, rnd)
		local speed = math.sqrt(p.vx * p.vx + p.vy * p.vy)
		t.ok(speed >= 380 - 1e-6 and speed <= 620 + 1e-6, "speed " .. speed)
		t.ok(p.vy < 0, "launches upwards")
		local ang = math.deg(math.atan2(-p.vy, p.vx)) -- 90 is straight up
		t.ok(ang >= 20 - 1e-6 and ang <= 160 + 1e-6, "cone " .. ang)
		t.ok(p.life >= 0.9 and p.life <= 1.3)
		t.ok(p.size >= 10 and p.size <= 16)
		t.ok(math.abs(p.vr) <= 360)
	end
	local p = M.confettiSpawn(0, 0, { 1 }, function()
		return 0.5
	end)
	t.near(p.vx, 0, 1e-6)
	local vy0 = p.vy
	t.eq(M.confettiTransparency(p), 0)
	t.ok(M.confettiStep(p, 0.1))
	t.near(p.vy, vy0 + 140, 1e-6, "gravity 1400 px/s^2")
	t.ok(M.confettiStep(p, p.life - p.age - 0.15))
	t.near(M.confettiTransparency(p), 0.5, 1e-6, "halfway through the fade")
	t.eq(M.confettiStep(p, 1), false, "dies at the end of its life")
end)

t.test("float text: rises 28, holds 0.35 s then fades; spends drift down 20", function()
	local y0, a0 = M.floatAt(0)
	t.eq(y0, 0)
	t.eq(a0, 0)
	local y1, a1 = M.floatAt(0.7)
	t.near(y1, -28, 1e-9)
	t.near(a1, 1, 1e-9)
	local _, aMid = M.floatAt(0.35)
	t.eq(aMid, 0)
	local yd = M.floatAt(0.7, true)
	t.near(yd, 20, 1e-9)
end)

t.test("caps and counts per device", function()
	t.eq(M.tweenCap("phone"), 48)
	t.eq(M.tweenCap("tablet"), 64)
	t.eq(M.tweenCap("desktop"), 96)
	t.eq(M.flyCount(50, "phone", false, false), 12)
	t.eq(M.flyCount(50, "tablet", false, false), 16)
	t.eq(M.flyCount(50, "desktop", false, false), 20)
	t.eq(M.flyCount(50, "desktop", true, false), 5)
	t.eq(M.flyCount(50, "desktop", false, true), 3)
	t.eq(M.flyCount(2, "desktop", false, false), 2)
	t.eq(M.confettiCount(14, "phone", false, true), 0)
	t.eq(M.confettiCount(100, "phone", false, false), 40)
	t.eq(M.confettiCount(100, "tablet", false, false), 60)
	t.eq(M.confettiCount(100, "desktop", false, false), 80)
	t.eq(M.confettiCount(20, "desktop", true, false), 10)
	t.eq(M.blurSize("phone", false), 8)
	t.eq(M.blurSize("tablet", false), 12)
	t.eq(M.blurSize("desktop", true), 0)
	t.eq(M.flashPeak(1, true), 0.35)
	t.eq(M.flashPeak(0.2, true), 0.2)
	t.eq(M.flashPeak(1, false), 1)
end)

t.test("flyTo flight timeline: launches 30 ms apart, phases in order, total bounded", function()
	local function rnd(): number
		return 0.5
	end
	local f1, f3 = M.flightFor(1, rnd), M.flightFor(3, rnd)
	t.near(f3.launch - f1.launch, 0.06, 1e-9)
	local phase = M.flightPhase(f1, -0.1)
	t.eq(phase, "wait")
	t.eq((M.flightPhase(f1, 0.1)), "burst")
	t.eq((M.flightPhase(f1, M.FLY_BURST + f1.hold / 2)), "hold")
	t.eq((M.flightPhase(f1, M.FLY_BURST + f1.hold + 0.1)), "fly")
	t.eq((M.flightPhase(f1, M.flightTotal(f1) + 0.01)), "done")
	for _ = 1, 100 do
		local f = M.flightFor(1, math.random)
		t.ok(f.flight >= 0.45 and f.flight <= 0.6)
		t.ok(f.hold >= 0.04 and f.hold <= 0.12)
		t.ok(f.offset >= 80 and f.offset <= 160)
		t.ok(f.burstR >= 30 and f.burstR <= 80)
	end
end)

return t.finish()
