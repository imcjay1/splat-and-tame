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
	t.ok(S.MIN_SHOW <= 3 and S.REDUCED_MIN < S.MIN_SHOW, "a fast load is hardly held")
	t.ok(S.SUB.at + S.SUB.len <= S.MIN_SHOW and S.WORD.at + 11 * S.WORD.step + S.WORD.len <= S.MIN_SHOW, "every piece is in by then")
end)

t.test("the letter: a K, inside its box, both arms growing out of the upright", function()
	local rows: { [number]: { any } } = {}
	for _, p in S.pieces() do
		t.ok(p.x - p.w / 2 >= -1e-9 and p.x + p.w / 2 <= S.WIDTH + 0.01 and p.y > 0 and p.y < 1, "inside the box")
		rows[p.row] = rows[p.row] or {}
		table.insert(rows[p.row], p)
	end
	t.eq(#rows, S.BLADES)
	local function gap(row: number): number
		return (rows[row][2].x - rows[row][2].w / 2) - (rows[row][1].x + rows[row][1].w / 2)
	end
	local mid = math.ceil(S.BLADES / 2)
	t.ok(gap(mid) < 0.001, "joined at the waist"); t.ok(gap(1) > 0.3 and gap(S.BLADES) > 0.3, "open at the foot and the top")
	for i = 1, S.BLADES do
		t.near(gap(i), gap(S.BLADES + 1 - i), 1e-9, "the two arms match")
	end
end)

t.test("the blades: hidden and wound at the start, home and whole when it may lift, gone at the end, never quite still", function()
	for i = 1, S.BLADES do
		local turn0, seen0 = S.blade(i, 0, 0)
		t.ok(seen0 == 0 and math.abs(turn0) > 6)
		local turn1, seen1 = S.blade(i, S.TURN.at + S.TURN.each + S.TURN.len, 0)
		t.ok(seen1 > 0.999 and math.abs(turn1) < 0.05, "home by the time the light crosses")
		t.ok(select(2, S.blade(i, 5, 1)) < 0.001, "gone")
	end
	t.ok(S.TURN.at + S.TURN.each + S.TURN.len <= S.MIN_SHOW)
	local a, b = S.blade(5, 6, 0), S.blade(5, 6.8, 0)
	t.ok(math.abs(a - b) > 0.02, "the ripple keeps it alive while it waits")
end)

t.test("it fits every screen with room round it", function()
	for _, vp in { { 390, 844 }, { 320, 568 }, { 667, 375 }, { 844, 390 }, { 820, 1180 }, { 1280, 720 }, { 1920, 1080 }, { 3440, 1440 } } do
		local L = S.layout(vp[1], vp[2])
		local name = vp[1] .. "x" .. vp[2]
		t.ok(L.h <= vp[2] * 0.86, name .. " height " .. L.h)
		t.ok(L.word * 11 * 0.78 + L.track * 11 <= vp[1] * 0.94, name .. " name fits")
		t.ok(L.wordY >= L.mark and L.barY >= L.wordY + L.word and L.numY >= L.barY + 3, "nothing overlaps")
	end
end)

t.test("pre-roll ads: the screen stays up while an advert is in front of it, and gives up only after minutes", function()
	local all = { dataReady = true, character = true, plot = true, art = true, elapsed = 40, present = false }
	t.eq(Fade.ready(all), false)
	all.present = true
	t.eq(Fade.ready(all), true)
	t.eq(Fade.ready({ dataReady = true, character = true, plot = true, art = true, elapsed = Fade.AWAY_MAX, present = false }), true)
	-- the advert's own seconds do not use up the player's 8
	local slow = { dataReady = false, character = false, plot = false, art = false, elapsed = 33, present = true, away = 30 }
	t.eq(Fade.ready(slow), false, "3 s of real waiting")
	t.near(Fade.progress(slow, 0), 3 / Fade.MAX_WAIT, 1e-9)
	slow.elapsed = 38.1
	t.eq(Fade.ready(slow), true)
	local src = fs.readFile("src/Client/Intro/Intro.client.luau")
	t.ok(string.find(src, "Hush.start()", 1, true) ~= nil and string.find(src, "loader.replay()", 1, true) ~= nil)
	t.ok(string.find(fs.readFile("src/Client/Audio/SoundService.luau"), "behind the loading screen", 1, true) ~= nil, "no sound behind it")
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
