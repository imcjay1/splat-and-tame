--!strict
-- Combat maths: creature health, damage and crits, stat modifiers, lag-compensated shot validation,
-- projectile travel time and paint decay. Pure: plain numbers and tables in, no requires, no Roblox
-- types, so Lune tests it (tests/combat_math.spec.luau). Config.Combat tables are passed in.

local CombatMath = {}

local function len(x: number, y: number, z: number): number
	return math.sqrt(x * x + y * y + z * z)
end

-------------------------------------------------------------------------------- health
-- Hits to tame at damage 1. base = Rarities.hitsToTame; toughness, alpha and flock as before.
function CombatMath.maxHp(
	baseHits: number,
	rarity: string,
	creatureId: string?,
	toughness: number,
	alphaMul: number,
	flockMul: number,
	hpCfg: any
): number
	local mul = (hpCfg and hpCfg.hpMultiplier and hpCfg.hpMultiplier[rarity]) or 1
	local species = creatureId and hpCfg and hpCfg.speciesMultiplier and hpCfg.speciesMultiplier[creatureId] or 1
	local h = math.max(0.01, baseHits) * mul * species * math.max(1, toughness) * alphaMul * flockMul
	return math.max(0.01, h)
end

-------------------------------------------------------------------------------- stats
export type StatMods = { flat: number?, percent: number? }
export type TargetStats = {
	tamePower: number,
	alphaDamage: number,
	splash: number,
	fleeSlow: number,
	paintHold: number,
	dodgeDown: number,
}

export type Stats = {
	damage: number,
	fireRate: number,
	range: number,
	critChance: number,
	critMultiplier: number,
	target: TargetStats?, -- per-target stats (pass 4b); getStats always fills it
}

local STAT_KEYS = { "damage", "fireRate", "range", "critChance", "critMultiplier" }
CombatMath.STAT_KEYS = STAT_KEYS
local TARGET_KEYS = { "tamePower", "alphaDamage", "splash", "fleeSlow", "paintHold", "dodgeDown" }
CombatMath.TARGET_KEYS = TARGET_KEYS

local function finite(x: any): number
	if type(x) ~= "number" or x ~= x or x == math.huge or x == -math.huge then
		return 0
	end
	return x
end

-- base: the upgrade-derived values. mods: a list of { [statKey] = { flat, percent } } from providers
-- (stat tree, pets, skins). stat = (base + sum flat) * (1 + sum percent), clamped to [0, cap].
-- Bad numbers (NaN, inf, wrong type) count as 0, so one broken provider can never break combat.
function CombatMath.combineStats(base: Stats, mods: { any }, caps: any): Stats
	local out = {} :: any
	for _, key in STAT_KEYS do
		local flat, pct = 0, 0
		for _, m in mods do
			local e = type(m) == "table" and m[key]
			if type(e) == "table" then
				flat += finite(e.flat)
				pct += finite(e.percent)
			end
		end
		local v = ((base :: any)[key] + flat) * math.max(0, 1 + pct)
		local cap = caps and caps[key]
		out[key] = math.clamp(v, 0, if type(cap) == "number" then cap else math.huge)
	end
	-- a blaster that cannot fire or reach would soft-lock play, so keep a floor
	out.fireRate = math.max(0.1, out.fireRate)
	out.damage = math.max(0.01, out.damage)
	out.critMultiplier = math.max(1, out.critMultiplier)
	return out :: Stats
end

-- Per-target stats from the same provider mods: value = sum of (flat + percent), clamped to [0, cap].
function CombatMath.combineTargetStats(mods: { any }, caps: any): TargetStats
	local out = {} :: any
	for _, key in TARGET_KEYS do
		local v = 0
		for _, m in mods do
			local e = type(m) == "table" and m[key]
			if type(e) == "table" then
				v += finite(e.flat) + finite(e.percent)
			end
		end
		local cap = caps and caps[key]
		out[key] = math.clamp(v, 0, if type(cap) == "number" then cap else 1)
	end
	return out :: TargetStats
end

function CombatMath.noTargetStats(): TargetStats
	return { tamePower = 0, alphaDamage = 0, splash = 0, fleeSlow = 0, paintHold = 0, dodgeDown = 0 }
end

-- Damage after the per-target bonuses: Tame Power on rank >= minRank, Alpha Damage on Alphas. They add.
function CombatMath.targetDamage(damage: number, ts: TargetStats?, rarityRank: number, isAlpha: boolean, minRank: number): number
	if not ts then
		return damage
	end
	local bonus = 0
	if rarityRank >= minRank then
		bonus += ts.tamePower
	end
	if isAlpha then
		bonus += ts.alphaDamage
	end
	return damage * (1 + bonus)
end

-- Fade rate with Paint Hold, flee speed factor with Flee Slow, dodge chance factor with Dodge Down.
function CombatMath.holdRate(perSecond: number, paintHold: number): number
	return perSecond * (1 - math.clamp(paintHold, 0, 1))
