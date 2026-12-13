--!strict
-- The follower pet's attack lunge on PetShotFx (design section 3, "Auto-attack"). Pure curve, tested in
-- tests/ui_pets4_client.spec.luau. A short wind-up (lean back), a snap towards the target, a squash on the hit, then
-- an ease back into the formation. The pet never actually leaves its slot by more than `reach` studs, so the follow
-- maths stays in charge and a lunge can never strand a pet.

local PetLunge = {}

PetLunge.config = {
	windup = 0.09, -- seconds leaning back
	strike = 0.11, -- seconds snapping forward
	recover = 0.32, -- seconds easing home
	reach = 2.4, -- studs towards the target at the peak (capped to half the distance)
	back = 0.5, -- studs leaned back in the wind-up
	hop = 0.9, -- studs of lift at the peak
	squash = 0.18, -- scale punch on the hit (body squash is drawn as tilt, models do not scale per frame)
	tilt = 0.35, -- radians pitched forward at the peak
	cooldown = 0.45, -- a pet does not start a new lunge sooner than this
}

function PetLunge.duration(): number
	local c = PetLunge.config
	return c.windup + c.strike + c.recover
end

local function easeOut(x: number): number
	return 1 - (1 - x) * (1 - x)
end

local function easeInOut(x: number): number
	return x * x * (3 - 2 * x)
end

-- t seconds into the lunge, distance to the target in studs. Returns forward offset (studs, negative = back), lift
-- (studs), pitch (radians) and done.
function PetLunge.sample(t: number, distance: number): (number, number, number, boolean)
	local c = PetLunge.config
	local reach = math.min(c.reach, math.max(0, distance) * 0.5)
	if t <= 0 then
		return 0, 0, 0, false
	end
	if t < c.windup then
		local a = easeOut(t / c.windup)
		return -c.back * a, 0, -c.tilt * 0.4 * a, false
	end
	t -= c.windup
	if t < c.strike then
		local a = easeOut(t / c.strike)
		return -c.back + (reach + c.back) * a, c.hop * math.sin(a * math.pi * 0.5), -c.tilt * 0.4 + c.tilt * 1.4 * a, false
	end
	t -= c.strike
	if t < c.recover then
		local a = easeInOut(t / c.recover)
		return reach * (1 - a), c.hop * (1 - a), c.tilt * (1 - a), false
	end
	return 0, 0, 0, true
end

return PetLunge
