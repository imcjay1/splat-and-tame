--!strict
-- How every sign moves: pure functions of time. No requires, no Roblox globals (tests/signs12_motion.spec.luau loads it;
-- tools/voxel/defs/signs/_run.py draws filmstrips with the very same file). Signs.luau turns the numbers into CFrames.
--
-- pose(id, t, near, aim, out): t seconds of the shared clock; near 0..1, how much the sign has noticed the player; aim
-- -1..1, which side of the sign the player stands on (the reader's left to right). Writes out[partName] = { x, y, z, rx,
-- ry, rz, show }: a shift in studs and a turn in radians about the part's joint, in the joint's frame (SignSpec), and 1
-- or 0 for drawn or not. A part that is not written stays at rest.
--
-- Every sign is a short story and a rest, and every period ends where it began (the tests check the join).

local Motion = {}

export type Pose = { number }
export type Out = { [string]: Pose }

local sin, cos, pi, exp, abs, floor, clamp = math.sin, math.cos, math.pi, math.exp, math.abs, math.floor, math.clamp
local TAU = 2 * pi

Motion.PERIOD = { Meadow = 12, Candy = 9, Crystal = 10, Storm = 8, Pods = 9, Fuse = 8, Skills = 11, Top = 9, Catch = 9 }

local function set(out: Out, name: string, x: number, y: number, z: number, rx: number, ry: number, rz: number, show: number?)
	local p = out[name]
	if not p then
		p = { 0, 0, 0, 0, 0, 0, 1 }
		out[name] = p
	end
	p[1], p[2], p[3], p[4], p[5], p[6], p[7] = x, y, z, rx, ry, rz, show or 1
end

------------------------------------------------------------------------ curves
-- 0 to 1 with soft ends
local function smooth(k: number): number
	k = clamp(k, 0, 1)
	return k * k * (3 - 2 * k)
end
Motion.smooth = smooth

-- 0 to 1, past it and back (over: how far past)
local function back(k: number, over: number?): number
	k = clamp(k, 0, 1)
	local c = over or 1.7
	local u = k - 1
	return 1 + (c + 1) * u * u * u + c * u * u
end
Motion.back = back

-- 1 inside [a, b], with soft sides of `s` seconds
local function gate(t: number, a: number, b: number, s: number): number
	return smooth((t - a) / s) * (1 - smooth((t - b) / s))
end

-- A blow that rings and dies away: 0 before it, never a jump (it starts with speed, not with distance).
local function ring(since: number, freq: number, die: number): number
	return if since <= 0 or since > 6 / die then 0 else exp(-since * die) * sin(since * freq)
end
Motion.ring = ring

-- A thrown thing: 0 at both ends, 1 at the top.
local function arc(k: number): number
	return if k <= 0 or k >= 1 then 0 else 4 * k * (1 - k)
end

local function mix(a: number, b: number, k: number): number
	return a + (b - a) * k
end

local rad = math.rad

------------------------------------------------------------------------ Puffmeadow: a bee visits the flower
local BEE_LAND, BEE_GO = 4.2, 8.4
-- Where the bee is on its round trip, k 0..1 from the flower back to the flower: left over the top of PUFF in front of
-- the sign, home behind it. Soft at both ends, so it leaves and lands gently.
local function beeAt(k: number): (number, number, number)
	local u = k - sin(TAU * k) / TAU
	return -13 * (1 - cos(TAU * u)), 6 * sin(pi * u) + 0.9 * sin(TAU * 4 * u) * sin(pi * u), 6.5 * sin(TAU * u)
end

