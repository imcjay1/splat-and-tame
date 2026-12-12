--!strict
-- Pure maths for the island ambience (spec 6.3 and 6.4): which island the camera is in, per-device emitter
-- rates (clamped to the ambient particle budget), crossfade weights, coin-glint timing and the Storm
-- lightning schedule. Nothing here touches Roblox.

local AmbientModel = {}

---------------------------------------------------------------- island detection
export type Box = { id: string, cx: number, cy: number, cz: number, hx: number, hy: number, hz: number } -- centre and half-extents

-- The island whose box, grown by `pad` studs, contains the point. If boxes overlap the nearest centre wins.
-- Outside every island is "Home". Kept for its tests; the controller now uses AmbientZone (CurrentStage plus
-- Config.Islands bounds), because model bounding boxes change as models stream.
function AmbientModel.islandAt(px: number, py: number, pz: number, boxes: { Box }, pad: number): string
	local best = "Home"
	local bestD = math.huge
	for _, b in boxes do
		if math.abs(px - b.cx) <= b.hx + pad and math.abs(py - b.cy) <= b.hy + pad and math.abs(pz - b.cz) <= b.hz + pad then
			local dx, dy, dz = px - b.cx, py - b.cy, pz - b.cz
			local d = dx * dx + dy * dy + dz * dz
			if d < bestD then
				best, bestD = b.id, d
			end
		end
	end
	return best
end

---------------------------------------------------------------- rates
-- Emitter keys: pollen, petal1..3, sprinkle1..4, twinkle, snow, glint, rain. Rates are for phone, tablet,
-- desktop (spec 6.3 table); lowEffects multiplies by 0.4 (rain by its own 25 on phone).
local KEYS = { "pollen", "petal1", "petal2", "petal3", "sprinkle1", "sprinkle2", "sprinkle3", "sprinkle4", "twinkle", "snow", "glint", "rain" }
AmbientModel.Keys = KEYS

-- Average particle lifetime per emitter (seconds), used for the budget clamp.
AmbientModel.Life = {
	pollen = 6.5, petal1 = 7.5, petal2 = 7.5, petal3 = 7.5,
	sprinkle1 = 5, sprinkle2 = 5, sprinkle3 = 5, sprinkle4 = 5,
	twinkle = 0.6, snow = 7.5, glint = 0.5, rain = 0.55,
}

local FORM_INDEX = { phone = 1, tablet = 2, desktop = 3 }

local function pick(form: string, a: number, b: number, c: number): number
	local i = FORM_INDEX[form] or 1
	return if i == 1 then a elseif i == 2 then b else c
end

-- Target rates for one island (full weight).
function AmbientModel.islandRates(island: string, form: string, low: boolean): { [string]: number }
	local r: { [string]: number } = {}
	for _, k in KEYS do
		r[k] = 0
	end
	if island == "Home" then
		r.pollen = pick(form, 4, 6, 8)
	elseif island == "Meadow" then
		local petals = pick(form, 6, 10, 14)
		r.petal1, r.petal2, r.petal3 = petals / 3, petals / 3, petals / 3
		r.pollen = pick(form, 4, 6, 8)
	elseif island == "Candy" then
		local s = pick(form, 10, 16, 22)
		r.sprinkle1, r.sprinkle2, r.sprinkle3, r.sprinkle4 = s / 4, s / 4, s / 4, s / 4
		r.twinkle = pick(form, 2, 3, 4)
	elseif island == "Crystal" then
		r.snow = pick(form, 14, 22, 30)
		r.glint = pick(form, 2, 3, 4)
	elseif island == "Storm" then
		r.rain = pick(form, 60, 100, 160)
	end
	if low then
		for k, v in r do
			r[k] = v * 0.4
		end
		if island == "Storm" then
			r.rain = math.min(r.rain, 25) -- spec: lowEffects rain 25
		end
	end
	return r
end

-- Weighted sum of every island's rates (crossfade): weights[id] in 0..1.
function AmbientModel.blend(weights: { [string]: number }, form: string, low: boolean): { [string]: number }
	local out: { [string]: number } = {}
	for _, k in KEYS do
		out[k] = 0
	end
	for island, w in weights do
		if w > 0 then
			local r = AmbientModel.islandRates(island, form, low)
			for _, k in KEYS do
				out[k] += r[k] * w
			end
		end
	end
	return out
end

-- Stage multipliers by emitter group (petal, pollen, sprinkle, twinkle, snow, glint, rain): a key "petal"
-- scales petal1..3. Returns a new table; nil scales leaves the rates alone. The budget clamp runs after this.
function AmbientModel.scaleGroups(rates: { [string]: number }, scales: { [string]: number }?): { [string]: number }
	if not scales then
		return rates
	end
	local out: { [string]: number } = {}
	for k, v in rates do
		local group = string.gsub(k, "%d+$", "")
		local f = scales[group]
		out[k] = if type(f) == "number" then v * math.max(0, f) else v
	end
	return out
end

-- Scales every rate down so live particles (rate x lifetime) fit the budget. Never scales up.
function AmbientModel.fitBudget(rates: { [string]: number }, budget: number): { [string]: number }
	local live = 0
	for k, v in rates do
		live += v * ((AmbientModel.Life :: any)[k] or 1)
	end
	if live <= budget or live <= 0 then
		return rates
	end
	local f = budget / live
	local out: { [string]: number } = {}
	for k, v in rates do
		out[k] = v * f
	end
	return out
end

