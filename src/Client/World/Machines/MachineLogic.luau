--!strict
-- How every podium, stand and machine moves (premium12, docs/machines12.md). Pure: no requires, no Roblox globals.
-- KEEP TO THE SUBSET tools/voxel/defs/machines/_film.py can read (locals, arithmetic, if, return): the filmstrips are
-- drawn by running this very file, so what was looked at is what ships.
--
--   Logic.pose(kind, part, index, t, near, use, grow, on, look) -> x, y, z, rx, ry, rz [, scale]
--     studs and radians about the part's joint, inside its parent; turns are yaw, then pitch, then roll
--     t     shared clock, seconds          near  0..1, a player is close
--     use   seconds since the last use      grow  1..3, the upgrade's size
--     on    0..1, the machine's own state   look  yaw to the player, radians (only where a head turns)
-- Every loop ends where it began: poses at s = 0 and s = PERIOD match (turns may differ by whole turns).

local Logic = {}

Logic.PERIOD = { FireRate = 8, BlasterRange = 9, PaintStrength = 6, PenSpace = 8, PetPower = 6, PetRange = 7, Forge = 10, Skill = 12, Podium123 = 9, PortalMeadow = 10, PortalCandy = 8, PortalCrystal = 9, PortalStorm = 9, Rebirth = 10, Gift = 5, Luck = 8, Index = 7, Nest = 6, Showcase = 12, SpawnPad = 6, Chest = 6, Waypoint = 6, Bounce = 5, StoreA = 16, StoreB = 24 }
-- how long the performance after a use lasts
Logic.USE = { FireRate = 1.6, BlasterRange = 1.8, PaintStrength = 1.8, PenSpace = 1.8, PetPower = 1.7, PetRange = 1.8, Forge = 2.6, Skill = 2.4, Rebirth = 2.8, Gift = 2.2, Luck = 3.3, Nest = 1.6, SpawnPad = 1.4, Chest = 1.2, Waypoint = 1.4, Bounce = 0.9 }

local PI = math.pi
local TAU = math.pi * 2
local sin = math.sin
local cos = math.cos
local exp = math.exp

local function clamp01(v: number): number
	return math.clamp(v, 0, 1)
end
-- 0..1 across [a, b]
local function seg(s: number, a: number, b: number): number
	return math.clamp((s - a) / (b - a), 0, 1)
end
local function smooth(k: number): number
	local c = math.clamp(k, 0, 1)
	return c * c * (3 - 2 * c)
end
-- fast start, soft stop
local function out(k: number): number
	local c = 1 - math.clamp(k, 0, 1)
	return 1 - c * c * c
end
-- slow start, hard stop: things that fall or slam
local function fall(k: number): number
	local c = math.clamp(k, 0, 1)
	return c * c * c
end
-- 0 to 1 past the mark and back, like a drawer on a spring; k in seconds since it was let go
local function spring(k: number, rate: number, stiff: number): number
	return if k <= 0 then 0 else 1 - exp(-k * stiff) * cos(k * rate)
end
-- a knock that rings and dies; 0 before it happens
local function ring(k: number, rate: number, stiff: number): number
	return if k <= 0 then 0 else exp(-k * stiff) * sin(k * rate)
end
-- up and back down between a and b
local function hump(s: number, a: number, b: number): number
	return if s <= a or s >= b then 0 else sin(PI * (s - a) / (b - a))
end
Logic.smooth = smooth
-- 0 to 1 with a little run past the mark; ends exactly on it
local function back(k: number): number
	local c = math.clamp(k, 0, 1) - 1
	return 1 + 2.7 * c * c * c + 1.7 * c * c
end
-- n clicks between a and b, each with its own overshoot: a ratchet
local function notches(s: number, a: number, b: number, n: number): number
	local x = seg(s, a, b) * n
	local done = math.floor(x)
	return if done >= n then n else done + back((x - done) / 0.55)
end
-- how much of a performance shows, d seconds long: in at once, out softly
local function over(use: number, d: number): number
	return if use >= d then 0 else smooth(use / 0.12) * (1 - smooth((use - d + 0.35) / 0.35))
end
local function mix(a: number, b: number, w: number): number
	return a + (b - a) * w
end

------------------------------------------------------------------------ upgrade stands

-- Fire Rate. Shot n (0..11) leaves at 0.4 + 4.8 * sqrt(n / 12): the gaps shrink from 1.4 s to 0.2 s.
local SHOTS = 12
local FLY = 0.42
local function shotTime(n: number): number
	return 0.4 + 4.8 * (n / SHOTS) ^ 0.5
end
local function lastShot(s: number): number
	local x = clamp01((s - 0.4) / 4.8)
	return if s < 0.4 then -1 else math.min(SHOTS - 1, math.floor(SHOTS * x * x + 0.000001))
end
local function fireRate(part: string, i: number, t: number, near: number, use: number, grow: number): ...number
	local s = t % 8
	local n = lastShot(s)
	local since = if n < 0 then 9 else s - shotTime(n)
	-- bought: five quick shots from 0.35 s
	local burst = use < 1.5
	if burst then
		n = if use < 0.35 then -1 else math.min(4, math.floor((use - 0.35) / 0.13))
		since = if n < 0 then 9 else use - 0.35 - n * 0.13
	end
	if part == "Gun" then
		local shake = if use < 0.35 then 0.05 * sin(use * 90) else 0
		local kick = 0.3 * exp(-since * 13) * (if since < 9 then 1 else 0)
		return -kick + shake, 0, 0, 0, 0, 0.05 * near * sin(t * 1.7) + 0.35 * kick + 0.03 * sin(s * TAU / 8)
	elseif part == "Rotor" then
		local turn = 6 * seg(s, 0.4, 5.2) ^ 2.2 + 2 * out(seg(s, 5.2, 7.4))
		local extra = if use < 1.6 then 4 * smooth(use / 1.6) else 0
		return 0.5 * (grow - 1), 0, 0, TAU * (turn + extra), 0, 0
	elseif part == "Lid" then
		-- cools down: pops, flaps twice, falls shut
		local open = smooth(seg(s, 5.4, 5.6)) * (1 - fall(seg(s, 6.9, 7.15)))
		local flap = 0.12 * sin((s - 5.4) * 17) * open
		return 0, 0, 0, 0, 0, open * 0.95 + flap + 0.05 * hump(s, 7.15, 7.4)
	elseif part == "Bucket" then
		local hit = since - FLY
		if hit < 0 then
			hit = if burst then hit + 0.13 else (if n > 0 then s - shotTime(n - 1) - FLY else 9)
		end
		local jolt = ring(hit, 26, 8)
		local jump = if burst and use > 1.05 then 0.7 * hump(use, 1.05, 1.45) else 0
		return 0.12 * jolt, jump, 0, 0, 0, -0.13 * jolt
	elseif part == "Shot" then
		-- blob i carries every third shot; between flights it hides inside the gun
		local m = -1
		if n >= 0 then
			m = n - (n + 4 - i) % 3
		end
		if m < 0 then
			return 0, 0, 0, 0, 0, 0
		end
		local u = if burst then (use - 0.35 - m * 0.13) / 0.3 else (s - shotTime(m)) / FLY
		if u >= 1 then
			return 0, 0, 0, 0, 0, 0
		end
		-- along the barrel first, then a hop into the bucket
		local hop = clamp01((u - 0.45) / 0.55)
		return 4 * math.min(1, u / 0.45) + 2.25 * hop, 11 * hop * (1 - hop) - 0.9 * hop, 0, hop * 4, 0, hop * 6
	end
	return 0, 0, 0, 0, 0, 0
