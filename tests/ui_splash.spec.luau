--!strict
-- The Kaizen Games studio splash (17 Dec): timing cap, skip, reduced motion, order splash -> sky cover -> arrival,
-- and the logo fits every screen with clear margins.
local fs = require("@lune/fs")
local t = require("./lib/t")
local S = require("../src/Client/Intro/SplashModel")
local Fade = require("../src/Client/Intro/FadeModel")

t.test("the splash is capped at about 2.3 s however slow loading is", function()
	t.ok(S.MAX_END <= 2.5 and S.MAX_END >= 2)
	for _, loaded in { 0.1, 1, 2, 5, 30 } do
		local tl = S.timeline(loaded, nil, false, Fade.FADE, Fade.MAX_WAIT)
		t.ok(tl.splashEnd <= S.MAX_END + 1e-9, "splash gone by the cap, loaded at " .. loaded)
	end
	local never = S.timeline(nil, nil, false, Fade.FADE, Fade.MAX_WAIT)
	t.ok(never.splashEnd <= S.MAX_END + 1e-9)
end)

t.test("fast loads add the least wait: the reveal is at the splash minimum, slow loads add none", function()
	local fast = S.timeline(0.2, nil, false, Fade.FADE, Fade.MAX_WAIT)
	t.ok(fast.reveal <= S.MIN_SHOW + S.FADE + 1e-9, "a fast load waits only for the short splash")
	local slow = S.timeline(4, nil, false, Fade.FADE, Fade.MAX_WAIT)
	t.eq(slow.reveal, 4, "a slow load: the cover lifts the moment data is ready, the splash added nothing")
end)

t.test("tap or click skips from 0.5 s, not before", function()
	t.eq(S.canSkip(0.49), false)
	t.eq(S.canSkip(0.5), true)
	local early = S.fadeStart(nil, 0.3, false)
	t.ok(early >= S.SKIP_AFTER, "a skip before 0.5 s cannot cut it under 0.5 s")
	local skipped = S.fadeStart(nil, 0.8, false)
	t.eq(skipped, 0.8)
	t.ok(skipped < S.fadeStart(nil, nil, false), "skipping is quicker than waiting")
end)

t.test("reduced motion: a static splash held 1.5 s whatever loads", function()
	t.eq(S.fadeStart(nil, nil, true), 1.5)
	t.eq(S.fadeStart(0.1, nil, true), 1.5)
	t.ok(S.fadeSeconds(true) < S.fadeSeconds(false))
	local src = fs.readFile("src/Client/Intro/Intro.client.luau")
	t.ok(string.find(src, "if reduced then 1 else 0.88", 1, true) ~= nil, "no pop-in with reduced motion")
end)

t.test("order: splash, then sky cover, then arrival", function()
	for _, case in { { 0.2, nil }, { 3, nil }, { nil, nil }, { 0.2, 0.6 } } do
		local tl = S.timeline(case[1], case[2], false, Fade.FADE, Fade.MAX_WAIT)
		t.ok(tl.splashEnd <= tl.reveal and tl.reveal < tl.done, "splash ends before the cover lifts")
	end
	local src = fs.readFile("src/Client/Intro/Intro.client.luau")
	local splashGone = string.find(src, "splashGone = true", 1, true)
	local gate = string.find(src, "if splashGone then", 1, true)
	local reveal = string.find(src, 'IntroSignal.set("revealing")', 1, true)
	t.ok(splashGone ~= nil and gate ~= nil and reveal ~= nil and splashGone < reveal and gate < reveal, "the reveal waits for the splash")
	local active = string.find(src, 'IntroSignal.set("active")', 1, true)
	t.ok(active ~= nil and active < (splashGone :: number), "HUD and arrival stay held (active) under the splash")
	-- the arrival drop and the HUD both wait for the reveal, so CameraLease is only taken after the cover lifts
	t.ok(string.find(fs.readFile("src/Client/UI/FirstSession.luau"), "waitDone(30)", 1, true) ~= nil)
	t.ok(string.find(fs.readFile("src/Client/UI/UI.client.luau"), "IntroSignal).waitDone(30)", 1, true) ~= nil)
	t.eq(string.find(src, "CameraLease", 1, true), nil, "the splash never touches the camera")
	t.ok(string.find(src, "Click to play", 1, true) == nil and string.find(src, "Tap to play", 1, true) == nil, "no title step")
end)

t.test("the logo fits and stays clear of every edge at the four test sizes", function()
	for _, vp in { { 667, 375 }, { 844, 390 }, { 1366, 1024 }, { 1920, 1080 } } do
		local L = S.layout(vp[1], vp[2])
		local m = 16
		t.ok(L.x >= m and L.y >= m and L.x + L.w <= vp[1] - m and L.y + L.h <= vp[2] - m, vp[1] .. "x" .. vp[2] .. " logo inside the margins")
		t.ok(L.h >= vp[2] * 0.4, "readable size")
		for _, p in S.pieces do
			local r = S.pieceRect(p, L.scale)
			t.ok(r.x >= -0.5 and r.y >= -0.5 and r.x + r.w <= L.w + 0.5 and r.y + r.h <= L.h + 0.5, "piece clipped by the logo box")
		end
	end
end)

return t.finish()
