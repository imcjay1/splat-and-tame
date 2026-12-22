--!strict
-- The 3D egg in the hatch (premium12): every number of how it drops, strains, cracks along its own seam, bursts, and what
-- flies off it. Pure: no requires, no Roblox globals. HatchModel.plan stays the only clock (drop, cracks, pause, burst,
-- total): this file only says what the egg looks like at a moment of that plan, so nothing here can make a hatch longer.
--
--   at(plan, lt, reduced)          the egg at lt seconds: drop, squash, tilt, how far the seam is open, light, camera
--   storyTime(pod, plan, lt)       which moment of the pod's own story to show, so its big beat lands on the burst
--   shell(id, state, joint)        the shove on one part (Low, Up, or a feature thrown clear), studs and radians
--   drop(i, n, state, ...)         the paint that squirts out of the crack
--   fleck(kind, i, n, k)           the island's burst: petals, sprinkles, shards, lightning, stars, paint
--   sign / tear                    the Masterpiece Pod: the signature and the torn canvas

local M = {}

local TAU = math.pi * 2
local sin, cos, exp, abs, max, min = math.sin, math.cos, math.exp, math.abs, math.max, math.min

local function clamp01(v: number): number
	return if v < 0 then 0 elseif v > 1 then 1 else v
end
local function ramp(s: number, a: number, b: number): number
	local k = clamp01((s - a) / max(1e-4, b - a))
	return k * k * (3 - 2 * k)
end
local function spring(k: number, hz: number, damp: number): number
	return if k <= 0 then 0 else 1 - exp(-damp * k) * cos(TAU * hz * k)
end
local function ring(k: number, hz: number, damp: number): number
	return if k <= 0 then 0 else exp(-damp * k) * sin(TAU * hz * k)
end
-- a steady pseudo-random number 0..1 for piece i: the same burst on every device
local function rnd(i: number, salt: number): number
	local v = sin(i * 127.1 + salt * 311.7) * 43758.5453
	return v - math.floor(v)
end
M.rnd = rnd

M.GONE = 0.62 -- seconds after the burst when the last bit of shell is off the stage

export type State = {
	y: number, -- where the egg's middle is on its stage, as HatchModel's drop always had it: -1.5 off the top, 0.5 home
	w: number, h: number, -- squash
	tilt: number, -- radians, sideways
	nod: number, -- radians, forwards
	open: number, -- 0 shut .. 1 the seam wide open
	lean: number, -- which way the lid tips, -1..1
	light: number, -- 0..1 what leaks out
	dark: number, -- 0..1 how far the egg itself falls into shadow round that light
	zoom: number, -- 1 = the framing distance; smaller is closer
	jolt: number, -- 0..1 fades after each crack (camera, droplets)
	out: number, -- seconds since the burst (below 0: not yet)
	size: number, -- 1, then to 0 as the pieces leave
}

