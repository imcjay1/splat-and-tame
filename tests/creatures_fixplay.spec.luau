--!strict
-- QA fix round: effects budget for baked creature emitters, held-fire safety, rotation-safe pen footprint.
local fs = require("@lune/fs")
local t = require("./lib/t")
local EmitterBudget = require("../src/Client/Blaster/EmitterBudget")
local HeldGuard = require("../src/Client/Blaster/HeldGuard")
local FxMath = require("../src/Client/Blaster/FxMath")
local PenFootprint = require("../src/Server/Creatures/PenFootprint")
local W = require("../src/Client/Pen/PenWander")

------------------------------------------------------------------ pure files
for _, f in { "src/Client/Blaster/EmitterBudget.luau", "src/Client/Blaster/HeldGuard.luau", "src/Server/Creatures/PenFootprint.luau" } do
	t.test("pure: " .. f, function()
		local src = fs.readFile(f)
		t.ok(not string.find(src, "require%("), "no require")
		t.ok(not string.find(src, "game:"), "no game")
		t.ok(not string.find(src, "Instance%.new"), "no Instance")
	end)
end

------------------------------------------------------------------ emitter budget
t.test("Low effects keeps 30 percent, normal keeps all", function()
	t.near(EmitterBudget.scale(false, nil, 1), 1, 1e-9)
	t.near(EmitterBudget.scale(true, nil, 1), 0.3, 1e-9)
	t.ok(EmitterBudget.scale(true, 8, 1) <= 0.4, "checklist 6.4: 40 percent or less")
end)

t.test("low graphics quality and Low effects: the lower wins", function()
	t.near(EmitterBudget.scale(false, 2, 1), 0.25, 1e-9)
	t.near(EmitterBudget.scale(true, 1, 1), 0.25, 1e-9)
	t.near(EmitterBudget.scale(true, 0, 1), 0.3, 1e-9, "quality 0 is unknown")
end)

t.test("pen copies take the aura strength on top", function()
	t.near(EmitterBudget.scale(false, nil, 0.25), 0.25, 1e-9)
	t.near(EmitterBudget.scale(true, nil, 0.25), 0.075, 1e-9)
	t.eq(EmitterBudget.scale(true, nil, 0), 0)
	t.near(EmitterBudget.scale(false, nil, 5), 1, 1e-9, "strength clamps to 1")
end)

t.test("scaling is base * scale, so re-applying never compounds", function()
	local base = 38.4
	local rate = base
	for _ = 1, 5 do
		rate = EmitterBudget.rate(base, EmitterBudget.scale(true, nil, 1))
	end
	t.near(rate, 11.52, 1e-9)
	t.near(EmitterBudget.rate(base, EmitterBudget.scale(false, nil, 1)), base, 1e-9, "turning Low off restores the authored rate")
end)

t.test("the tester's live mix drops to 40 percent or less", function()
	-- Voltstripe FxSparks 38.4, Shardhorn FxSparkles 24, Nimbusneck FxMist 14.4, AmbientBox 8, PenSparkles 7
	local baked = { 38.4, 24, 14.4 }
	local total, low = 0, 0
	for _, r in baked do
		total += r
		low += EmitterBudget.rate(r, EmitterBudget.scale(true, nil, 1))
	end
	total += 15
	low += 15 * 0.4
	t.ok(low / total <= 0.4, "got " .. low / total)
end)

t.test("lights dim, trails drop, signature changes with the budget", function()
	t.eq(EmitterBudget.lightScale(true), 0.5)
	t.eq(EmitterBudget.lightScale(false), 1)
	t.eq(EmitterBudget.trailsOn(true, 1), false)
	t.eq(EmitterBudget.trailsOn(false, 1), true)
	t.eq(EmitterBudget.trailsOn(false, 0), false)
	t.ok(EmitterBudget.signature(true, nil, 1) ~= EmitterBudget.signature(false, nil, 1))
	t.eq(EmitterBudget.signature(true, nil, 1), EmitterBudget.signature(true, nil, 1))
end)

t.test("aura rate scale agrees with the emitter budget", function()
	t.eq(FxMath.rateScale(true, nil), EmitterBudget.LOW_SCALE)
	t.eq(FxMath.rateScale(false, 2), EmitterBudget.QUALITY_SCALE)
end)

------------------------------------------------------------------ held guard
t.test("touch safety stop only fires while held and quiet", function()
	t.eq(HeldGuard.touchIdleExpired(false, 0, 100), false)
	t.eq(HeldGuard.touchIdleExpired(true, 98, 100), false)
	t.eq(HeldGuard.touchIdleExpired(true, 90, 100), true)
	t.eq(HeldGuard.touchIdleExpired(true, 95, 100), true, "exactly at the limit releases")
	t.eq(HeldGuard.touchIdleExpired(true, 97, 100, 2), true, "custom limit")
end)

