--!strict
-- World systems: cooldowns, travel decisions, bounce pad sanity, glider rules, walk speed.
local t = require("./lib/t")
local Cooldown = require("../src/Server/World/Cooldown")
local TravelLogic = require("../src/Server/World/TravelLogic")
local BounceLogic = require("../src/Server/World/BounceLogic")
local GliderLogic = require("../src/Server/World/GliderLogic")
local WalkSpeedLogic = require("../src/Server/World/WalkSpeedLogic")
local Economy = require("../src/Shared/Config/Economy") :: any
local Islands = require("../src/Shared/Config/Islands") :: { any }
local Pets = require("../src/Shared/Config/Pets") :: any

t.test("the travel cooldown is 3 s (Economy.stage.travelCooldownSeconds)", function()
	local cd = Cooldown.new(Economy.stage.travelCooldownSeconds)
	t.eq(cd.seconds, 3)
	local ok, left = Cooldown.try(cd, 1, 10)
	t.ok(ok)
	t.eq(left, 0)
	local ok2, left2 = Cooldown.try(cd, 1, 11)
	t.eq(ok2, false)
	t.near(left2, 2, 1e-9)
	local ok3 = Cooldown.try(cd, 1, 12.99)
	t.eq(ok3, false)
	local ok4 = Cooldown.try(cd, 1, 13)
	t.eq(ok4, true, "ready exactly at 3 s")
end)

t.test("cooldown is per key", function()
	local cd = Cooldown.new(3)
	t.ok((Cooldown.try(cd, "a", 0)))
	t.ok((Cooldown.try(cd, "b", 0.1)))
	t.eq((Cooldown.try(cd, "a", 0.2)), false)
end)

t.test("a failed try does not restart the cooldown", function()
	local cd = Cooldown.new(3)
	Cooldown.try(cd, 1, 0)
	Cooldown.try(cd, 1, 2)
	t.eq((Cooldown.try(cd, 1, 3)), true)
end)

t.test("busy hold blocks even when the cooldown is over, and never shortens", function()
	local cd = Cooldown.new(3)
	Cooldown.hold(cd, 1, 20)
	local ok, left = Cooldown.try(cd, 1, 10)
	t.eq(ok, false)
	t.near(left, 10, 1e-9)
	Cooldown.hold(cd, 1, 15)
	t.near(Cooldown.remaining(cd, 1, 10), 10, 1e-9)
	t.eq((Cooldown.try(cd, 1, 20)), true)
	Cooldown.hold(cd, 2, 99)
	Cooldown.release(cd, 2)
	t.eq((Cooldown.try(cd, 2, 0)), true)
end)

t.test("forget clears a leaving player", function()
	local cd = Cooldown.new(3)
	Cooldown.try(cd, 1, 0)
	Cooldown.hold(cd, 1, 50)
	Cooldown.forget(cd, 1)
	t.eq((Cooldown.try(cd, 1, 0.5)), true)
end)

t.test("travel: Invalid, Busy, Locked, Ok in that order", function()
	local base = { known = true, isHome = false, unlocked = true, visited = true, alive = true }
	t.eq(TravelLogic.decide(base), "Ok")
	t.eq(TravelLogic.decide({ known = false, isHome = false, unlocked = true, visited = true, alive = true }), "Invalid")
	t.eq(TravelLogic.decide({ known = true, isHome = false, unlocked = true, visited = false, alive = true }), "Ok", "unlocked is enough; no prior visit needed")
	t.eq(TravelLogic.decide({ known = true, isHome = false, unlocked = false, visited = true, alive = true }), "Locked")
	t.eq(TravelLogic.decide({ known = true, isHome = false, unlocked = true, visited = true, alive = false }), "Busy")
	t.eq(TravelLogic.decide({ known = true, isHome = true, unlocked = false, visited = false, alive = true }), "Ok", "Home always works")
end)

t.test("bounce velocity: clamped, rejects junk", function()
	t.eq(BounceLogic.sanitise(nil), nil)
	t.eq(BounceLogic.sanitise({ x = 0, y = 0, z = 0 }), nil)
	t.eq(BounceLogic.sanitise({ x = 0 / 0, y = 50, z = 0 }), nil)
	t.eq(BounceLogic.sanitise({ x = math.huge, y = 50, z = 0 }), nil)
	local ok = BounceLogic.sanitise({ x = 0, y = 80, z = 0 })
	t.eq((ok :: any).y, 80)
	local big = BounceLogic.sanitise({ x = 0, y = 1000, z = 0 })
	t.near((big :: any).y, BounceLogic.MAX_SPEED, 1e-9)
	local diag = BounceLogic.sanitise({ x = 3000, y = 4000, z = 0 })
	t.near(math.sqrt((diag :: any).x ^ 2 + (diag :: any).y ^ 2), BounceLogic.MAX_SPEED, 1e-6)
	t.near((diag :: any).y / (diag :: any).x, 4 / 3, 1e-9, "direction kept")
end)

t.test("bounce pad: only when standing on it", function()
	local pad = { x = 10, y = 5, z = 10 }
	local size = { x = 8, y = 1, z = 8 }
	t.eq(BounceLogic.onPad(pad, size, { x = 10, y = 8, z = 10 }), true)
	t.eq(BounceLogic.onPad(pad, size, { x = 13, y = 8, z = 10 }), true)
	t.eq(BounceLogic.onPad(pad, size, { x = 40, y = 8, z = 10 }), false, "across the map")
	t.eq(BounceLogic.onPad(pad, size, { x = 10, y = 60, z = 10 }), false, "far above")
	t.eq(BounceLogic.onPad(pad, size, { x = 10, y = -20, z = 10 }), false, "far below")
end)

