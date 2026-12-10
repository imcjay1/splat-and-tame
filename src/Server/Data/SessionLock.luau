--!strict
-- Session lock rules for one saved record. Pure: used inside DataStore UpdateAsync callbacks.
--
-- Record shape stored under "u_<userId>": { data: any?, lockJobId: string?, lockTime: number?, savedAt: number }
-- A server owns a record while lockJobId == its JobId. Its autosave refreshes lockTime, so a lock
-- older than STALE_SECONDS belongs to a crashed server and may be stolen.

export type Record = { data: any?, lockJobId: string?, lockTime: number?, savedAt: number? }

local SessionLock = {}

SessionLock.STALE_SECONDS = 15 * 60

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