end

-- Range. The tubes come out at 0.8 and 1.7 s and snap home at 7.2 s.
local function blasterRange(part: string, t: number, near: number, use: number, grow: number): ...number
	local s = t % 9
	local w = over(use, 1.8)
	local reach = 1 + 0.3 * grow -- the lens stays over its own plot, whatever the level
	if part == "Tube" then
		local wind = -0.1 * hump(s, 0.2, 0.9)
		local scan = smooth(seg(s, 2.4, 3)) * (1 - smooth(seg(s, 6.4, 6.9)))
		local nod = 0.16 * sin((s - 2.4) * 1.9) * scan
		local spot = 0.14 * spring(s - 6.1, 16, 7) * (1 - smooth(seg(s, 6.9, 7.2)))
		local kick = 0.12 * ring(s - 7.4, 22, 6) + 0.1 * w * ring(use - 0.55, 24, 5)
		return -0.25 * hump(s, 7.3, 7.6), 0, 0, 0, 0.3 * sin((s - 2.4) * 1.25) * scan * (1 - 0.5 * near), 0.12 + 0.12 * near + wind + nod + spot + kick - 0.18 * w * hump(use, 0, 0.5)
	elseif part == "Tube1" or part == "Tube2" then
		local first = part == "Tube1"
		local a = if first then 0.8 else 1.7
		local b = if first then 7.35 else 7.2
		local x = reach * spring(s - a, 13, 6) * (1 - fall(seg(s, b, b + 0.2)))
		local perf = (reach + 0.2) * spring(use - (if first then 0.4 else 0.55), 17, 8) * (1 - fall(seg(use, 1.45, 1.65)))
		return mix(x, perf, w), 0, 0, 0, 0, 0
	elseif part == "Crank" then
		local turns = 2 * smooth(seg(s, 0.8, 2.5)) - 2 * out(seg(s, 7.15, 8.3))
		return 0, 0, 0, 0, 0, -TAU * (turns + 2 * smooth(use / 1.7) * (if use < 1.8 then 1 else 0))
	end
	return 0, 0, 0, 0, 0, 0
end

-- Paint Power. The plate's height over the blob in studs; below 0 it is squeezing.
local function plate(s: number, near: number, use: number): number
	local lift = mix(0.4, 1.2 + 0.3 * near, smooth(seg(s, 0.8, 2.2)))
	local shake = 0.05 * sin(s * 70) * smooth(seg(s, 2.2, 2.6)) * (1 - seg(s, 2.86, 2.9))
	local down = mix(lift + shake, -1, fall(seg(s, 2.9, 3.05)))
	local y = down + 0.35 * hump(s, 3.05, 3.25) + 1.4 * smooth(seg(s, 4, 5.4))
	local perf = mix(mix(0.4, 1.5, out(seg(use, 0, 0.3))), -0.8, fall(seg(use, 0.32, 0.45)))
	perf = mix(mix(perf, 1.5, out(seg(use, 0.55, 0.9))), -1.1, fall(seg(use, 0.95, 1.08)))
	return mix(y, perf, over(use, 1.8))
end
local function paintPress(part: string, i: number, t: number, near: number, use: number, grow: number): ...number
	local s = t % 6
	local y = plate(s, near, use)
	if part == "Ram" then
		return 0, y, 0, 0, 0, 0
	elseif part == "Blob" then
		return 0, math.min(0, y), 0, 0, 0, 0
	elseif part == "SquirtL" or part == "SquirtR" then
		-- shoots out with the slam, sags, creeps back under the plate as it lifts
		local go = 1.35 * spring(s - 3.02, 11, 6) * (1 - smooth(seg(s, 4.1, 5.8)))
		local perf = 1.1 * out(seg(use, 0.42, 0.6)) + 0.9 * out(seg(use, 1.05, 1.25))
		local x = mix(go, perf, over(use, 1.8))
		local side = if part == "SquirtL" then -1 else 1
		return side * 0.55 * x, -0.1 * x - 0.03, 1.15 * x - 0.04, 0.12 * x, 0, 0
	elseif part == "Weight" then
		-- weight 1 comes up at size 2, weight 2 under it at size 3; both hop when the plate lands
		local up = if i == 1 then clamp01(grow - 1) + clamp01(grow - 2) else clamp01(grow - 2)
		local hop = up * (0.16 * hump(s, 3.05, 3.3 + 0.05 * i) + 0.3 * hump(use, 1.06, 1.4))
		return 0, up + hop - 0.1, 0, 0, 0.5 * i, 0
	end
	return 0, 0, 0, 0, 0, 0
end

