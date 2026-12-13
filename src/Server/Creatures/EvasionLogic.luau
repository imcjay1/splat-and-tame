--!strict
-- Creature evasion state machine: wary strafing, dodge dashes against incoming shots, a one-off burst
-- escape at low health, knockback, and the flock alert pick. Pure (no requires, no Roblox types) and
-- allocation-free per step; tests/combat_evasion.spec.luau drives it. Tier tables are
-- Config.Combat.evasion.tiers[n].
--
-- Modes, highest priority first: Dash (dodging a shot) > Burst (low-health escape) > Strafe (wary
-- sidestepping) > None (the runtime falls back to ordinary wander and flee steering). Knockback is a
-- short extra velocity on top of whatever mode is running.

local EvasionLogic = {}

export type State = {
	tier: number,
	alertUntil: number,
	threatX: number,
	threatZ: number,
	strafeDir: number, -- +1 or -1
	strafeSwitchAt: number,
	dashStart: number,
	dashEnd: number,
	dashVX: number,
	dashVZ: number,
	nextDodgeAt: number,
	burstUsed: boolean,
	burstEnd: number,
	burstVX: number,
	burstVZ: number,
	knockEnd: number,
	knockVX: number,
	knockVZ: number,
	mode: string, -- last mode returned by step
}

-- tier from config: speciesTier or byRarity, + island bonus, + Alpha bonus, capped. Flock members use
-- flockTier and the reserved first tame is always 0.
function EvasionLogic.resolveTier(ev: any, rarity: string, island: string?, creatureId: string?, alpha: boolean, flock: boolean, firstTame: boolean): number
	if firstTame then
		return 0
	end
	local maxTier = ev.maxTier or 4
	if flock then
		return math.clamp(ev.flockTier or 1, 0, maxTier)
	end
	local base = (creatureId and ev.speciesTier and ev.speciesTier[creatureId]) or (ev.byRarity and ev.byRarity[rarity]) or 1
	local bonus = (island and ev.islandBonus and ev.islandBonus[island]) or 0
	if alpha then
		bonus += ev.alphaBonus or 0
	end
	return math.clamp(math.floor(base + bonus), 0, maxTier)
end

function EvasionLogic.newState(tier: number): State
	return {
		tier = tier,
		alertUntil = -math.huge,
		threatX = 0,
		threatZ = 0,
		strafeDir = 1,
		strafeSwitchAt = 0,
		dashStart = -math.huge,
		dashEnd = -math.huge,
		dashVX = 0,
		dashVZ = 0,
		nextDodgeAt = -math.huge,
		burstUsed = false,
		burstEnd = -math.huge,
		burstVX = 0,
		burstVZ = 0,
		knockEnd = -math.huge,
		knockVX = 0,
		knockVZ = 0,
		mode = "None",
	}
end

local function unit2(x: number, z: number): (number, number)
	local l = math.sqrt(x * x + z * z)
	if l < 1e-6 then
		return 0, 0
	end
	return x / l, z / l
end

local function between(range: { number }?, r: number): number
	local a = if range then range[1] or 1 else 1
	local b = if range then range[2] or a else a
	return a + (b - a) * r
end

function EvasionLogic.isWary(st: State, now: number): boolean
	return now < st.alertUntil
end

-- Something (a shot, a hit, a flock-mate) made this creature wary. tx, tz: where the threat stands.
function EvasionLogic.alert(st: State, cfg: any, now: number, tx: number, tz: number, rng: () -> number)
	local secs = cfg.alertSeconds or 0
	if secs <= 0 then
		return
	end
	if now >= st.alertUntil then
		-- fresh alert: pick a side and a first switch time
		st.strafeDir = if rng() < 0.5 then -1 else 1
		st.strafeSwitchAt = now + between(cfg.strafeSwitch, rng())
	end
	st.alertUntil = math.max(st.alertUntil, now + secs)
	st.threatX, st.threatZ = tx, tz
end

-- A shot is on its way: fired at fireTime (server receive time), lands at impactAt. The creature at
-- (px, pz) may dash sideways to the shot. Returns true when the shot will miss because of a dash:
-- a dash that is running or about to start covers the shot when it starts before the impact and was
-- still going at the moment of firing (a dash that ended before the shot was fired already moved the
-- creature, so the shooter aimed at its new place).
function EvasionLogic.onShotIncoming(
	st: State,
	cfg: any,
	fireTime: number,
	impactAt: number,
	px: number,
	pz: number,
	shotDX: number,
	shotDZ: number,
	rng: () -> number,
	chanceMul: number? -- Dodge Down: the shooter's factor on dodgeChance (1 = none)
): boolean
	local function covered(): boolean
		return st.dashEnd > fireTime and st.dashStart < impactAt
	end
	if covered() then
		return true
	end
	local chance = (cfg.dodgeChance or 0) * math.clamp(if chanceMul then chanceMul else 1, 0, 1)
	if chance <= 0 or (cfg.dashSpeed or 0) <= 0 or fireTime < st.nextDodgeAt or st.tier <= 0 then
		return false
	end
	if rng() >= chance then
		return false
	end
	local start = fireTime + (cfg.reaction or 0.05)
	if start >= impactAt then
		return false -- too close to react: point-blank shots always land
	end
	-- sideways to the shot, on a random side
	local sx, sz = unit2(-shotDZ, shotDX)
	if sx == 0 and sz == 0 then
		sx, sz = 1, 0
	end
	if rng() < 0.5 then
		sx, sz = -sx, -sz
	end
	st.dashStart = start
	st.dashEnd = start + (cfg.dashSeconds or 0.2)
	st.dashVX, st.dashVZ = sx * cfg.dashSpeed, sz * cfg.dashSpeed
	st.nextDodgeAt = fireTime + (cfg.dodgeCooldown or 2)
	-- a creature that dodged is wary of where the shot came from
	EvasionLogic.alert(st, cfg, fireTime, px - shotDX * 10, pz - shotDZ * 10, rng)
	return true
