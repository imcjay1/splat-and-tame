--!strict
-- Pure maths behind Motion.luau: easing curves, the countTo curve and auto duration, quadratic Bezier flight paths,
-- stagger delays, shake offsets, spring steps and confetti physics. No requires, no Roblox globals: Lune tests it.

local M = {}

local PI = math.pi

------------------------------------------------------------------------ easing (t in 0..1 -> 0..1)
function M.linear(t: number): number
	return t
end

function M.quadOut(t: number): number
	return 1 - (1 - t) * (1 - t)
end

function M.quadIn(t: number): number
	return t * t
end

function M.quintOut(t: number): number
	local u = 1 - t
	return 1 - u * u * u * u * u
end

function M.sineInOut(t: number): number
	return -(math.cos(PI * t) - 1) / 2
end

local C1 = 1.70158 -- Roblox's fixed Back overshoot
local C3 = C1 + 1

function M.backOut(t: number): number
	local u = t - 1
	return 1 + C3 * u * u * u + C1 * u * u
end

function M.backIn(t: number): number
	return C3 * t * t * t - C1 * t * t
end

function M.elasticOut(t: number): number
	if t <= 0 then
		return 0
	elseif t >= 1 then
		return 1
	end
	local c4 = (2 * PI) / 3
	return 2 ^ (-10 * t) * math.sin((t * 10 - 0.75) * c4) + 1
end

-- The names in Motion.ease. snap and standard share Quad Out; exit is Quad In.
local CURVES: { [string]: (number) -> number } = {
	snap = M.quadOut,
	standard = M.quadOut,
	decel = M.quintOut,
	exit = M.quadIn,
	back = M.backOut,
	backIn = M.backIn,
	elastic = M.elasticOut,
	sine = M.sineInOut,
	linear = M.linear,
}
M.easeNames = { "snap", "standard", "decel", "exit", "back", "backIn", "elastic", "sine", "linear" }

function M.ease(name: string, t: number): number
	local f = CURVES[name] or M.quadOut
	return f(math.clamp(t, 0, 1))
end

-- Reduced motion removes overshoot: back, backIn and elastic become plain curves.
function M.reducedEase(name: string): string
	if name == "back" or name == "elastic" then
		return "standard"
	elseif name == "backIn" then
		return "exit"
	end
	return name
end

------------------------------------------------------------------------ durations and caps
M.dur = { instant = 0.06, xfast = 0.09, fast = 0.14, base = 0.20, medium = 0.28, slow = 0.40, slower = 0.60, stagger = 0.04 }

-- Concurrent motion caps per device form (tweens plus driver motions).
function M.tweenCap(form: string?): number
	if form == "desktop" then
		return 96
	elseif form == "tablet" then
		return 64
	end
	return 48
end

-- Icons a flyTo may launch: phone 12, tablet 16, desktop 20, lowEffects 5, reduced motion 3.
function M.flyCount(requested: number, form: string?, lowEffects: boolean, reduced: boolean): number
	local cap = if form == "desktop" then 20 elseif form == "tablet" then 16 else 12
	if lowEffects then
		cap = math.min(cap, 5)
	end
	if reduced then
		cap = math.min(cap, 3)
	end
	return math.max(0, math.min(math.floor(requested), cap))
end

-- Confetti pool size per form; lowEffects halves what is asked for; reduced motion is none.
function M.confettiPool(form: string?): number
	return if form == "desktop" then 80 elseif form == "tablet" then 60 else 40
end

function M.confettiCount(requested: number, form: string?, lowEffects: boolean, reduced: boolean): number
	if reduced then
		return 0
	end
	local n = math.floor(requested)
	if lowEffects then
		n = math.ceil(n * 0.5)
	end
	return math.max(0, math.min(n, M.confettiPool(form)))
end

-- Screen blur size for panels: 12 on tablet and desktop, 8 on phone, none with lowEffects.
function M.blurSize(form: string?, lowEffects: boolean): number
	if lowEffects then
		return 0
	end
	return if form == "phone" or form == nil then 8 else 12