-- Pen Space. The pup bumps the left side at 1.4 s and the right side at 3.8 s.
local function penSpace(part: string, t: number, near: number, use: number, grow: number): ...number
	local s = t % 8
	local w = over(use, 1.8)
	local wide = 0.4 * (grow - 1)
	local home = 1 - smooth(seg(s, 6.2, 7.6))
	if part == "FenceL" then
		local gave = 0.6 * spring(s - 1.4, 15, 7) * home
		return -wide - mix(gave, 0.9 * spring(use - 0.3, 15, 5), w), 0, 0, 0, 0, 0.14 * ring(s - 1.4, 20, 6)
	elseif part == "FenceR" then
		local gave = 0.6 * spring(s - 3.8, 15, 7) * home
		return wide + mix(gave, 0.9 * spring(use - 0.3, 15, 5), w), 0, 0, 0, 0, -0.14 * ring(s - 3.8, 20, 6)
	elseif part == "Pup" then
		local left = smooth(seg(s, 0.5, 1.4)) * (1 - out(seg(s, 1.42, 2)))
		local right = smooth(seg(s, 2.9, 3.8)) * (1 - out(seg(s, 3.82, 4.4)))
		local x = (1 + wide) * (right - left)
		local hops = 0.45 * math.abs(sin(PI * 3 * seg(s, 0.5, 1.4))) + 0.45 * math.abs(sin(PI * 3 * seg(s, 2.9, 3.8)))
			+ 0.5 * hump(s, 1.42, 2) + 0.5 * hump(s, 3.82, 4.4)
		local joy = hump(s, 5, 5.7)
		local crouch = -0.12 * hump(s, 4.75, 5.02)
		local flip = if use < 1.8 then smooth(seg(use, 0.35, 1.05)) else 0
		local face = -0.7 * hump(s, 0.3, 2) + 0.7 * hump(s, 2.7, 4.4)
		return x * (1 - w), hops * (1 - w) + (1.3 + 0.6 * near) * joy + crouch + 2.4 * hump(use, 0.35, 1.05), 0,
			-TAU * flip, face * (1 - w) + TAU * smooth(seg(s, 5, 5.7)), 0.22 * (ring(s - 1.4, 16, 5) - ring(s - 3.8, 16, 5)) * (1 - w)
	end
	return 0, 0, 0, 0, 0, 0
end

-- Pet Power. How high the bar is off its hooks.
local function press(s: number, near: number): number
	local up = 1.9 * smooth(seg(s, 0.9, 1.9)) - 0.12 * hump(s, 1.2, 1.7) -- the sticking point
	local shake = 0.035 * sin(s * 60) * hump(s, 1.7, 2.8)
	local down = 1 - smooth(seg(s, 2.8, 3.8))
	return (up + shake) * down + 0.18 * hump(s, 3.8, 4) + near * 1.3 * smooth(seg(s, 4.3, 4.7)) * (1 - smooth(seg(s, 4.8, 5.3)))
end
local function petPower(part: string, t: number, near: number, use: number, grow: number): ...number
	local s = t % 6
	local w = over(use, 1.7)
	local y = press(s, near)
	local slide = 0.75 * clamp01(grow - 1) + 0.5 * clamp01(grow - 2) -- the small discs come out of the big ones
	if part == "Bar" then
		-- thrown: away at 0.3 s, back in the paw at 1.1 s
		local air = 1.2 * smooth(seg(use, 0.05, 0.3)) + 2.2 * hump(use, 0.3, 1.1) - 1.2 * smooth(seg(use, 1.1, 1.5)) - 0.3 * hump(use, 1.1, 1.35)
		local flip = if use < 1.7 then smooth(seg(use, 0.3, 1.1)) else 0
		return 0, mix(y, air, w), 0, TAU * flip, 0, 0.03 * sin(s * 47) * hump(s, 1.6, 2.8) * (1 - w)
	elseif part == "Paw" then
		local reachUp = -0.35 * hump(s, 0.2, 0.9)
		local air = 1.2 * smooth(seg(use, 0.05, 0.3)) - 0.5 * hump(use, 0.35, 0.9) - 1.2 * smooth(seg(use, 1.1, 1.5)) - 0.4 * hump(use, 1.1, 1.35)
		return 0, mix(y + reachUp, air, w), 0, 0, 0, 0.06 * hump(s, 4, 5.8) * sin(s * 9) * (1 - near) * (1 - w)
	elseif part == "WeightL" then
		return 0.25 - slide, 0, 0, 0, 0, 0
	elseif part == "WeightR" then
		return slide - 0.25, 0, 0, 0, 0, 0
	end
	return 0, 0, 0, 0, 0, 0
end

-- Pet Range. The ring goes out at 2.6 s; something answers at 3.5 s.
local function petRange(part: string, t: number, near: number, use: number, grow: number, look: number): ...number
	local s = t % 7
	local w = over(use, 1.8)
	if part == "Head" then
		local yaw = -0.6 * smooth(seg(s, 0.2, 0.7)) + 1.2 * smooth(seg(s, 1.3, 1.8)) - 0.6 * smooth(seg(s, 2.2, 2.5))
			+ 0.5 * spring(s - 3.5, 14, 8) * (1 - smooth(seg(s, 5.6, 6.2)))
		local up = 0.35 * hump(s, 2.35, 2.7) + 0.25 * spring(s - 3.5, 14, 8) * (1 - smooth(seg(s, 5.6, 6.2))) + 0.3 * hump(use, 0.1, 1.2)
		local turn = if use < 1.8 then TAU * smooth(seg(use, 0.15, 1.3)) else 0
		local tilt = 0.16 * smooth(seg(s, 4.3, 4.6)) * (1 - smooth(seg(s, 5.4, 5.7)))
		return 0, up, 0, -0.08 * near, mix(yaw, look, 0.85 * near) * (1 - w) + turn, tilt
	elseif part == "EarL" or part == "EarR" then
		local side = if part == "EarL" then -1 else 1
		local prick = spring(s - 3.05, 18, 7) * (1 - smooth(seg(s, 5.8, 6.4)))
		local flick = 0.3 * hump(s, 1 + 0.2 * side, 1.25 + 0.2 * side)
		return 0, 0, 0, 0, 0, side * (0.08 + 2.3 * math.max(prick, 0.9 * near, w) + flick)
	elseif part == "Ring" then
		local size = (0.5 + 0.18 * grow) * out(seg(s, 2.6, 3.4)) * (1 - smooth(seg(s, 3.5, 4.2)))
		local perf = (0.6 + 0.2 * grow) * (out(seg(use, 0.1, 0.6)) * (1 - smooth(seg(use, 0.6, 0.8))) + out(seg(use, 0.85, 1.3)) * (1 - smooth(seg(use, 1.4, 1.75))))
		local dip = -0.2 * hump(s, 2.35, 2.62)
		return 0, dip + 0.1 * sin(TAU * s / 7), 0, 0.1 * sin(TAU * 2 * s / 7), 0, 0.1 * cos(TAU * 2 * s / 7), 1 + mix(size, perf, w)
	end
	return 0, 0, 0, 0, 0, 0
