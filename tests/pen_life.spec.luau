--!strict
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local t = require("./lib/t")
local W = require("../src/Client/Pen/PenWander")
local P = require("../src/Client/Pen/PenPose")
local B = require("../src/Client/Pen/PenBudget")
local F = require("../src/Client/Pen/PenFlight")

local function seeded(seed: number): () -> number
	local s = seed
	return function()
		s = (s * 1103515245 + 12345) % 2147483648
		return s / 2147483648
	end
end

------------------------------------------------------------------ files
for _, name in { "PenWander", "PenPose", "PenBudget", "PenFlight" } do
	t.test("pure: " .. name, function()
		local src = fs.readFile("src/Client/Pen/" .. name .. ".luau")
		t.ok(not string.find(src, "require%("), "no require")
		t.ok(not string.find(src, "game:"), "no game")
		t.ok(not string.find(src, "Instance%.new"), "no Instance")
	end)
end
for _, name in fs.readDir("src/Client/Pen") do
	t.test("compiles: " .. name, function()
		local src = fs.readFile("src/Client/Pen/" .. name)
		luau.compile(src)
		t.ok(string.sub(src, 1, 9) == "--!strict", "starts with --!strict")
	end)
end
t.test("PenDisplay compiles", function()
	luau.compile(fs.readFile("src/Server/Creatures/PenDisplay.luau"))
end)

------------------------------------------------------------------ wander
t.test("walkers never leave a rotated pen", function()
	local rand = seeded(7)
	local r = W.rect(10, -4, 28, 20, 0.6)
	local p = W.params(2.5)
	local s = W.new(10, -4, 0, rand, p)
	for _ = 1, 6000 do
		W.step(s, 1 / 30, p, r, rand, nil, nil)
		t.ok(W.contains(r, s.x, s.z, p.margin - 0.01), "inside at step")
	end
end)

t.test("a creature actually walks sometimes", function()
	local rand = seeded(3)
	local r = W.rect(0, 0, 28, 28, 0)
	local p = W.params(1.5)
	local s = W.new(0, 0, 0, rand, p)
	local total = 0
	for _ = 1, 1800 do
		total += W.step(s, 1 / 30, p, r, rand, nil, nil)
	end
	t.ok(total > 10, "moved " .. total)
end)

t.test("look target turns it and holds it still", function()
	local rand = seeded(5)
	local r = W.rect(0, 0, 28, 28, 0)
	local p = W.params(1.5)
	local s = W.new(0, 0, 0, rand, p)
	s.mode = "Walk"
	s.tx, s.tz = 5, 5
	for _ = 1, 120 do
		t.eq(W.step(s, 1 / 30, p, r, rand, 10, 0), 0)
	end
	-- facing +X means yaw = atan2(-10, 0) = -pi/2
	t.near(W.angleDiff(s.yaw, -math.pi / 2), 0, 1e-6)
	t.eq(s.mode, "Idle")
end)

t.test("angles wrap the short way", function()
	t.near(W.angleDiff(3.0, -3.0), 2 * math.pi - 6.0, 1e-9)
	t.near(W.turnToward(0, 1, 0.25), 0.25, 1e-9)
	t.eq(W.turnToward(0, 0.1, 0.25), 0.1)
end)

t.test("look hysteresis", function()
	t.eq(W.wantsLook(13, false, 12, 14), false)
	t.eq(W.wantsLook(13, true, 12, 14), true)
	t.eq(W.wantsLook(15, true, 12, 14), false)
end)

t.test("pickTarget stays inside and respects the step range when it can", function()
	local rand = seeded(11)
	local r = W.rect(0, 0, 30, 30, 1.1)
	for _ = 1, 300 do
		local x, z = W.pickTarget(r, 0, 0, 2, 2.5, 8, rand)
		t.ok(W.contains(r, x, z, 2 - 0.01))
	end
end)

t.test("a tiny pen still gives a target", function()
	local rand = seeded(2)
	local r = W.rect(0, 0, 3, 3, 0)
	local x, z = W.pickTarget(r, 0, 0, 5, 2.5, 8, rand)
	t.eq(x, 0)
	t.eq(z, 0)
end)

------------------------------------------------------------------ pose
t.test("arrival falls, squashes, settles and finishes", function()
	local dy0, _, d0 = P.arrival(0)
	t.near(dy0, 9, 1e-9)
	t.eq(d0, false)
	local land, sy = P.arrival(0.4 + 0.1)
	t.near(land, 0, 1e-9)
	t.ok(sy < 0.7, "squashed on contact: " .. sy)
	local _, _, done = P.arrival(P.ARRIVAL_TOTAL)
	t.eq(done, true)
	for i = 0, 115 do
		local lift, s2 = P.arrival(i / 100)
		t.ok(lift >= -1e-9 and lift <= 9.0001, "lift in range")
		t.ok(s2 > 0.5 and s2 < 1.2, "sy in range " .. s2)
	end
end)