local function meadow(t: number, near: number, aim: number, out: Out)
	local s = t % 12
	local onIt = gate(s, BEE_LAND, BEE_GO, 0.12)
	local dip = ring(s - BEE_LAND, 9, 2.2) + 0.6 * ring(s - BEE_GO, 11, 2.6)
	-- the whole flower nods under the bee and turns to a player who is near
	local nod = 0.16 * dip + 0.07 * onIt + 0.03 * sin(t * TAU / 4)
	local turn = 0.42 * aim * near
	for i = 1, 6 do
		-- opens petal after petal at 1 s, folds at 9.8
		local a = s - 1 - i * 0.11
		local open = back(a / 0.8, 2.4) * (1 - smooth((s - 9.8 - i * 0.07) / 1.1))
		open = math.max(open, near)
		local flutter = 0.05 * sin(t * TAU / 3 + i * 1.05)
		-- fold about the petal's own foot, towards the reader
		set(out, "Petal" .. i, 0, -0.35 * dip, 0, mix(1.12, 0.1, open) + flutter + nod * cos((i - 1) * pi / 3), 0, turn * 0.25 * sin((i - 1) * pi / 3))
	end
	set(out, "Heart", 0, -0.35 * dip, 0.15 * near, nod, turn, 0.1 * sin(t * TAU / 6))
	set(out, "LeafR", 0, 0, 0, 0, 0, 0.12 * sin(t * TAU / 6) - 0.28 * dip)
	set(out, "LeafL", 0, 0, 0, 0, 0, 0.12 * sin(t * TAU / 6 + 1.1) - 0.28 * dip)
	-- the vines hang loose: a slow swing, and a tug when the bee lands
	set(out, "VineL", 0, 0, 0, 0.1 * sin(t * TAU / 4 + 0.6), 0, 0.13 * sin(t * TAU / 4) + 0.1 * dip)
	set(out, "VineR", 0, 0, 0, 0.1 * sin(t * TAU / 4 + 2.6), 0, 0.13 * sin(t * TAU / 4 + 1.9) + 0.16 * dip)

	local x, y, z, head, lean = 0, 0, 0, -pi / 2, 0
	local flap = 1
	if s >= BEE_LAND and s < BEE_GO then
		-- it sinks with the flower, looks about, wipes its face, crouches, goes
		local w = gate(s, BEE_LAND + 0.8, BEE_GO - 1, 0.4)
		y = -0.5 * dip - 0.12 * smooth((s - BEE_GO + 0.5) / 0.4)
		head += w * 0.75 * sin((s - BEE_LAND - 0.8) * TAU / 2.6)
		lean = 0.1 * w * sin(s * 13) * gate(s, 6, 7, 0.2)
		flap = 0.12 + 0.88 * (1 - gate(s, BEE_LAND + 0.3, BEE_GO - 0.5, 0.3))
	else
		local k = ((s - BEE_GO) % 12) / (12 - BEE_GO + BEE_LAND)
		x, y, z = beeAt(k)
		local e = 0.004
		local x0, _, z0 = beeAt(math.max(k - e, 0))
		local x1, _, z1 = beeAt(math.min(k + e, 1))
		head = math.atan2(-(z1 - z0), x1 - x0)
		lean = 0.25 * sin(TAU * k)
	end
	set(out, "Bee", x, y + 0.12 * sin(t * TAU / 0.6) * flap, z, 0, head, lean)
	-- drawn at 30 frames a second a wing beat must be slow enough to see: 7 a second, wide
	local beat = 0.75 * sin(t * TAU * 7) * flap
	set(out, "WingL", 0, 0, 0, -0.55 - beat, 0, -0.35)
	set(out, "WingR", 0, 0, 0, 0.55 + beat, 0, -0.35)
end

------------------------------------------------------------------------ Sugar Shelf: a cherry plays the letters, and one thing leads to another
local HOP0, HOP = 0.9, 0.62 -- first jump, seconds a jump
-- stops on the way, x and y in studs from the cherry's place in the left cup: cup, S, U, G, A, R, cup
local STOP_X = { 0, 5, 9, 13, 17, 21, 26 }
local STOP_Y = { 0, 2.1, 2.1, 2.1, 2.1, 2.1, 0 }
Motion.CHERRY = { first = HOP0, hop = HOP, x = STOP_X, y = STOP_Y }