end

------------------------------------------------------------------------ the hub

-- Fusion Forge. Pink drops at 1.9 s, blue at 2.8 s; stamps at 4.5, 5.0 and 5.85 s; the star is out from 6.3 to 9.3 s.
local function stamp(s: number, a: number, depth: number): number
	return -depth * fall(seg(s, a - 0.15, a)) * (1 - smooth(seg(s, a + 0.08, a + 0.32)))
end
local function ramY(s: number, near: number, use: number): number
	local y = stamp(s, 4.5, 2.4) + stamp(s, 5, 2.5) + stamp(s, 5.85, 2.8) + 0.4 * hump(s, 4, 4.4) + 0.6 * hump(s, 5.3, 5.75) + 0.1 * near * sin(s * TAU / 5)
	local perf = stamp(use, 0.35, 2.4) + stamp(use, 0.65, 2.5) + stamp(use, 0.95, 2.6) + stamp(use, 1.3, 2.9) + 0.5 * hump(use, 0, 0.24)
	return mix(y, perf, over(use, 2.6))
end
local function forge(part: string, i: number, t: number, near: number, use: number): ...number
	local s = t % 10
	local w = over(use, 2.6)
	if part == "ArmL" or part == "ArmR" then
		local a = if part == "ArmL" then 0.7 else 1.6
		local over_ = smooth(seg(s, a, a + 0.9)) + 0.05 * ring(s - a - 0.9, 16, 6) -- swings over the pot, sways on arrival
		local away = 1 - over_ + smooth(seg(s, a + 1.6, a + 2.5))
		local side = if part == "ArmL" then 1 else -1
		return 0, 0.12 * hump(s, a + 1.2, a + 1.5), 0, 0, side * 1.15 * away + 0.05 * side * near * sin(s * TAU / 5), 0
	elseif part == "BallL" or part == "BallR" then
		-- falls into the paint, then a new one swells at the nozzle
		local a = if part == "BallL" then 1.9 else 2.8
		local drop = -3.2 * fall(seg(s, a, a + 0.32))
		if s > a + 0.32 then
			drop = 0
		end
		local size = if s > a + 0.32 then back(seg(s, a + 3.2, a + 4.4)) else 1
		return 0, drop, 0, 0, 0, 0.08 * sin(s * TAU / 2.5), math.max(0.02, size * (1 + 0.12 * hump(s, a - 0.35, a)))
	elseif part == "Pot" then
		local j = ring(s - 2.2, 24, 7) + ring(s - 3.1, 24, 7) + ring(s - 4.5, 26, 8) + 1.2 * ring(s - 5, 26, 8) + 2 * ring(s - 5.85, 26, 6)
			+ 1.5 * (ring(use - 0.35, 26, 9) + ring(use - 0.65, 26, 9) + ring(use - 0.95, 26, 9) + 1.6 * ring(use - 1.3, 26, 6))
		return 0, -0.05 * j, 0, 0.02 * j, 0, 0.035 * j
	elseif part == "Core" then
		-- the glow climbs through the paint with every stamp, then drains away under the star
		local up = 0.3 * smooth(seg(s, 4.45, 4.55)) + 0.3 * smooth(seg(s, 4.95, 5.05)) + 0.35 * smooth(seg(s, 5.8, 5.9))
		up = up * (1 - smooth(seg(s, 8.4, 9.6)))
		return 0, mix(up, 0.95 * smooth(seg(use, 0.3, 1.3)), w), 0, 0, 0, 0
	elseif part == "Ram" then
		return 0, ramY(s, near, use), 0, 0, 0, 0
	elseif part == "Gear" then
		local turn = (notches(s, 4.38, 6.2, 3) + notches(s, 0.7, 3.2, 3)) / 6 + (if use < 2.6 then smooth(use / 2.4) else 0)
		return 0, 0, 0, 0, 0, TAU * turn * (if i == 1 then 1 else -1)
	elseif part == "Star" then
		local up = 4.3 * spring(s - 6.3, 9, 4) * (1 - smooth(seg(s, 8.5, 9.3))) + 0.3 * hump(s, 8.1, 8.6)
		local perf = 5.2 * spring(use - 1.42, 9, 4) * (1 - smooth(seg(use, 2.1, 2.55)))
		local spin = TAU * out(seg(s, 6.3, 7.9)) + (if use < 2.6 then TAU * 2 * out(seg(use, 1.4, 2.4)) else 0)
		-- it leaps out toward the player, clear of the ram
		local h = mix(up, perf, w)
		return 0, h, -1.15 * math.max(0, h), 0, spin, 0.08 * sin((s - 6.3) * 5) * hump(s, 6.6, 8.5)
	end
	return 0, 0, 0, 0, 0, 0
end