end

-- Full-screen flashes are capped at 0.35 in reduced motion.
function M.flashPeak(peak: number, reduced: boolean): number
	local p = math.clamp(peak, 0, 1)
	return if reduced then math.min(p, 0.35) else p
end

------------------------------------------------------------------------ countTo
-- Duration: clamp(0.35 + 0.12 * log10(|to - from| + 1), 0.35, 1.2). Spends (counting down) take 0.35 s.
function M.countDuration(from: number, to: number): number
	if to < from then
		return 0.35
	end
	return math.clamp(0.35 + 0.12 * math.log10(math.abs(to - from) + 1), 0.35, 1.2)
end

-- Value at progress t: from + (to - from) * quintOut(t).
function M.countValue(from: number, to: number, t: number): number
	return from + (to - from) * M.quintOut(math.clamp(t, 0, 1))
end

------------------------------------------------------------------------ flight paths
-- Quadratic Bezier through p0, p1 (control) and p2 at t.
function M.bezier(p0x: number, p0y: number, p1x: number, p1y: number, p2x: number, p2y: number, t: number): (number, number)
	local u = 1 - t
	return u * u * p0x + 2 * u * t * p1x + t * t * p2x, u * u * p0y + 2 * u * t * p1y + t * t * p2y
end

-- Control point: the midpoint pushed `offset` px along the perpendicular, to `side` (+1 or -1).
function M.controlPoint(ax: number, ay: number, bx: number, by: number, offset: number, side: number): (number, number)
	local mx, my = (ax + bx) / 2, (ay + by) / 2
	local dx, dy = bx - ax, by - ay
	local len = math.sqrt(dx * dx + dy * dy)
	if len < 1e-6 then
		return mx, my
	end
	local nx, ny = -dy / len, dx / len
	local s = if side < 0 then -1 else 1
	return mx + nx * offset * s, my + ny * offset * s
end

------------------------------------------------------------------------ stagger
-- Delay of item i (1-based): (i - 1) * step, with items past `cap` sharing the cap's delay (12 items, 0.44 s at 0.04).
function M.staggerDelay(i: number, step: number?, cap: number?): number
	local s = step or M.dur.stagger
	local c = cap or 12
	return (math.min(math.max(i, 1), c) - 1) * s
end

------------------------------------------------------------------------ shake
-- Position X offsets for the denied shake, each held 0.035 s: +10, -9, +7, -5, +3, 0 scaled by amplitude / 10.
M.SHAKE_STEP = 0.035
local SHAKE = { 10, -9, 7, -5, 3, 0 }
function M.shakeOffsets(amplitude: number?): { number }
	local k = (amplitude or 10) / 10
	local out: { number } = {}
	for i, v in SHAKE do
		out[i] = v * k
	end
	return out
end

------------------------------------------------------------------------ springs
M.springs = {
	press = { f = 6.0, z = 0.55 },
	soft = { f = 3.0, z = 0.85 },
	wobble = { f = 4.5, z = 0.32 },
}

-- Semi-implicit damped spring: w = 2 pi f; v += (-w^2 (x - target) - 2 z w v) dt; x += v dt. dt is clamped to 1/30.
function M.springStep(x: number, v: number, target: number, f: number, z: number, dt: number): (number, number)
	local h = math.min(math.max(dt, 0), 1 / 30)
	local w = 2 * PI * f
	v += (-(w * w) * (x - target) - 2 * z * w * v) * h
	x += v * h
	return x, v
end

function M.springSettled(x: number, v: number, target: number, eps: number?): boolean
	local e = eps or 1e-3
	return math.abs(x - target) < e and math.abs(v) < e * 4
end

------------------------------------------------------------------------ confetti
export type Piece = { x: number, y: number, vx: number, vy: number, rot: number, vr: number, age: number, life: number, size: number, colour: number, cell: number }