end

function CombatMath.slowFactor(fleeSlow: number): number
	return 1 - math.clamp(fleeSlow, 0, 0.95)
end

function CombatMath.dodgeFactor(dodgeDown: number): number
	return 1 - math.clamp(dodgeDown, 0, 1)
end

-- Splash: indices of up to `max` other creatures within radius of the hit (nearest first) and the damage each takes.
function CombatMath.splashTargets(hx: number, hy: number, hz: number, others: { { x: number, y: number, z: number } }, radius: number, max: number): { number }
	local hits: { { i: number, d: number } } = {}
	for i, o in others do
		local d = len(o.x - hx, o.y - hy, o.z - hz)
		if d <= radius then
			table.insert(hits, { i = i, d = d })
		end
	end
	table.sort(hits, function(a, b)
		return a.d < b.d
	end)
	local out = {}
	for k = 1, math.min(max, #hits) do
		out[k] = hits[k].i
	end
	return out
end

-- One shot's damage. roll in [0, 1): a crit when roll < critChance.
function CombatMath.rollDamage(stats: Stats, roll: number): (number, boolean)
	local crit = roll < stats.critChance
	return (if crit then stats.damage * stats.critMultiplier else stats.damage), crit
end

-- Applies damage to a creature's paint bar (0..1). Returns new paint, the fraction added and whether full.
function CombatMath.applyDamage(paint: number, damage: number, maxHp: number): (number, number, boolean)
	local add = math.max(0, damage) / math.max(0.01, maxHp)
	local p = math.min(1, paint + add)
	return p, p - paint, p >= 1 - 1e-6
end

-- Paint left after fading: nothing fades for `delay` seconds after the last hit, then perSecond.
function CombatMath.decay(paint: number, sinceHit: number, dt: number, delay: number, perSecond: number): number
	if paint <= 0 or sinceHit < delay then
		return paint
	end
	local fade = math.min(dt, sinceHit - delay) * perSecond
	return math.max(0, paint - fade)
end

-- Shown damage number in paint drops (never 0 for a hit that landed).
function CombatMath.drops(damage: number, dropsPerHp: number): number
	return math.max(1, math.floor(damage * dropsPerHp + 0.5))
end

-------------------------------------------------------------------------------- travel
function CombatMath.travelTime(dist: number, speed: number, maxSeconds: number): number
	return math.clamp(dist / math.max(1, speed), 0, maxSeconds)
end

-- Visual lob height for a shot of this length.
function CombatMath.arcHeight(dist: number, perStud: number, maxH: number): number
	return math.clamp(dist * perStud, 0, maxH)
end

-- Height of the lob at progress a (0..1): a parabola peaking at h in the middle.
function CombatMath.arcAt(a: number, h: number): number
	local c = math.clamp(a, 0, 1)
	return 4 * h * c * (1 - c)
end

-------------------------------------------------------------------------------- validation

-- Angle in degrees between d and the vector o -> t (0 if t is at o).
function CombatMath.angleDeg(dx: number, dy: number, dz: number, ox: number, oy: number, oz: number, tx: number, ty: number, tz: number): number
	local vx, vy, vz = tx - ox, ty - oy, tz - oz
	local lv, ld = len(vx, vy, vz), len(dx, dy, dz)
	if lv < 1e-4 or ld < 1e-4 then
		return 0
	end
	local c = (vx * dx + vy * dy + vz * dz) / (lv * ld)
	return math.deg(math.acos(math.clamp(c, -1, 1)))
end

export type Sample = { t: number, x: number, y: number, z: number }

-- Position history: a fixed ring per creature. push keeps at most `cap` samples.
function CombatMath.pushSample(hist: { Sample }, cap: number, t: number, x: number, y: number, z: number)
	local n = #hist
	if n >= cap then
		local s = table.remove(hist, 1) :: Sample
		s.t, s.x, s.y, s.z = t, x, y, z
		table.insert(hist, s)
	else
		table.insert(hist, { t = t, x = x, y = y, z = z })
	end
end

-- Candidate target positions for a shot fired at clientTime: the current position plus every
-- history sample from (now - maxRewind) to now that is not older than clientTime - 0.1 (a client
-- can never claim a shot further in the past than the rewind window).
function CombatMath.rewindCandidates(hist: { Sample }, now: number, clientTime: number, maxRewind: number, cur: Sample): { Sample }
	local out = { cur }
	local oldest = now - maxRewind
	local claimed = math.clamp(if clientTime == clientTime then clientTime else now, oldest, now)
	for _, s in hist do
		if s.t >= oldest and s.t >= claimed - 0.1 and s.t <= now then
			table.insert(out, s)
		end
	end
	return out
end

export type ShotCheck = {
	ox: number, oy: number, oz: number, -- claimed muzzle
	rx: number, ry: number, rz: number, -- character root (server)
	dx: number, dy: number, dz: number, -- aim direction
	radius: number, -- target body radius plus movement slack
	range: number,
	coneDeg: number,
	maxOriginOffset: number,
	rangeSlack: number,
}

-- Returns nil and the matched sample index when some candidate position fits, else a reason:
-- "BadDirection" | "OriginTooFar" | "OutOfRange" | "OffAim". Line of sight is the caller's raycast.
function CombatMath.validateRewound(s: ShotCheck, cands: { Sample }): (string?, number?)
	if len(s.dx, s.dy, s.dz) < 1e-3 or s.dx ~= s.dx or s.dy ~= s.dy or s.dz ~= s.dz then
		return "BadDirection", nil
	end
	if len(s.ox - s.rx, s.oy - s.ry, s.oz - s.rz) > s.maxOriginOffset then
		return "OriginTooFar", nil
	end
	local reason = "OutOfRange"
	for i, c in cands do
		local dist = len(c.x - s.ox, c.y - s.oy, c.z - s.oz)
		if dist - s.radius <= s.range + s.rangeSlack then
			local cone = s.coneDeg
			if dist > 1e-3 then
				cone = math.max(cone, math.deg(math.atan(s.radius / dist)))
			end
			if CombatMath.angleDeg(s.dx, s.dy, s.dz, s.ox, s.oy, s.oz, c.x, c.y, c.z) <= cone then
				return nil, i
			end
			reason = "OffAim"
		end
	end
	return reason, nil
end

-- big1: index of the first rewound sample whose hit volume (box centred on the sample, turned by yaw, grown by
-- slack) the shot ray enters within maxDist studs; nil when none. rayEntry is HitVolume.rayEntry, passed in so
-- this module stays require-free.
function CombatMath.boxMatch(
	ox: number, oy: number, oz: number, dx: number, dy: number, dz: number, cands: { Sample }, yaw: number,
	hx: number, hy: number, hz: number, slack: number, maxDist: number,
	rayEntry: (number, number, number, number, number, number, number, number, number, number, number, number, number) -> number?
): number?
	local s = math.max(0, slack)
	for i, c in cands do
		local t = rayEntry(ox, oy, oz, dx, dy, dz, c.x, c.y, c.z, yaw, hx + s, hy + s, hz + s)
		if t and t <= maxDist then
			return i
		end
	end
	return nil
end

-- big1: how "big" a creature is, 0 (ordinary, horizontal hit radius up to BIG_FROM) to 1 (BIG_TO and over).
CombatMath.BIG_FROM = 3.5
CombatMath.BIG_TO = 7
function CombatMath.bigness(radius: number): number
	return math.clamp((radius - CombatMath.BIG_FROM) / (CombatMath.BIG_TO - CombatMath.BIG_FROM), 0, 1)
end

-- Knockback studs for a hit: full on small creatures, none on big ones (a shoved Alpha filling the screen read
-- as the model glitching).
function CombatMath.knockbackFor(studs: number, big: number): number
	return math.max(0, studs) * (1 - math.clamp(big, 0, 1))
end

-- Dodge chance multiplier: big creatures sidestep less (a dash of a huge body is a jump across the screen),
-- down to 0.25 at full size.
function CombatMath.dodgeScaleFor(big: number): number
	return 1 - 0.75 * math.clamp(big, 0, 1)
end

-- Line-of-sight tolerance: the shot is clear when any probe is clear. probes: booleans (true = blocked).
function CombatMath.losClear(blockedProbes: { boolean }): boolean
	if #blockedProbes == 0 then
		return true
	end
	for _, b in blockedProbes do
		if not b then
			return true
		end
	end
	return false
end

-------------------------------------------------------------------------------- pets
-- Pet hit amount after the per-hit cap (share of the creature's full bar).
function CombatMath.petDamage(amount: number, maxHp: number, maxFraction: number): number
	local a = finite(amount)
	if a <= 0 then
		return 0
	end
	return math.min(a, math.max(0.01, maxHp) * math.max(0, maxFraction))
end

-- Simple per-key rate gate: ok when now >= nextAt; returns ok and the new nextAt.
function CombatMath.gate(nextAt: number?, now: number, interval: number): (boolean, number)
	local n = nextAt or -math.huge
	if now < n then
		return false, n
	end
	return true, now + interval
end

-- Pass 10 first-minute assist (Combat.hp.earlyTames): a player's own blaster paint counts x damageMul until they
-- have tamed `tames` creatures. Never applies to pets or splash, and never afterwards.
function CombatMath.earlyDamage(damage: number, tamed: number, cfg: { tames: number, damageMul: number }): number
	if tamed < cfg.tames then
		return damage * cfg.damageMul
	end
	return damage
end

return CombatMath
