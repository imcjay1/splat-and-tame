--!strict
-- Budgets and scheduling for pen life. Pure: no requires, no Roblox globals.
--   * which pen creatures animate at full rate (at most MAX_FULL), which at 10 Hz, which not at all
--   * the 3 per second cap on floating coins, and which creature earns the next one
--   * when a creature next does something happy or shimmers
--   * a short coin formatter for the floating text

local PenBudget = {}

PenBudget.MAX_FULL = 8
PenBudget.NEAR_RADIUS = 120 -- studs from the camera; beyond this nothing animates
PenBudget.SLOW_INTERVAL = 0.1 -- 10 Hz
PenBudget.COIN_EVERY = 2 -- seconds between one pet's coin pops ...
PenBudget.COINS_AT_ONCE = 8 -- ... stretched so no more than this many pop per second in a big pen
PenBudget.ARRIVAL_WINDOW = 3 -- seconds an arrival counts as fresh
PenBudget.LOOK_ENTER = 12
PenBudget.LOOK_LEAVE = 14

export type Candidate = { id: number, dist: number, mine: boolean }

-- Picks the nearest `max` creatures for full-rate animation. The local player's own pen wins ties
-- by a bonus of `mineBonus` studs, and creatures that already hold a slot keep it unless beaten by
-- `stickBonus` studs, so two creatures at the same distance do not swap slots every pass.
function PenBudget.selectFull(cands: { Candidate }, max: number, current: { [number]: boolean }, mineBonus: number, stickBonus: number): { [number]: boolean }
	local scored: { { id: number, score: number } } = {}
	for _, c in cands do
		local score = c.dist - (if c.mine then mineBonus else 0) - (if current[c.id] then stickBonus else 0)
		table.insert(scored, { id = c.id, score = score })
	end
	table.sort(scored, function(a, b)
		if a.score ~= b.score then
			return a.score < b.score
		end
		return a.id < b.id
	end)
	local out: { [number]: boolean } = {}
	for i = 1, math.min(max, #scored) do
		out[scored[i].id] = true
	end
	return out
end

-- "full", "slow" (10 Hz) or "skip" for one creature.
function PenBudget.tier(dist: number, selectedFull: boolean, nearRadius: number): string
	if dist > nearRadius then
		return "skip"
	end
	return if selectedFull then "full" else "slow"
end

-- Slow tier accumulates dt and runs once an interval has passed. Returns the new accumulator and
-- the dt to simulate (0 when not due).
function PenBudget.slowDue(acc: number, dt: number, interval: number): (number, number)
	acc += dt
	if acc >= interval - 0.004 then -- tolerate one 240 Hz frame so 60 fps lands on 10 Hz, not 8.6
		return 0, acc
	end
	return acc, 0
end

------------------------------------------------------------------------ coin pops
export type Limiter = { times: { number } }

function PenBudget.newLimiter(): Limiter
	return { times = {} }
end

-- True and records the pop when fewer than maxPerSecond happened in the last second.
function PenBudget.allow(l: Limiter, now: number, maxPerSecond: number): boolean
	local kept: { number } = {}
	for _, t in l.times do
		if now - t < 1 then
			table.insert(kept, t)
		end
	end
	l.times = kept
	if #kept >= maxPerSecond then
		return false
	end
	table.insert(l.times, now)
	return true
end

-- Index of the highest earner. Creatures within a hair of the top value take turns by tick, so a
-- pen of identical Commons does not always pop the same one.
function PenBudget.topEarner(values: { number }, tick: number): number?
	local best = -math.huge
	for _, v in values do
		best = math.max(best, v)
	end
	if best <= 0 then
		return nil
	end
	local tied: { number } = {}
	for i, v in values do
		if v >= best - 1e-6 then
			table.insert(tied, i)
		end
	end
	return tied[(tick % #tied) + 1]
end

-- This creature's share of one second of income. total is the value of the whole pen, so creatures
-- the pen does not draw still count.
function PenBudget.coinShare(value: number, total: number, incomePerSecond: number): number
	if total <= 0 or value <= 0 or incomePerSecond <= 0 then
		return 0
	end
	return incomePerSecond * math.min(1, value / total)
end

-- look12: seconds between pops for each pet in a pen of n earners.
function PenBudget.coinEvery(n: number): number
	return math.max(PenBudget.COIN_EVERY, math.ceil(n / PenBudget.COINS_AT_ONCE))
end

-- "+3/s": the pop says the pet's rate, the same number its inventory card shows.
function PenBudget.formatRate(n: number): string
	if n < 0.05 then
		return "+0.1/s"
	end
	return PenBudget.formatCoins(if n >= 10 then math.floor(n + 0.5) else n) .. "/s"
end

function PenBudget.formatCoins(n: number): string
	if n >= 1e9 then
		return string.format("+%.1fB", n / 1e9)
	elseif n >= 1e6 then
		return string.format("+%.1fM", n / 1e6)
	elseif n >= 1e4 then
		return string.format("+%.1fK", n / 1e3)
	elseif n >= 100 or math.abs(n - math.floor(n + 0.5)) < 0.05 then
		return string.format("+%d", math.floor(n + 0.5))
	end
	return string.format("+%.1f", n)
end

------------------------------------------------------------------------ scheduling
-- Seconds until a creature's next happy bounce or spin.
function PenBudget.nextHappyDelay(rand: () -> number): number
	return 7 + rand() * 12
end

-- "bounce", "spin" or nil. Reduced motion never gets either.
function PenBudget.pickHappy(rand: () -> number, reducedMotion: boolean): string?
	if reducedMotion then
		return nil
	end
	return if rand() < 0.65 then "bounce" else "spin"
end

-- Seconds until the next shimmer. rank is the rarity rank; below Legendary (5) there is none.
function PenBudget.nextShimmerDelay(rank: number, rand: () -> number): number?
	if rank < 5 then
		return nil
	end
	local base = if rank >= 7 then 4 elseif rank == 6 then 6 else 8
	return base + rand() * base
end

function PenBudget.isFreshArrival(age: number, window: number): boolean
	return age >= 0 and age < window
end

return PenBudget
