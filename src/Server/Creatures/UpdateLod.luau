--!strict
-- Server creature motion rate by distance (pass 9 perf, Config.Perf.creatureLod). Pure: no requires, no Roblox.
--
-- Every live creature used to move on every bucket pass (about 20 Hz), and each move is a root CFrame write that
-- replicates to every client that has the creature streamed in. A creature no player is near enough to shoot only
-- needs to drift convincingly: past farStuds it moves on every farDivisor-th pass, past idleStuds on every
-- idleDivisor-th pass. Movement is dt-based (CreatureService caps dt at 0.5 s), so it covers the same ground.

local UpdateLod = {}

export type Cfg = { farStuds: number, farDivisor: number, idleStuds: number, idleDivisor: number }
export type Pos = { x: number, z: number }

-- Squared 2D distance from (x, z) to the nearest player position; math.huge with no players.
function UpdateLod.nearestSq(x: number, z: number, players: { [any]: Pos }): number
	local best = math.huge
	for _, p in players do
		local dx, dz = p.x - x, p.z - z
		local d = dx * dx + dz * dz
		if d < best then
			best = d
		end
	end
	return best
end

-- How many bucket passes one move covers: 1 near a player, cfg.farDivisor far, cfg.idleDivisor out of sight.
-- `pinned` (a flock member on its sweep, a creature a player is painting) always gets 1.
function UpdateLod.divisor(nearestSq: number, cfg: Cfg, pinned: boolean?): number
	if pinned then
		return 1
	end
	if nearestSq > cfg.idleStuds * cfg.idleStuds then
		return math.max(1, math.floor(cfg.idleDivisor))
	end
	if nearestSq > cfg.farStuds * cfg.farStuds then
		return math.max(1, math.floor(cfg.farDivisor))
	end
	return 1
end

-- Whether a creature moves on bucket pass `round`. `slot` (any integer fixed per creature) spreads the slow ones
-- across passes, so they never all move on the same frame.
function UpdateLod.due(round: number, divisor: number, slot: number): boolean
	if divisor <= 1 then
		return true
	end
	return (round + slot) % divisor == 0
end

-- Moves per second for `count` creatures at `divisor`, with buckets passes per `hz` frames: the network budget
-- tests pin (each move is one replicated CFrame).
function UpdateLod.movesPerSecond(count: number, divisor: number, buckets: number, hz: number): number
	return count * hz / (buckets * math.max(1, divisor))
end

return UpdateLod