t.test("bounce stays off the floor and returns to rest", function()
	for i = 1, 99 do
		local dy, sy = P.bounce(i / 100, 1)
		t.ok(dy >= -1e-9 and dy <= 1.0001)
		t.ok(sy > 0.6 and sy < 1.3)
	end
	local dy, sy = P.bounce(1, 1)
	t.eq(dy, 0)
	t.eq(sy, 1)
end)

t.test("spin is one full turn", function()
	local yaw = P.spin(0.9999, 1)
	t.near(yaw, 2 * math.pi, 0.01)
	t.eq((P.spin(0, 1)), 0)
end)

t.test("stepHop is zero at stride boundaries and peaks mid stride", function()
	t.near((P.stepHop(1.6, 1.6, 0.4)), 0, 1e-9)
	t.near((P.stepHop(0.8, 1.6, 0.4)), 0.4, 1e-9)
end)

t.test("coin rises, holds, fades and is gone at the end", function()
	local r0, a0 = P.coin(0)
	t.eq(r0, 0)
	t.eq(a0, 0)
	local _, aMid = P.coin(P.COIN_TOTAL * 0.4)
	t.eq(aMid, 0)
	local rEnd, aEnd = P.coin(P.COIN_TOTAL)
	t.near(rEnd, 3.4, 1e-9)
	t.near(aEnd, 1, 1e-9)
	local prev = -1
	for i = 0, 20 do
		local r = P.coin(i / 20 * P.COIN_TOTAL)
		t.ok(r >= prev)
		prev = r
	end
end)

t.test("breathe stays small", function()
	for i = 0, 50 do
		local dy, sy = P.breathe(i * 0.2, 1, 0.1)
		t.ok(dy >= 0 and dy <= 0.1 + 1e-9)
		t.ok(math.abs(sy - 1) <= 0.011)
	end
end)

t.test("shimmer is brief and periodic", function()
	t.eq(P.shimmer(5, 0, 8, 0.9), 0)
	t.near(P.shimmer(0.45, 0, 8, 0.9), 1, 1e-9)
	t.near(P.shimmer(8.45, 0, 8, 0.9), 1, 1e-9)
end)

------------------------------------------------------------------ roaming
t.test("walking only ever moves the way it faces", function()
	local rand = seeded(13)
	local r = W.rect(0, 0, 30, 24, 0.4)
	local p = W.params(1.5)
	local s = W.new(0, 0, 2, rand, p)
	for _ = 1, 4000 do
		local x, z = s.x, s.z
		local moved = W.step(s, 1 / 30, p, r, rand, nil, nil)
		if moved > 1e-6 then
			t.near(W.angleDiff(s.yaw, W.yawTo(s.x - x, s.z - z)), 0, 1e-6, "no sliding or moonwalking")
		end
	end
end)

t.test("a walker goes round a body and never into it", function()
	local rand = seeded(4)
	local r = W.rect(0, 0, 40, 40, 0)
	local s = W.new(-10, 0, -math.pi / 2, rand, W.params(1))
	local bodies = { { id = 2, x = 0, z = 0, r = 2 } }
	local arrived = false
	for _ = 1, 900 do
		local _, done = W.walk(s, 1 / 30, 10, 0, 2.5, 3.4, r, 1, 0.5, bodies, 1, 1.5)
		t.ok(math.sqrt(s.x * s.x + s.z * s.z) >= 3.5 - 1e-6, "kept clear")
		if done then
			arrived = true
			break
		end
	end
	t.ok(arrived, "got there")
end)

t.test("overlapping pets may part but not close in", function()
	local bodies = { { id = 2, x = 0, z = 0, r = 2 } }
	t.eq(W.clear(bodies, 1, 2, 1, 0, 1.5, 0), true)
	t.eq(W.clear(bodies, 1, 2, 1, 0, 0.5, 0), false)
	t.eq(W.clear(bodies, 2, 2, 1, 0, 0.5, 0), true, "never blocked by itself")
	t.eq(W.clear({ { id = -1, x = 0, z = 0, r = 2 } }, 1, 2, 5, 0, 1, 0), true, "nor by its own plinth")
end)

------------------------------------------------------------------ flight
t.test("flight paths stay inside the fence", function()
	local rand = seeded(9)
	for _ = 1, 100 do
		local p = F.plan(16, 12, 3, 6, 5, 1, nil, nil, rand)
		for i = 0, 60 do
			local x, z = F.point(p, i * 0.21)
			t.ok(math.abs(x) <= 13 + 1e-6 and math.abs(z) <= 9 + 1e-6)
		end
	end
	local tiny = F.plan(4, 4, 6, 6, 5, 1, nil, nil, rand)
	local x, z = F.point(tiny, 1.3)
	t.near(x, 0, 1e-9)
	t.near(z, 0, 1e-9)
end)

t.test("chase is speed limited and arrives", function()
	local x, h, z = 0, 0, 0
	for i = 1, 100 do
		local nx, nh, nz = F.chase(x, h, z, 6, 4, 8, 0.1, 5, 1)
		t.ok(math.sqrt((nx - x) ^ 2 + (nz - z) ^ 2) <= 0.5 + 1e-9)
		t.ok(math.abs(nh - h) <= 0.4 + 1e-9)
		x, h, z = nx, nh, nz
	end
	t.near(x, 6, 1e-6)
	t.near(h, 4, 1e-6)
	t.near(z, 8, 1e-6)
end)

