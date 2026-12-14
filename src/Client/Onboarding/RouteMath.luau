--!strict
-- Maths for the walkable guide route (pass 7: "arrows on the floor should show the actual path, like across the
-- bridge"). Pure: plain points in, plain points out (tests/onboard_route.spec.luau). Route.luau gets the raw
-- waypoints from PathfindingService; this module cleans them into a smooth ground line and answers the questions the
-- renderers ask every frame (where is distance d along it, how far has the player strayed, when to ask again).

local RouteMath = {}

export type P = { x: number, y: number, z: number }

RouteMath.look = {
	simplifyTolerance = 0.9, -- studs: drop waypoints that sit on a straight run (sideways error in XZ)
	smoothPasses = 2, -- Chaikin corner cuts: turns become curves, ends stay put
	maxCornerCut = 3, -- studs: a cut never moves a corner further than this (keeps the curve on a narrow bridge deck)
	resampleStep = 1.5, -- studs between points of the drawn line (each one is snapped to the ground once)
	strayDistance = 9, -- studs off the line before the route is asked again
	targetMoved = 7, -- studs the target may move before the route is asked again
	minInterval = 1.5, -- seconds between two route requests
	maxAge = 12, -- seconds: a route is refreshed this often even when nothing seems to change
}

local function flatDist(a: P, b: P): number
	local dx, dz = a.x - b.x, a.z - b.z
	return math.sqrt(dx * dx + dz * dz)
end

local function dist3(a: P, b: P): number
	local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function lerp(a: P, b: P, t: number): P
	return { x = a.x + (b.x - a.x) * t, y = a.y + (b.y - a.y) * t, z = a.z + (b.z - a.z) * t }
end

-- Distance in XZ from p to the segment a-b, and the fraction along it of the closest point.
function RouteMath.segmentDistance(p: P, a: P, b: P): (number, number)
	local abx, abz = b.x - a.x, b.z - a.z
	local len2 = abx * abx + abz * abz
	local t = 0
	if len2 > 1e-9 then
		t = math.clamp(((p.x - a.x) * abx + (p.z - a.z) * abz) / len2, 0, 1)
	end
	local cx, cz = a.x + abx * t, a.z + abz * t
	local dx, dz = p.x - cx, p.z - cz
	return math.sqrt(dx * dx + dz * dz), t
end

-- Ramer-Douglas-Peucker in XZ (heights ride along): keeps the corners, drops the points on straight runs. A point
-- whose height differs from the straight run by more than `tolerance` x 2 is a corner too (a bridge ramp).
function RouteMath.simplify(points: { P }, tolerance: number?): { P }
	local tol = tolerance or RouteMath.look.simplifyTolerance
	local n = #points
	if n <= 2 then
		return table.clone(points)
	end
	local keep = table.create(n, false)
	keep[1], keep[n] = true, true
	local stack = { { 1, n } }
	while #stack > 0 do
		local span = table.remove(stack) :: { number }
		local i0, i1 = span[1], span[2]
		local worst, at = 0, -1
		for i = i0 + 1, i1 - 1 do
			local d, t = RouteMath.segmentDistance(points[i], points[i0], points[i1])
			local yLine = points[i0].y + (points[i1].y - points[i0].y) * t
			local score = math.max(d, math.abs(points[i].y - yLine) * 0.5)
			if score > worst then
				worst, at = score, i
			end
		end
		if at > 0 and worst > tol then
			keep[at] = true
			table.insert(stack, { i0, at })
			table.insert(stack, { at, i1 })
		end
	end
	local out: { P } = {}
	for i = 1, n do
		if keep[i] then
			table.insert(out, points[i])
		end
	end
	return out
end

-- Chaikin corner cutting, ends fixed. Each cut sits at most `maxCut` studs from the corner, so long straight runs
-- stay straight and only the turn itself rounds off.
function RouteMath.smooth(points: { P }, passes: number?, maxCut: number?): { P }
	local cutMax = maxCut or RouteMath.look.maxCornerCut
	local cur = points
	for _ = 1, passes or RouteMath.look.smoothPasses do
		local n = #cur
		if n <= 2 then
			return table.clone(cur)
		end
		local out: { P } = { cur[1] }
		for i = 1, n - 1 do
			local a, b = cur[i], cur[i + 1]
			local len = dist3(a, b)
			local f = if len > 1e-9 then math.min(0.25, cutMax / len) else 0.25
			if i > 1 then
				table.insert(out, lerp(a, b, f))
			end
			if i < n - 1 then
				table.insert(out, lerp(a, b, 1 - f))
			end
		end
		table.insert(out, cur[n])
		cur = out
	end
	return cur
end

function RouteMath.length(points: { P }): number
	local total = 0
	for i = 2, #points do
		total += dist3(points[i - 1], points[i])
	end
	return total
end

-- Points no more than `step` studs apart, every original point kept (so the drawn line keeps its corners and stays
-- on the route; each segment is split evenly).
function RouteMath.resample(points: { P }, step: number?): { P }
	local s = step or RouteMath.look.resampleStep
	local n = #points
	if n == 0 then
		return {}
	end
	local out: { P } = { points[1] }
	for i = 2, n do
		local a, b = points[i - 1], points[i]
		local len = dist3(a, b)
		local parts = math.max(1, math.ceil(len / s - 1e-9))
		for k = 1, parts do
			table.insert(out, if k == parts then b else lerp(a, b, k / parts))
		end
	end
	return out
end

-- Cumulative distances: cum[i] = distance along the line to points[i].
function RouteMath.cumulative(points: { P }): { number }
	local cum = { 0 }
	for i = 2, #points do
		cum[i] = cum[i - 1] + dist3(points[i - 1], points[i])
	end
	return cum
end

-- Position and unit direction at distance d along the line (clamped to the ends). Binary search on `cum`.
function RouteMath.at(points: { P }, cum: { number }, d: number): (P, P)
	local n = #points
	if n == 0 then
		return { x = 0, y = 0, z = 0 }, { x = 0, y = 0, z = 1 }
	elseif n == 1 then
		return points[1], { x = 0, y = 0, z = 1 }
	end
	local total = cum[n]
	local dd = math.clamp(d, 0, total)
	local lo, hi = 1, n
	while hi - lo > 1 do
		local mid = (lo + hi) // 2
		if cum[mid] <= dd then
			lo = mid
		else
			hi = mid
		end
	end
	local a, b = points[lo], points[hi]
	local seg = cum[hi] - cum[lo]
	local t = if seg > 1e-9 then (dd - cum[lo]) / seg else 0
	local len = math.max(seg, 1e-9)
	return lerp(a, b, t), { x = (b.x - a.x) / len, y = (b.y - a.y) / len, z = (b.z - a.z) / len }
end

-- The player's place on the line: XZ distance to it and the distance along it of the nearest point.
function RouteMath.project(points: { P }, cum: { number }, p: P): (number, number)
	local n = #points
	if n == 0 then
		return math.huge, 0
	elseif n == 1 then
		return flatDist(p, points[1]), 0
	end
	local best, along = math.huge, 0
	for i = 1, n - 1 do
		local d, t = RouteMath.segmentDistance(p, points[i], points[i + 1])
		if d < best then
			best = d
			along = cum[i] + (cum[i + 1] - cum[i]) * t
		end
	end
	return best, along
end

-- Should the route be asked for again? Never more often than minInterval; then when there is none yet, the target
-- changed or moved, the player strayed off it, or it is old.
export type Ask = { hasRoute: boolean, sameTarget: boolean, targetMoved: number, strayed: number, sinceAsked: number, age: number }
function RouteMath.shouldRecompute(s: Ask, look: any?): boolean
	local L = look or RouteMath.look
	if s.sinceAsked < L.minInterval then
		return false
	end
	return not s.hasRoute or not s.sameTarget or s.targetMoved > L.targetMoved or s.strayed > L.strayDistance or s.age > L.maxAge
end

-- The cleaned line from raw waypoints: simplify, round the turns, then even points for drawing.
function RouteMath.clean(raw: { P }, look: any?): { P }
	local L = look or RouteMath.look
	if #raw < 2 then
		return table.clone(raw)
	end
	return RouteMath.resample(RouteMath.smooth(RouteMath.simplify(raw, L.simplifyTolerance), L.smoothPasses, L.maxCornerCut), L.resampleStep)
end

-- The drawn line from the player: the route from the player's nearest point on it to the end, with the player's
-- feet first and the live target position last (the target may have walked on since the route was made).
function RouteMath.fromPlayer(points: { P }, cum: { number }, feet: P, goal: P): ({ P }, number)
	if #points < 2 then
		return { feet, goal }, 0
	end
	local strayed, along = RouteMath.project(points, cum, feet)
	local out: { P } = { feet }
	local start = RouteMath.at(points, cum, along)
	if flatDist(start, feet) > 0.5 then
		table.insert(out, start)
	end
	for i = 1, #points do
		if cum[i] > along + 0.25 then
			table.insert(out, points[i])
		end
	end
	local last = out[#out]
	if flatDist(last, goal) > 0.5 then
		table.insert(out, goal)
	end
	return out, strayed
end

return RouteMath
