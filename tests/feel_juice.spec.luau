--!strict
-- Pass 9 game feel maths (src/Client/Blaster/JuiceMath): splat build-up, flinch, hit-stop, FOV punch, tame spin and
-- burst, the NEW SPECIES stamp, the combo meter (drain, gentle break, placement out of the phone centre box), the
-- phone caps and aim profile, and the feel sound keys.
local t = require("./lib/t")
local Combat = require("../src/Shared/Config/Combat")
local Sounds = require("./lib/sounds") -- pass 9 audio: UI.Sounds is built from Config.Sounds (needs Roblox); this is the same table
local J = require("../src/Client/Blaster/JuiceMath")
local L = require("../src/Client/UI/Layout")
local ML = require("../src/Client/Movement/MovementLayout")
local MoveTiles = require("./lib/movetiles")

local FB = Combat.feedback :: any

t.test("splats build up with paint and stay while the creature carries it", function()
	t.eq(J.stickersFor(0, "phone", FB), FB.stickersBase)
	t.eq(J.stickersFor(1, "phone", FB), FB.stickersBase + FB.stickersPerPaint.phone)
	t.ok(J.stickersFor(1, "phone", FB) <= 6, "phones stay at 6 or fewer")
	t.ok(J.stickersFor(0.5, "desktop", FB) > J.stickersFor(0.1, "desktop", FB))
	t.eq(J.stickersFor(2, "tablet", FB), FB.stickersBase + FB.stickersPerPaint.tablet, "clamped")
	t.eq(J.stickersFor(0 / 0, "unknown", FB), FB.stickersBase)
	t.eq(J.stickerScale(0, 0.6), 1)
	t.near(J.stickerScale(1, 0.6), 1.6, 1e-9)
	t.eq(J.stickerAge(9, 0.5), 0, "held while painted")
	t.eq(J.stickerAge(9, 0.02), 9, "fades once the paint wears off")
end)

t.test("flinch, hit-stop and the crit FOV punch", function()
	t.eq(J.flinchDeg(0.22, 0.22, 9, false), 9)
	t.near(J.flinchDeg(0.22, 0.22, 9, true), 14.4, 1e-9)
	t.eq(J.flinchDeg(-1, 0.22, 9, false), -9, "clamped")
	t.eq(J.flinchDeg(1, 0, 9, false), 0)
	t.eq(J.stopScale(1.00, 1.04), 0)
	t.eq(J.stopScale(1.05, 1.04), 1)
	t.eq(J.stopScale(1, nil), 1)
	t.eq(J.hitStopSeconds(FB.hitStopSeconds), FB.hitStopSeconds)
	t.eq(J.hitStopSeconds(0.2), 0.05, "never a long freeze")
	t.eq(J.hitStopSeconds(0), 0.03)
	t.eq(J.fovPunch(0, 0.2, 2.5), 2.5)
	t.ok(J.fovPunch(0.1, 0.2, 2.5) < 2.5 and J.fovPunch(0.1, 0.2, 2.5) > 0)
	t.eq(J.fovPunch(0.2, 0.2, 2.5), 0)
	t.eq(J.fovPunch(-1, 0.2, 2.5), 0)
end)

t.test("tame moment: spin eases to its turns, glow peaks at the pop, burst grows with rarity", function()
	t.eq(J.spinAngle(0, 0.45, 1.25), 0)
	t.near(J.spinAngle(0.45, 0.45, 1.25), 1.25 * 2 * math.pi, 1e-9)
	t.near(J.spinAngle(9, 0.45, 1.25), 1.25 * 2 * math.pi, 1e-9)
	t.ok(J.spinAngle(0.2, 0.45, 1.25) > 0.5 * 1.25 * 2 * math.pi, "eases out: over half the turn by mid-spin")
	t.eq(J.spinGlow(0.45, 0.45), 1)
	t.eq(J.burstCount(1, FB, false), FB.tameBurstBase)
	t.ok(J.burstCount(5, FB, false) > J.burstCount(3, FB, false))
	t.eq(J.burstCount(5, FB, true), math.max(6, math.floor(J.burstCount(5, FB, false) / 2)))
	t.ok(not J.bigTame(2, FB) and J.bigTame(3, FB) and J.bigTame(7, FB), "Rare and up are big")
	t.eq(J.stampScale(0), 1.6)
	t.ok(J.stampScale(0.12) < 1, "overshoots")
	t.eq(J.stampScale(1), 1)
	t.eq(J.stampFade(0.5, 1.8), 0)
	t.eq(J.stampFade(1.8, 1.8), 1)
end)

t.test("combo meter: punches on a step, drains over the window, breaks gently, hides", function()
	local m = J.newMeter()
	t.eq(J.meterTame(m, 1, 0, 12, 0), false, "x1 shows nothing")
	t.eq(m.phase, "Hidden")
	t.eq(J.meterTame(m, 2, 5, 12, 0), true)
	local phase, fill = J.meterStep(m, 6)
	t.eq(phase, "Live")
	t.near(fill, 0.5, 1e-9)
	t.eq(J.meterTame(m, 3, 9, 12, 10), true, "a step refills")
	phase, fill = J.meterStep(m, 10)
	t.near(fill, 1, 1e-9)
	phase = J.meterStep(m, 22.1)
	t.eq(phase, "Breaking", "ran out: a soft fade, not a loss")
	local _, fade = J.meterStep(m, 22.2)
	t.ok(fade > 0 and fade < 1)
	phase = J.meterStep(m, 23)
	t.eq(phase, "Hidden")
	-- the server saying x1 while live (a new combo started) fades the old one gently too
	J.meterTame(m, 4, 1, 12, 30)
	J.meterTame(m, 1, 0, 12, 31)
	t.eq(m.phase, "Breaking")
	t.eq(J.comboPitch(2), 1)
	t.ok(J.comboPitch(10) > J.comboPitch(5))
	t.eq(J.comboPitch(40), J.comboPitch(10))
	t.eq(J.comboFly(1, 10), 0)
	t.eq(J.comboFly(5, 0), 0)
	t.ok(J.comboFly(10, 50) <= 8)
end)

