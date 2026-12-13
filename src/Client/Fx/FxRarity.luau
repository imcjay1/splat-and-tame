--!strict
-- Pure lookups and maths for the FX layer: rarity profiles and their scaling, auras, variants, coin counts,
-- swirl and coin-magnet motion, and parsing the EquippedPets attribute. No requires, no Roblox globals:
-- every function takes the Config.Fx table (or plain numbers), so Lune tests load this by path.

local FxRarity = {}

export type Profile = {
	id: string,
	rank: number,
	colours: { number },
	splat: number,
	ring: number,
	swirlTrails: number,
	swirl: number,
	trailWidth: number,
	trailLife: number,
	stream: number,
	arrive: number,
	light: number,
	shake: number,
	prism: boolean,
}

-- Rank of a rarity in Config.Fx.rarityOrder (1 = Common). Unknown ids count as Common.
function FxRarity.rank(cfg: any, rarity: string?): number
	for i, id in cfg.rarityOrder do
		if id == rarity then
			return i
		end
	end
	return 1
end

local COUNT_KEYS = { "splat", "swirl", "stream", "arrive" }

-- The rarity's profile with counts multiplied by `scale` (others' tames, Low effects), rounded and never
-- below 1 for a non-zero base. Width, lifetimes and ring size do not scale: the look stays the same, only
-- the particle count drops. scale <= 0.5 also turns off the light and the shake.
function FxRarity.profile(cfg: any, rarity: string?, scale: number?): Profile
	local id = if rarity and cfg.rarity[rarity] then rarity else "Common"
	local base = cfg.rarity[id]
	local s = scale or 1
	local p: any = {}
	for k, v in base do
		p[k] = v
	end
	p.id = id
	p.rank = FxRarity.rank(cfg, id)
	for _, k in COUNT_KEYS do
		local v = base[k]
		if v > 0 then
			p[k] = math.max(1, math.floor(v * s + 0.5))
		end
	end
	p.swirlTrails = if base.swirlTrails > 0 then math.max(1, math.floor(base.swirlTrails * math.min(1, s + 0.25) + 0.5)) else 0
	if s <= 0.5 then
		p.light = 0
		p.shake = 0
	end
	return p :: Profile
end

-- Aura spec for a wild creature of this rarity, or nil (Common and Uncommon get none).
function FxRarity.aura(cfg: any, rarity: string?): any?
	if not rarity then
		return nil
	end
	return cfg.aura[rarity]
end

-- "Shiny" | "Gold" | nil from a finish id (WetPaint, Prism) or a variant name.
function FxRarity.variantOf(cfg: any, finish: any): string?
	if type(finish) ~= "string" then
		return nil
	end
	return cfg.variantOfFinish[finish]
end

-- Variant of a model from its attributes: PetVariant first (a name or a finish id), then Finish.
function FxRarity.modelVariant(cfg: any, petVariant: any, finish: any): string?
	return FxRarity.variantOf(cfg, petVariant) or FxRarity.variantOf(cfg, finish)
end

-- Sparkle rate for a variant: phone and Low effects use the art spec's own rates; the rest climbs gently
-- with the variant's pet multiplier from Config.RarityTables.variants (nil keeps the base rate).
function FxRarity.variantRate(cfg: any, kind: string, form: string, low: boolean, petMultiplier: number?): number
	local v = cfg.variant[kind]
	if not v then
		return 0
	end
	local r = v.rate
	if low then
		r = v.lowRate
	elseif form == "phone" then
		r = v.phoneRate
	end
	if petMultiplier and petMultiplier > 0 and v.baseMult and v.baseMult > 0 then
		r *= math.clamp(math.sqrt(petMultiplier / v.baseMult), 0.5, 2)
	end
	return r
end

-- petMultiplier per finish id from Config.RarityTables.variants (a list of { finishId, petMultiplier }).
function FxRarity.variantPower(variants: any, finishId: string?): number?
	if type(variants) ~= "table" or not finishId then
		return nil
	end
	for _, v in variants do
		if v.finishId == finishId then
			return v.petMultiplier
		end
	end
	return nil
end

-- Star pips to draw: 0..max, from a number attribute or a numeric string.
function FxRarity.starCount(raw: any, max: number): number
	local n = if type(raw) == "number" then raw elseif type(raw) == "string" then tonumber(raw) else nil
	if not n then
		return 0
	end
	return math.clamp(math.floor(n), 0, max)
