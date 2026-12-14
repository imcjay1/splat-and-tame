--!strict
-- onboarding4 pass 7: the walkable guide route (src/Client/Onboarding/RouteMath): cleaning pathfinding waypoints,
-- walking along the line, and when to ask for a new route.
local t = require("./lib/t")
local R = require("../src/Client/Onboarding/RouteMath")

local function p(x: number, y: number, z: number): R.P
	return { x = x, y = y, z = z }
end

-- A hub-to-bridge route: along the plot, a right-angle turn, then over a 30 stud bridge with a ramp up and down.
local function bridgeRoute(): { R.P }
	local pts: { R.P } = {}
	for x = 0, 20, 4 do
		table.insert(pts, p(x, 0, 0)) -- along the plot
	end
	for z = 4, 20, 4 do
		table.insert(pts, p(20, 0, z)) -- turn toward the bridge
	end
	table.insert(pts, p(20, 1.5, 24)) -- ramp up
	for z = 28, 52, 4 do
		table.insert(pts, p(20, 3, z)) -- the deck
	end
	table.insert(pts, p(20, 1.5, 56)) -- ramp down
	table.insert(pts, p(20, 0, 60))
	return pts
end

t.test("simplify keeps corners and ramps, drops straight runs", function()
	local raw = bridgeRoute()
	local s = R.simplify(raw, 0.5)
	t.ok(#s < #raw, "fewer points")
	t.eq(s[1].x, 0); t.eq(s[#s].z, 60)
	local hasCorner, hasDeck = false, false
	for _, q in s do
		if q.x == 20 and q.z == 0 then
			hasCorner = true
		end
		if q.y == 3 then
			hasDeck = true
		end
	end
	t.ok(hasCorner, "the turn survives"); t.ok(hasDeck, "the bridge deck height survives")
	t.eq(#R.simplify({ p(0, 0, 0), p(5, 0, 0) }), 2)
end)

t.test("smoothing rounds the turn but never far from the corner, ends fixed", function()
	local s = R.smooth({ p(0, 0, 0), p(20, 0, 0), p(20, 0, 20) }, 2, 3)
	t.eq(s[1].x, 0); t.eq(s[#s].z, 20)
	t.ok(#s > 3)
	for _, q in s do
		-- every point stays within the corner cut of the original L (on x-axis leg or z leg)
		local offLeg = math.min(math.abs(q.z), math.abs(q.x - 20))
		t.ok(offLeg <= 3 + 1e-6, "inside the cut")
	end
	-- the sharp corner itself is gone
	for _, q in s do
		t.ok(not (q.x == 20 and q.z == 0))
	end
end)

t.test("a smoothed line on a narrow bridge stays on the deck", function()
	local line = R.clean(bridgeRoute())
	for _, q in line do
		if q.z > 26 and q.z < 54 then
			t.near(q.x, 20, 1.5, "within half a 4-stud deck")
		end
	end
end)

t.test("resample: short even steps, corners and both ends kept, length unchanged", function()
	local r = R.resample({ p(0, 0, 0), p(10, 0, 0), p(10, 0, 5) }, 1.5)
	t.eq(r[1].x, 0); t.eq(r[#r].z, 5)
	local corner = false
	for i = 2, #r do
		local a, b = r[i - 1], r[i]
		t.ok(math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2) <= 1.5 + 1e-6)
		if b.x == 10 and b.z == 0 then
			corner = true
		end
	end
	t.ok(corner, "the corner is kept")
	t.near(R.length(r), 15, 1e-6)
	t.eq(#R.resample({}, 1), 0)
end)

t.test("at(): position and direction along the line", function()
	local line = { p(0, 0, 0), p(10, 0, 0), p(10, 0, 10) }
	local cum = R.cumulative(line)
	t.eq(cum[3], 20)
	local a, da = R.at(line, cum, 5)
	t.near(a.x, 5, 1e-9); t.near(da.x, 1, 1e-9)
	local b, db = R.at(line, cum, 15)
	t.near(b.z, 5, 1e-9); t.near(db.z, 1, 1e-9)
	local c = R.at(line, cum, 999)
	t.near(c.z, 10, 1e-9, "clamped to the end")
end)

t.test("project: how far off the line and how far along", function()
	local line = { p(0, 0, 0), p(10, 0, 0), p(10, 0, 10) }
	local cum = R.cumulative(line)
	local off, along = R.project(line, cum, p(4, 0, 3))
	t.near(off, 3, 1e-9); t.near(along, 4, 1e-9)
	local off2, along2 = R.project(line, cum, p(13, 0, 6))
	t.near(off2, 3, 1e-9); t.near(along2, 16, 1e-9)
end)

t.test("fromPlayer: starts at the feet, skips the part behind, ends at the live target", function()
	local line = R.resample({ p(0, 0, 0), p(20, 0, 0), p(20, 0, 20) }, 1.5)
	local cum = R.cumulative(line)
	local drawn, strayed = R.fromPlayer(line, cum, p(12, 0, 1), p(21, 0, 22))
	t.near(strayed, 1, 1e-6)
	t.eq(drawn[1].x, 12); t.eq(drawn[1].z, 1)
	t.near(drawn[2].x, 12, 1e-6, "joins the route at the nearest point"); t.near(drawn[2].z, 0, 1e-6)
	for i = 3, #drawn - 1 do
		t.ok(drawn[i].x >= 12 - 1e-6, "nothing behind the player")
	end
	t.eq(drawn[#drawn].x, 21); t.eq(drawn[#drawn].z, 22)
	-- the drawn line follows the turn: it is longer than the straight hop
	local dc = R.cumulative(drawn)
	t.ok(dc[#dc] > math.sqrt(9 ^ 2 + 21 ^ 2) + 3)
	local straight = R.fromPlayer({}, {}, p(0, 0, 0), p(5, 0, 0))
	t.eq(#straight, 2)
end)

t.test("recompute: throttled, then on stray, target move, new target or age", function()
	local base = { hasRoute = true, sameTarget = true, targetMoved = 0, strayed = 0, sinceAsked = 5, age = 5 }
	local function with(k: string, v: any)
		local s = table.clone(base) :: any
		s[k] = v
		return s
	end
	t.eq(R.shouldRecompute(base), false)
	t.eq(R.shouldRecompute(with("strayed", 12)), true)
	t.eq(R.shouldRecompute(with("targetMoved", 9)), true)
	t.eq(R.shouldRecompute(with("hasRoute", false)), true)
	t.eq(R.shouldRecompute(with("sameTarget", false)), true)
	t.eq(R.shouldRecompute(with("age", 30)), true)
	local hurry = with("strayed", 50)
	hurry.sinceAsked = 0.4
	t.eq(R.shouldRecompute(hurry), false, "never faster than minInterval")
end)

return t.finish()