t.test("glider: next island by order, none after the last or from Home", function()
	t.eq(GliderLogic.nextIsland(Islands, "Meadow"), "Candy")
	t.eq(GliderLogic.nextIsland(Islands, "Candy"), "Crystal")
	t.eq(GliderLogic.nextIsland(Islands, "Crystal"), "Storm")
	t.eq(GliderLogic.nextIsland(Islands, "Storm"), nil)
	t.eq(GliderLogic.nextIsland(Islands, "Home"), nil)
	t.eq(GliderLogic.nextIsland(Islands, "Nowhere"), nil)
	t.eq(GliderLogic.landingStageId("Candy"), "Candy_01")
	t.eq(GliderLogic.GLIDE_SECONDS, 4)
end)

t.test("glider start rules", function()
	local ok = { nextIsland = "Candy", landingUnlocked = true, gliding = false, alive = true, distance = 3 }
	t.eq(GliderLogic.canStart(ok), "Ok")
	t.eq(GliderLogic.canStart({ nextIsland = "Candy", landingUnlocked = false, gliding = false, alive = true, distance = 3 }), "Locked")
	t.eq(GliderLogic.canStart({ nextIsland = nil, landingUnlocked = true, gliding = false, alive = true, distance = 3 }), "Invalid")
	t.eq(GliderLogic.canStart({ nextIsland = "Candy", landingUnlocked = true, gliding = true, alive = true, distance = 3 }), "Busy")
	t.eq(GliderLogic.canStart({ nextIsland = "Candy", landingUnlocked = true, gliding = false, alive = false, distance = 3 }), "Busy")
	t.eq(GliderLogic.canStart({ nextIsland = "Candy", landingUnlocked = true, gliding = false, alive = true, distance = 90 }), "TooFar")
end)

t.test("walk speed from the Speed pet buff", function()
	local cap = Pets.caps.Speed
	t.eq(WalkSpeedLogic.speed(16, 0, cap), 16)
	t.eq(WalkSpeedLogic.speed(16, 0.25, cap), 20)
	t.eq(WalkSpeedLogic.speed(16, cap, cap), 22.4)
	t.eq(WalkSpeedLogic.speed(16, 5, cap), 22.4, "over the cap")
	t.eq(WalkSpeedLogic.speed(16, -1, cap), 16, "negative ignored")
	t.eq(WalkSpeedLogic.speed(16, 0 / 0, cap), 16)
	t.eq(WalkSpeedLogic.speed(16, nil, cap), 16)
	t.eq(WalkSpeedLogic.speed(16, "fast", cap), 16)
	t.eq(WalkSpeedLogic.needsUpdate(16, 16.04), false)
	t.eq(WalkSpeedLogic.needsUpdate(16, 20), true)
end)

-- QA round 2: bounce pads launch from the owning client (server writes moved the character 0 studs).
do
	local BounceArc = require("../src/Client/World/BounceArc")
	local launch = { x = 12, y = 60, z = -30 }

	t.test("bounce arc: the horizontal part is re-applied while airborne, vertical left to gravity", function()
		local out = BounceArc.step(launch, { x = 9, y = 41, z = -22 }, 0.5, false)
		t.ok(out ~= nil)
		if out then
			t.eq(out.x, 12); t.eq(out.z, -30); t.eq(out.y, 41)
		end
	end)

	t.test("bounce arc: the hold ends on landing, but not on the launch frame", function()
		t.ok(BounceArc.step(launch, { x = 12, y = 60, z = -30 }, 0.05, true) ~= nil, "still on the pad the first frames")
		t.eq(BounceArc.step(launch, { x = 0, y = 0, z = 0 }, 0.8, true), nil)
	end)

	t.test("bounce arc: the hold times out at 1.5 s and stops when a wall blocks the drift", function()
		t.eq(BounceArc.step(launch, { x = 12, y = -20, z = -30 }, 1.5, false), nil)
		t.ok(BounceArc.step(launch, { x = 12, y = -20, z = -30 }, 1.4, false) ~= nil)
		t.eq(BounceArc.step(launch, { x = 0.5, y = 10, z = -1 }, 0.6, false), nil, "stalled against a wall")
		t.ok(BounceArc.step(launch, { x = 0.5, y = 10, z = -1 }, 0.1, false) ~= nil, "too early to call it blocked")
	end)

	t.test("bounce arc: clamp rejects non-finite and zero, caps the magnitude at 150", function()
		t.eq(BounceArc.clamp({ x = 0 / 0, y = 1, z = 1 }), nil)
		t.eq(BounceArc.clamp({ x = 0, y = 0, z = 0 }), nil)
		t.eq(BounceArc.clamp({ x = math.huge, y = 1, z = 1 }), nil)
		local c = BounceArc.clamp({ x = 300, y = 0, z = 400 })
		t.ok(c ~= nil)
		if c then
			t.near(math.sqrt(c.x * c.x + c.z * c.z), 150, 1e-6)
		end
		t.eq(BounceArc.clamp(nil), nil)
	end)

	t.test("bounce arc: apex and range match the ballistic formulas (Meadow_03 pad vy 92 reaches ~ 13 + 21)", function()
		t.near(BounceArc.apexHeight(60, 196.2), 60 * 60 / (2 * 196.2), 1e-9)
		t.eq(BounceArc.apexHeight(-5, 196.2), 0)
		t.near(BounceArc.rangeAtLaunchHeight({ x = 30, y = 60, z = 40 }, 196.2), 50 * (120 / 196.2), 1e-9)
		t.eq(BounceArc.rangeAtLaunchHeight({ x = 30, y = 0, z = 40 }, 196.2), 0)
	end)
end

return t.finish()
