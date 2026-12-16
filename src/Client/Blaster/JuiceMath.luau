--!strict
-- Pure maths for the pass 9 game feel (feel/juice9): splats that build up with paint, the flinch, the crit hit-stop
-- and FOV punch, the tame spin and burst, the combo meter, phone caps and the phone aim profile. No requires, no
-- Roblox globals (tests/feel_juice.spec.luau). Config.Combat.feedback / .combo are passed in.

local JuiceMath = {}

local function clamp01(v: any): number
	if type(v) ~= "number" or v ~= v then
		return 0
	end
	return math.clamp(v, 0, 1)
end
JuiceMath.clamp01 = clamp01

---------------------------------------------------------------- splats
-- How many splats a creature may carry at this paint fraction: base + paint x perPaint[form] (desktop if unknown).
function JuiceMath.stickersFor(paint: any, form: string, fb: any): number
	local per = fb.stickersPerPaint[form] or fb.stickersPerPaint.desktop
	return fb.stickersBase + math.floor(clamp01(paint) * per + 1e-9)
end

-- Splat size multiplier: a splat on a nearly full creature is (1 + growth) x a fresh one.
function JuiceMath.stickerScale(paint: any, growth: number): number
	return 1 + growth * clamp01(paint)
end

-- Seconds a creature splat counts as "since the last hit" for its fade: held at 0 while the creature still
-- carries paint, so the splats stay until the paint wears off (or the creature is tamed or flees).
function JuiceMath.stickerAge(sinceLastHit: number, paint: any): number
	if clamp01(paint) >= 0.1 then
		return 0
	end
	return sinceLastHit
end

---------------------------------------------------------------- flinch and hit-stop
-- Tilt (degrees) away from the shot for a wobble displacement w of amplitude amp; crits tilt 1.6x.
function JuiceMath.flinchDeg(w: number, amp: number, deg: number, crit: boolean): number
	if amp <= 0 then
		return 0
	end
	return math.clamp(w / amp, -1, 1) * deg * (if crit then 1.6 else 1)
end

-- Time scale for a creature under a hit-stop: 0 until `untilAt`, then 1.
function JuiceMath.stopScale(now: number, untilAt: number?): number
	if untilAt and now < untilAt then
		return 0
	end
	return 1
end

-- Clamp a configured hit-stop into the 30 to 50 ms the design asks for.
function JuiceMath.hitStopSeconds(v: any): number
	return math.clamp(if type(v) == "number" and v == v then v else 0.04, 0.03, 0.05)
end

-- FOV punch (degrees) t seconds into a punch of `dur`: up at once, eased back out (quadratic).
function JuiceMath.fovPunch(t: number, dur: number, deg: number): number
	if t < 0 or t >= dur or dur <= 0 then
		return 0
	end
	local k = 1 - t / dur
	return deg * k * k
end

---------------------------------------------------------------- tame moment
-- Spin angle (radians) t seconds into the tame spin: eases out over `dur` to `turns` full turns.
function JuiceMath.spinAngle(t: number, dur: number, turns: number): number
	local a = math.clamp(t / math.max(dur, 1e-3), 0, 1)
	local e = 1 - (1 - a) ^ 3
	return e * turns * math.pi * 2
end

-- Glow 0..1 over the spin: ramps up, peaks at the end (the pop).
function JuiceMath.spinGlow(t: number, dur: number): number
	return math.clamp(t / math.max(dur, 1e-3), 0, 1) ^ 2
end

-- Paint-burst particles for a rarity rank (1 Common .. 7 Secret); halved in low effects, at least 6.
function JuiceMath.burstCount(rank: number, fb: any, low: boolean): number
	local n = fb.tameBurstBase + math.max(0, math.floor(rank) - 1) * fb.tameBurstPerRank
	if low then
		n = math.floor(n / 2)
	end
	return math.max(6, n)
end

function JuiceMath.bigTame(rank: number, fb: any): boolean
	return rank >= fb.tameBigRank
end

