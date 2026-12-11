--!strict
-- Pure: sanity checks for bounce pads. The pad's LaunchVelocity attribute is trusted (the builder
-- sets it), but it is clamped, and a launch only happens if the player is actually standing on the
-- pad, so a spoofed touch from across the map does nothing.

local BounceLogic = {}

BounceLogic.MAX_SPEED = 150 -- studs/s, well above any intended pad
BounceLogic.COOLDOWN = 0.6 -- seconds per player per pad
BounceLogic.SLACK = 5 -- studs of horizontal leniency for latency

export type Vec = { x: number, y: number, z: number }

local function finite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

-- The launch velocity, clamped to MAX_SPEED, or nil if it is missing, non-finite or zero.
function BounceLogic.sanitise(v: Vec?): Vec?
	if not v or not (finite(v.x) and finite(v.y) and finite(v.z)) then
		return nil
	end
	local mag = math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z)
	if mag < 1e-3 then
		return nil
	end
	if mag > BounceLogic.MAX_SPEED then
		local k = BounceLogic.MAX_SPEED / mag
		return { x = v.x * k, y = v.y * k, z = v.z * k }
	end
	return v
end

-- Is the root over the pad? Circle test on the pad's larger horizontal half-size (pads may be
-- rotated), and vertically between just under the surface and a jump above it.
function BounceLogic.onPad(pad: Vec, size: Vec, root: Vec): boolean
	local radius = math.max(size.x, size.z) / 2 + BounceLogic.SLACK
	local dx, dz = root.x - pad.x, root.z - pad.z
	if dx * dx + dz * dz > radius * radius then
		return false
	end
	local dy = root.y - pad.y
	return dy >= -(size.y / 2 + 2) and dy <= size.y / 2 + 10
end

return BounceLogic