local function candy(t: number, near: number, _aim: number, out: Out)
	local s = t % 9
	for i = 1, 5 do
		-- a letter gives under the cherry, springs back over, settles; and waves at a player who comes close
		local since = s - (HOP0 + HOP * i)
		local hit = ring(since, 15, 4.2)
		local wave = near * math.max(0, sin(t * TAU / 3 - i * 0.7)) ^ 2
		set(out, "L" .. i, 0, 0.75 * wave - 0.8 * hit, 0, 0.12 * hit, 0, (if i % 2 == 0 then 1 else -1) * (0.1 * ring(since, 11, 2.6) + 0.05 * wave))
	end
	local k = (s - HOP0) / HOP
	local n = floor(k)
	if k < 0 then
		-- in the cup: it bobs in the icing, then ducks to jump
		local duck = smooth((s - HOP0 + 0.45) / 0.35)
		set(out, "Cherry", 0, 0.14 * sin(t * TAU / 1.5) * (1 - duck) - 0.8 * duck, 0, 0, 0, 0.12 * sin(t * TAU / 3) * (1 - duck))
	elseif n < 6 then
		local f = k - n
		local a, b = n + 1, n + 2
		local high = if n == 0 or n == 5 then 3.2 else 2.6
		local y0 = STOP_Y[a] + (if n == 0 then -0.8 * (1 - f) else 0)
		-- it turns once on the way down into the cup, and rolls a little on every hop
		local roll = if n == 5 then -TAU * smooth(f) else -0.5 * sin(pi * f)
		set(out, "Cherry", mix(STOP_X[a], STOP_X[b], f), mix(y0, STOP_Y[b], f) + high * arc(f), 0, 0, 0, roll)
	elseif s < 5.1 then
		-- down through the icing
		set(out, "Cherry", STOP_X[7], -9 * (s - HOP0 - 6 * HOP), 0, 0, 0, 0, if s < 4.86 then 1 else 0)
	else
		-- and up in the first cup, with a bounce
		local up = back((s - 5.7) / 0.55, 2.6)
		set(out, "Cherry", 0, -2.6 * (1 - up) + 0.14 * sin(t * TAU / 1.5) * smooth((s - 6.6) / 0.6), 0, 0, 0,
			0.12 * sin(t * TAU / 3) * smooth((s - 6.6) / 0.6), if s < 5.7 then 0 else 1)
	end
	-- the drip over the right lollipop swells all round the story, and the cherry's landing in that cupcake shakes it
	-- loose; it hits the lollipop's edge and sets it turning, and the left one catches up
	local land = HOP0 + 6 * HOP
	local d = (s - land - 0.12) % 9
	local fall = d * d * 30
	local grow = smooth((d - 1.2) / 2) * 1.0 + 1.3 * smooth((d - 3.2) / 5.4) ^ 2
	if d < 0.3 then
		set(out, "Drop", 0, -1.3 - fall, 0, 0, 0, 0, if fall < 1.7 then 1 else 0)
	else
		set(out, "Drop", 0, 1 - grow, 0, 0, 0, 0)
	end
	set(out, "String", 0, if d < 0.4 then -0.9 - 2.3 * (1 - back(d / 0.4, 3)) else -0.9 - math.max(0, grow), 0, 0, 0, 0)
	for i, name in { "PopR", "PopL" } do
		local a = s - land - 0.34 - (i - 1) * 0.3
		-- a knock, two fast turns that run down, a last rock past the mark and back
		local w = 2 * TAU * (1 - (1 - clamp(a / 2.6, 0, 1)) ^ 3) + (if a > 2.4 then 0.12 * ring(a - 2.4, 7, 2.2) else 0)
		set(out, name, 0, if i == 1 then -0.3 * ring(a, 20, 6) else 0, 0, 0, 0, (if i == 1 then 1 else -1) * (w % TAU))
	end
end

------------------------------------------------------------------------ Glassreach: light walks behind the mirrors
local BEAM0, BEAM1 = 0.8, 4.8 -- the bar leaves the left post, reaches the right one
local BEAM_W = 28 -- studs it walks
local function crystal(t: number, near: number, aim: number, out: Out)
	local s = t % 10
	local k = smooth((s - BEAM0) / (BEAM1 - BEAM0)) * 0.35 + clamp((s - BEAM0) / (BEAM1 - BEAM0), 0, 1) * 0.65
	set(out, "Beam", BEAM_W * k, 0, 0, 0, 0, 0, if k > 0.01 and k < 0.985 then 1 else 0)
	for i = 1, 5 do
		-- when does the bar stand behind this column? (columns 5 studs apart, the first 4 from the post)
		local at = BEAM0 + (BEAM1 - BEAM0) * ((5 * i - 1) / BEAM_W)
		for row, name in { "T", "B" } do
			local a = (s - at - (row - 1) * 0.16 + 0.1) / 1.25
			local turn = TAU * back(a, 1.1)
			-- off the beat they lean with the player like mirrors following a face
			local lean = 0.3 * aim * near * (1 - gate(s, BEAM0, BEAM1 + 1.2, 0.4))
			set(out, name .. i, 0, 0, 0, 0, (if row == 1 then -1 else 1) * turn + lean + 0.05 * sin(t * TAU / 5 + i), 0)
		end
	end
	-- the prism takes the light, kicks round, and throws the fan
	local hit = s - BEAM1
	set(out, "Prism", 0, 0.25 * sin(t * TAU / 5) + 0.7 * ring(hit, 12, 3), 0, 0.12 * ring(hit, 10, 2), TAU * back(hit / 1.6, 1.4) + t % 10 * TAU / 10, 0)
	for i, name in { "RayA", "RayB", "RayC" } do
		local e = back((hit - i * 0.08) / 0.5, 2.2) * (1 - smooth((s - 8.4 - i * 0.12) / 0.5))
		e = math.max(e, near)
		local wag = 0.07 * sin(t * TAU / 2.5 + i * 0.9)
		set(out, name, mix(-6.6, 2.6, e) + 0.25 * sin(t * TAU / 2 + i * 2), 0, 0, 0, 0, wag, if e > 0.04 then 1 else 0)
	end
	for i = 1, 2 do
		-- round the crown: high in front, low behind, never across the words
		local a = t * TAU / 14 + i * pi
		set(out, "Shard" .. i, 18 * cos(a), 1.6 + 1.8 * sin(a) + 0.4 * sin(t * TAU / 3.5 + i), 5.5 * sin(a), 0.3 * sin(a), t * TAU / 3.5, 0.35 * cos(a))
	end