end

-- The creature was painted (paint is the new 0..1 bar). Starts the one-off burst escape when the bar
-- crosses burstAtPaint; returns true when the burst started. (ax, az) points away from the attacker.
function EvasionLogic.onDamaged(st: State, cfg: any, now: number, paint: number, ax: number, az: number, speed: number): boolean
	local at = cfg.burstAtPaint or 0
	if st.burstUsed or at <= 0 or paint < at or paint >= 1 or (cfg.burstSeconds or 0) <= 0 then
		return false
	end
	local ux, uz = unit2(ax, az)
	if ux == 0 and uz == 0 then
		return false
	end
	st.burstUsed = true
	st.burstEnd = now + cfg.burstSeconds
	local v = math.max(0, speed) * (cfg.burstSpeedMul or 1)
	st.burstVX, st.burstVZ = ux * v, uz * v
	return true
end

-- A shove along (dx, dz): `studs` spread over `seconds`.
function EvasionLogic.knock(st: State, now: number, dx: number, dz: number, studs: number, seconds: number)
	local ux, uz = unit2(dx, dz)
	if (ux == 0 and uz == 0) or studs <= 0 or seconds <= 0 then
		return
	end
	st.knockEnd = now + seconds
	st.knockVX, st.knockVZ = ux * studs / seconds, uz * studs / seconds
end

-- Velocity this frame. Returns vx, vz and the mode ("Dash" | "Burst" | "Strafe" | "None"). In "None"
-- the vx, vz are just the knockback and the runtime adds its own wander/flee steering.
-- (x, z): the creature's position; walkSpeed for strafing.
function EvasionLogic.step(st: State, cfg: any, now: number, x: number, z: number, walkSpeed: number, rng: () -> number): (number, number, string)
	local kx, kz = 0, 0
	if now < st.knockEnd then
		kx, kz = st.knockVX, st.knockVZ
	end
	local mode = "None"
	local vx, vz = 0, 0
	if now >= st.dashStart and now < st.dashEnd then
		mode = "Dash"
		vx, vz = st.dashVX, st.dashVZ
	elseif now < st.burstEnd then
		mode = "Burst"
		vx, vz = st.burstVX, st.burstVZ
	elseif now < st.alertUntil and (cfg.strafeSpeedMul or 0) > 0 then
		mode = "Strafe"
		if now >= st.strafeSwitchAt then
			st.strafeDir = -st.strafeDir
			st.strafeSwitchAt = now + between(cfg.strafeSwitch, rng())
		end
		-- perpendicular to the line from the threat, so the creature circles rather than closes in
		local ax, az = unit2(x - st.threatX, z - st.threatZ)
		if ax == 0 and az == 0 then
			ax, az = 1, 0
		end
		local sp = walkSpeed * cfg.strafeSpeedMul
		vx, vz = -az * st.strafeDir * sp, ax * st.strafeDir * sp
	end
	st.mode = mode
	return vx + kx, vz + kz, mode
end

-- Flock alert: up to `max` neighbours within `radius` of (x, z), nearest first. others: { x, z }.
-- Returns their indices.
function EvasionLogic.flockPick(x: number, z: number, others: { { x: number, z: number } }, radius: number, max: number): { number }
	if radius <= 0 or max <= 0 then
		return {}
	end
	local hits: { { i: number, d: number } } = {}
	local r2 = radius * radius
	for i, o in others do
		local dx, dz = o.x - x, o.z - z
		local d = dx * dx + dz * dz
		if d <= r2 and d > 1e-6 then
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

-- Effective flee speed for the tier: species value x fleeSpeedMul, at least fleeMin (when > 0).
function EvasionLogic.fleeSpeed(speciesFlee: number, cfg: any): number
	local v = math.max(0, speciesFlee) * (cfg.fleeSpeedMul or 1)
	local floor = cfg.fleeMin or 0
	if floor > 0 then
		v = math.max(v, floor)
	end
	return v
end

return EvasionLogic