-- Stamp scale t seconds into the NEW SPECIES stamp: slams in from 1.6 to 1 with a small overshoot, holds.
function JuiceMath.stampScale(t: number): number
	if t <= 0 then
		return 1.6
	end
	if t < 0.12 then
		return 1.6 - 0.7 * (t / 0.12) -- 1.6 -> 0.9
	end
	if t < 0.22 then
		return 0.9 + 0.1 * ((t - 0.12) / 0.1) -- 0.9 -> 1
	end
	return 1
end

-- Stamp transparency: solid, then fades over its last 0.3 s.
function JuiceMath.stampFade(t: number, life: number): number
	if t <= life - 0.3 then
		return 0
	end
	return math.clamp((t - (life - 0.3)) / 0.3, 0, 1)
end

---------------------------------------------------------------- combo meter (client view of the server's combo)
export type Meter = { count: number, coins: number, window: number, at: number, phase: string }

function JuiceMath.newMeter(): Meter
	return { count = 0, coins = 0, window = 0, at = -math.huge, phase = "Hidden" }
end

-- A TameResult arrived (combo, comboCoins, comboWindow from the server). Returns true when the meter should
-- punch (a step of x2 or more); a combo of 1 ends any shown meter gently.
function JuiceMath.meterTame(m: Meter, combo: any, coins: any, window: any, now: number): boolean
	local c = if type(combo) == "number" and combo == combo then math.floor(combo) else 0
	if c < 2 then
		if m.phase == "Live" then
			m.phase = "Breaking"
			m.at = now
		end
		m.count = math.max(0, c)
		return false
	end
	m.count = c
	m.coins = if type(coins) == "number" and coins == coins then math.max(0, coins) else 0
	m.window = if type(window) == "number" and window > 0 then window else 12
	m.at = now
	m.phase = "Live"
	return true
end

local BREAK_SECONDS = 0.45
JuiceMath.BREAK_SECONDS = BREAK_SECONDS

-- Advance the meter: Live drains over the window, then Breaking (a soft fade) for BREAK_SECONDS, then Hidden.
-- Returns the phase and the drain fill (1 full .. 0 empty) or the fade (0 solid .. 1 gone) while breaking.
function JuiceMath.meterStep(m: Meter, now: number): (string, number)
	if m.phase == "Live" then
		local left = 1 - (now - m.at) / m.window
		if left > 0 then
			return "Live", left
		end
		m.phase = "Breaking"
		m.at = m.at + m.window
	end
	if m.phase == "Breaking" then
		local f = (now - m.at) / BREAK_SECONDS
		if f < 1 then
			return "Breaking", math.clamp(f, 0, 1)
		end
		m.phase = "Hidden"
		m.count = 0
	end
	return "Hidden", 1
end

-- Pitch for the combo step sound: climbs 6 % a step from x2, capped at x10.
function JuiceMath.comboPitch(count: number): number
	return 1 + 0.06 * (math.clamp(count, 2, 10) - 2)
end

-- Coins the combo bonus flies to the coin plate: 0 for no bonus, then 2 + step / 2, at most 8.
function JuiceMath.comboFly(count: number, coins: number): number
	if coins <= 0 or count < 2 then
		return 0
	end
	return math.min(8, 2 + math.floor(count / 2))
end

---------------------------------------------------------------- caps and aim
-- Floaty numbers alive at once: maxNumbersPhone on phones, maxNumbers elsewhere, halved (at least 3) in low effects.
function JuiceMath.numberCap(form: string, low: boolean, fb: any): number
	local n = if form == "phone" then fb.maxNumbersPhone else fb.maxNumbers
	if low then
		n = math.max(3, math.floor(n / 2))
	end
	return n
end

-- The Combat.aim profile key for an input kind on this form: phones get TouchPhone (larger pick, light magnet).
function JuiceMath.aimKey(kind: string, form: string, aim: any): string
	if kind == "Touch" and form == "phone" and aim.TouchPhone then
		return "TouchPhone"
	end
	if aim[kind] then
		return kind
	end
	return "Mouse"
end

---------------------------------------------------------------- combo meter placement
export type Rect = { x: number, y: number, w: number, h: number }

local function apart(a: Rect, b: Rect): number
	return math.max(b.x - (a.x + a.w), a.x - (b.x + b.w), b.y - (a.y + a.h), a.y - (b.y + b.h))
end
JuiceMath.apart = apart

-- Meter size (px) on this form: small on phones so it fits beside the centre box.
function JuiceMath.meterSize(form: string): (number, number)
	if form == "phone" then
		return 88, 46
	end
	return 128, 56
end

-- Sizes to try in order on this form: phones step down to a 64 x 44 meter when the HUD leaves no 88 px gap.
function JuiceMath.meterSizes(form: string): { { number } }
	if form == "phone" then
		return { { 88, 46 }, { 72, 44 }, { 64, 44 } }
	end
	return { { 128, 56 }, { 104, 48 } }
end

-- Where the combo meter goes, in the crosshair's screen space. Design review (docs/retention9.md 3.7): on phones the
-- HUD's centre box is a keep-out, so the meter goes to the free spot nearest the crosshair outside it; elsewhere it
-- sits beside the crosshair. Every spot must stay `gap` clear of each `avoid` rect (HUD buttons, the movement tiles,
-- the fire and jump buttons, the thumbstick zone) and inside the screen. The quick candidates come first; if none
-- fits, an 8 px grid search finds the nearest free spot. Falls back to the first candidate.
function JuiceMath.meterPlace(cx: number, cy: number, w: number, h: number, sw: number, sh: number, centre: Rect?, avoid: { Rect }, gap: number): (Rect, boolean)
	local function fits(r: Rect): boolean
		if r.x < gap or r.y < gap or r.x + r.w > sw - gap or r.y + r.h > sh - gap then
			return false
		end
		if centre and apart(r, centre) < gap - 1e-9 then
			return false
		end
		for _, a in avoid do
			if apart(r, a) < gap - 1e-9 then
				return false
			end
		end
		return true
	end
	local cands: { Rect } = {}
	if centre then
		table.insert(cands, { x = centre.x + centre.w + gap, y = cy - h / 2, w = w, h = h })
		table.insert(cands, { x = centre.x - gap - w, y = cy - h / 2, w = w, h = h })
	else
		table.insert(cands, { x = cx + 56, y = cy + 18, w = w, h = h })
		table.insert(cands, { x = cx - 56 - w, y = cy + 18, w = w, h = h })
		table.insert(cands, { x = cx + 56, y = cy - 18 - h, w = w, h = h })
	end
	for _, r in cands do
		if fits(r) then
			return r, true
		end
	end
	local best: Rect? = nil
	local bestD = math.huge
	local step = 8
	local y = gap
	while y + h <= sh - gap do
		local x = gap
		while x + w <= sw - gap do
			local r = { x = x, y = y, w = w, h = h }
			local dx, dy = x + w / 2 - cx, y + h / 2 - cy
			local d = dx * dx + dy * dy
			if d < bestD and fits(r) then
				best, bestD = r, d
			end
			x += step
		end
		y += step
	end
	if best then
		return best, true
	end
	return cands[1], false
end

-- meterPlace over meterSizes: the biggest size that fits; the smallest's best guess if none does.
function JuiceMath.meterPlaceFit(cx: number, cy: number, sizes: { { number } }, sw: number, sh: number, centre: Rect?, avoid: { Rect }, gap: number): (Rect, boolean)
	local last: Rect? = nil
	for _, sz in sizes do
		local r, ok = JuiceMath.meterPlace(cx, cy, sz[1], sz[2], sw, sh, centre, avoid, gap)
		if ok then
			return r, true
		end
		last = r
	end
	return last :: Rect, false
end

-- big1: hit reactions shrink on big bodies. The wobble and flinch turn the body about the root joint, so on an
-- Alpha the same degrees swing tens of studs of model; above ~3 studs of hit radius they fade to 15%.
function JuiceMath.hitReactScale(radius: number): number
	if radius ~= radius or radius <= 3 then
		return 1
	end
	return math.clamp(3 / radius, 0.15, 1)
end

-- big1: a new hit restarts the wobble only once the last one has settled past its first swing; under steady
-- fire the old code reset it to zero every shot, a visible snap per hit. Returns true to restart.
JuiceMath.REWOBBLE_AFTER = 0.3
function JuiceMath.restartWobble(wobbleT: number): boolean
	return wobbleT < 0 or wobbleT >= JuiceMath.REWOBBLE_AFTER
end

return JuiceMath