end

------------------------------------------------------------------------ Thunderhead: the cloud strikes its own name
local STRIKE = 5.2
Motion.STRIKE = STRIKE
local function storm(t: number, near: number, aim: number, out: Out)
	local s = t % 8
	local charge = smooth((s - 0.8) / 4) ^ 1.6 * (if s < STRIKE then 1 else 0)
	local since = s - STRIKE
	local kick = ring(since, 9, 1.6)
	local shiver = 0.09 * charge * charge * sin(t * TAU * 9)
	local rest = 1 - charge
	local calm = 0.35 * sin(t * TAU / 8)
	-- the two lobes draw together and down over the name, then the bolt throws them apart
	local let = if since > 0 then exp(-since * 7) else 0
	local pull = charge + let
	set(out, "CloudL", 1.7 * pull - 1.9 * kick + calm + shiver, -1.0 * pull + 1.3 * kick + 0.3 * sin(t * TAU / 4), 0.8 * near, 0.16 * near, 0, -0.05 * pull + 0.06 * kick)
	set(out, "CloudR", -1.9 * pull + 2.2 * kick - calm - shiver, -1.3 * pull + 1.5 * kick + 0.3 * sin(t * TAU / 4 + 1.7), 0.6 + 1.1 * near, 0.2 * near, 0, 0.07 * pull - 0.08 * kick)
	-- the plate swings on its springs, hardest on the side that was hit
	set(out, "Word", 0.12 * shiver, -1.1 * ring(since, 17, 2.6) + 0.1 * sin(t * TAU / 4) * rest, 0.35 * ring(since, 13, 2), -0.1 * ring(since, 11, 1.8), 0.04 * aim * near, -0.055 * ring(since, 14, 1.9) + 0.012 * sin(t * TAU / 8) * rest)
	for i = 1, 3 do
		-- three rings fill, one by one, and go out with the bolt
		local at = 0.6 + i * 1.05
		local on = s > at and s < STRIKE + 0.1
		set(out, "Charge" .. i, 0, 0, 0, 0, 0, 0, if on then 1 else 0)
	end
	-- two forks of the bolt, the name alight once: never more than three flashes in a second (photosensitive players)
	local fork = (since > 0 and since < 0.12) or (since > 0.2 and since < 0.36)
	set(out, "Lit", 0, 0, 0, 0, 0, 0, if since > 0 and since < 0.42 then 1 else 0)
	set(out, "Bolt", if since > 0.18 then -5 else 0, 0, 0, 0, 0, 0, if fork then 1 else 0)
	-- the cups: a lazy turn that races as the charge builds and runs down after; whole turns, so it joins up
	set(out, "Cups", 0, 0, 0, 0.05 * sin(t * TAU / 2) * charge, TAU * 7 * (s / 8 + 0.12 * sin(TAU * (s / 8 - 0.62)) + 0.12 * sin(TAU * 0.62)), 0)
end

------------------------------------------------------------------------ Pet Pods: somebody lives in the O
local function pods(t: number, near: number, aim: number, out: Out)
	local s = t % 9
	local quiet = 1 - near
	-- three tries, each harder than the last
	local rock = quiet * (0.07 * gate(s, 0.4, 0.95, 0.12) * sin((s - 0.4) * 19) + 0.13 * gate(s, 1.35, 2.0, 0.12) * sin((s - 1.35) * 19) + 0.2 * gate(s, 2.4, 3.2, 0.12) * sin((s - 2.4) * 19))
	-- it looks out from 3.5 to 7.3, or as long as somebody is there
	local up = back((s - 3.5) / 0.6, 2.2) * (1 - smooth((s - 7.2) / 0.22))
	up = math.max(up, near)
	local slam = quiet * ring(s - 7.42, 16, 4)
	local hop = quiet * 0.35 * arc((s - 2.4) / 0.4)
	set(out, "Egg", 0, hop, 0, 0, 0, rock + 0.05 * slam + 0.015 * sin(t * TAU / 3) * quiet)
	-- the lid rides on its head like a hat
	set(out, "Lid", 0.7 * up, 2.7 * up + 0.35 * abs(slam) + 0.1 * sin(t * TAU / 1.5) * up, -0.4 * up, -0.1 * up, 0.12 * sin(t * TAU / 3) * up, -0.36 * up + 0.05 * sin(t * TAU / 1.5) * up)
	-- left, right, then straight at you
	local look = 0.9 * (gate(s, 5.6, 6.5, 0.18) - gate(s, 4.4, 5.3, 0.18))
	look = mix(look, aim, near)
	set(out, "Pal", 0.12 * look * up, 0.7 * up + 0.1 * sin(t * TAU / 1.5) * up, 0, 0.05 * up, 0.38 * look, -0.05 * look)
	-- a blink now and then: the pupils drop out of the whites for a tenth of a second
	local blink = (t % 3) > 2.88
	set(out, "Pupils", 0.36 * look, 0.22 * up * sin(t * TAU / 4.5) * quiet, 0.02, 0, 0, 0, if blink or up < 0.08 then 0 else 1)
