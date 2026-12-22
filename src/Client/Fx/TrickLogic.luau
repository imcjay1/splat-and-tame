--!strict
-- When a shop animal does its Trick (the clip only the six store animals have, docs/pets12.md) and what it plays in
-- between. Pure: no requires, no Roblox globals; the clock is whatever the caller passes, as long as it only goes up.
--   local s = TrickLogic.new(idleSeconds, trickSeconds)
--   local clip, t = TrickLogic.step(s, now, somebodyNear, math.random())
--   TrickLogic.play(s, startedAt)      now, because it was asked for (a tap, its page opening)

local TrickLogic = {}

TrickLogic.NEAR = 40 -- studs: nobody closer, no tricks
TrickLogic.EVERY = { 12, 20 } -- seconds from the start of one trick to the start of the next, Idle in between
TrickLogic.SETTLE = 3 -- seconds somebody has been near before the first one
TrickLogic.PEN_EVERY = { 45, 90 } -- the same for a bought animal in the pen

export type State = { idle: number, trick: number, idleFrom: number?, trickAt: number?, nextAt: number?, restUntil: number }

function TrickLogic.new(idle: number, trick: number): State
	return { idle = idle, trick = trick, idleFrom = nil, trickAt = nil, nextAt = nil, restUntil = -math.huge }
end

local function gap(range: { number }, r: number): number
	return range[1] + (range[2] - range[1]) * math.clamp(r, 0, 1)
end
function TrickLogic.penGap(r: number): number
	return gap(TrickLogic.PEN_EVERY, r)
end

function TrickLogic.playing(s: State, now: number): boolean
	return s.trickAt ~= nil and now - s.trickAt < s.trick
end

-- startedAt may be a moment ago (the page was drawn again while it played) or shortly ahead. A trick is never cut short
-- by another one: false when it did not start.
function TrickLogic.play(s: State, startedAt: number): boolean
	if s.trick > 0 and s.trickAt == nil then
		s.trickAt = startedAt
		return true
	end
	return false
end

-- Back to standing: nobody is watching any more.
function TrickLogic.stop(s: State)
	s.trickAt, s.nextAt = nil, nil
end

-- The clip and the seconds into it. near: somebody is close enough to see. r: 0..1, sets the next wait.
function TrickLogic.step(s: State, now: number, near: boolean, r: number): (string, number)
	local at = s.trickAt
	if at ~= nil and now - at >= s.trick then
		s.trickAt, s.nextAt, s.idleFrom = nil, nil, now -- a Trick ends in Idle's first pose
		s.restUntil = at + gap(TrickLogic.EVERY, r)
	elseif at ~= nil and now >= at then
		return "Trick", now - at
	elseif at == nil and near and s.trick > 0 then
		local due = s.nextAt or math.max(now + TrickLogic.SETTLE, s.restUntil)
		s.nextAt = due
		if now >= due then
			s.trickAt, s.nextAt = now, nil
			return "Trick", 0
		end
	elseif not near then
		s.nextAt = nil
	end
	local from = s.idleFrom or now
	s.idleFrom = from
	return "Idle", if s.idle > 0 then (now - from) % s.idle else 0
end

-- How much smaller (never bigger) an animal must stand so that `reach` studs from its middle stay on a stage of this
-- half width. Not below `least`: a tail over the edge for a moment looks better than a toy.
function TrickLogic.fit(reach: number, half: number, least: number): number
	return if reach > half then math.max(least, half / reach) else 1
end

return TrickLogic
