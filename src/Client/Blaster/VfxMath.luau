--!strict
-- Pure maths for the world VFX overhaul (spec section 6): device budgets, sticker caps and lifetimes,
-- paint-fill read, hit wobble, muzzle kick. Nothing here touches Roblox.

local VfxMath = {}

-- Same rule as Layout.classify, copied so this folder stays self-contained (spec 6.4).
function VfxMath.classify(w: number, h: number, touch: boolean): string
	if not touch then
		return "desktop"
	end
	return if math.min(w, h) < 600 then "phone" else "tablet"
end

---------------------------------------------------------------- budgets (spec 6.4)
local BUDGETS: { [string]: { total: number, blaster: number, auras: number, ambient: number, celebrations: number } } = {
	phone = { total = 350, blaster = 80, auras = 110, ambient = 70, celebrations = 90 },
	tablet = { total = 600, blaster = 130, auras = 200, ambient = 120, celebrations = 150 },
	desktop = { total = 1000, blaster = 200, auras = 360, ambient = 200, celebrations = 240 },
}
local LOW_SCALE = 0.4

-- section: "total" | "blaster" | "auras" | "ambient" | "celebrations"
function VfxMath.budget(form: string, section: string, low: boolean): number
	local b = BUDGETS[form] or BUDGETS.phone
	local v = (b :: any)[section] or b.total
	return if low then math.floor(v * LOW_SCALE) else v
end

-- Particle rate from a live-particle budget and the average lifetime.
function VfxMath.rateFor(budget: number, lifetime: number): number
	return budget / math.max(0.1, lifetime)
end

local STICKER_CAP = { phone = 30, tablet = 50, desktop = 80 }
function VfxMath.stickerCap(form: string, low: boolean): number
	if low then
		return 12
	end
	return (STICKER_CAP :: any)[form] or 30
end

-- Concurrent one-shot burst parts (muzzle, impact, flee puffs). Beyond this the oldest is recycled at once.
function VfxMath.burstCap(form: string, low: boolean): number
	local base = if form == "phone" then 10 elseif form == "tablet" then 16 else 24
	if low then
		return math.max(4, math.floor(base * LOW_SCALE))
	end
	return base
end

function VfxMath.maxTrails(form: string): number
	return if form == "phone" then 6 else 12
end

-- Burst particle count: halved plus a bit in lowEffects (never zero), unchanged otherwise.
function VfxMath.count(base: number, low: boolean): number
	if low then
		return math.max(1, math.ceil(base * 0.4))
	end
	return base
end

-- Index of the oldest stamp (smallest time), nil for an empty list.
function VfxMath.oldest(stamps: { number }): number?
	local best: number? = nil
	local bestT = math.huge
	for i, t in stamps do
		if t < bestT then
			best, bestT = i, t
		end
	end
	return best
end

-- How many to evict so that adding `adding` stays within `cap`.
function VfxMath.evictCount(current: number, adding: number, cap: number): number
	return math.max(0, current + adding - cap)
end

---------------------------------------------------------------- stickers (spec 6.1)
-- Creature sticker size in studs: 0.8..1.6 by rng (0..1), scaled by 1 + 0.25 x creature scale.
function VfxMath.stickerSize(rng01: number, creatureScale: number): number
	local base = 0.8 + 0.8 * math.clamp(rng01, 0, 1)
	return base * (1 + 0.25 * math.max(0, creatureScale))
end

-- Ground sticker size 1.4..2.4.
function VfxMath.groundStickerSize(rng01: number): number
	return 1.4 + 1.0 * math.clamp(rng01, 0, 1)
end

-- Size pop: 0.4 to 1.15 over 0.07 s, then to 1 over 0.05 s (0.12 s total). Returns a size multiplier.
function VfxMath.stickerPop(age: number): number
	if age <= 0 then
		return 0.4
	elseif age < 0.07 then
		return 0.4 + (1.15 - 0.4) * (age / 0.07)
	elseif age < 0.12 then
		return 1.15 - 0.15 * ((age - 0.07) / 0.05)
	end
	return 1
end

