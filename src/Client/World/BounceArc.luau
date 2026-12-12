--!strict
-- Pure: the owning client's side of a bounce pad launch. The server cannot move a character the
-- client simulates, so the client writes the launch velocity itself. Humanoid air control then eats
-- the horizontal part of the arc (a 2-stud drift was measured), so for a short window each physics
-- step puts the horizontal velocity back and leaves the vertical part to gravity.

local BounceArc = {}

BounceArc.MAX_SPEED = 150 -- same clamp as the server's BounceLogic
BounceArc.HOLD_SECONDS = 1.5 -- stop holding after this long even if still airborne
BounceArc.MIN_AIR = 0.2 -- seconds before a "grounded" reading counts (the foot is still on the pad at launch)
BounceArc.BLOCKED_AFTER = 0.3 -- seconds before a stalled horizontal speed counts as hitting a wall
BounceArc.BLOCKED_RATIO = 0.35 -- measured horizontal speed under this share of the target means blocked

export type Vec = { x: number, y: number, z: number }

local function finite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

-- The launch velocity, clamped to MAX_SPEED, or nil if it is not a sane vector.
function BounceArc.clamp(v: Vec?): Vec?
	if not v or not (finite(v.x) and finite(v.y) and finite(v.z)) then
		return nil
	end
	local mag = math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z)
	if mag < 1e-3 then
		return nil
	end
	if mag > BounceArc.MAX_SPEED then
		local k = BounceArc.MAX_SPEED / mag
		return { x = v.x * k, y = v.y * k, z = v.z * k }
	end
	return v
end

-- One physics step of the hold. Returns the velocity to write, or nil when the hold is over
-- (landed, timed out, or blocked by a wall). `current` is the root's velocity now.
function BounceArc.step(launch: Vec, current: Vec, elapsed: number, grounded: boolean): Vec?
	if elapsed >= BounceArc.HOLD_SECONDS then
		return nil
	end
	if grounded and elapsed >= BounceArc.MIN_AIR then
		return nil
	end
	if elapsed >= BounceArc.BLOCKED_AFTER then
		local want = math.sqrt(launch.x * launch.x + launch.z * launch.z)
		local have = math.sqrt(current.x * current.x + current.z * current.z)
		if want > 1e-3 and have < want * BounceArc.BLOCKED_RATIO then
			return nil
		end
	end
	return { x = launch.x, y = current.y, z = launch.z }
end

-- Where the arc tops out above the launch point (no air resistance): vy^2 / 2g.
function BounceArc.apexHeight(vy: number, gravity: number): number
	if vy <= 0 or gravity <= 0 then
		return 0
	end
	return vy * vy / (2 * gravity)
end

-- Horizontal distance covered by the time the arc returns to the launch height.
function BounceArc.rangeAtLaunchHeight(v: Vec, gravity: number): number
	if v.y <= 0 or gravity <= 0 then
		return 0
	end
	local flight = 2 * v.y / gravity
	return math.sqrt(v.x * v.x + v.z * v.z) * flight
end

return BounceArc