t.test("finished input states and engine button state release", function()
	t.eq(HeldGuard.stateFinished("End"), true)
	t.eq(HeldGuard.stateFinished("Cancel"), true)
	t.eq(HeldGuard.stateFinished("Begin"), false)
	t.eq(HeldGuard.stateFinished("Change"), false)
	t.eq(HeldGuard.mouseStillHeld(true, false), false)
	t.eq(HeldGuard.mouseStillHeld(true, true), true)
	t.eq(HeldGuard.mouseStillHeld(false, true), false)
	t.eq(HeldGuard.pressClearsHold(true), true)
	t.eq(HeldGuard.pressClearsHold(false), false)
end)

t.test("every release reason the controller uses exists", function()
	local src = fs.readFile("src/Client/Blaster/BlasterController.luau")
	for name in string.gmatch(src, "HeldGuard%.Reasons%.(%w+)") do
		t.ok((HeldGuard.Reasons :: any)[name] ~= nil, name)
	end
	for _, needle in { "WindowFocusReleased", "TextBoxFocused", "Humanoid", "Died", "CharacterRemoving", "IsMouseButtonPressed" } do
		t.ok(string.find(src, needle, 1, true) ~= nil, needle)
	end
end)

------------------------------------------------------------------ pen footprint
t.test("the tester's whale: 5.3 x 7 is over the cap at some yaw, and is shrunk", function()
	t.ok(PenFootprint.worstExtent(5.3, 7) > 7)
	local f = PenFootprint.orientedFactor(5.3, 7, 7)
	t.ok(f < 1)
	t.ok(PenFootprint.worstExtent(5.3 * f, 7 * f) <= 7)
end)

t.test("largest horizontal extent is 7 or less at every yaw after the fit", function()
	local sizes = { { 5.3, 7 }, { 20, 14 }, { 6.6, 4.9 }, { 4.9, 7 }, { 12, 12 }, { 3, 2 }, { 7, 7 }, { 0.5, 30 } }
	for _, sz in sizes do
		local f = PenFootprint.orientedFactor(sz[1], sz[2], PenFootprint.MAX_EXTENT)
		t.ok(f <= 1)
		for i = 0, 720 do
			local yaw = math.rad(i * 0.5)
			local wx, wz = PenFootprint.extentAtYaw(sz[1] * f, sz[2] * f, yaw)
			t.ok(wx <= 7 and wz <= 7, string.format("%.1f x %.1f at yaw %.1f gave %.3f x %.3f", sz[1], sz[2], i * 0.5, wx, wz))
		end
	end
end)

t.test("small creatures are not grown or touched", function()
	t.eq(PenFootprint.orientedFactor(3, 2, 7), 1)
	t.eq(PenFootprint.orientedFactor(0, 0, 7), 1)
	t.eq(PenFootprint.orientedFactor(4.9, 4.9, 7), 1, "diagonal 6.93 fits")
end)

t.test("extent at yaw: axis aligned and 45 degrees", function()
	local wx, wz = PenFootprint.extentAtYaw(5, 3, 0)
	t.near(wx, 5, 1e-9)
	t.near(wz, 3, 1e-9)
	local dx = PenFootprint.extentAtYaw(5, 3, math.pi / 4)
	t.near(dx, 8 / math.sqrt(2), 1e-9)
	t.near(PenFootprint.safeRadius(3, 4), 2.5, 1e-9)
end)

------------------------------------------------------------------ pen wander keeps capped Secrets inside
local function seeded(seed: number): () -> number
	local s = seed
	return function()
		s = (s * 1103515245 + 12345) % 2147483648
		return s / 2147483648
	end
end

t.test("a capped Secret never leaves the fence while wandering, at any yaw", function()
	for _, penYaw in { 0, 0.6, 2.1 } do
		for _, size in { { 5.3, 7 }, { 20, 14 }, { 6.6, 4.9 } } do
			local f = PenFootprint.orientedFactor(size[1], size[2], PenFootprint.MAX_EXTENT)
			local sx, sz = size[1] * f, size[2] * f
			local radius = PenFootprint.safeRadius(sx, sz)
			local rect = W.rect(10, -4, 28, 28, penYaw)
			local rand = seeded(7 + math.floor(penYaw * 10))
			local params = W.params(radius + 0.5)
			local hx, hz = W.randomPoint(rect, radius + 1, rand)
			local s = W.new(hx, hz, rand() * 6.28, rand, params)
			for _ = 1, 4000 do
				W.step(s, 1 / 20, params, rect, rand, nil, nil)
				for _, cx in { -0.5, 0.5 } do
					for _, cz in { -0.5, 0.5 } do
						-- CFrame.Angles(0, yaw, 0) applied to a local corner
						local lx, lz = cx * sx, cz * sz
						local wx = s.x + lx * math.cos(s.yaw) + lz * math.sin(s.yaw)
						local wz = s.z - lx * math.sin(s.yaw) + lz * math.cos(s.yaw)
						t.ok(W.contains(rect, wx, wz, 0), string.format("corner outside the fence at %.2f, %.2f", wx, wz))
					end
				end
			end
		end
	end
end)

return t.finish()
