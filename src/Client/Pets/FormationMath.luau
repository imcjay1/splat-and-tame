--!strict
-- Follow maths for pets, pure (no requires, no Roblox globals; Lune-tested). Everything is flat XZ
-- plus a height lift; the runtime (PetController) owns raycasts and CFrames.
--
-- Yaw uses the same convention as the rest of the game (CFrame.Angles(0, yaw, 0) looks along
-- (-sin yaw, -cos yaw)), so a heading of 0 faces -Z. A formation offset is in the owner's frame:
-- +x is the owner's right, +z is BEHIND them.

local FormationMath = {}

-- Pets per row before the next row starts (7 pets = 5 in the front row, 2 behind them).
FormationMath.PER_ROW = 5
-- Not in Config.Pets (contract request pending): a pet this far from its slot jumps to it, so a
-- teleport, respawn or fall never leaves pets trailing across the map.
FormationMath.TELEPORT_DISTANCE = 40
FormationMath.FOLLOW_RATE = 8 -- exponential approach, 1/s: about 0.3 s to close most of a gap
FormationMath.HEADING_TURN_RATE = 2.5 -- rad/s the formation swings round after the owner turns
FormationMath.MIN_HEADING_SPEED = 2 -- studs/s: slower than this the formation keeps its heading
FormationMath.GROUND_RATE = 12 -- 1/s, smooths the 0.2 s ground samples so pets do not step

local PI = math.pi

function FormationMath.yawTo(dx: number, dz: number): number
	return math.atan2(-dx, -dz)
end

-- Signed shortest turn from a to b, in (-pi, pi].
function FormationMath.angleDiff(a: number, b: number): number
	local d = (b - a) % (PI * 2)
	if d > PI then
		d -= PI * 2
	end
	return d
end

function FormationMath.turnToward(yaw: number, target: number, maxStep: number): number
	local d = FormationMath.angleDiff(yaw, target)
	if math.abs(d) <= maxStep then
		return target
	end
	return yaw + (if d > 0 then maxStep else -maxStep)
end

-- The heading the formation faces. While the owner moves it swings to their direction of travel;
-- standing still it keeps the last heading, so pets do not shuffle every time the player turns the
-- camera or the character.
function FormationMath.stepHeading(heading: number, vx: number, vz: number, dt: number): number
	local speed = math.sqrt(vx * vx + vz * vz)
	if speed < FormationMath.MIN_HEADING_SPEED then
		return heading
	end
	return FormationMath.turnToward(heading, FormationMath.yawTo(vx, vz), FormationMath.HEADING_TURN_RATE * dt)
end

export type Offset = { x: number, z: number }

-- Slot positions on arcs behind the owner. Row r sits followRadius + r x spacing back and holds up
-- to perRow pets, centred on straight behind, `spacing` studs apart along the arc.
function FormationMath.offsets(count: number, radius: number, spacing: number, perRow: number?): { Offset }
	local per = math.max(1, perRow or FormationMath.PER_ROW)
	local out: { Offset } = {}
	local placed = 0
	local row = 0
	while placed < count do
		local m = math.min(per, count - placed)
		local r = radius + row * spacing
		local step = spacing / r
		for k = 0, m - 1 do
			local theta = (k - (m - 1) / 2) * step
			table.insert(out, { x = r * math.sin(theta), z = r * math.cos(theta) })
		end
		placed += m
		row += 1
	end
	return out
end

-- Owner-frame offset to world XZ for a formation facing `heading`, centred on (cx, cz).
function FormationMath.toWorld(ox: number, oz: number, heading: number, cx: number, cz: number): (number, number)
	local c, s = math.cos(heading), math.sin(heading)
	return cx + ox * c + oz * s, cz - ox * s + oz * c
end

-- One frame of following. Returns the new position and whether it teleported.
function FormationMath.follow(x: number, z: number, tx: number, tz: number, dt: number): (number, number, boolean)
	local dx, dz = tx - x, tz - z
	if dx * dx + dz * dz > FormationMath.TELEPORT_DISTANCE * FormationMath.TELEPORT_DISTANCE then
		return tx, tz, true
	end
	local k = 1 - math.exp(-math.max(0, dt) * FormationMath.FOLLOW_RATE)
	return x + dx * k, z + dz * k, false
end

-- Frame-rate independent approach of a scalar (ground height).
function FormationMath.approach(current: number, target: number, dt: number, rate: number): number
	return current + (target - current) * (1 - math.exp(-math.max(0, dt) * rate))
end

-- Walk or idle clip from the pet's real speed, with a gap between the two thresholds so a pet
-- hovering round 2 studs/s does not flicker. enter = Config.Pets.walkClipSpeed.
function FormationMath.motionFor(speed: number, previous: string, enter: number): string
	if previous == "walk" then
		return if speed < enter * 0.6 then "idle" else "walk"
	end
	return if speed > enter then "walk" else "idle"
end

-- Multiplier to apply to the model's current scale: the wanted size factor, but never so big that
-- the pet passes Config.Pets.heightCap for its rarity.
function FormationMath.fitScale(height: number, factor: number, cap: number): number
	if height <= 0 then
		return factor
	end
	return math.min(factor, cap / height)
end

-- Height of a pet's feet above the ground. Walkers stand on it; Hover and Fly species float
-- floatHeight studs up (never lower than the model's own authored hover, restHoverLift).
function FormationMath.lift(movement: string, restHoverLift: number, floatHeight: number): number
	if movement == "Walk" then
		return 0
	end
	return math.max(floatHeight, restHoverLift)
end

-- Level-up ring, t seconds after the level change: expands and fades. Returns size multiplier
-- (relative to the pet's width) and transparency, and whether it is finished.
FormationMath.RING_SECONDS = 0.7
function FormationMath.ring(t: number): (number, number, boolean)
	local u = math.clamp(t / FormationMath.RING_SECONDS, 0, 1)
	local ease = 1 - (1 - u) * (1 - u)
	return 0.8 + 1.6 * ease, 0.15 + 0.85 * u * u, u >= 1
end

return FormationMath