-- Creature sticker transparency: solid until 2.5 s after the last hit, then fades to 1 over 0.6 s.
function VfxMath.stickerFade(sinceLastHit: number): number
	if sinceLastHit <= 2.5 then
		return 0
	end
	return math.clamp((sinceLastHit - 2.5) / 0.6, 0, 1)
end

-- Ground sticker transparency: solid for 6 s, fades over 1 s.
function VfxMath.groundFade(age: number): number
	if age <= 6 then
		return 0
	end
	return math.clamp((age - 6) / 1.0, 0, 1)
end

-- A sticker is dead once fully faded.
function VfxMath.groundDead(age: number): boolean
	return age >= 7
end

---------------------------------------------------------------- paint fill read (spec 6.1)
function VfxMath.fillTransparency(paint: number): number
	return 1 - 0.6 * math.clamp(paint, 0, 1)
end

-- Outline appears from paint 0.5: transparency 1 to 0.2 across 0.5..1.
function VfxMath.outlineTransparency(paint: number): number
	local p = math.clamp(paint, 0, 1)
	if p <= 0.5 then
		return 1
	end
	return 1 - 0.8 * ((p - 0.5) / 0.5)
end

-- Drip emitter rate from paint 0.6.
function VfxMath.dripRate(paint: number): number
	if paint < 0.6 then
		return 0
	end
	return 4 * math.min(1, paint)
end

-- Hit flash window: the fill dips by 0.25 for 0.08 s and the colour is half white. Returns dip, whiteMix.
function VfxMath.hitFlash(sinceHit: number): (number, number)
	if sinceHit >= 0 and sinceHit < 0.08 then
		return 0.25, 0.5
	end
	return 0, 0
end

-- Hit wobble: a damped spring (4.5 Hz, damping 0.32) offset in studs along the shot direction.
function VfxMath.wobble(t: number, amplitude: number): number
	if t < 0 then
		return 0
	end
	local f, z = 4.5, 0.32
	local w = 2 * math.pi * f
	local wd = w * math.sqrt(1 - z * z)
	return amplitude * math.exp(-z * w * t) * math.cos(wd * t)
end

---------------------------------------------------------------- blaster (spec 6.1)
-- Muzzle star size over its 0.08 s life: 1.8 to 0.
function VfxMath.muzzleStarSize(age: number): number
	return 1.8 * (1 - math.clamp(age / 0.08, 0, 1))
end

-- Grip kick in degrees: -6 at once, back to 0 over 0.1 s.
function VfxMath.kickDegrees(sinceShot: number): number
	if sinceShot < 0 or sinceShot >= 0.1 then
		return 0
	end
	local u = sinceShot / 0.1
	return -6 * (1 - u) * (1 - u)
end

-- 30 percent towards white.
function VfxMath.muzzleColour(r: number, g: number, b: number): (number, number, number)
	return r + (1 - r) * 0.3, g + (1 - g) * 0.3, b + (1 - b) * 0.3
end

-- Projectile wobble: 0.12 studs lateral at 18 Hz.
function VfxMath.projectileWobble(t: number): number
	return 0.12 * math.sin(t * 18 * 2 * math.pi)
end

-- Is a point light allowed (desktop and tablet only, not in lowEffects)?
function VfxMath.allowLights(form: string, low: boolean): boolean
	return form ~= "phone" and not low
end

---------------------------------------------------------------- aura strength (pen copies)
-- Orchestrator contract: pen display copies carry InPen = true and AuraStrength 0.25. A missing strength
-- on a pen copy counts as 0.25; wild creatures are 1.
function VfxMath.auraStrength(inPen: boolean?, strength: number?): number
	if type(strength) == "number" then
		return math.clamp(strength, 0, 1)
	end
	return if inPen == true then 0.25 else 1
end

---------------------------------------------------------------- rarity auras (spec 6.2)
-- Emitter set per aura kind. Rates are for full strength on a desktop budget; callers scale.
function VfxMath.auraKinds(aura: string): { ring: boolean, haze: boolean, orbit: boolean, motes: boolean, rim: boolean, light: boolean, doubleRing: boolean, ribbons: boolean, cloud: boolean }
	return {
		ring = aura == "Ring" or aura == "Full" or aura == "Weather",
		doubleRing = aura == "Ring" or aura == "Full" or aura == "Weather",
		haze = aura == "Haze" or aura == "Full" or aura == "Weather",
		orbit = aura == "Haze" or aura == "Full" or aura == "Weather",
		motes = aura == "Full" or aura == "Weather",
		rim = aura == "Full" or aura == "Weather",
		light = aura == "Full" or aura == "Weather",
		ribbons = aura == "Weather",
		cloud = aura == "Weather",
	}