end

------------------------------------------------------------------------ Fuse Pets: two halves, one gold paw
local SLAM, SPLIT = 3.7, 7.1
Motion.SLAM = SLAM
local function fuse(t: number, near: number, _aim: number, out: Out)
	local s = t % 8
	local since = s - SLAM
	local whole = since >= 0 and s < SPLIT
	-- the halves: they fly out of the gold paw, circle faster and faster, draw back, and slam
	local k = clamp((s + 8 - SPLIT) % 8 / (8 - SPLIT + SLAM), 0, 1)
	local spin = TAU * 3 * k ^ 1.7
	local r = 4.6 * back(k / 0.16, 1.6) * (1 - 0.25 * near) + 1.3 * smooth((k - 0.78) / 0.12) -- the draw back
	r *= 1 - smooth((k - 0.93) / 0.07) ^ 2
	local lift = 0.5 * sin(TAU * 2 * k) * (1 - k)
	local shake = 0.1 * (gate(k, 0.8, 0.93, 0.03) + 0.5 * near) * sin(t * TAU * 8)
	for i, name in { "HalfL", "HalfR" } do
		local a = spin + (if i == 1 then pi else 0)
		set(out, name, r * cos(a) + shake, lift + shake, 0.55 * r * sin(a), 0, spin * 1.0 % TAU * (1 - smooth((k - 0.78) / 0.12)), (if i == 1 then 1 else -1) * 0.25 * r / 4.6, if whole then 0 else 1)
	end
	if whole then
		-- one flip on the way down into its seat, a bounce, a proud turn, a shudder before it splits
		local f = clamp(since / 0.55, 0, 1)
		local y = 5.3 * (1 - f * f) + 2.2 * arc(since / 0.55) + 1.1 * arc((since - 0.55) / 0.36) + 0.4 * arc((since - 0.91) / 0.24)
		local out2 = smooth((s - SPLIT + 0.45) / 0.45)
		local shudder = 0.12 * gate(s, SPLIT - 0.9, SPLIT, 0.1) * sin(t * TAU * 9)
		set(out, "Gold", shudder, y + 5.3 * out2, 0, 0, TAU * smooth(since / 0.55) + TAU * smooth((since - 1.6) / 1.2), 0)
	else
		set(out, "Gold", 0, 0, 0, 0, 0, 0, 0)
	end
	-- landing, it shoves the two words apart; they roll back along the rail and touch it again
	local shove = ring(since - 0.55, 8, 1.9) + 0.35 * ring(s - SPLIT, 10, 3)
	set(out, "WordL", -1.6 * shove, 0, 0, 0, 0, 0.03 * ring(since - 0.55, 15, 3))
	set(out, "WordR", 1.6 * shove, 0, 0, 0, 0, -0.03 * ring(since - 0.55, 15, 3))
end

