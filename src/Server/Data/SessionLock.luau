--!strict
-- Session lock rules for one saved record. Pure: used inside DataStore UpdateAsync callbacks.
--
-- Record shape stored under "u_<userId>": { data: any?, lockJobId: string?, lockTime: number?, savedAt: number }
-- A server owns a record while lockJobId == its JobId. Its autosave (every 60 s, DataService) is the
-- heartbeat: it refreshes lockTime, so a lock older than STALE_SECONDS belongs to a crashed server and may
-- be stolen. 12 Dec: 15 minutes -> 4 minutes (4 missed autosaves), and a load that finds a live lock keeps
-- retrying for LOAD_WAIT_SECONDS (longer than the lock), so a player whose last server crashed waits at
-- most about 4 minutes instead of being kicked after 30 seconds and locked out for 15.

export type Record = { data: any?, lockJobId: string?, lockTime: number?, savedAt: number? }

local SessionLock = {}

SessionLock.STALE_SECONDS = 4 * 60
SessionLock.HEARTBEAT_SECONDS = 60 -- DataService.AUTOSAVE_SECONDS must not exceed this
SessionLock.LOAD_WAIT_SECONDS = SessionLock.STALE_SECONDS + 45 -- a loader outlasts any stale lock

-- Seconds a loader should wait before trying again when `old` is locked by another job: until the lock
-- goes stale (plus a second), but never less than minWait or more than maxWait (so a lock released on
-- leave is picked up quickly).
function SessionLock.retryAfter(old: Record?, now: number, minWait: number?, maxWait: number?): number
	local lo, hi = minWait or 3, maxWait or 15
	local since = if old ~= nil then old.lockTime else nil
	if since == nil then
		return lo
	end
	local left = SessionLock.STALE_SECONDS - (now - since) + 1
	return math.clamp(left, lo, hi)
end

-- Returns (newRecord, nil) when this job may take the lock, or (nil, "Locked") when another live
-- server holds it. Never loses the stored data.
function SessionLock.acquire(old: Record?, jobId: string, now: number): (Record?, string?)
	local rec: Record = old or {}
	local holder, since = rec.lockJobId, rec.lockTime
	if holder ~= nil and holder ~= jobId and since ~= nil and now - since < SessionLock.STALE_SECONDS then
		return nil, "Locked"
	end
	return { data = rec.data, lockJobId = jobId, lockTime = now, savedAt = rec.savedAt }, nil
end

-- Returns (newRecord, nil) to write, or (nil, "LockLost") if someone else owns the record now.
-- release = true clears the lock (final save on leave).
function SessionLock.save(old: Record?, data: any, jobId: string, now: number, release: boolean): (Record?, string?)
	local rec: Record = old or {}
	if rec.lockJobId ~= nil and rec.lockJobId ~= jobId then
		return nil, "LockLost"
	end
	return {
		data = data,
		lockJobId = if release then nil else jobId,
		lockTime = if release then nil else now,
		savedAt = now,
	}, nil
end

return SessionLock