-- The meter on a phone, in screen px (the reticle's space). The HUD frame starts under the 58 px top bar.
local function phoneScene(w: number, h: number): (any, { any }, any)
	local TOP = MoveTiles.TOP
	local info = L.compute(w, h - TOP, true, nil)
	local hud = L.hud(info, 6, { quest = true, utility = 4, players = true })
	local s = info.scale
	local function screen(r: any): any
		return { x = r.x * s, y = TOP + r.y * s, w = r.w * s, h = r.h * s }
	end
	local avoid = {}
	for _, n in { "coins", "goal", "stage", "more", "rail", "xp", "toasts", "tip" } do
		local r = hud[n]
		if r and r.w > 0 and r.h > 0 then
			table.insert(avoid, screen(L.drawn(r)))
		end
	end
	local tiles = MoveTiles.place(info, hud)
	table.insert(avoid, screen(L.drawn(tiles.sprint)))
	table.insert(avoid, screen(L.drawn(tiles.autoRun)))
	local jump = ML.robloxJump(w, h)
	table.insert(avoid, jump)
	table.insert(avoid, ML.reticleFire(jump))
	table.insert(avoid, { x = 0, y = h * 0.6, w = w * 0.35, h = h * 0.4 }) -- the thumbstick zone
	table.insert(avoid, { x = 0, y = 0, w = w, h = TOP }) -- Roblox's top bar row
	return screen(hud.centre), avoid, info
end

for _, v in { { 844, 390 }, { 932, 430 }, { 667, 375 }, { 750, 388 } } do
	t.test(string.format("combo meter on a %dx%d phone: outside the centre box and clear of the HUD", v[1], v[2]), function()
		local w, h = v[1], v[2]
		local centre, avoid = phoneScene(w, h)
		local cx, cy = w * 0.5, h * Combat.aim.crosshairY
		local r, fits = J.meterPlaceFit(cx, cy, J.meterSizes("phone"), w, h, centre, avoid, 8)
		t.ok(fits, "no free spot at any meter size")
		local mw, mh = r.w, r.h
		t.ok(J.apart(r, centre) >= 8 - 1e-9, "inside or touching the centre box")
		for i, a in avoid do
			t.ok(J.apart(r, a) >= 8 - 1e-9, string.format("closer than 8 px to avoid rect %d", i))
		end
		t.ok(r.x >= 8 and r.y >= 8 and r.x + r.w <= w - 8 and r.y + r.h <= h - 8, "off screen")
		t.ok(mw >= 44 and mh >= 44, "readable")
	end)
end

t.test("combo meter on PC and tablet sits beside the crosshair", function()
	local mw, mh = J.meterSize("desktop")
	local r = J.meterPlace(640, 302, mw, mh, 1280, 720, nil, {}, 8)
	t.eq(mw, J.meterSizes("desktop")[1][1])
	t.ok(math.abs((r.x + r.w / 2) - 640) < 260 and math.abs((r.y + r.h / 2) - 302) < 120, "near the crosshair")
	t.ok(J.apart(r, { x = 630, y = 292, w = 20, h = 20 }) >= 8, "not on the crosshair")
end)

t.test("caps and aim: fewer numbers on phones; phones use the TouchPhone profile", function()
	t.eq(J.numberCap("phone", false, FB), FB.maxNumbersPhone)
	t.eq(J.numberCap("desktop", false, FB), FB.maxNumbers)
	t.eq(J.numberCap("phone", true, FB), math.max(3, math.floor(FB.maxNumbersPhone / 2)))
	local aim = Combat.aim :: any
	t.eq(J.aimKey("Touch", "phone", aim), "TouchPhone")
	t.eq(J.aimKey("Touch", "tablet", aim), "Touch")
	t.eq(J.aimKey("Gamepad", "phone", aim), "Gamepad")
	t.eq(J.aimKey("Weird", "desktop", aim), "Mouse")
	t.ok(aim.TouchPhone.radiusFrac > aim.Touch.radiusFrac and aim.TouchPhone.minRadiusPx >= aim.Touch.minRadiusPx, "a larger pick on phones")
	t.ok(aim.TouchPhone.magnet > 0 and aim.TouchPhone.magnet < 1, "light magnetism")
end)

t.test("every feel moment has a SoundService key and a real fallback", function()
	local keys = {}
	for name, cue in Combat.feelSounds :: any do
		t.ok(type(cue.key) == "string" and #cue.key > 0, name .. " key")
		t.ok(not keys[cue.key], name .. " key is unique")
		keys[cue.key] = true
		local fb = (Sounds.ids :: any)[cue.fallback]
		t.ok(type(fb) == "string" and fb ~= "", name .. " fallback " .. tostring(cue.fallback) .. " is a real asset")
		t.ok(cue.pitch > 0.3 and cue.pitch < 3 and cue.volume > 0 and cue.volume <= 1, name .. " levels")
	end
	for _, moment in { "critStop", "tameSpin", "tameBurst", "tameBurstBig", "newSpecies", "comboStep", "comboCoins", "comboBreak" } do
		t.ok((Combat.feelSounds :: any)[moment] ~= nil, moment .. " has a key")
	end
end)

return t.finish()
