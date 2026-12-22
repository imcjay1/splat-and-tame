--!strict
-- premium12: how the signs move. Pure curves only: no jumps, nothing out of bounds, every moving piece moved.
local t = require("./lib/t")
local Motion = require("../src/Client/World/Signs/SignMotion")
local Spec = require("../src/Shared/Boards/SignSpec")

local IDS = { "Meadow", "Candy", "Crystal", "Storm", "Pods", "Fuse", "Skills", "Top", "Catch" }
local TAU = 2 * math.pi
local FRAME = 1 / 60

local function copy(out: any): any
	local c = {}
	for k, p in out do
		c[k] = { p[1], p[2], p[3], p[4], p[5], p[6], p[7] }
	end
	return c
end

-- the short way round between two angles
local function turn(a: number, b: number): number
	local d = (a - b) % TAU
	return math.min(d, TAU - d)
end

t.test("every sign has a period and moves exactly the pieces that can move", function()
	for _, id in IDS do
		local s = Spec[id]
		t.ok(s ~= nil, id .. " has no spec")
		t.eq(Motion.PERIOD[id], s.period, id .. " period")
		local out = Motion.pose(id, 1.3, 0, 0, {})
		local known = {}
		for _, p in s.parts do
			known[p.name] = true
			if p.still then
				t.ok(out[p.name] == nil, id .. "." .. p.name .. " is still but is posed")
			else
				t.ok(out[p.name] ~= nil, id .. "." .. p.name .. " never moves")
			end
			if p.up then
				t.ok(known[p.up], id .. "." .. p.name .. " comes before its carrier")
			end
		end
		for name in out do
			t.ok(known[name], id .. " poses unknown " .. name)
		end
	end
end)

t.test("no jumps: a drawn piece never leaps between two frames, over the joins too, near or far", function()
	for _, id in IDS do
		for _, near in { 0, 1 } do
			local period = Motion.PERIOD[id]
			local before: any = nil
			local n = math.floor(period * 2.2 / FRAME)
			for i = 0, n do
				local at = 5000 * period + i * FRAME
				local now = copy(Motion.pose(id, at, near, 0.5, {}))
				if before then
					for name, p in now do
						local q = before[name]
						if p[7] == 1 and q[7] == 1 then
							local d = math.sqrt((p[1] - q[1]) ^ 2 + (p[2] - q[2]) ^ 2 + (p[3] - q[3]) ^ 2)
							t.ok(d < 1.5, string.format("%s.%s near %d leaps %.2f studs at %.2f s", id, name, near, d, at % period))
							-- the bolt changes fork, wings beat, nothing else may turn a third of a circle in a frame
							local r = math.max(turn(p[4], q[4]), turn(p[5], q[5]), turn(p[6], q[6]))
							t.ok(r < 0.75, string.format("%s.%s near %d turns %.2f at %.2f s", id, name, near, r, at % period))
						end
					end
				end
				before = now
			end
		end
	end
end)

t.test("pieces stay round their sign", function()
	for _, id in IDS do
		for i = 0, 240 do
			local out = Motion.pose(id, i * Motion.PERIOD[id] / 240, i % 2, (i % 3) - 1, {})
			for name, p in out do
				for k = 1, 7 do
					t.ok(p[k] == p[k], id .. "." .. name .. " is not a number")
				end
				if p[7] == 1 then
					t.ok(math.abs(p[1]) <= 32 and math.abs(p[2]) <= 24 and math.abs(p[3]) <= 12, string.format("%s.%s strays to %.1f %.1f %.1f", id, name, p[1], p[2], p[3]))
				end
			end
		end
	end
end)

t.test("Thunderhead never flashes more than three times in a second", function()
	local on, starts = {}, {}
	for i = 0, 960 do
		local at = i / 120
		local out = Motion.pose("Storm", at, 0, 0, {})
		for _, name in { "Lit", "Bolt" } do
			local lit = out[name][7] == 1
			if lit and not on[name] then
				table.insert(starts, at)
			end
			on[name] = lit
		end
	end
	for i, a in starts do
		local n = 0
		for _, b in starts do
			if b >= a and b < a + 1 then
				n += 1
			end
		end
		t.ok(n <= 3, "flash " .. i .. ": " .. n .. " in a second")
	end
end)

t.test("the cherry comes down on the letters it should", function()
	local C = Motion.CHERRY
	for i = 1, 5 do
		local out = Motion.pose("Candy", C.first + C.hop * i, 0, 0, {})
		t.near(out.Cherry[1], C.x[i + 1], 0.05, "letter " .. i)
		t.near(out.Cherry[2], C.y[i + 1], 0.05, "letter " .. i)
	end
end)

t.test("the paint is all on before the arrow presses, all off before the roller comes back", function()
	local full = Motion.pose("Catch", 5.8, 0, 0, {})
	local bare = Motion.pose("Catch", 0.5, 0, 0, {})
	for i = 1, 4 do
		t.eq(full["Dab" .. i][7], 1)
		t.near(full["Dab" .. i][2], 0, 0.05)
		t.eq(bare["Dab" .. i][7], 0)
	end
end)

t.test("gate lock: still when short, strains downward when it can be paid, never up over the price", function()
	for i = 0, 400 do
		local _, y0, _, _, _, r0 = Motion.lock("short", i * 0.05, 3)
		t.eq(y0, 0)
		t.ok(math.abs(r0) < 0.06)
		local _, y, _, _, _, _, up = Motion.lock("ready", i * 0.05, 3)
		t.ok(y + up < 0.5, "the shackle climbs " .. (y + up))
	end
	local low = 0
	for i = 0, 200 do
		local _, y = Motion.lock("ready", i * 0.02, 0)
		low = math.min(low, y)
	end
	t.ok(low < -0.6, "it pulls")
end)

t.test("gate opening: the board ends turned right over, the lock is gone", function()
	t.near(Motion.burst(0).flip, 0, 1e-6)
	t.near(Motion.burst(Motion.OPEN).flip, math.pi, 1e-6)
	t.eq(Motion.burst(Motion.OPEN).body[7], 0)
	t.eq(Motion.burst(0.2).body[7], 1)
	t.ok(math.abs(Motion.calm(3, 1)) < 0.05)
end)

t.test("small motions start and end at rest", function()
	local P = { Medal = 6, Clap = 5, Vane = 7, Nudge = 3.6, Pat = 5 }
	for name, fn in Motion.SMALL do
		t.ok(P[name] ~= nil, name .. " has no period here")
		local before = nil :: any
		for i = 0, 1200 do
			local v = { fn(i * FRAME, 0) }
			t.eq(#v, 6, name)
			if before then
				for k = 1, 6 do
					t.ok((if k <= 3 then math.abs(v[k] - before[k]) else turn(v[k], before[k])) < 0.5, name .. " jumps at " .. i * FRAME)
				end
			end
			before = v
		end
	end
end)

t.test("the paw trail is a step that runs along, a few prints at a time", function()
	local up = 0
	for along = 0, 270, 9 do
		if Motion.trail(100, along) > 0 then
			up += 1
		end
	end
	t.ok(up >= 1 and up <= 8, up .. " prints up")
	local a = Motion.trail(100, 0)
	t.near(Motion.trail(100 + 34 / Motion.TRAIL_SPEED, 34), a, 1e-6, "the same step, further on")
end)

return t.finish()
