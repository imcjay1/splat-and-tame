--!strict
-- Pure GateStuck detection (world spec 4.5 item 9). No requires, no Roblox globals, so Lune loads it by path.
-- The runtime wrapper (CommerceService) samples each player every couple of seconds with the nearest
-- locked gate (if any) and their coins; this decides when "stood near a gate, short of coins" has held
-- long enough to count as stuck.
--
-- Rules:
--   * the condition is: a locked gate within gateRadius AND coins < shortFraction * gate coin cost
--   * it must hold without a break for `seconds`; any sample where it fails (walked away, earned
--     enough, gate unlocked, switched to another gate) restarts the timer
--   * one event per streak, and never twice for the same stage inside refireSeconds, so a player
--     pacing at the edge of the radius cannot spam analytics

local StuckLogic = {}

export type Config = {
	radius: number,
	seconds: number,
	shortFraction: number,
	refireSeconds: number,
}

export type State = {
	stageId: string?,
	since: number?,
	firedThisStreak: boolean,
	lastFired: { [string]: number },
}

export type Gate = { stageId: string, x: number, y: number, z: number, coins: number }

export type Stuck = { stageId: string, fraction: number }

StuckLogic.REFIRE_SECONDS = 600

-- Builds the config from Config.Economy.offers.gateStuck ({ radius, seconds, shortFraction, offerId }).
function StuckLogic.fromEconomy(g: { radius: number, seconds: number, shortFraction: number }): Config
	return {
		radius = g.radius,
		seconds = g.seconds,
		shortFraction = g.shortFraction,
		refireSeconds = StuckLogic.REFIRE_SECONDS,
	}
end

function StuckLogic.newState(): State
	return { stageId = nil, since = nil, firedThisStreak = false, lastFired = {} }
end

-- Fraction of the gate cost the player is missing, 0..1. This is the GateStuck analytics value.
function StuckLogic.shortOf(coins: number, cost: number): number
	if cost <= 0 or coins ~= coins then
		return 0
	end
	return math.clamp(1 - coins / cost, 0, 1)
end

-- Nearest gate within radius of (x, y, z); nil when none. Gates with no coin cost are ignored: GateStuck
-- is about coins only.
function StuckLogic.nearest(gates: { Gate }, x: number, y: number, z: number, radius: number): Gate?
	local best: Gate? = nil
	local bestD = radius * radius
	for _, g in gates do
		if g.coins > 0 then
			local dx, dy, dz = g.x - x, g.y - y, g.z - z
			local d = dx * dx + dy * dy + dz * dz
			if d <= bestD then
				best = g
				bestD = d
			end
		end
	end
	return best
end

-- One sample. `gate` is the nearest locked gate in range (or nil). Returns a Stuck record on the
-- sample where the streak first reaches `seconds`, else nil.
function StuckLogic.sample(s: State, cfg: Config, now: number, gate: Gate?, coins: number): Stuck?
	local short = gate ~= nil and gate.coins > 0 and coins < cfg.shortFraction * gate.coins
	if gate == nil or not short then
		s.stageId, s.since, s.firedThisStreak = nil, nil, false
		return nil
	end
	if s.stageId ~= gate.stageId or s.since == nil then
		s.stageId, s.since, s.firedThisStreak = gate.stageId, now, false
		return nil
	end
	if s.firedThisStreak or now - s.since < cfg.seconds then
		return nil
	end
	local last = s.lastFired[gate.stageId]
	if last ~= nil and now - last < cfg.refireSeconds then
		s.firedThisStreak = true -- hold the streak without firing; it re-arms when the streak breaks
		return nil
	end
	s.firedThisStreak = true
	s.lastFired[gate.stageId] = now
	return { stageId = gate.stageId, fraction = StuckLogic.shortOf(coins, gate.coins) }
end

return StuckLogic