-- Skill Shrine. Three rings click round (6, 4 and 2 notches), all home by 7.6 s; the crown jumps at 8.4 s.
local function skill(part: string, i: number, t: number, near: number, use: number): ...number
	local s = t % 12
	local w = over(use, 2.4)
	local spin = if use < 2.4 then smooth(seg(use, 0.05, 1.4)) else 0
	if part == "Core" then
		return 0, 0.35 * sin(TAU * s / 6) * (0.5 + 0.5 * near) + 0.5 * hump(s, 8.2, 9), 0, 0, TAU * smooth(seg(s, 9.4, 11.6)), 0, 1 + 0.06 * hump(s, 8.2, 8.9) + 0.1 * hump(use, 1.3, 2)
	elseif part == "Ring1" then
		return 0, 0.2 * sin(TAU * s / 6) + 0.6 * hump(s, 7.9, 8.5) + 0.8 * hump(use, 1.3, 1.8), 0, 0, TAU * (notches(s, 0.6, 7.6, 6) / 6 + spin), 0.04 * near * sin(TAU * s / 4)
	elseif part == "Ring2" then
		return 0, 0.25 * sin(TAU * (s / 6 - 0.2)) + 0.7 * hump(s, 8.1, 8.7) + 0.9 * hump(use, 1.4, 1.9), 0, 0, -TAU * (notches(s, 1, 7, 4) / 4 + spin), 0
	elseif part == "Ring3" then
		return 0, 0.3 * sin(TAU * (s / 6 - 0.4)) + 0.8 * hump(s, 8.3, 8.9) + 1 * hump(use, 1.5, 2), 0, 0, TAU * (notches(s, 1.6, 6.4, 2) / 2 + spin), 0
	elseif part == "Node" then
		-- i = ring * 10 + number: when the rings are home every star twirls once, from the bottom up
		local a = 7.7 + 0.25 * math.floor(i / 10) + 0.08 * (i % 10)
		return 0, 0, 0, 0, TAU * smooth(seg(s, a, a + 0.7)), 0, 1 + 0.25 * hump(s, a, a + 0.7) + 0.25 * hump(use, 1.3, 1.9)
	elseif part == "Crown" then
		local squat = -0.35 * hump(s, 8.05, 8.42)
		local leap = 1.7 * hump(s, 8.42, 9.3) + 1.7 * hump(use, 1.4, 2.2)
		local land = -0.25 * ring(s - 9.3, 13, 5)
		return 0, 0.2 * sin(TAU * (s / 6 - 0.6)) + squat + leap + land, 0, 0, TAU * smooth(seg(s, 8.42, 9.3)) + TAU * 2 * smooth(seg(use, 1.35, 2.25)) * (if use < 2.4 then 1 else 0), 0, 1 + 0.12 * near * hump(s, 8.42, 9.3)
	end
	return 0, 0, 0, 0, 0, 0
end

-- Winners' podium. The cannons pop at 5 and 5.35 s; a flag runs up each pole after its bang and slips down again.
local function podium(part: string, i: number, t: number, near: number): ...number
	local s = t % 9
	local a = 4.65 + 0.35 * i
	local side = if i == 1 then 1 else -1
	if part == "Cannon" then
		local aim = 0.3 + 0.12 * near + 0.1 * smooth(seg(s, a - 1.4, a - 0.8)) * (1 - smooth(seg(s, a + 0.8, a + 1.6)))
		local shiver = 0.05 * sin(s * 75) * smooth(seg(s, a - 0.8, a - 0.1)) * (if s < a then 1 else 0)
		local kick = ring(s - a, 18, 5)
		return 0, -0.35 * math.max(0, kick), 0, -0.1, 0, side * (aim + shiver + 0.35 * kick)
	elseif part == "Flag" then
		local up = 2.4 * back(seg(s, a + 0.15, a + 0.75)) * (1 - smooth(seg(s, 7.4, 8.8)))
		local wave = 0.14 * sin(TAU * s / 3 + i) + 0.3 * ring(s - a - 0.5, 9, 1.6)
		return 0, up, 0, 0, wave, 0.03 * sin(TAU * s / 1.5 + i)
	end
	return 0, 0, 0, 0, 0, 0
end

-- Portals. near does the welcoming: the flower opens, the shards join, the coils race.
local function portalMeadow(part: string, i: number, t: number, near: number): ...number
	local s = t % 10
	local breath = 0.04 * sin(TAU * s / 5)
	if part == "PetalA" then
		return 0, 0, 0, 0, 0, TAU / 8 * notches(s, 1, 4.6, 4) + 0.03 * sin(TAU * s / 5), 0.78 + 0.3 * near + breath
	elseif part == "PetalB" then
		return 0, 0, 0, 0, 0, -TAU / 8 * notches(s, 5, 8.6, 4), 0.72 + 0.4 * near - breath
	elseif part == "Heart" then
		return 0, 0, 0.12 * hump(s, 0.4, 1) + 0.3 * near, 0, 0, 0, 1 + 0.12 * near + 0.5 * breath
	elseif part == "Vine" then
		local side = if i == 1 then -1 else 1
		return 0, 0, 0, 0.1 * sin(TAU * s / 5 + i), 0, side * (0.1 + 0.45 * near) + 0.08 * sin(TAU * s / 5 + i * 2)
	end
	return 0, 0, 0, 0, 0, 0
end

local function portalCandy(part: string, i: number, t: number, near: number): ...number
	local s = t % 8
	if part == "Lolli" then
		-- wound up in five clicks, then let go: a turn and a half back past zero, and home
		local side = if i == 1 then 1 else -1
		local wind = notches(s, 0.5, 3.5, 5) / 5
		local free = out(seg(s, 3.9, 6.6))
		local turn = 0.5 * wind * (1 - free) + -1 * free
		return 0, 0.15 * hump(s, 3.8, 4.3), 0, 0, 0, side * TAU * turn + side * 0.12 * ring(s - 6.6, 10, 4), 1 + 0.05 * near
	elseif part == "Cherry" then
		local h = (1.5 + 0.4 * near) * hump(s, 4, 4.8) + 0.8 * hump(s, 4.8, 5.25) + 0.3 * hump(s, 5.25, 5.5)
		local squash = -0.25 * hump(s, 3.6, 4)
		return 0, h + squash, 0, 0, TAU * smooth(seg(s, 4, 4.8)), 0.25 * hump(s, 4.8, 5.25)
	end
	return 0, 0, 0, 0, 0, 0
end

-- Shard i of 7 round the arch: its own angle, drifting out from the centre and back; joined when a player is near.
local function portalCrystal(part: string, i: number, t: number, near: number): ...number
	local s = t % 9
	if part == "Shard" then
		local home = (4 - i) * 0.435
		local join = smooth(near * 1.6 - 0.08 * math.abs(i - 4))
		local drift = 0.55 + 0.25 * sin(TAU * (s / 9 + i * 0.29)) + 0.35 * hump(s, 3 + 0.18 * i, 4.4 + 0.18 * i)
		local loose = drift * (1 - join)
		local snap = 0.12 * near * hump(s, 6 + 0.1 * i, 6.5 + 0.1 * i)
		return -sin(home) * (loose + snap), cos(home) * (loose + snap) - 1.6, 0.35 * (1 - join) * sin(TAU * (s / 9 + i * 0.41)), 0.2 * (1 - join) * sin(TAU * (s / 9 + i * 0.17)), 0.5 * (1 - join) * sin(TAU * (s / 9 + i * 0.37)), home
	elseif part == "Heart" then
		return 0, 0.25 * sin(TAU * s / 4.5) + 0.4 * near + 0.2, 0.2, 0, TAU / 2 * back(seg(s, 6.2, 7.4)), 0, 0.9 + 0.35 * near + 0.1 * hump(s, 6.2, 7)
	end
	return 0, 0, 0, 0, 0, 0
