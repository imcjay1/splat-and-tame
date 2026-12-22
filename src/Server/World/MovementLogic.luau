--!strict
-- Pure: the walk speed the server writes and the lenient speed sanity check (14 Dec movement). No requires, no
-- Roblox globals, so Lune loads it by path (tests/move_logic.spec.luau). Config.Movement is passed in.

local MovementLogic = {}

local function finite(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

-- base x (1 + Speed pet buff, clamped to [0, cap]) x sprint, clamped to [min, max], to 0.1 stud/s. A bad buff (nil,
-- NaN, text, negative) counts as none, so nothing a client can influence makes a player fast enough to skip a gate.
-- onBridge: the island bridges are a run (ring12); the maximum still holds.
function MovementLogic.resolve(cfg: any, buff: any, cap: number, sprinting: boolean, onBridge: boolean?): number
	local b = 0
	if finite(buff) then
		b = math.clamp(buff, 0, math.max(0, cap))
	end
	local s = cfg.baseWalkSpeed * (1 + b) * (if sprinting then cfg.sprintMultiplier else 1) * (if onBridge then cfg.bridgeMultiplier or 1 else 1)
	s = math.clamp(s, cfg.minWalkSpeed, cfg.maxWalkSpeed)
	return math.floor(s * 10 + 0.5) / 10
end

export type Sanity = { strikes: number, lastLogAt: number }

function MovementLogic.newSanity(): Sanity
	return { strikes = 0, lastLogAt = -math.huge }
end

export type Sample = {
	dx: number, -- root displacement over the sample, studs
	dy: number,
	dz: number,
	dt: number, -- seconds
	allowed: number, -- the fastest the player may legally walk now (their sprint speed), studs/s
	skip: boolean?, -- airborne, anchored, gliding, respawned or seated during the sample
}

-- One sample. Returns "Skip" (ignored: air, teleport, bad data), "Ok", "Over" (over the limit, not yet logged) or
-- "Log" (strikesToLog over-limit samples in a row and no log for logCooldownSeconds), and the horizontal speed.
-- Never a kick: an over-limit sample is often lag, a bounce or a push, so this only tells us something is odd.
function MovementLogic.sanityStep(st: Sanity, s: Sample, now: number, cfg: any): (string, number)
	local c = cfg.sanity
	if s.skip or not (finite(s.dx) and finite(s.dy) and finite(s.dz) and finite(s.dt)) or s.dt <= 0 then
		st.strikes = 0
		return "Skip", 0
	end
	local horiz = math.sqrt(s.dx * s.dx + s.dz * s.dz)
	if math.abs(s.dy) > c.skipVerticalStuds or horiz > c.skipJumpStuds then
		st.strikes = 0
		return "Skip", horiz / s.dt
	end
	local allowed = if finite(s.allowed) then math.max(0, s.allowed) else cfg.maxWalkSpeed
	local limit = allowed * c.slackFactor * s.dt + c.slackStuds
	local speed = horiz / s.dt
	if horiz <= limit then
		st.strikes = 0
		return "Ok", speed
	end
	st.strikes += 1
	if st.strikes >= c.strikesToLog and now - st.lastLogAt >= c.logCooldownSeconds then
		st.strikes = 0
		st.lastLogAt = now
		return "Log", speed
	end
	return "Over", speed
end

return MovementLogic
