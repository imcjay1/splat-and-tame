--!strict
-- Maths for the animation kit adapter and the reserved ring. Pure.

local MotionLogic = {}

-- idle / walk / run from the speed a creature actually moved at. Anything clearly faster than its
-- walk speed (fleeing, the flock) counts as a run.
function MotionLogic.motionFor(speed: number, walkSpeed: number): string
	if speed < 0.3 then
		return "idle"
	end
	if speed > walkSpeed * 1.25 and speed > 2 then
		return "run"
	end
	return "walk"
end

-- Only talk to the kit when something visible changed, so a quiet creature costs nothing.
function MotionLogic.needsUpdate(lastMotion: string?, lastSpeed: number, motion: string, speed: number): boolean
	if lastMotion ~= motion then
		return true
	end
	return motion ~= "idle" and math.abs(speed - lastSpeed) > 0.75
end

-- Some pack exports name clips "Armature|Idle". Strip everything up to the last "|".
function MotionLogic.cleanClip(name: string): string
	local clean = string.match(name, "([^|]+)$")
	return clean or name
end

-- Points of a ring of n blocks around the origin on the XZ plane: { { x, z, yaw } }.
function MotionLogic.ringPoints(n: number, radius: number): { { x: number, z: number, yaw: number } }
	local pts = {}
	for i = 0, n - 1 do
		local a = i / n * math.pi * 2
		table.insert(pts, { x = math.cos(a) * radius, z = math.sin(a) * radius, yaw = -a })
	end
	return pts
end

-- The reveal for Mythic and Secret tames plays inside the cinematic window, 5 to 10 s.
function MotionLogic.revealWindow(cinematicSeconds: number): number
	return math.clamp(cinematicSeconds, 5, 10)
end

return MotionLogic