-- plan: HatchModel.Plan. Rarer pods have more cracks, a longer pause and more of everything in it, all from the plan.
function M.at(plan: any, lt: number, reduced: boolean): State
	local drop, burst = max(0.01, plan.drop), plan.burst
	local k = clamp01(lt / drop)
	local y = if k < 1 then -1.5 + 2 * (1 - (1 - k) ^ 3) else 0.5
	local land = lt - drop
	local calm = if reduced then 0.35 else 1
	-- the landing: a squash that rings once
	local a = 0.16 * calm * ring(land, 3.4, 11) - 0.1 * calm * (if k < 1 then ramp(k, 0.2, 0.9) else 0)
	local tilt, nod = 0, 0
	if lt >= drop and lt < plan.pauseStart then
		-- the wobble keeps HatchModel's strength and rate (degrees), rocking about the foot
		local span = max(0.01, plan.pauseStart - drop)
		local g = clamp01(land / span)
		tilt = math.rad(plan.wobbleMax * (0.3 + 0.7 * g)) * sin(land * (2.5 + 3.5 * g) * TAU) * (1 - ramp(lt, plan.pauseStart - 0.07, plan.pauseStart))
		nod = tilt * 0.35 * cos(land * 9)
	end
	-- each crack is a snap: the lid jumps up a step and nearly settles
	local open, lean, jolt = 0, 0, 0
	local n = #plan.cracks
	for i, c in plan.cracks do
		local kk = lt - c
		if kk >= 0 then
			open += (0.34 / n) * spring(kk, 5, 16)
			lean = if i % 2 == 1 then 1 else -1
			jolt = max(jolt, exp(-kk * 9))
		end
	end
	local strain = 0
	if plan.pauseEnd > plan.pauseStart and lt >= plan.pauseStart then
		strain = clamp01((lt - plan.pauseStart) / (plan.pauseEnd - plan.pauseStart))
		-- held shut from outside, pushed from inside: it swells, trembles, and shows more light every moment
		open += strain * 0.22 + calm * 0.05 * strain * abs(sin(lt * 38))
		a -= 0.05 * calm * strain * (1 + 0.4 * sin(lt * 31))
		tilt += math.rad(1.6) * calm * strain * sin(lt * 47)
	end
	-- the last breath in
	local gather = ramp(lt, plan.pauseEnd, burst)
	if lt < burst then
		a += 0.13 * calm * gather
		open *= 1 - 0.6 * gather
	end
	local out = lt - burst
	local light = if lt < burst then clamp01(open * 2.2 + 0.25 * strain) else exp(-max(0, out) * 5)
	local h = 1 - a
	return {
		y = y, w = 1 / math.sqrt(max(0.3, h)), h = h, tilt = tilt, nod = nod, open = open, lean = lean, light = light,
		dark = if lt < burst then strain * clamp01((plan.fx.darken or 0) * 2) else 0,
		zoom = 1 - 0.1 * calm * strain, jolt = jolt * calm, out = out,
		size = if out <= 0 then 1 else 1 - ramp(out, 0.3, M.GONE),
	}
end

-- The pod's own story, wound back so that its beat (the hammer's blow, the bloom, the plates' clap) IS the burst.
function M.storyTime(pod: any, plan: any, lt: number): number
	local b = pod.beat
	return (if b then b.at else pod.period * 0.5) + (lt - plan.burst)
end

export type Shove = { x: number, y: number, z: number, rx: number, ry: number, rz: number }
-- The two halves open along the seam; at the burst the lid goes over backwards, the bowl kicks down and back, and every
-- part that is not riding on them is thrown clear the way it already points.
function M.shell(id: string, s: State, joint: { number }, i: number, reduced: boolean): Shove
	local o: Shove = { x = 0, y = 0, z = 0, rx = 0, ry = 0, rz = 0 }
	local k = max(0, s.out)
	local far = if reduced then 0.35 else 1
	if id == "Up" then
		o.y = 1.15 * s.open + (15 * k - 22 * k * k) * far
		o.z = 3.5 * k * far
		o.rx = 0.38 * s.open + (if reduced then 0 else 6.5 * k)
		o.rz = 0.42 * s.open * s.lean + (if reduced then 0 else 2 * s.lean * k)
		o.x = 2.4 * s.lean * k * far
	elseif id == "Low" or id == "Body" then
		o.y = (-1.5 * k - 5 * k * k) * far
		o.z = 2.5 * k * far
		o.rx = if reduced then 0 else -1.2 * k
	elseif k > 0 then
		local x, z = joint[1], joint[3]
		local d = math.sqrt(x * x + z * z)
		local ang = if d > 0.4 then math.atan2(z, x) else rnd(i, 3) * TAU
		local v = (8 + 5 * rnd(i, 5)) * far
		o.x, o.z = cos(ang) * v * k, sin(ang) * v * k * 0.5
		o.y = ((7 + 5 * rnd(i, 7)) * k - 24 * k * k) * far
		if not reduced then
			o.rx, o.ry, o.rz = (rnd(i, 9) - 0.5) * 16 * k, (rnd(i, 11) - 0.5) * 16 * k, (rnd(i, 13) - 0.5) * 16 * k
		end
	end
	return o
end

