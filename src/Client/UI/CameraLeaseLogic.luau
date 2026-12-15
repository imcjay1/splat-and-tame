--!strict
-- Pure rules of the camera lease (CameraLease; Lune-tested in tests/qa10c_fixes). QA pass 10, v156: twice in PC Play
-- the camera stopped following the player, once stuck on Scriptable at about 50 s. A cinematic restored the camera
-- type it found when it started, which could be another moment's Scriptable. Now every client place that scripts the
-- camera holds a lease with an owner and a timeout, and Custom comes back when the last lease ends; a watchdog puts
-- Custom back when the camera is scripted with no lease for WATCH seconds.

local CameraLeaseLogic = {}

CameraLeaseLogic.WATCH = 0.5 -- scripted with no lease this long: restore

export type State = { leases: { [string]: { until_: number, token: number } }, nextToken: number }

function CameraLeaseLogic.new(): State
	return { leases = {}, nextToken = 0 }
end

-- Takes (or renews) `owner`'s lease until now + timeout. Returns its token (a later take by the same owner wins).
function CameraLeaseLogic.take(s: State, owner: string, now: number, timeout: number): number
	s.nextToken += 1
	s.leases[owner] = { until_ = now + math.max(0, timeout), token = s.nextToken }
	return s.nextToken
end

-- Ends `owner`'s lease (only the take with `token`, when given). Returns true when no lease is left: restore Custom.
function CameraLeaseLogic.release(s: State, owner: string, token: number?): boolean
	local l = s.leases[owner]
	if l and (token == nil or l.token == token) then
		s.leases[owner] = nil
	end
	return next(s.leases) == nil
end

-- Drops leases past their timeout; true when any lease is still live.
function CameraLeaseLogic.active(s: State, now: number): boolean
	for owner, l in s.leases do
		if now > l.until_ then
			s.leases[owner] = nil
		end
	end
	return next(s.leases) ~= nil
end

-- The watchdog: restore when the camera has been scripted (Scriptable or Fixed) with no live lease for WATCH s.
-- scriptedSince: when it was first seen so with no lease (nil = not so). Returns "restore", "wait" or "ok".
function CameraLeaseLogic.watch(s: State, cameraType: string, scriptedSince: number?, now: number): string
	local scripted = cameraType == "Scriptable" or cameraType == "Fixed"
	if not scripted or CameraLeaseLogic.active(s, now) then
		return "ok"
	end
	if scriptedSince ~= nil and now - scriptedSince >= CameraLeaseLogic.WATCH - 1e-9 then
		return "restore"
	end
	return "wait"
end

return CameraLeaseLogic