M.CONFETTI_GRAVITY = 1400
M.CONFETTI_FADE = 0.3

-- Spawn from the screen point (x, y). `rnd` returns 0..1. The launch cone is `spread` degrees wide (default 140),
-- centred straight up; speed 380 to 620 px/s; rotation +-360 deg/s; life 0.9 to 1.3 s; pieces 10 to 16 px.
function M.confettiSpawn(x: number, y: number, palette: { number }, rnd: () -> number, spread: number?): Piece
	local cone = math.rad(spread or 140)
	local angle = -PI / 2 + (rnd() - 0.5) * cone -- screen y grows downwards, so "up" is -90 degrees
	local speed = 380 + rnd() * 240
	local pick = math.floor(rnd() * #palette) + 1
	return {
		x = x, y = y,
		vx = math.cos(angle) * speed, vy = math.sin(angle) * speed,
		rot = rnd() * 360, vr = (rnd() * 2 - 1) * 360,
		age = 0, life = 0.9 + rnd() * 0.4,
		size = 10 + rnd() * 6,
		colour = palette[math.min(pick, #palette)],
		cell = math.floor(rnd() * 16) + 1,
	}
end

-- Advances one piece; returns false when it has died. Transparency fades over the last 0.3 s (see confettiAlpha).
function M.confettiStep(p: Piece, dt: number): boolean
	p.age += dt
	if p.age >= p.life then
		return false
	end
	p.vy += M.CONFETTI_GRAVITY * dt
	p.x += p.vx * dt
	p.y += p.vy * dt
	p.rot += p.vr * dt
	return true
end

-- Transparency 0..1 for a piece: opaque until the last 0.3 s, then linear to 1.
function M.confettiTransparency(p: Piece): number
	local left = p.life - p.age
	if left >= M.CONFETTI_FADE then
		return 0
	end
	return math.clamp(1 - left / M.CONFETTI_FADE, 0, 1)
end

------------------------------------------------------------------------ float text
-- Rises 28 px over 0.7 s (decel); transparency holds 0.35 s then fades out (exit). Returns offset y (negative = up)
-- and transparency at time t. `down` makes it drift down 20 px (spends).
function M.floatAt(t: number, down: boolean?): (number, number)
	local p = math.clamp(t / 0.7, 0, 1)
	local dist = if down then 20 else -28
	local y = dist * M.quintOut(p)
	local a = 0
	if t > 0.35 then
		a = M.quadIn(math.clamp((t - 0.35) / 0.35, 0, 1))
	end
	return y, a
end

------------------------------------------------------------------------ flyTo timing
-- One flying icon's timeline in seconds: pop and burst, a short hold, then the flight.
export type Flight = { launch: number, burstR: number, angle: number, hold: number, flight: number, side: number, offset: number }

function M.flightFor(i: number, rnd: () -> number): Flight
	return {
		launch = (i - 1) * 0.03,
		burstR = 30 + rnd() * 50,
		angle = rnd() * PI * 2,
		hold = 0.04 + rnd() * 0.08,
		flight = 0.45 + rnd() * 0.15,
		side = if rnd() < 0.5 then -1 else 1,
		offset = 80 + rnd() * 80,
	}
end

M.FLY_POP = 0.18
M.FLY_BURST = 0.22

-- Phase of a flight at local time t (seconds since launch): returns phase name and progress 0..1.
function M.flightPhase(f: Flight, t: number): (string, number)
	if t < 0 then
		return "wait", 0
	end
	local burstEnd = M.FLY_BURST
	if t < burstEnd then
		return "burst", t / burstEnd
	end
	local holdEnd = burstEnd + f.hold
	if t < holdEnd then
		return "hold", (t - burstEnd) / math.max(f.hold, 1e-6)
	end
	local fly = t - holdEnd
	if fly < f.flight then
		return "fly", fly / f.flight
	end
	return "done", 1
end

function M.flightTotal(f: Flight): number
	return f.launch + M.FLY_BURST + f.hold + f.flight
end

return M