end

-- Under pressure: the coils squeeze down in five strokes, the needle follows with a lag, the valves lift at 6 s.
local function portalStorm(part: string, i: number, t: number, near: number): ...number
	local s = t % 9
	local load = notches(s, 1, 5.4, 5) / 5 * (1 - smooth(seg(s, 6, 6.9)))
	if part == "Coil" then
		local squeeze = 1.4 * load
		return 0, squeeze + 0.1 * ring(s - 6.9, 14, 4), 0, 0, (if i == 1 then 1 else -1) * TAU / 4 * load, 0
	elseif part == "Needle" then
		-- calm sits at 0.75 of a right angle to the left, trouble the same to the right
		local calm = 1.25 - 0.35 * near
		local jitter = 0.05 * sin(s * 40) * smooth(seg(s, 4.6, 5.8)) * (1 - seg(s, 5.95, 6))
		return 0, 0, 0, 0, 0, calm - (2.3 - 0.35 * near) * smooth(seg(s, 1.2, 5.7)) * (1 - back(seg(s, 6.05, 6.9))) + jitter + 0.05 * sin(TAU * s / 3)
	elseif part == "Valve" then
		local a = 5.95 + 0.12 * i
		local lift = 0.9 * spring(s - a, 15, 5) * (1 - fall(seg(s, a + 1, a + 1.25)))
		local rattle = 0.05 * sin(s * 55 + i) * smooth(seg(s, 4.8, 5.8)) * (if s < a then 1 else 0)
		return 0, lift + math.abs(rattle), 0, 0, 0.6 * lift, 0.5 * rattle
	end
	return 0, 0, 0, 0, 0, 0
end

------------------------------------------------------------------------ plots

-- Rebirth. Leans back at 2 s, over by 3.6 s; a gem clicks round the ring every second.
local function rebirth(part: string, t: number, near: number, use: number): ...number
	local s = t % 10
	local spun = if use < 2.8 then smooth(seg(use, 0.25, 2.1)) else 0
	if part == "Glass" then
		local lean = -0.22 * hump(s, 1.6, 2.5)
		local over_ = PI * back(seg(s, 2.4, 3.6)) + PI * back(seg(s, 7.4, 8.6)) - 0.22 * hump(s, 6.6, 7.5)
		return 0, 0.08 * near * sin(TAU * s / 5), 0, 0, 0, lean + over_ + TAU * 3 * spun - 0.3 * hump(use, 0, 0.35)
	elseif part == "Tick" then
		return 0, 0, 0, 0, 0, -TAU * notches(s, 0, 9.6, 8) / 8 - TAU * spun
	elseif part == "Orb" then
		return 0, 0.35 * sin(TAU * s / 5) + 0.6 * hump(s, 3.4, 4.2) + 0.6 * hump(s, 8.4, 9.2) + 2.2 * hump(use, 1.4, 2.6), 0, 0,
			TAU * smooth(seg(s, 3.4, 4.6)) + (if use < 2.8 then TAU * 2 * smooth(seg(use, 1.2, 2.6)) else 0), 0, 1 + 0.15 * near + 0.4 * hump(use, 1.4, 2.6)
	end
	return 0, 0, 0, 0, 0, 0
end

-- Daily gift. Ready (on = 1): two peeks, a shove, a slam. Not ready: asleep, breathing. Claimed: wide open.
local function gift(part: string, t: number, near: number, use: number, on: number): ...number
	local s = t % 5
	local w = over(use, 2.2)
	local eager = on * (1 - w)
	local open = 0.16 * hump(s, 0.9, 1.25) + 0.26 * hump(s, 1.5, 1.95) + (0.75 + 0.25 * near) * hump(s, 2.5, 3.5) ^ 0.7
	local shake = sin(s * 44) * (hump(s, 0.5, 0.95) + hump(s, 2.05, 2.55))
	if part == "Lid" then
		local sleep = 0.018 * (1 + sin(TAU * s / 5)) * (1 - on)
		local fling = 1.7 * spring(use - 0.18, 13, 5) * (1 - smooth(seg(use, 1.6, 2.05)))
		return 0, 0, 0, eager * (open + 0.02 * shake) + sleep + w * fling, 0, eager * 0.012 * shake
	elseif part == "Bow" then
		return 0, 0, 0, -0.35 * eager * open + 0.05 * (1 - on) * sin(TAU * s / 5), eager * 0.06 * shake, 0.1 * eager * ring(s - 3.5, 18, 5), 1 + 0.05 * eager * hump(s, 3.5, 3.8)
	elseif part == "Prize" then
		local up = eager * (1.3 * hump(s, 1.5, 1.95) * 0.4 + 2.1 * hump(s, 2.5, 3.5))
		local leap = w * (4.5 * out(seg(use, 0.2, 0.8)) - 4.5 * fall(seg(use, 1.4, 1.9)))
		return 0, up + leap, -0.35 * eager * hump(s, 2.5, 3.5) - 1.2 * w * hump(use, 0.2, 1.8), 0, 0.5 * eager * sin(s * 9) * hump(s, 2.5, 3.5) + w * TAU * smooth(seg(use, 0.3, 1.5)), 0, 0.85 + 0.35 * w
	elseif part == "Eyelids" then
		-- asleep: shut. awake: gone, with a blink at 4.2 s
		local shut = (on < 0.5 and w < 0.1) or (s > 4.15 and s < 4.3)
		return 0, 0, -0.08, 0, 0, 0, if shut then 1 else 0.02
	end
	return 0, 0, 0, 0, 0, 0
end