end

-- Pulse 0..1 for a light that swells every `every` seconds over `dur` (sine hump), else 0.
function FxRarity.pulse(t: number, every: number, dur: number): number
	local phase = t % every
	if phase > dur then
		return 0
	end
	return math.sin(phase / dur * math.pi)
end

-- How many coin billboards stand for `coins`: one per perCoin up to 4, then a log curve to the device cap.
function FxRarity.coinCount(cfg: any, coins: number, form: string, low: boolean): number
	local cap = cfg.coins.max[form] or cfg.coins.max.phone
	if low then
		cap = math.max(2, math.floor(cap * cfg.budget.lowScale))
	end
	if coins <= 0 then
		return 0
	end
	local linear = math.ceil(coins / cfg.coins.perCoin)
	local n = if linear <= 4 then linear else 4 + math.floor(math.log10(coins / (cfg.coins.perCoin * 4)) * 4 + 0.5)
	return math.clamp(n, 1, cap)
end

-- Position on an inward spiral: t in 0..1, returns the radius factor and angle (radians) for trail i of n.
function FxRarity.swirl(t: number, i: number, n: number, turns: number): (number, number)
	local a = math.clamp(t, 0, 1)
	local ease = 1 - (1 - a) * (1 - a) -- decelerate into the bubble
	local radius = 1 - ease
	local angle = (i - 1) / math.max(1, n) * math.pi * 2 + ease * turns * math.pi * 2
	return radius, angle
end

-- One step of the coin magnet: velocity turns toward the target with `accel`, capped at `maxSpeed`.
-- Returns the new position and velocity as plain x, y, z numbers (so it stays testable without Vector3).
function FxRarity.magnetStep(px: number, py: number, pz: number, vx: number, vy: number, vz: number,
	tx: number, ty: number, tz: number, accel: number, maxSpeed: number, dt: number): (number, number, number, number, number, number)
	local dx, dy, dz = tx - px, ty - py, tz - pz
	local d = math.sqrt(dx * dx + dy * dy + dz * dz)
	if d > 1e-4 then
		vx += dx / d * accel * dt
		vy += dy / d * accel * dt
		vz += dz / d * accel * dt
	end
	-- damp the sideways part so coins curve in instead of orbiting
	vx *= 1 - math.min(0.9, 3 * dt)
	vy *= 1 - math.min(0.9, 3 * dt)
	vz *= 1 - math.min(0.9, 3 * dt)
	local speed = math.sqrt(vx * vx + vy * vy + vz * vz)
	if speed > maxSpeed then
		local k = maxSpeed / speed
		vx, vy, vz = vx * k, vy * k, vz * k
	end
	local step = math.sqrt((vx * dt) ^ 2 + (vy * dt) ^ 2 + (vz * dt) ^ 2)
	if step >= d then
		return tx, ty, tz, vx, vy, vz
	end
	return px + vx * dt, py + vy * dt, pz + vz * dt, vx, vy, vz
end

-- Hue 0..1 for the Shiny shimmer at time t.
function FxRarity.hue(t: number, speed: number, offset: number?): number
	return (t * speed + (offset or 0)) % 1
end

-- Gold shine sweep: 0..1 position of the band up the model while sweeping, or nil between sweeps.
function FxRarity.sweep(t: number, every: number, dur: number): number?
	local phase = t % every
	if phase > dur then
		return nil
	end
	return phase / dur
end

-- Parses "creatureId:rarity:finish:level[:star:uid];..." into entries in slot order.
function FxRarity.parseEquipped(s: any): { { creatureId: string, rarity: string, finish: string, level: number, star: number, uid: string? } }
	local out = {}
	if type(s) ~= "string" then
		return out
	end
	for entry in string.gmatch(s, "[^;]+") do
		local parts = string.split(entry, ":")
		if #parts >= 2 then
			table.insert(out, {
				creatureId = parts[1],
				rarity = parts[2],
				finish = parts[3] or "None",
				level = tonumber(parts[4]) or 1,
				star = tonumber(parts[5]) or 0,
				uid = if parts[6] and parts[6] ~= "" then parts[6] else nil,
			})
		end
	end
	return out
end

-- Slot order (1-based) of the pet with this uid, or nil.
function FxRarity.slotOfUid(s: any, uid: string): number?
	for i, e in FxRarity.parseEquipped(s) do
		if e.uid == uid then
			return i
		end
	end
	return nil
end

return FxRarity
