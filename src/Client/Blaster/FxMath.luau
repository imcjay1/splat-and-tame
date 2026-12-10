--!strict
-- Maths for creature FX (part animations, aura budgets, sky takeover timing). Pure.
-- Kinds follow Contracts/World.luau PartFxAttributes.

local FxMath = {}

local TWO_PI = math.pi * 2

local function phase(t: number, period: number, offset: number): number
	local p = math.max(0.05, period)
	return ((t + offset) % p) / p
end

-- Drift: rise `amount` studs over one period while shrinking to nothing and fading out.
-- Returns rise (studs), size multiplier (1 to 0) and transparency (0 to 1).
function FxMath.drift(t: number, period: number, offset: number, amount: number): (number, number, number)
	local p = phase(t, period, offset)
	return amount * p, 1 - p, p
end

-- Pulse: swell to `peak` (a size multiplier such as 1.25) and back. Returns size multiplier and a
-- 0..1 glow weight for brightness.
function FxMath.pulse(t: number, period: number, offset: number, peak: number): (number, number)
	local p = phase(t, period, offset)
	local w = 0.5 - 0.5 * math.cos(p * TWO_PI)
	return 1 + (peak - 1) * w, w
end

local function easeOut(u: number): number
	return 1 - (1 - u) * (1 - u)
end

local function bounceOut(u: number): number
	if u < 1 / 2.75 then
		return 7.5625 * u * u
	elseif u < 2 / 2.75 then
		local v = u - 1.5 / 2.75
		return 7.5625 * v * v + 0.75
	elseif u < 2.5 / 2.75 then
		local v = u - 2.25 / 2.75
		return 7.5625 * v * v + 0.9375
	end
	local v = u - 2.625 / 2.75
	return 7.5625 * v * v + 0.984375
end

local STRETCH_UP = 0.6
local STRETCH_HOLD = 0.2
local STRETCH_SNAP = 0.35

-- Stretch: Y scale rises to `peak` over 0.6 s, holds 0.2 s, snaps back with a bounce; then rests
-- until the period ends. Returns the Y scale multiplier (1 at rest).
function FxMath.stretch(t: number, period: number, offset: number, peak: number): number
	local p = math.max(STRETCH_UP + STRETCH_HOLD + STRETCH_SNAP + 0.05, period)
	local tt = (t + offset) % p
	if tt < STRETCH_UP then
		return 1 + (peak - 1) * easeOut(tt / STRETCH_UP)
	elseif tt < STRETCH_UP + STRETCH_HOLD then
		return peak
	elseif tt < STRETCH_UP + STRETCH_HOLD + STRETCH_SNAP then
		local u = (tt - STRETCH_UP - STRETCH_HOLD) / STRETCH_SNAP
		return 1 + (peak - 1) * (1 - bounceOut(u))
	end
	return 1
end

export type SparkState = { nextAt: number, visible: boolean, jx: number, jy: number, jz: number }

function FxMath.newSpark(): SparkState
	return { nextAt = 0, visible = true, jx = 0, jy = 0, jz = 0 }
end

-- Spark: at random moments within `period`, flicker visibility and jitter the position by up to
-- `amount` studs. Mutates and returns the state; rng returns [0, 1).
function FxMath.sparkStep(s: SparkState, now: number, period: number, amount: number, rng: () -> number): SparkState
	if now >= s.nextAt then
		s.nextAt = now + 0.03 + rng() * math.max(0.05, period) * 0.5
		s.visible = rng() < 0.65
		s.jx = (rng() * 2 - 1) * amount
		s.jy = (rng() * 2 - 1) * amount
		s.jz = (rng() * 2 - 1) * amount
	end
	return s
end

---------------------------------------------------------------- auras
FxMath.TierBudget = { Legendary = 60, Mythic = 200, Secret = 200 } -- live particles per aura
FxMath.MAX_AURAS = 6
FxMath.MAX_DISTANCE = 120

-- Emission rate that keeps live particles at the tier budget for a given particle lifetime.
function FxMath.auraRate(tier: string?, lifetime: number, lowEffects: boolean): number
	local budget = (FxMath.TierBudget :: any)[tier or "Legendary"] or FxMath.TierBudget.Legendary
	local rate = budget / math.max(0.1, lifetime)
	return if lowEffects then rate * 0.5 else rate
end

export type AuraCandidate = { id: string, dist: number }