-- Paint out of the crack: droplet i of n. seam and radius in studs. Returns x, y, z, size (0 = not out).
M.DROPS = 10
function M.drop(i: number, n: number, plan: any, lt: number, seam: number, radius: number): (number, number, number, number)
	local which = (i - 1) % max(1, #plan.cracks) + 1
	local k = lt - plan.cracks[which]
	if k <= 0 or k > 0.7 or lt >= plan.burst then
		return 0, 0, 0, 0
	end
	local ang = -math.pi / 2 + (rnd(i, 1) - 0.5) * 2.6 -- the front half, where the player sees it (front is -Z)
	local v = 3 + 3.5 * rnd(i, 2)
	local d = radius + v * k
	return cos(ang) * d, seam + (3 + 3 * rnd(i, 4)) * k - 11 * k * k, sin(ang) * d, (0.2 + 0.22 * rnd(i, 6)) * (1 - ramp(k, 0.45, 0.7)) * ramp(k, 0, 0.05)
end

------------------------------------------------------------------------ the island's burst, on screen
-- One piece, k seconds after the burst: x and y from the middle of the pod in pod widths (y down), turn in degrees, size
-- in pod widths, alpha 0..1 (0: not drawn).
export type Fleck = { x: number, y: number, turn: number, size: number, alpha: number }
M.FLECK_TIME = { petals = 1.5, sprinkles = 1.05, shards = 0.75, lightning = 0.55, stars = 1.1, paint = 1.1 } :: { [string]: number }
function M.fleckCount(step: number, reduced: boolean, low: boolean): number
	if reduced then
		return 0
	end
	local n = 8 + 2 * math.clamp(step, 1, 7)
	return if low then math.floor(n / 2) else n
end
function M.fleck(kind: string, i: number, n: number, k: number): Fleck
	local long = M.FLECK_TIME[kind] or 1
	local f: Fleck = { x = 0, y = 0, turn = 0, size = 0.1, alpha = 0 }
	if k < 0 or k >= long then
		return f
	end
	local u = k / long
	local ang = (i - 0.5 + 0.6 * (rnd(i, 21) - 0.5)) / n * TAU
	local r1, r2, r3 = rnd(i, 22), rnd(i, 23), rnd(i, 24)
	if kind == "petals" then
		-- thrown out, caught by the air, rocking down
		local out = (0.55 + 0.55 * r1) * (1 - exp(-k * 4.5))
		f.x = cos(ang) * out + 0.09 * sin(k * 6 + r2 * 6)
		f.y = sin(ang) * out * 0.8 - 0.25 * (1 - exp(-k * 5)) + 0.42 * k * k * (0.7 + 0.6 * r3)
		f.turn = r2 * 360 + 70 * sin(k * 5 + r1 * 6)
		f.size = 0.12 + 0.07 * r3
		f.alpha = 1 - ramp(u, 0.65, 1)
	elseif kind == "sprinkles" then
		-- a party popper: fast, heavy, tumbling
		local vx, vy = cos(ang) * (1 + 0.7 * r1), -0.75 - 1.1 * r2
		f.x = vx * k
		f.y = vy * k + 2.3 * k * k
		f.turn = r3 * 360 + (600 + 500 * r1) * k * (if i % 2 == 0 then 1 else -1)
		f.size = 0.08 + 0.05 * r3
		f.alpha = 1 - ramp(u, 0.75, 1)
	elseif kind == "shards" then
		-- straight, hard, slowing, each pointing the way it flies, a glint as it stops
		local out = 0.3 + (0.75 + 0.6 * r1) * (1 - exp(-k * 8))
		f.x, f.y = cos(ang) * out, sin(ang) * out
		f.turn = math.deg(ang) + 90
		f.size = (0.13 + 0.1 * r2) * (1 - ramp(u, 0.55, 1)) + 0.03 * exp(-abs(k - 0.3) * 25)
		f.alpha = 1 - ramp(u, 0.7, 1)
	elseif kind == "lightning" then
		-- a few bolts, standing still, twice: strike, dark, strike
		local t0 = 0.05 * (i % 3)
		local kk = k - t0
		local on = (kk >= 0 and kk < 0.09) or (kk > 0.15 and kk < 0.34)
		local out = 0.62 + 0.25 * r1
		f.x, f.y = cos(ang) * out, sin(ang) * out
		f.turn = math.deg(ang) + 90 + 20 * (r2 - 0.5)
		f.size = 0.34 + 0.22 * r3
		f.alpha = if on then 1 - ramp(kk, 0.2, 0.34) else 0
	elseif kind == "stars" then
		local out = (0.5 + 0.7 * r1) * (1 - exp(-k * 5))
		local spin = ang + k * 1.6
		f.x, f.y = cos(spin) * out, sin(spin) * out - 0.1 * k
		f.turn = 180 * k + r2 * 90
		f.size = (0.1 + 0.1 * r3) * (0.75 + 0.25 * sin(k * 20 + i))
		f.alpha = 1 - ramp(u, 0.6, 1)
	else -- paint: blobs that fly, hit the glass between you and it, spread, and run a little
		local fly = 0.16 + 0.12 * r1
		local out = 0.45 + 0.75 * r2
		local g = clamp01(k / fly)
		f.x, f.y = cos(ang) * out * g, sin(ang) * out * g * 0.85 + (if k > fly then 0.09 * (k - fly) * r3 else 0)
		f.turn = r3 * 360
		f.size = if k < fly then 0.06 + 0.04 * r3 else (0.1 + 0.16 * r3) * (1 + 0.25 * exp(-(k - fly) * 14))
		f.alpha = 1 - ramp(u, 0.6, 1)
	end
	return f
end

------------------------------------------------------------------------ the Masterpiece Pod
-- shut -> ready -> sign -> tear -> empty, on the plan's own beats: it lands (shut), the brush salutes (ready), signs
-- through the wobble, the canvas tears a step at each crack and strains through the pause, and flies open at the burst.
function M.stateOf(plan: any, lt: number): string
	if lt < plan.drop then
		return "shut"
	elseif lt < plan.drop + 0.12 * (plan.wobbleEnd - plan.drop) then
		return "ready"
	elseif lt < plan.wobbleEnd then
		return "sign"
	elseif lt < plan.burst then
		return "tear"
	end
	return "empty"
end
function M.signed(plan: any, lt: number): number
	return clamp01((lt - plan.drop - 0.12 * (plan.wobbleEnd - plan.drop)) / max(0.01, 0.88 * (plan.wobbleEnd - plan.drop)))
end
-- The signature: a big loop, two waves and an underline flourish, u 0..1, in studs from the canvas's middle (x to the
-- right as the player sees it), on the bare strip under the picture.
function M.signature(u: number): (number, number)
	if u < 0.35 then
		local a = u / 0.35 * TAU * 1.1 + 2.4
		return -0.85 + 0.32 * cos(a), -1.05 + 0.36 * sin(a)
	elseif u < 0.72 then
		local k = (u - 0.35) / 0.37
		return -0.6 + 1.7 * k, -1.1 + 0.2 * sin(k * TAU * 2.5) * (1 - 0.4 * k)
	end
	local k = (u - 0.72) / 0.28
	return 1.1 - 2.1 * k, -1.5 - 0.1 * k + 0.08 * sin(k * math.pi)
