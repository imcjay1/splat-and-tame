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

Logic.PERIOD = { FireRate = 8, BlasterRange = 9, PaintStrength = 6, PenSpace = 8, PetPower = 6, PetRange = 7 }
-- how long the performance after a use lasts
Logic.USE = { FireRate = 1.6, BlasterRange = 1.8, PaintStrength = 1.8, PenSpace = 1.8, PetPower = 1.7, PetRange = 1.8 }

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
local function fireRate(part: string, i: number, t: number, near: number, use: number, grow: number)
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
		return 4 * math.min(1, u / 0.45) + 2.25 * hop, 5.5 * hop * (1 - hop) - 0.9 * hop, 0, hop * 4, 0, hop * 6
	end
	return 0, 0, 0, 0, 0, 0
end

-- Range. The tubes come out at 0.8 and 1.7 s and snap home at 7.2 s.
local function blasterRange(part: string, t: number, near: number, use: number, grow: number)
	local s = t % 9
	local w = over(use, 1.8)
	local reach = 1.6 + 0.6 * grow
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
		local perf = (reach + 0.8) * spring(use - (if first then 0.4 else 0.55), 17, 4.5) * (1 - fall(seg(use, 1.45, 1.65)))
		return mix(x, perf, w), 0, 0, 0, 0, 0
	elseif part == "Crank" then
		local turns = 2 * smooth(seg(s, 0.8, 2.5)) - 2 * out(seg(s, 7.15, 7.7))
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
local function paintPress(part: string, i: number, t: number, near: number, use: number, grow: number)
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
		return side * 0.55 * x, -0.1 * x - 0.03, 1.15 * x, 0.12 * x, 0, 0
	elseif part == "Weight" then
		-- weight 1 comes up at size 2, weight 2 under it at size 3; both hop when the plate lands
		local up = if i == 1 then clamp01(grow - 1) + clamp01(grow - 2) else clamp01(grow - 2)
		local hop = up * (0.16 * hump(s, 3.05, 3.3 + 0.05 * i) + 0.3 * hump(use, 1.06, 1.4))
		return 0, up + hop - 0.1, 0, 0, 0.5 * i, 0
	end
	return 0, 0, 0, 0, 0, 0
end

-- Pen Space. The pup bumps the left side at 1.4 s and the right side at 3.8 s.
local function penSpace(part: string, t: number, near: number, use: number, grow: number)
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
local function petPower(part: string, t: number, near: number, use: number, grow: number)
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
local function petRange(part: string, t: number, near: number, use: number, grow: number, look: number)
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
		local size = (0.7 + 0.25 * grow) * out(seg(s, 2.6, 3.4)) * (1 - smooth(seg(s, 3.5, 4.2)))
		local perf = (0.8 + 0.3 * grow) * (out(seg(use, 0.1, 0.6)) * (1 - smooth(seg(use, 0.6, 0.8))) + out(seg(use, 0.85, 1.3)) * (1 - smooth(seg(use, 1.4, 1.75))))
		local dip = -0.2 * hump(s, 2.35, 2.62)
		return 0, dip + 0.1 * sin(TAU * s / 7), 0, 0.1 * sin(TAU * 2 * s / 7), 0, 0.1 * cos(TAU * 2 * s / 7), 1 + mix(size, perf, w)
	end
	return 0, 0, 0, 0, 0, 0
end

------------------------------------------------------------------------ the one door

function Logic.pose(kind: string, part: string, i: number, t: number, near: number, use: number, grow: number, on: number, look: number)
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
	end
	return 0, 0, 0, 0, 0, 0
end

return Logic