end

-- Ring pulse (Epic): every 1.6 s the ring grows 1 to 1.7 and fades 0.3 to 1 over 1.0 s; two rings 0.8 s apart.
function VfxMath.ringPulse(t: number, offset: number): (number, number)
	local p = (t + offset) % 1.6
	if p >= 1.0 then
		return 1, 1
	end
	local u = p / 1.0
	local e = u * u -- exit easing
	return 1 + 0.7 * e, 0.3 + 0.7 * e
end

-- Orbit position of sparkle i of n at time t: radius around the centre, 0.5 rev/s. Returns x, z offsets.
function VfxMath.orbit(t: number, i: number, n: number, radius: number): (number, number)
	local a = (t * 0.5 + (i - 1) / math.max(1, n)) * 2 * math.pi
	return math.cos(a) * radius, math.sin(a) * radius
end

-- Radius of the orbit and ring from a bounding-box extent (the real size, so a capped pen copy shrinks it).
function VfxMath.auraRadius(extentX: number, extentZ: number): number
	return math.max(extentX, extentZ) * 0.6
end

-- Glow colours per rarity (spec 1.1 table). Secret has no single glow: use auroraColour.
local GLOW = { Common = 0xFFFFFF, Uncommon = 0x7EF08C, Rare = 0x6CC0FF, Epic = 0xC98BFF, Legendary = 0xFFD25C, Mythic = 0xFF7CC0, Secret = 0xC9B6FF }
function VfxMath.glow(rarityId: string): number
	return (GLOW :: any)[rarityId] or 0xFFFFFF
end

local AURORA = { { 0x7A, 0x3C, 0xFF }, { 0x3F, 0xE0, 0xD0 }, { 0xFF, 0x4F, 0xA3 } }
-- Aurora stops (0x7A3CFF, 0x3FE0D0, 0xFF4FA3) cycled every `period` seconds. Returns 0..1 r, g, b.
function VfxMath.auroraColour(t: number, period: number): (number, number, number)
	local p = ((t / math.max(0.1, period)) % 1) * #AURORA
	local i = math.floor(p)
	local f = p - i
	local a = AURORA[i % #AURORA + 1]
	local b = AURORA[(i + 1) % #AURORA + 1]
	return (a[1] + (b[1] - a[1]) * f) / 255, (a[2] + (b[2] - a[2]) * f) / 255, (a[3] + (b[3] - a[3]) * f) / 255
end

-- Ring transparency after the pen strength is applied (strength 1 keeps it, 0 hides it).
function VfxMath.fadeByStrength(transparency: number, strength: number): number
	return 1 - (1 - transparency) * math.clamp(strength, 0, 1)
end

---------------------------------------------------------------- sky takeover ribbons
-- 0..1 weight over a fade-in, hold and fade-out (the ribbons fade with the rest of the takeover).
function VfxMath.phaseWeight(t: number, fadeIn: number, hold: number, fadeOut: number): number
	if t <= 0 then
		return 0
	elseif t < fadeIn then
		return t / math.max(0.01, fadeIn)
	elseif t < fadeIn + hold then
		return 1
	elseif t < fadeIn + hold + fadeOut then
		return 1 - (t - fadeIn - hold) / math.max(0.01, fadeOut)
	end
	return 0
end

-- Ribbon transparency: 0.2 at full weight to 0.6 at the quiet end of its wave, fully clear at weight 0.
function VfxMath.ribbonTransparency(weight: number, wave: number): number
	local base = 0.2 + 0.4 * math.clamp(wave, 0, 1)
	return 1 - (1 - base) * math.clamp(weight, 0, 1)
end

---------------------------------------------------------------- flee (spec 6.1)
function VfxMath.fleeCounts(low: boolean): (number, number)
	return VfxMath.count(12, low), VfxMath.count(3, low)
end

return VfxMath
