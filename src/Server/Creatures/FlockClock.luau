--!strict
-- Golden Flock state machine: Idle -> Warning -> Active -> Idle. Pure; time is passed in
-- (the runtime uses workspace:GetServerTimeNow()).
--
-- phaseEndsAt: Idle = when the warning starts, Warning = when the flock arrives, Active = when it ends.
-- nextFlockAt: when the next (or current) flock arrives.

local FlockClock = {}

export type State = { phase: string, phaseEndsAt: number, nextFlockAt: number }
export type Cfg = { intervalSeconds: number, warningSeconds: number, durationSeconds: number }

function FlockClock.new(now: number, cfg: Cfg): State
	local nextAt = now + cfg.intervalSeconds
	return { phase = "Idle", phaseEndsAt = nextAt - cfg.warningSeconds, nextFlockAt = nextAt }
end

-- Advances to `now`, mutating state. Returns the events crossed, in order:
-- "Warning", "Started", "Ended". Loops so a long stall cannot skip a phase silently.
function FlockClock.advance(st: State, now: number, cfg: Cfg): { string }
	local events: { string } = {}
	for _ = 1, 8 do
		if st.phase == "Idle" and now >= st.phaseEndsAt then
			st.phase = "Warning"
			st.phaseEndsAt = st.nextFlockAt
			table.insert(events, "Warning")
		elseif st.phase == "Warning" and now >= st.phaseEndsAt then
			st.phase = "Active"
			st.phaseEndsAt = st.nextFlockAt + cfg.durationSeconds
			table.insert(events, "Started")
		elseif st.phase == "Active" and now >= st.phaseEndsAt then
			local endedAt = st.phaseEndsAt
			st.phase = "Idle"
			-- every interval from the previous arrival, but never closer than a full warning away
			st.nextFlockAt = math.max(st.nextFlockAt + cfg.intervalSeconds, endedAt + cfg.warningSeconds + 1)
			st.phaseEndsAt = st.nextFlockAt - cfg.warningSeconds
			table.insert(events, "Ended")
		else
			break
		end
	end
	return events
end

-- Dev schedule: the warning is due immediately and the flock arrives `seconds` from now (at least
-- 1 s, so the warning always lands first). The next advance() call fires "Warning" at once.
function FlockClock.forceIn(st: State, now: number, seconds: number)
	st.phase = "Idle"
	st.nextFlockAt = now + math.max(1, seconds)
	st.phaseEndsAt = now
end

return FlockClock
