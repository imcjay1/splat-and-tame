--!strict
-- The Kaizen Games loader (22 Dec): one loading screen, its timing, its mark, and nothing of the game in it.
local fs = require("@lune/fs")
local t = require("./lib/t")
local S = require("../src/Client/Intro/SplashModel")
local Fade = require("../src/Client/Intro/FadeModel")

t.test("it lifts when the game is ready, after the animation, and never later than the longest wait", function()
	t.eq(S.canLift(false, 5, false), false, "not ready: it stays")
	t.eq(S.canLift(true, 1, false), false, "the animation finishes")
	t.eq(S.canLift(true, S.MIN_SHOW, false), true)
	t.ok(S.canLift(Fade.ready({ dataReady = false, character = false, plot = false, art = false, elapsed = Fade.MAX_WAIT }), Fade.MAX_WAIT, false), "out of time")
	t.ok(S.MIN_SHOW <= 2.5 and S.REDUCED_MIN < S.MIN_SHOW, "a fast load is hardly held")
	t.ok(S.SUB.at + S.SUB.len <= S.MIN_SHOW and S.WORD.at + 5 * S.WORD.step + S.WORD.len <= S.MIN_SHOW, "every piece is in by then")
end)

t.test("the mark: whole when drawn, inside its box, both arms growing out of one corner", function()
	t.eq(S.stem(1).h, 1)
	for _, up in { true, false } do
		local c = math.sqrt(0.5)
		for _, k in { 0.1, 0.5, 1 } do
			local b = S.arm(k, up)
			local a = math.rad(b.rot)
			local sx, sy = b.cx - math.cos(a) * b.w / 2, b.cy - math.sin(a) * b.w / 2
			t.ok(math.sqrt((sx - S.V.x) ^ 2 + (sy - S.V.y) ^ 2) <= S.T / 2 + 1e-6, "the near end stays at the corner")
			local ex, ey = b.cx + math.cos(a) * b.w / 2, b.cy + math.sin(a) * b.w / 2
			t.ok(ex + c * S.T / 2 <= S.WIDTH + 0.01 and ey - c * S.T / 2 >= -0.01 and ey + c * S.T / 2 <= 1.01, "inside the box")
		end
	end
end)

t.test("it fits every screen with room round it", function()
	for _, vp in { { 390, 844 }, { 320, 568 }, { 667, 375 }, { 844, 390 }, { 820, 1180 }, { 1280, 720 }, { 1920, 1080 }, { 3440, 1440 } } do
		local L = S.layout(vp[1], vp[2])
		t.ok(L.h * S.PUSH <= vp[2] * 0.8, vp[1] .. "x" .. vp[2] .. " height " .. L.h)
		t.ok(L.word * 6 * 0.8 + L.track * 5 * 1.6 <= vp[1] * 0.92, vp[1] .. "x" .. vp[2] .. " name fits")
		t.ok(L.wordY >= L.mark and L.subY >= L.wordY + L.word and L.barY >= L.subY + L.sub, "nothing overlaps")
	end
end)

t.test("one screen, reusable: the loader names no game and needs only its model", function()
	for _, f in { "src/Client/Intro/StudioLoader.luau", "src/Client/Intro/SplashModel.luau" } do
		local src = fs.readFile(f)
		for _, word in { "Splat", "SPLAT", "rbxassetid", "Shared", "ReplicatedStorage", "IntroSignal" } do
			t.eq(string.find(src, word, 1, true), nil, f .. " mentions " .. word)
		end
	end
	local src = fs.readFile("src/Client/Intro/Intro.client.luau")
	t.eq(string.find(src, "SPLAT & TAME", 1, true), nil, "no game title screen")
	local active, reveal = string.find(src, 'IntroSignal.set("active")', 1, true), string.find(src, 'IntroSignal.set("revealing")', 1, true)
	t.ok(active ~= nil and reveal ~= nil and active < reveal, "HUD and arrival stay held under the screen")
	t.ok(string.find(fs.readFile("src/Client/UI/FirstSession.luau"), "waitDone(30)", 1, true) ~= nil)
	t.eq(string.find(src, "CameraLease", 1, true), nil, "it never touches the camera")
end)

return t.finish()
