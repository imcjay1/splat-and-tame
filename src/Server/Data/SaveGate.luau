--!strict
-- Pure rate-limit and coalesce decisions for forced saves (DataService.saveNow). No requires, no
-- Roblox globals: the runtime passes the clock in. One gate per player session.
--
-- Why: Commerce asks for a save on every purchase. A burst of purchases must not exceed DataStore
-- write budgets, so at most one forced save starts per MIN_INTERVAL seconds per player.

local SaveGate = {}

SaveGate.MIN_INTERVAL = 6

export type Gate = {
	pending: boolean, -- a forced save is running right now
	lastStartedAt: number?, -- clock time the last forced save started (success or not)
	lastOk: boolean, -- result of the last finished forced save
	trailing: boolean, -- a deferred save is already scheduled
}

export type Decision = {
	action: "start" | "coalesce" | "defer",
	wait: number, -- defer only: seconds until a save is allowed again
}

function SaveGate.new(): Gate
	return { pending = false, lastStartedAt = nil, lastOk = true, trailing = false }
end

-- start: run a save now. coalesce: one is already running, wait for its result. defer: too soon;
-- the caller gets false now and a single trailing save is scheduled after `wait` seconds.
function SaveGate.decide(g: Gate, now: number, interval: number?): Decision
	if g.pending then
		return { action = "coalesce", wait = 0 }
	end
	local gap = interval or SaveGate.MIN_INTERVAL
	local last = g.lastStartedAt
	if last ~= nil then
		local since = now - last
		-- since < 0 means the clock went backwards: treat as too soon, never as a free pass.
		if since < gap then
			return { action = "defer", wait = math.max(gap - math.max(since, 0), 0) }
		end
	end
	return { action = "start", wait = 0 }
end

function SaveGate.begin(g: Gate, now: number)
	g.pending = true
	g.lastStartedAt = now
end

function SaveGate.finish(g: Gate, ok: boolean)
	g.pending = false
	g.lastOk = ok
end

-- True only for the first caller that needs a trailing save, so exactly one timer is scheduled.
function SaveGate.claimTrailing(g: Gate): boolean
	if g.trailing then
		return false
	end
	g.trailing = true
	return true
end

function SaveGate.clearTrailing(g: Gate)
	g.trailing = false
end

-- Robux amounts for stats.robuxSpent: positive and finite, otherwise ignored.
function SaveGate.validRobux(x: any): boolean
	return type(x) == "number" and x == x and x > 0 and x < math.huge
end

return SaveGate
