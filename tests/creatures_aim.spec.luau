--!strict
local t = require("./lib/t")
local AimAssist = require("../src/Client/Blaster/AimAssist")
local Smoothing = require("../src/Client/Blaster/Smoothing")

local function c(uid: string, sx: number, sy: number, dist: number): AimAssist.Candidate
	return { uid = uid, sx = sx, sy = sy, dist = dist }
end

t.test("aim assist: nearest to the aim point inside the radius", function()
	local pick = AimAssist.pick({ c("a", 500, 300, 20), c("b", 420, 300, 20), c("far", 900, 300, 5) }, 400, 300, 100, nil, 1.3)
	t.eq((pick :: AimAssist.Candidate).uid, "b")
	t.eq(AimAssist.pick({ c("far", 900, 300, 5) }, 400, 300, 100, nil, 1.3), nil, "nothing inside the radius")
	t.eq(AimAssist.pick({}, 0, 0, 100, nil, 1.3), nil)
end)

t.test("aim assist: closer creature wins a near tie", function()
	local pick = AimAssist.pick({ c("far", 450, 300, 60), c("near", 452, 300, 10) }, 400, 300, 100, nil, 1.3)
	t.eq((pick :: AimAssist.Candidate).uid, "near")
end)

t.test("aim assist: current target is sticky, but only up to radius x stickiness", function()
	local cands = { c("cur", 470, 300, 20), c("new", 440, 300, 20) }
	t.eq((AimAssist.pick(cands, 400, 300, 100, "cur", 1.3) :: AimAssist.Candidate).uid, "cur", "70 vs 40 px: lock holds")
	local out = { c("cur", 520, 300, 20), c("new", 440, 300, 20) }
	t.eq((AimAssist.pick(out, 400, 300, 100, "cur", 1.3) :: AimAssist.Candidate).uid, "new", "120 px: inside the sticky limit but too far to beat a creature 40 px away")
end)

t.test("aim assist: current target is dropped beyond radius x stickiness", function()
	local pick = AimAssist.pick({ c("cur", 540, 300, 20) }, 400, 300, 100, "cur", 1.3)
	t.eq(pick, nil, "140 px > 130")
end)

t.test("aim assist: radius per device, upgrade value, fire interval, particle halving", function()
	t.ok(AimAssist.radiusFor("Touch", 400) > AimAssist.radiusFor("Mouse", 400))
	t.ok(AimAssist.radiusFor("Mouse", 100) >= 36, "floor")
	t.near(AimAssist.upgradeValue(2.5, 0.4, 1), 2.5, 1e-9)
	t.near(AimAssist.upgradeValue(2.5, 0.4, 6), 4.5, 1e-9)
	t.ok(AimAssist.fireInterval(4) > 0.25, "client never faster than the server cooldown")
	t.eq(AimAssist.particleCount(12, true), 6)
	t.eq(AimAssist.particleCount(12, false), 12)
	t.eq(AimAssist.particleCount(1, true), 1)
end)

t.test("smoothing: alpha is frame-rate independent and bounded", function()
	t.near(Smoothing.alpha(0, 18), 0, 1e-9)
	t.ok(Smoothing.alpha(1 / 60, 18) > 0 and Smoothing.alpha(1 / 60, 18) < 1)
	-- two half-steps close the same gap as one full step
	local one = 1 - Smoothing.alpha(1 / 30, 18)
	local two = (1 - Smoothing.alpha(1 / 60, 18)) ^ 2
	t.near(one, two, 1e-9)
	t.ok(Smoothing.alpha(1 / 6, 18) > 0.94, "about 95% of the gap in a sixth of a second")
	t.eq(Smoothing.alpha(-1, 18), 0, "negative dt ignored")
	for i = 0, 50 do
		local v = Smoothing.pulse(i * 0.3, 0.05, 0.55, 3)
		t.ok(v >= 0.05 - 1e-9 and v <= 0.55 + 1e-9, "pulse stays in range")
	end
	t.ok(Smoothing.shouldSnap(25, 20) and not Smoothing.shouldSnap(5, 20))
end)

t.test("paint tint: off for revealed or Mythic and Secret models", function()
	t.ok(AimAssist.shouldTint(0.5, nil, nil))
	t.ok(AimAssist.shouldTint(0.5, "Legendary", false))
	t.ok(not AimAssist.shouldTint(0, nil, nil), "nothing painted yet")
	t.ok(not AimAssist.shouldTint(nil, nil, nil))
	t.ok(not AimAssist.shouldTint(1, "Secret", false), "the whale case")
	t.ok(not AimAssist.shouldTint(1, "Mythic", nil))
	t.ok(not AimAssist.shouldTint(1, nil, true), "Revealed flag")
end)

return t.finish()