---------------------------------------------------------------- spawn volume and rain shape
-- The ambient box used to sit on the camera, so a petal could spawn a stud from the lens and blur a quarter of the
-- screen (QA 11 Dec retest 2 issue 11). It now sits ahead of the camera, starting MIN_SPAWN_DIST studs away along the
-- camera's flat heading, so no particle is born nearer than that. `prevHx, prevHz` is the last heading, kept when
-- the camera looks straight up or down and its flat heading is undefined. Returns centre x, y, z and the heading.
AmbientModel.MIN_SPAWN_DIST = 6
AmbientModel.BOX_HALF_DEPTH = 24

function AmbientModel.spawnCentre(cx: number, cy: number, cz: number, lookX: number, lookZ: number, prevHx: number, prevHz: number, up: number): (number, number, number, number, number)
	local len = math.sqrt(lookX * lookX + lookZ * lookZ)
	local hx, hz
	if len >= 0.2 then
		hx, hz = lookX / len, lookZ / len
	elseif prevHx ~= 0 or prevHz ~= 0 then
		hx, hz = prevHx, prevHz
	else
		hx, hz = 0, -1
	end
	local d = AmbientModel.MIN_SPAWN_DIST + AmbientModel.BOX_HALF_DEPTH
	return cx + hx * d, cy + up, cz + hz * d, hx, hz
end

-- Storm rain streak. Roblox ParticleEmitter.Squash: a NEGATIVE value makes a particle wider and shorter, a POSITIVE one
-- narrower and taller. Rain needs thin tall streaks, so Squash is positive (the first build used -3 and drew
-- 0.08 stud flat blips that nobody could see, QA 11 Dec retest 2 issue 4).
AmbientModel.RAIN = { size = 0.35, squash = -3, transparency = 0.1, colour = 0xE1EBFA, lightEmission = 0.3 } -- tuned in Studio 11 Dec: +3 drew horizontal hairlines; -3 at 0.35 reads as streaks against the pale sky

---------------------------------------------------------------- crossfade
-- Moves each island weight towards 1 for the active island and 0 for the rest, taking `fade` seconds for a
-- full change (spec: 2.0 s). Mutates and returns the table.
function AmbientModel.stepWeights(weights: { [string]: number }, active: string, dt: number, fade: number): { [string]: number }
	if weights[active] == nil then
		weights[active] = 0
	end
	local step = dt / math.max(0.05, fade)
	for id, w in weights do
		local target = if id == active then 1 else 0
		if w < target then
			weights[id] = math.min(target, w + step)
		elseif w > target then
			weights[id] = math.max(target, w - step)
		end
	end
	return weights
end

---------------------------------------------------------------- coin glints and pen sparkles
-- Seconds between coin glints above the pen: busier pens glint more often. 2.5 s at no income down to 0.5 s.
function AmbientModel.coinGlintInterval(income: number, low: boolean): number
	local base = math.clamp(2.5 - math.log10(math.max(0, income) + 1) * 0.35, 0.5, 2.5)
	return if low then base * 2 else base
end

-- Glints per burst: 3 normally, 1 in lowEffects.
function AmbientModel.coinGlintCount(low: boolean): number
	return if low then 1 else 3
end

-- Pen sparkle rate per second near the pen.
function AmbientModel.penSparkleRate(form: string, low: boolean): number
	local r = pick(form, 3, 5, 7)
	return if low then math.ceil(r * 0.4) else r
end

---------------------------------------------------------------- storm lightning
-- Next strike in 6 to 14 seconds. rng returns [0, 1).
function AmbientModel.nextStrike(rng: () -> number): number
	return 6 + rng() * 8
end

-- Photosensitivity: never more than one strike per 4 seconds.
function AmbientModel.canStrike(now: number, lastStrikeAt: number): boolean
	return now - lastStrikeAt >= 4
end

-- ColorCorrection brightness `t` seconds after a strike: 0 to +0.35 in 0.03 s, back to 0 by 0.09 s, then a
-- second flicker of +0.2 from 0.14 to 0.20 s. Reduced motion caps the peak at +0.12 and drops the flicker.
function AmbientModel.lightningBrightness(t: number, reduced: boolean): number
	local peak = if reduced then 0.12 else 0.35
	if t < 0 then
		return 0
	elseif t < 0.03 then
		return peak * (t / 0.03)
	elseif t < 0.09 then
		return peak * (1 - (t - 0.03) / 0.06)
	end
	if reduced then
		return 0
	end
	if t >= 0.14 and t < 0.17 then
		return 0.2 * ((t - 0.14) / 0.03)
	elseif t >= 0.17 and t < 0.20 then
		return 0.2 * (1 - (t - 0.17) / 0.03)
	end
	return 0
end

-- Strike effects last this long after the strike begins.
AmbientModel.STRIKE_LENGTH = 0.2
AmbientModel.BOLT_VISIBLE = 0.15

-- Thunder arrives 0.4 to 1.2 s after the flash.
function AmbientModel.thunderDelay(rng: () -> number): number
	return 0.4 + rng() * 0.8
end

-- A random sky point 300 to 450 studs from the camera, up to 80 studs above it.
function AmbientModel.boltPoint(cx: number, cy: number, cz: number, rng: () -> number): (number, number, number)
	local ang = rng() * math.pi * 2
	local dist = 300 + rng() * 150
	return cx + math.cos(ang) * dist, cy + 120 + rng() * 80, cz + math.sin(ang) * dist
end

-- Bolt shows on desktop and tablet only, not in lowEffects.
function AmbientModel.allowBolt(form: string, low: boolean): boolean
	return form ~= "phone" and not low
end

return AmbientModel