------------------------------------------------------------------------ Skills: a comet draws a paw of stars
-- star places in studs from the comet's joint (the plate's centre, half a stud up); the comet starts and ends off the plate
local STAR_X = { -6, -3, 3, 6, 0 }
local STAR_Y = { 0.25, 4.75, 4.75, 0.25, -4.75 }
local DRAW0, LEG = 1, 0.95 -- first star, seconds from star to star
Motion.STARS = { x = STAR_X, y = STAR_Y, first = DRAW0, leg = LEG }
local function skills(t: number, near: number, aim: number, out: Out)
	local s = t % 11
	local done = DRAW0 + 5 * LEG -- back at the first star: the paw is whole
	local fade = 9.4
	for i = 1, 5 do
		local at = DRAW0 + (i - 1) * LEG
		local since = s - at
		-- lit as the comet passes; when the paw closes they jump one after another; they go out one by one
		local on = (s > at and s < fade + i * 0.16) or near > 0.5
		local cheer = s - done - 0.25 - i * 0.12
		local jump = 1.1 * arc(cheer / 0.5) + 0.8 * near * math.max(0, sin(t * TAU / 2.75 - i * 0.8)) ^ 4
		set(out, "Star" .. i, 0, 0, 0.25 + jump, 0, 0, pi * back(since / 0.6, 2) + pi * smooth(cheer / 0.5) + 0.1 * sin(t * TAU / 2.75 + i), if on then 1 else 0)
		local line = (s > at + LEG and s < fade + i * 0.16) or near > 0.5
		set(out, "Line" .. i, 0, 0, 0.35 * arc(cheer / 0.5), 0, 0, 0, if line then 1 else 0)
	end
	-- the comet: in from the top left, star to star with a pause of breath on each, round and out to the top right
	local k = (s - DRAW0) / LEG
	local x, y, z = 0, 0, 0
	-- it banks into each new leg over the first third of it
	local head, last, bank = 0, 0, 1
	if k < 0 then
		local f = smooth(1 + k)
		x, y, z = mix(-17, STAR_X[1], f), mix(11, STAR_Y[1], f), mix(-3, 1.2, f)
		head = math.atan2(STAR_Y[1] - 11, STAR_X[1] + 17)
	elseif k < 5 then
		local n = floor(k)
		local f = smooth(k - n)
		local a, b = n + 1, (n + 1) % 5 + 1
		x, y = mix(STAR_X[a], STAR_X[b], f), mix(STAR_Y[a], STAR_Y[b], f)
		z = 1.2 + 1.1 * sin(pi * f)
		head = math.atan2(STAR_Y[b] - STAR_Y[a], STAR_X[b] - STAR_X[a])
		last = if n == 0 then math.atan2(STAR_Y[1] - 11, STAR_X[1] + 17) else math.atan2(STAR_Y[a] - STAR_Y[n], STAR_X[a] - STAR_X[n])
		bank = smooth((k - n) / 0.34)
	else
		local f = clamp((s - done) / 1.3, 0, 1)
		x, y, z = mix(STAR_X[1], 17, f * f), STAR_Y[1] + 14 * f * f, 1.2 + 2 * f
		head = math.atan2(14, 17 - STAR_X[1])
		last = math.atan2(STAR_Y[1] - STAR_Y[5], STAR_X[1] - STAR_X[5])
		bank = smooth(f / 0.3)
	end
	local swing = (head - last + pi) % TAU - pi -- the short way round
	set(out, "Comet", x, y, z, 0, 0, if bank < 1 then last + swing * bank else head, if s < done + 1.3 then 1 else 0)
	-- the ring turns like clockwork: an eighth at a time with a small overshoot, a moon riding on it
	local tick = floor(t / 3)
	local ringA = (tick + back((t / 3 - tick) / 0.35, 2)) * TAU / 8
	set(out, "Ring", 0, 0, 0, 0.1 * near, 0.22 * aim * near, -(ringA % TAU))
end

------------------------------------------------------------------------ Top Players: nobody keeps the crown
-- step tops in studs from the first step's: second to the left, third to the right
local SX = { 0, -6.75, 6.75 }
local SY = { 0, -2, -3.5 }
Motion.CROWN = { x = SX, y = SY }
local function top(t: number, near: number, aim: number, out: Out)
	local s = t % 9
	-- jumps: 3 to 2 at 1, 2 to 1 at 2.7, a flip on the spot at 4.6, off again to 3 at 7.4
	local J = { { 1, 0.8, 3, 2, 4.6 }, { 2.7, 0.6, 2, 1, 3 }, { 4.6, 0.85, 1, 1, 5 }, { 7.4, 0.75, 1, 3, 2.2 } }
	local press = { 0, 0, 0 }
	local onStep = 3
	local x, y, roll, bow = SX[3], SY[3], 0, 0
	for i, j in J do
		local at, dur, a, b, high = j[1], j[2], j[3], j[4], j[5]
		if s >= at + dur then
			onStep = b
			x, y = SX[b], SY[b]
		elseif s >= at then
			local f = (s - at) / dur
			x, y = mix(SX[a], SX[b], f), mix(SY[a], SY[b], f) + high * arc(f)
			onStep = 0
			roll = if i == 3 then -TAU * smooth(f) else (if SX[b] > SX[a] then -1 else 1) * 0.35 * sin(TAU * f)
		end
		-- each step dips as the crown pushes off and gives when it lands
		press[a] += 0.45 * gate(s, at - 0.3, at - 0.02, 0.2) - 0.35 * ring(s - at, 13, 4)
		press[b] += 0.7 * ring(s - at - dur, 14, 3.4)
	end
	-- the step it is about to land on rises to meet it: everybody wants the crown
	press[2] -= 0.5 * gate(s, 0.7, 1.5, 0.3)
	press[1] -= 0.6 * gate(s, 2.3, 3.1, 0.3)
	press[3] -= 0.4 * gate(s, 7.2, 7.9, 0.3)
	for n = 1, 3 do
		set(out, "Step" .. n, 0, clamp(-press[n], -0.9, 0.9), 0, 0, 0, 0)
	end
	if onStep > 0 then
		y -= press[onStep]
		bow = 0.3 * near * (0.6 + 0.4 * sin(t * TAU / 3))
	end
	set(out, "Crown", x, y, 0, bow, 0.35 * aim * near + 0.12 * sin(t * TAU / 4.5), roll)
	set(out, "FlagL", 0, 0, 0, 0, 0.35 * sin(t * TAU / 3) - 0.15, 0.06 * sin(t * TAU / 3 + 1))
	set(out, "FlagR", 0, 0, 0, 0, 0.35 * sin(t * TAU / 3 + 2) + 0.15, 0.06 * sin(t * TAU / 3 + 2.4))