end
M.INK = 40 -- dabs in the signature

export type Tear = { left: number, right: number, brush: Shove, frame: number, back: number }
-- left / right: how far each half has swung (radians); frame: its extra scale; back: 0..1 as it falls behind the animal.
function M.tear(plan: any, lt: number, reduced: boolean): Tear
	local s = M.at(plan, lt, reduced)
	local k = s.out
	local swing = s.open * 1.1
	if k > 0 then
		-- thrown open, past the frame, and flapping back
		swing = 0.4 + 1.75 * spring(k, 1.5, if reduced then 12 else 4.2)
	end
	local u = M.signed(plan, lt)
	local x, y = M.signature(u)
	local b: Shove = { x = 0, y = 0, z = 0, rx = 0, ry = 0, rz = 0 }
	-- the brush rests at (3.4, 4.4, -2.9), its tip 2.2 below; the canvas's middle is (0, 3, -1.9). -X is the player's right
	local tipX, tipY = -x, 3 + y
	local writing = ramp(lt, plan.drop, plan.drop + 0.12 * (plan.wobbleEnd - plan.drop))
	local away = ramp(lt, plan.wobbleEnd - 0.02, plan.wobbleEnd + 0.16)
	b.x = (tipX + 0.55 - 3.4) * writing * (1 - away) + 1.6 * away
	b.y = (tipY + 2.05 - 4.4) * writing * (1 - away) + (1.4 * away)
	b.z = 0.25 * writing * (1 - away) - 0.6 * away
	b.rz = -0.3 * writing * (1 - away) + 0.9 * away
	b.rx = -0.12 * writing * (1 - away)
	if k > 0 then -- it bows and leaves
		b.x += 7 * k
		b.y += 2.5 * k - 5 * k * k
		b.rz += 5 * k * (if reduced then 0 else 1)
	end
	return { left = swing, right = -swing * 0.93, brush = b, frame = 0.1 * ring(k, 1.6, 5), back = ramp(k, 0.1, 0.6) }
end

return M