-- Nearest first, at most maxActive, none beyond maxDist. Models already active get a 15% distance
-- bonus so two creatures at similar range do not swap their auras every pass.
function FxMath.selectAuras(cands: { AuraCandidate }, maxActive: number, maxDist: number, active: { [string]: boolean }): { [string]: boolean }
	local list: { AuraCandidate } = {}
	for _, c in cands do
		if c.dist <= maxDist then
			table.insert(list, c)
		end
	end
	table.sort(list, function(a, b)
		local da = if active[a.id] then a.dist * 0.85 else a.dist
		local db = if active[b.id] then b.dist * 0.85 else b.dist
		if da ~= db then
			return da < db
		end
		return a.id < b.id
	end)
	local out: { [string]: boolean } = {}
	for i = 1, math.min(maxActive, #list) do
		out[list[i].id] = true
	end
	return out
end

---------------------------------------------------------------- rare accents (Mythic, Secret)
-- Particle rate scale: 25% on low graphics quality (Roblox levels 1..3), 30% with the lowEffects
-- setting (EmitterBudget.LOW_SCALE; the checklist asks for 40% or less), whichever is lower. qualityLevel 0 or nil (unknown) counts as normal.
function FxMath.rateScale(lowEffects: boolean, qualityLevel: number?): number
	local scale = 1
	if lowEffects then
		scale = 0.3
	end
	if qualityLevel and qualityLevel >= 1 and qualityLevel <= 3 then
		scale = math.min(scale, 0.25)
	end
	return scale
end

export type Flicker = { nextAt: number, dipUntil: number, dim: boolean }

function FxMath.newFlicker(): Flicker
	return { nextAt = 0, dipUntil = 0, dim = false }
end

-- Random brightness dips of 0.1 to 0.3 s separated by 0.4 to 1.6 s. Returns the brightness
-- (1 normal, 0.2 dipped) and whether it changed this call, so callers only write on change.
function FxMath.flickerStep(f: Flicker, now: number, rng: () -> number): (number, boolean)
	if f.dim then
		if now >= f.dipUntil then
			f.dim = false
			f.nextAt = now + 0.4 + rng() * 1.2
			return 1, true
		end
		return 0.2, false
	end
	if now >= f.nextAt then
		f.dim = true
		f.dipUntil = now + 0.1 + rng() * 0.2
		return 0.2, true
	end
	return 1, false
end

-- One revolution per `period` seconds (default 4), in radians 0..2pi.
function FxMath.haloAngle(t: number, period: number?): number
	local p = math.max(0.1, period or 4)
	return (t % p) / p * TWO_PI
end

-- Parts a ring attachment drives: "<Name>_*" parts (HaloRing_3) and "<Prefix>Core" (HaloCore),
-- where the attachment is "<Prefix>Ring". Nothing is species specific.
function FxMath.ringPartMatches(attName: string, partName: string): boolean
	if string.sub(attName, -4) ~= "Ring" then
		return false
	end
	local prefix = string.sub(attName, 1, -5)
	return string.sub(partName, 1, #attName + 1) == attName .. "_" or string.sub(partName, 1, #prefix + 4) == prefix .. "Core"
end

export type TrailPlan = { pairs: { { string } }, singles: { string } }

-- Trail attachments by name: "<Base>0" with "<Base>1" make a pair; a name containing "Trail" with no
-- digit suffix is a single (short trail).
function FxMath.trailPlan(names: { string }): TrailPlan
	local set: { [string]: boolean } = {}
	for _, n in names do
		set[n] = true
	end
	local sorted = table.clone(names)
	table.sort(sorted)
	local plan: TrailPlan = { pairs = {}, singles = {} }
	for _, n in sorted do
		if string.find(n, "Trail", 1, true) then
			local base = string.match(n, "^(.-)0$")
			if base and set[base .. "1"] then
				table.insert(plan.pairs, { n, base .. "1" })
			elseif not string.match(n, "%d$") then
				table.insert(plan.singles, n)
			end
		end
	end
	return plan
end

-- Index of the anchor nearest to a point (1-based), nil when there are no anchors.
function FxMath.nearestIndex(px: number, py: number, pz: number, anchors: { { number } }): number?
	local best, bestD: number? = nil, math.huge
	for i, a in anchors do
		local dx, dy, dz = a[1] - px, a[2] - py, a[3] - pz
		local d = dx * dx + dy * dy + dz * dz
		if d < bestD then
			best, bestD = i, d
		end
	end
	return best
end

-- Reveal beats as seconds after the reveal starts: Mythic one, Secret two (the second lands with the
-- sky takeover), always inside the window.
function FxMath.revealBeats(tier: string, window: number): { number }
	if tier == "Secret" then
		return { window * 0.4, window * 0.65 }
	end
	return { window * 0.4 }
end

-- Eye flash intensity 0..1 at time t after reveal start: instant rise, fast decay over 0.5 s.
function FxMath.flashIntensity(t: number, beats: { number }): number
	local best = 0
	for _, b in beats do
		local dt = t - b
		if dt >= 0 and dt < 0.5 then
			best = math.max(best, math.exp(-dt * 8))
		end
	end
	return best
end

---------------------------------------------------------------- sky takeover
-- Fade in, hold, fade out, all inside `duration` seconds.
function FxMath.takeoverPhases(duration: number): (number, number, number)
	local d = math.max(1, duration)
	local fadeIn = math.min(1.5, d * 0.2)
	local fadeOut = math.min(2.0, d * 0.25)
	return fadeIn, math.max(0, d - fadeIn - fadeOut), fadeOut
end

function FxMath.hexToRGB(hex: number): (number, number, number)
	return bit32.extract(hex, 16, 8), bit32.extract(hex, 8, 8), bit32.extract(hex, 0, 8)
end

return FxMath