t.test("a swoop dips and recovers", function()
	t.eq(F.swoop(8, 0), 8)
	t.eq(F.swoop(8, 1), 8)
	t.near(F.swoop(8, 0.5), F.LOW, 1e-9)
end)

------------------------------------------------------------------ turns
t.test("plinth pets take turns one at a time and go round", function()
	local rand = seeded(6)
	local s = B.newStars(0)
	t.eq(B.nextStar(s, { 3, 7 }, 0, rand), nil, "not straight away")
	t.eq(B.nextStar(s, { 3, 7 }, 10, rand), 3)
	t.eq(B.nextStar(s, { 3, 7 }, 11, rand), nil, "only one at a time")
	B.endTurn(s, 12, rand)
	t.eq(B.nextStar(s, { 3, 7 }, 20, rand), 7)
	B.endTurn(s, 21, rand)
	t.eq(B.nextStar(s, { 3, 7 }, 30, rand), 3)
	t.eq(B.nextStar(s, { 7 }, 31, rand), nil, "a star that left frees the turn")
	t.eq(s.current, nil)
end)

t.test("calm pets never chase or run up to each other", function()
	local rand = seeded(8)
	for _ = 1, 200 do
		local k = B.pickIdle(rand, true, true)
		t.ok(k ~= "chase" and k ~= "meet")
	end
end)

------------------------------------------------------------------ budget
t.test("selectFull caps at 8 and prefers the nearest, own pen first", function()
	local cands: { B.Candidate } = {}
	for i = 1, 20 do
		table.insert(cands, { id = i, dist = i * 3, mine = false })
	end
	table.insert(cands, { id = 99, dist = 45, mine = true })
	local out = B.selectFull(cands, B.MAX_FULL, {}, 30, 6)
	local n = 0
	for _ in out do
		n += 1
	end
	t.eq(n, 8)
	t.eq(out[99], true, "own pen beats equally distant others")
	t.eq(out[1], true)
	t.eq(out[20], nil)
end)

t.test("a held slot is sticky", function()
	local cands: { B.Candidate } = { { id = 1, dist = 10, mine = false }, { id = 2, dist = 8, mine = false } }
	t.eq(B.selectFull(cands, 1, { [1] = true }, 0, 6)[1], true)
	t.eq(B.selectFull(cands, 1, {}, 0, 6)[2], true)
end)

t.test("tiers", function()
	t.eq(B.tier(50, true, 120), "full")
	t.eq(B.tier(50, false, 120), "slow")
	t.eq(B.tier(121, true, 120), "skip")
end)

t.test("slow tier runs at 10 Hz", function()
	local acc, runs = 0, 0
	for _ = 1, 60 do
		local run: number
		acc, run = B.slowDue(acc, 1 / 60, B.SLOW_INTERVAL)
		if run > 0 then
			runs += 1
		end
	end
	t.ok(runs >= 9 and runs <= 10, "runs " .. runs)
end)

t.test("coin limiter allows 3 per second", function()
	local l = B.newLimiter()
	local ok = 0
	for i = 0, 9 do
		if B.allow(l, i * 0.05, 3) then
			ok += 1
		end
	end
	t.eq(ok, 3)
	t.eq(B.allow(l, 1.2, 3), true)
end)

t.test("topEarner picks the best and rotates ties", function()
	t.eq(B.topEarner({ 1, 5, 2 }, 0), 2)
	t.eq(B.topEarner({ 3, 3, 1 }, 0), 1)
	t.eq(B.topEarner({ 3, 3, 1 }, 1), 2)
	t.eq(B.topEarner({ 0, 0 }, 0), nil)
	t.eq(B.topEarner({}, 0), nil)
end)

t.test("coin share and format", function()
	t.near(B.coinShare(2, 10, 50), 10, 1e-9)
	t.eq(B.coinShare(2, 0, 50), 0)
	t.near(B.coinShare(20, 10, 50), 50, 1e-9)
	t.eq(B.formatCoins(3), "+3")
	t.eq(B.formatCoins(3.4), "+3.4")
	t.eq(B.formatCoins(250), "+250")
	t.eq(B.formatCoins(12500), "+12.5K")
	t.eq(B.formatCoins(3.2e6), "+3.2M")
end)

t.test("scheduling", function()
	local rand = seeded(1)
	t.eq(B.pickHappy(rand, true), nil)
	t.ok(B.pickHappy(rand, false) ~= nil)
	t.eq(B.nextShimmerDelay(4, rand), nil)
	t.ok((B.nextShimmerDelay(5, rand) :: number) >= 8)
	t.ok((B.nextShimmerDelay(7, rand) :: number) <= 8)
	local d = B.nextHappyDelay(rand)
	t.ok(d >= 7 and d <= 19)
	t.eq(B.isFreshArrival(1, 3), true)
	t.eq(B.isFreshArrival(5, 3), false)
	t.eq(B.isFreshArrival(-1, 3), false)
end)

return t.finish()