-- Luck. The wheel runs down like a real one: fast, slower, and lands on the pointer at 5.2 s.
local function luck(part: string, i: number, t: number, near: number, use: number): ...number
	local s = t % 8
	local run = seg(s, 0.6, 5.2)
	local turn = 3 * (1 - (1 - run) ^ 3)
	local extra = if use < 3.3 then 4 * (1 - (1 - seg(use, 0.05, 2.3)) ^ 3) else 0
	if part == "Clover" then
		return 0, 0, 0, 0, 0, -TAU * (turn + extra) + 0.12 * ring(s - 5.2, 11, 3.5) + 0.05 * hump(s, 0.2, 0.6), 1 + 0.08 * near + 0.1 * hump(s, 5.3, 5.9)
	elseif part == "Flap" then
		-- flicked by each leaf edge, less often as the wheel slows
		local click = (turn + extra) * 8 % 1
		local live = if (s > 0.6 and s < 5.2) or use < 2.3 then 1 else 0
		return 0, 0, 0, 0, 0, live * 0.5 * (1 - click) ^ 3 + 0.3 * ring(s - 5.2, 20, 6)
	elseif part == "Coin" then
		local a = 5.35
		local u = if i == 1 then seg(s, a, a + 1.1) else 0
		if use < 3.3 then
			u = seg(use, 1.6 + 0.2 * i, 2.6 + 0.2 * i)
		end
		if u <= 0 or u >= 1 then
			return 0, 0, 0, 0, 0, 0
		end
		local dx = 0
		if use < 3.3 then
			dx = (i - 2) * 1.1 * u * (1 - u) * 4
		end
		return dx, 9.5 * u * (1 - u) * 1.35, 0.9 * u * (1 - u) * 4, TAU * 2 * u, 0, 0
	end
	return 0, 0, 0, 0, 0, 0
end

-- Index. A leaf is hinged on the spine: 0 lies on the right, minus pi on the left.
local function index(part: string, i: number, t: number, near: number): ...number
	local s = t % 7
	if part == "Page" then
		local a = if i == 1 then 1 else 4.3
		-- lifts, hangs in the air a moment, falls over; then slides back under while the next one covers it
		local lift = 0.35 * smooth(seg(s, a, a + 0.5)) + 0.25 * smooth(seg(s, a + 0.5, a + 1.1)) + 0.4 * fall(seg(s, a + 1.1, a + 1.55))
		if i == 2 then
			lift = 1 - lift
		end
		if i == 1 then
			lift = lift * (1 - (0.35 * smooth(seg(s, 4.3, 4.8)) + 0.25 * smooth(seg(s, 4.8, 5.4)) + 0.4 * fall(seg(s, 5.4, 5.85))))
		else
			lift = 0.04 + 0.02 * near + 0.03 * sin(TAU * s / 3.5)
		end
		return 0, 0, 0.02 * i, 0, -PI * 0.98 * lift - 0.01, 0
	elseif part == "Ribbon" then
		return 0, 0, 0, 0.12 + 0.1 * sin(TAU * s / 3.5), 0, 0.14 * sin(TAU * s / 3.5 + 1) + 0.25 * ring(s - 2.55, 9, 2.5) + 0.25 * ring(s - 5.85, 9, 2.5)
	end
	return 0, 0, 0, 0, 0, 0
end

-- Paint Nest. on = 1 when a pod is ready: the dream gets lively.
local function nest(part: string, i: number, t: number, near: number, use: number, on: number): ...number
	local s = t % 6
	local rock = sin((s - 1) * 7) * hump(s, 1, 3.7)
	local wild = sin(s * TAU * 2) * (0.6 + 0.4 * sin(TAU * s / 3))
	local r = mix((0.07 + 0.04 * near) * rock, 0.17 * wild, on)
	if part == "Bowl" then
		return 0, 0.05 * math.abs(r) * 6 + 0.35 * hump(use, 0, 0.5), 0, 0.4 * r, 0, r + 0.2 * ring(use, 20, 4)
	elseif part == "Sprig" then
		return 0, 0, 0, 0.1 + 0.08 * sin(TAU * s / 6 + i * 2) + 0.12 * math.max(0, ring(s - 1.2 - 0.15 * i, 9, 1.4)), 0, 0
	end
	return 0, 0, 0, 0, 0, 0
end

-- Showcase. The stage pauses at each quarter so the animal is seen; the lamps bow in a wave.
local function showcase(part: string, i: number, t: number, near: number): ...number
	local s = t % 12
	if part == "Turn" then
		local q = math.floor(s / 3)
		return 0, 0, 0, 0, TAU / 4 * (q + smooth(seg(s - q * 3, 0.9, 2.7))), 0
	elseif part == "Rim" then
		return 0, 0.03 + 0.05 * (0.5 + 0.5 * sin(TAU * s / 3)), 0, 0, 0, 0
	elseif part == "Lamp" then
		local a = (s - 0.3 * i) % 6
		return 0, 0, 0, -0.35 - 0.2 * near + 0.45 * hump(a, 0.2, 1.4) - 0.05 * ring(a - 1.4, 14, 4), 0.35 * sin(TAU * (s / 6 + i * 0.25)) * (1 - 0.6 * near), 0
	end
	return 0, 0, 0, 0, 0, 0
end

local function spawnPad(part: string, i: number, t: number, near: number, use: number): ...number
	local s = t % 6
	if part == "Ring" then
		return 0, 0.03 + 0.22 * hump(s, 1, 1.7) + 0.4 * hump(use, 0, 0.5), 0, 0, TAU / 4 * back(seg(s, 1.1, 1.9)), 0
	elseif part == "Drop" then
		local a = 1.7 + 0.07 * i
		local far = 0.5 * hump(s, a, a + 0.9) + 0.9 * hump(use, 0.2, 1.2)
		return 0, 0.55 * hump(s, a, a + 0.5) + 0.2 * hump(s, a + 0.5, a + 0.8) + 1.1 * hump(use, 0.15 + 0.03 * i, 0.8 + 0.03 * i), 0, 0, 0, 0, 1 + 0.25 * far
	end
	return 0, 0, 0, 0, 0, 0
end

------------------------------------------------------------------------ stages (light: one clear motion each)

-- Chest. on = 1 once this player has opened it: the lid stays up and the paint lies still.
local function chest(part: string, t: number, near: number, use: number, on: number): ...number
	local s = t % 6
	local crack = (0.3 + 0.25 * near) * hump(s, 1.4, 2.6) ^ 0.6 + 0.07 * hump(s, 0.7, 1) + 0.05 * hump(s, 2.6, 2.8)
	local pop = 1.75 * spring(use - 0.05, 12, 4.5)
	if part == "Lid" then
		local open = if use < 1.2 then pop else 1.75
		return 0, 0, 0, mix(crack + 0.02 * sin(s * 50) * hump(s, 0.6, 1.4), open, on), 0, 0
	elseif part == "Goo" then
		return 0, (1 - on) * (-0.3 + 0.55 * hump(s, 1.5, 2.6)) + on * (0.1 + 0.6 * hump(use, 0.1, 0.7)), 0, 0, 0.15 * sin(TAU * s / 6), 0
	end
	return 0, 0, 0, 0, 0, 0
