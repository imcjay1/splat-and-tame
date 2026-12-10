--!strict
local t = require("./lib/t")
local M = require("../src/Client/UI/AudioMix")
local SL = require("../src/Client/UI/SoundLimit")

t.test("semitones: octave doubles, zero is neutral", function()
	t.near(M.semitones(12), 2, 1e-9)
	t.near(M.semitones(0), 1, 1e-9)
	t.near(M.semitones(-12), 0.5, 1e-9)
end)

t.test("jitter stays inside its bounds and volume never rises", function()
	local p0, v0 = M.jitter(0, 0, 0.05, 0.1)
	t.near(p0, 0.95, 1e-9)
	t.near(v0, 1, 1e-9)
	local p1, v1 = M.jitter(0.999999, 0.999999, 0.05, 0.1)
	t.near(p1, 1.05, 1e-4)
	t.near(v1, 0.9, 1e-4)
	local pm = M.jitter(0.5, 0.5, 0.05, 0.1)
	t.near(pm, 1, 1e-9)
	local pn, vn = M.jitter(0.3, 0.3, nil, nil)
	t.eq(pn, 1)
	t.eq(vn, 1)
end)

t.test("combo climbs inside the window and resets after a gap", function()
	local c = M.newCombo()
	t.eq(M.comboStep(c, "coinTick", 0, 0.4), 0)
	t.eq(M.comboStep(c, "coinTick", 0.1, 0.4), 1)
	t.eq(M.comboStep(c, "coinTick", 0.3, 0.4), 2)
	t.eq(M.comboStep(c, "coinTick", 0.8, 0.4), 0, "gap over the window starts again")
	t.eq(M.comboStep(c, "paintHit", 0.8, 0.4), 0, "keys are independent")
	M.comboReset(c, "coinTick")
	t.eq(M.comboStep(c, "coinTick", 0.85, 0.4), 0)
end)

t.test("resolve: base pitch, combo climb capped, no profile is neutral", function()
	local sp, vm = M.resolve(nil, 0.2, 0.2, 5)
	t.eq(sp, 1)
	t.eq(vm, 1)
	local prof: M.Profile = { pitch = 1.5, comboStep = 0.5, comboMax = 4 }
	local s0 = M.resolve(prof, 0.5, 0, 0)
	t.near(s0, 1.5, 1e-9)
	local s2 = M.resolve(prof, 0.5, 0, 2)
	t.near(s2, 1.5 * M.semitones(1), 1e-9)
	local sCap = M.resolve(prof, 0.5, 0, 99)
	t.near(sCap, 1.5 * M.semitones(2), 1e-9, "capped at comboMax")
	-- the coinTick roll-up lands near the README's 1.0 to 1.3
	local coin: M.Profile = { comboStep = 0.5, comboMax = 9 }
	t.near(M.resolve(coin, 0.5, 0, 9), 1.3, 0.01)
end)

t.test("duck: 40 percent down while held, smooth, then restored", function()
	local d = M.newDuck(0.2, 0.7)
	t.eq(M.duckStep(d, 0, 0.016), 1, "no hold, no duck")
	M.duckHold(d, "cinematic", math.huge, 0.4)
	local now, last = 0, 1
	for _ = 1, 300 do -- 5 s at 60 fps
		now += 1 / 60
		local lvl = M.duckStep(d, now, 1 / 60)
		t.ok(lvl <= last + 1e-9, "never rises while held")
		t.ok(lvl >= 0.6 - 1e-9, "never below 60 percent")
		last = lvl
	end
	t.near(d.level, 0.6, 0.001)
	M.duckRelease(d, "cinematic")
	local prev = d.level
	for i = 1, 600 do -- 10 s
		now += 1 / 60
		local lvl = M.duckStep(d, now, 1 / 60)
		t.ok(lvl >= prev - 1e-9, "restores monotonically")
		t.ok(lvl - prev < 0.02, "no jump at frame " .. i)
		prev = lvl
	end
	t.eq(d.level, 1)
end)

t.test("duck: timed holds expire, overlapping holds do not stack", function()
	local d = M.newDuck(0.2, 0.7)
	M.duckHold(d, "a", 2, 0.4)
	M.duckHold(d, "b", 3, 0.3)
	t.near(M.duckTarget(d, 1), 0.6, 1e-9, "deepest wins, not the sum")
	t.near(M.duckTarget(d, 2.5), 0.7, 1e-9, "a expired, b remains")
	t.near(M.duckTarget(d, 3.5), 1, 1e-9)
	M.duckHold(d, "c", 5, 0.4)
	M.duckHold(d, "c", 5, 0.2)
	t.near(M.duckTarget(d, 4), 0.8, 1e-9, "re-holding a token replaces it")
	t.eq(M.duckStep(M.newDuck(0, 0), 0, 0), 1)
end)

t.test("fade: smoothstep in, retarget from the current level, done flag", function()
	local f = M.newFade(0)
	M.fadeTo(f, 1, 2, 10)
	t.near(M.fadeLevel(f, 10), 0, 1e-9)
	t.near(M.fadeLevel(f, 11), 0.5, 1e-9)
	t.near(M.fadeLevel(f, 12), 1, 1e-9)
	t.ok(not M.fadeDone(f, 11))
	t.ok(M.fadeDone(f, 12))
	M.fadeTo(f, 0, 1, 11) -- stop half way up: starts from 0.5, not 1
	t.near(M.fadeLevel(f, 11), 0.5, 1e-9)
	t.near(M.fadeLevel(f, 11.5), 0.25, 1e-9)
	t.near(M.fadeLevel(f, 12), 0, 1e-9)
	local z = M.newFade(0.7)
	M.fadeTo(z, 0.2, 0, 5)
	t.eq(M.fadeLevel(z, 5), 0.2, "zero duration jumps")
	t.ok(M.fadeDone(z, 5))
end)

t.test("concurrent cap per key: acquire, release, leak guard", function()
	local a = SL.newActive()
	t.ok(SL.acquire(a, "impact", 0, 2))
	t.ok(SL.acquire(a, "impact", 0.1, 2))
	t.ok(not SL.acquire(a, "impact", 0.2, 2), "third instance refused")
	t.ok(SL.acquire(a, "riser", 0.2, 1), "keys independent")
	SL.release(a, "impact")
	t.eq(SL.activeCount(a, "impact"), 1)
	t.ok(SL.acquire(a, "impact", 0.3, 2), "slot freed")
	-- a sound that never ended cannot lock the key for ever
	t.ok(not SL.acquire(a, "impact", 5, 2))
	t.ok(SL.acquire(a, "impact", SL.LEAK_SECONDS + 1, 2))
	SL.release(a, "ghost") -- releasing an unknown key is harmless
end)

return t.finish()
