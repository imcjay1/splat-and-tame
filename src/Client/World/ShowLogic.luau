--!strict
-- Which world shows run, and how often (premium12). Pure: no requires, no Roblox globals. ShowLoop wires it.
-- A show is one animated thing in the world: a sign, an egg on its altar, a machine. Near shows move every frame,
-- further ones less often, and only so many run at once, so a hundred beautiful things cost what a dozen do.

local ShowLogic = {}

export type Tier = "desktop" | "tablet" | "phone" | "low"
type Limits = { cap: number, reach: number, near: number, step: number, farStep: number }

-- cap: summed cost of the shows awake at once. reach: multiplies a show's own radius. near: share of its radius inside
-- which it runs at `step` (0 = every frame); outside that, farStep.
ShowLogic.LIMITS = {
	desktop = { cap = 40, reach = 1, near = 0.5, step = 0, farStep = 1 / 30 },
	tablet = { cap = 26, reach = 0.85, near = 0.45, step = 0, farStep = 1 / 20 },
	phone = { cap = 18, reach = 0.7, near = 0.4, step = 1 / 30, farStep = 1 / 15 },
	low = { cap = 6, reach = 0.5, near = 0.3, step = 1 / 20, farStep = 1 / 10 },
} :: { [string]: Limits }

export type Candidate = { id: number, distance: number, radius: number, cost: number }

function ShowLogic.limits(tier: string): Limits
	return ShowLogic.LIMITS[tier] or ShowLogic.LIMITS.phone
end

-- The shows to keep awake: nearest first (as a share of their own radius, so a big sign is not beaten by a pebble).
function ShowLogic.choose(list: { Candidate }, tier: string, reduced: boolean): { [number]: boolean }
	local out: { [number]: boolean } = {}
	if reduced then
		return out
	end
	local l = ShowLogic.limits(tier)
	local inReach: { Candidate } = {}
	for _, c in list do
		if c.radius > 0 and c.distance <= c.radius * l.reach then
			table.insert(inReach, c)
		end
	end
	table.sort(inReach, function(a, b)
		local x, y = a.distance / a.radius, b.distance / b.radius
		return if x == y then a.id < b.id else x < y
	end)
	local spent = 0
	for _, c in inReach do
		if spent + c.cost <= l.cap then
			spent += c.cost
			out[c.id] = true
		end
	end
	return out
end

-- Seconds between steps for an awake show at this distance.
function ShowLogic.interval(distance: number, radius: number, tier: string): number
	local l = ShowLogic.limits(tier)
	return if distance <= radius * l.near then l.step else l.farStep
end

return ShowLogic
