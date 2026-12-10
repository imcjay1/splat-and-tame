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