end

------------------------------------------------------------------------ Catch Pets: the arrow is painted again and again
local STROKE, SLIDE = 0.7, 7.3
Motion.PAINT = { stroke = STROKE, slide = SLIDE }
local function catch(t: number, near: number, _aim: number, out: Out)
	local s = t % 9
	-- the roller: four strokes across, each lower; then up to the beam and out of the way
	local k = (s - 0.8) / STROKE
	-- numbers below are from the middle of the board; it hangs (its joint, its rest) 14.4 right of that and 5.2 up
	local x, y, z, tilt = 14.4, 5.2, 0.4, 0
	if k >= 0 and k < 4 then
		local n = floor(k)
		-- first a short step down to where the next stroke starts, then the stroke
		local down = smooth((k - n) / 0.24)
		local f = smooth((k - n - 0.24) / 0.76)
		local W = { 2.6, 2.6, 6, 3.6 }
		local w, w0 = W[n + 1], W[math.max(n, 1)]
		local way = if n % 2 == 0 then 1 else -1
		x = way * mix(if n == 0 then -w else mix(-w0, -w, down), w, f)
		y = 2.6 - 2.35 * (if n == 0 then 0 else n - 1 + down) - 0.3 * sin(pi * f)
		z, tilt = 0.25 * (1 - sin(pi * f)), -0.12 * way * cos(pi * f)
	end
	local park = if k < 0 then 1 - smooth((s - 0.1) / 0.7) else smooth((s - 0.8 - 4 * STROKE) / 0.8)
	if k < 0 then
		x, y, z, tilt = mix(-2.6, 14.4, park), mix(2.6, 5.2, park), mix(0.25, 0.4, park) + 1.2 * sin(pi * park), mix(-0.12, 0, park)
	elseif k >= 4 then
		x, y, z, tilt = mix(-3.6, 14.4, park), mix(-4.45, 5.2, park), mix(0.25, 0.4, park) + 1.2 * sin(pi * park), mix(-0.12, 0, park)
	end
	set(out, "Roller", x - 14.4, y - 5.2 + 0.12 * sin(t * TAU / 3) * park, z - 0.4, 0, 0, tilt + 0.04 * sin(t * TAU / 3) * park)
	-- the paint lands wet (it swells and settles), presses down twice, then slides off from the tip up
	local press = -0.75 * (arc((s - 4.5) / 0.42) + arc((s - 5.05) / 0.42)) - near * 0.6 * math.max(0, sin(t * TAU / 1.5)) ^ 3 * gate(s, 5.6, SLIDE - 0.2, 0.2)
	for i = 1, 4 do
		local born = s - (0.8 + STROKE * (i - 1) + 0.28)
		local off = s - SLIDE - (4 - i) * 0.17
		local fall = if off > 0 then 0.35 * smooth(off / 0.3) + 15 * math.max(0, off - 0.25) ^ 2 else 0
		local show = if born > 0 and fall < 7 then 1 else 0
		set(out, "Dab" .. i, 0, press * (1 - smooth(off / 0.1)) - fall, 0.28 * ring(born, 12, 4) + 0.05, 0, 0, 0, show)
	end
	set(out, "Bucket", 0, 0, 0, 0.05 * sin(t * TAU / 3), 0, 0.08 * sin(t * TAU / 2.25) + 0.16 * ring(s - 0.9, 7, 1.3) + 0.12 * ring(s - 4.6, 7, 1.3))
end

local POSES = { Meadow = meadow, Candy = candy, Crystal = crystal, Storm = storm, Pods = pods, Fuse = fuse, Skills = skills, Top = top, Catch = catch } :: { [string]: (number, number, number, Out) -> () }

function Motion.pose(id: string, t: number, near: number, aim: number, out: Out): Out
	local f = POSES[id]
	if f then
		f(t, near, aim, out)
	end
	return out
end