end

local function waypoint(part: string, t: number, near: number, use: number): ...number
	local s = t % 6
	if part == "Ring" then
		return 0, 0.02 + (0.22 + 0.2 * near) * hump(s, 1, 2.4) + 0.9 * hump(use, 0, 0.9), 0, 0, TAU / 4 * back(seg(s, 1.3, 2.1)) + (if use < 1.4 then TAU * smooth(use / 1.3) else 0), 0
	elseif part == "Star" then
		return 0, 0.02 + 0.08 * near * hump(s, 2.2, 3), 0, 0, -TAU / 4 * back(seg(s, 2.2, 3.1)), 0
	end
	return 0, 0, 0, 0, 0, 0
end

local function bounce(part: string, t: number, near: number, use: number): ...number
	local s = t % 5
	-- stepped on: straight down, then thrown up; left alone it breathes in and pops once a loop
	local idle = -0.34 * smooth(seg(s, 1.2, 1.9)) * (1 - seg(s, 2.2, 2.24)) + 0.45 * ring(s - 2.22, 21, 6)
	local y = mix(idle, -0.45 * hump(use, 0, 0.14) + 0.75 * ring(use - 0.1, 24, 6), over(use, 0.9))
	if part == "Cushion" then
		return 0, y, 0, 0, 0, 0, 1 + 0.03 * near * hump(s, 1.2, 2.2)
	elseif part == "Coil" then
		return 0, 0.5 * y, 0, 0, 0.4 * y, 0
	end
	return 0, 0, 0, 0, 0, 0
end

------------------------------------------------------------------------ the store

-- A drop climbs from the rim in 4 s, swelling in and shrinking away, a third of the way round as it goes.
local function drop(i: number, n: number, t: number, high: number, wide: number): ...number
	local u = (t / 8 + i / n) % 1
	local a = TAU * (i / n + u * 0.4)
	local r = wide * (1 - 0.25 * u)
	return r * sin(a), high * u * u * (0.6 + 0.4 * u), r * cos(a), 0, a, 0.35 * sin(TAU * u), math.max(0.02, math.min(1, 6 * u) * math.min(1, 4 * (1 - u)))
end
local function storeA(part: string, i: number, t: number, near: number): ...number
	local s = t % 16
	if part == "Turn" then
		return 0, 0, 0, 0, TAU * (s / 16) + 0.18 * sin(TAU * s / 8), 0
	elseif part == "Rim" then
		return 0, 0.04, 0, 0, TAU / 8 * notches(s, 0, 16, 8), 0
	elseif part == "Lamp" then
		-- the two sweep across each other, meet on the item and hold there
		local side = if i == 1 then 1 else -1
		local sweep = sin(TAU * s / 8) * (1 - 0.7 * near)
		return 0, 0, 0, -0.5 + 0.12 * sin(TAU * s / 16 * 3) - 0.15 * near, side * (0.83 - 0.35 * sweep), 0
	elseif part == "DropA" or part == "DropB" then
		return drop(i, 6, t, 11, 6.2)
	end
	return 0, 0, 0, 0, 0, 0
end
local function storeB(part: string, i: number, t: number, near: number): ...number
	local s = t % 12
	if part == "Turn" then
		local q = math.floor(s / 3)
		return 0, 0, 0, 0, TAU / 4 * (q + back(seg(s - q * 3, 1.2, 2.4))), 0
	elseif part == "Drop" then
		return drop(i, 3, t, 6.5, 3.6)
	end
	return 0, 0, 0, 0, 0, 0
end

------------------------------------------------------------------------ the one door

function Logic.pose(kind: string, part: string, i: number, t: number, near: number, use: number, grow: number, on: number, look: number): ...number
	if part == "Body" then
		return 0, 0, 0, 0, 0, 0
	elseif kind == "FireRate" then
		return fireRate(part, i, t, near, use, grow)
	elseif kind == "BlasterRange" then
		return blasterRange(part, t, near, use, grow)
	elseif kind == "PaintStrength" then
		return paintPress(part, i, t, near, use, grow)
	elseif kind == "PenSpace" then
		return penSpace(part, t, near, use, grow)
	elseif kind == "PetPower" then
		return petPower(part, t, near, use, grow)
	elseif kind == "PetRange" then
		return petRange(part, t, near, use, grow, look)
	elseif kind == "Forge" then
		return forge(part, i, t, near, use)
	elseif kind == "Skill" then
		return skill(part, i, t, near, use)
	elseif kind == "Podium123" then
		return podium(part, i, t, near)
	elseif kind == "PortalMeadow" then
		return portalMeadow(part, i, t, near)
	elseif kind == "PortalCandy" then
		return portalCandy(part, i, t, near)
	elseif kind == "PortalCrystal" then
		return portalCrystal(part, i, t, near)
	elseif kind == "PortalStorm" then
		return portalStorm(part, i, t, near)
	elseif kind == "Rebirth" then
		return rebirth(part, t, near, use)
	elseif kind == "Gift" then
		return gift(part, t, near, use, on)
	elseif kind == "Luck" then
		return luck(part, i, t, near, use)
	elseif kind == "Index" then
		return index(part, i, t, near)
	elseif kind == "Nest" then
		return nest(part, i, t, near, use, on)
	elseif kind == "Showcase" then
		return showcase(part, i, t, near)
	elseif kind == "SpawnPad" then
		return spawnPad(part, i, t, near, use)
	elseif kind == "Chest" then
		return chest(part, t, near, use, on)
	elseif kind == "Waypoint" then
		return waypoint(part, t, near, use)
	elseif kind == "Bounce" then
		return bounce(part, t, near, use)
	elseif kind == "StoreA" then
		return storeA(part, i, t, near)
	elseif kind == "StoreB" then
		return storeB(part, i, t, near)
	end
	return 0, 0, 0, 0, 0, 0
end

return Logic