------------------------------------------------------------------------ gate boards
-- The big padlock of a stage gate. state "short": hangs still, a slow sway. "ready": the body drags down on its shackle,
-- shakes, snaps back up: every 2.6 s, asking to be opened. (It pulls down, never up: up would cover the price.)
-- Returns x, y, z, rx, ry, rz of the body, and how much higher than that the shackle stays.
function Motion.lock(state: string, t: number, seed: number): (number, number, number, number, number, number, number)
	local p = t + seed * 1.37
	if state ~= "ready" then
		return 0, 0, 0, 0, 0, 0.05 * sin(p * TAU / 4), 0
	end
	local s = p % 2.6
	local pull = smooth(s / 0.5) * (1 - smooth((s - 1.15) / 0.08))
	local shake = pull * gate(s, 0.35, 1.1, 0.15)
	local snap = ring(s - 1.2, 15, 3.6)
	return 0.16 * shake * sin(s * 46), 0.35 * snap - 0.85 * pull, 0.35 * pull, 0, 0, 0.13 * shake * sin(s * 39) + 0.16 * ring(s - 1.2, 11, 2.4), 0.8 * pull
end

-- The opening, `a` seconds after the gate opened. The shackle snaps up and flies off; the body swells back, falls and
-- tumbles; then the plaque turns over on its axle (half a turn with an overshoot). OPEN: when it is all over.
Motion.OPEN = 1.9
Motion.FLIP0, Motion.FLIP1 = 0.45, 1.35
function Motion.burst(a: number): { flip: number, body: Pose, shackle: Pose }
	local f = clamp((a - Motion.FLIP0) / (Motion.FLIP1 - Motion.FLIP0), 0, 1)
	local fly = math.max(0, a - 0.12)
	local gone = if a < 1.1 then 1 else 0
	return {
		flip = pi * back(f, 1.6),
		shackle = { 7 * fly, 1.1 * back(a / 0.12, 3) + 15 * fly - 24 * fly * fly, 6 * fly, 5 * fly, 0, -8 * fly, gone },
		body = { -2.2 * fly, 0.4 * arc(a / 0.2) + 5 * fly - 26 * fly * fly, 4.5 * fly, -3 * fly, 0, 4 * fly, gone },
	}
end

-- The open plaque: small and calm, one slow breath.
function Motion.calm(t: number, seed: number): number
	return 0.035 * sin((t + seed) * TAU / 5)
end

------------------------------------------------------------------------ small things, one motion each
-- x, y, z, rx, ry, rz about the thing's own joint, in the reader's frame.
local SMALL: { [string]: (number, number) -> (number, number, number, number, number, number) } = {}

-- a medal turns over like a coin on its edge
function SMALL.Medal(t, seed)
	local s = (t + seed) % 6
	return 0, 0.5 * arc((s - 0.4) / 0.9), 0, 0, TAU * smooth((s - 0.4) / 0.9), 0.1 * ring(s - 1.3, 12, 3)
end
-- a plot's paw pats twice and waves
function SMALL.Pat(t, seed)
	local s = (t + seed) % 5
	local p = arc((s - 0.4) / 0.3) + arc((s - 0.78) / 0.3)
	return 0, 0.25 * p, 0.7 * p, 0, 0, 0.32 * gate(s, 1.4, 2.6, 0.2) * sin((s - 1.4) * 11)
end
-- half of a high five: the other half is the mirror of it (the runtime turns it round)
function SMALL.Clap(t, seed)
	local s = (t + seed) % 5
	local wind = smooth((s - 0.4) / 0.5) * (1 - smooth((s - 1.0) / 0.12))
	local hit = ring(s - 1.12, 13, 3.4)
	return -0.9 * wind - 0.5 * hit, 0.15 * wind, 0, 0, 0, 0.4 * wind + 0.12 * hit
end
-- the vane on a waypoint swings off its mark and settles back
function SMALL.Vane(t, seed)
	local s = (t + seed) % 7
	return 0, 0, 0, 0, 0.5 * smooth((s - 0.5) / 0.4) * (1 - smooth((s - 0.9) / 0.3)) - 0.42 * ring(s - 1.05, 6, 1.4), 0
end
-- a finger post's arm nudges the way it points (local -x is the tip)
function SMALL.Nudge(t, seed)
	local s = (t + seed) % 3.6
	return -0.7 * (arc((s - 0.4) / 0.4) + 0.7 * arc((s - 0.82) / 0.36)), 0, 0, 0, 0, 0
end
Motion.SMALL = SMALL

-- The paw trail: print n of a run of prints rises as the step passes. `along` is the print's place from the start in
-- studs; the step runs at SPEED and starts again every TRAIL seconds. Returns how high it is lifted and its glow 0..1.
Motion.TRAIL = 4
Motion.TRAIL_SPEED = 34
function Motion.trail(t: number, along: number): (number, number)
	local s = (t - along / Motion.TRAIL_SPEED) % Motion.TRAIL
	local k = arc(s / 0.5)
	return 0.55 * k, k
end

return Motion
