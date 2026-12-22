--!strict
-- premium12 eggs: every pod's idle story. The loop never shows, nothing snaps or leaves its room, nothing is NaN, a near
-- player gets a livelier egg, a player who can pay a livelier one still, and no two pods move alike.
local t = require("./lib/t")
local Spec = require("../src/Client/World/Eggs/EggSpec") :: any
local Logic = require("../src/Client/World/Eggs/EggLogic") :: any

local STEP = 1 / 60
-- strips that run for ever and start again one repeat on, by design (the pattern repeats, so nobody sees it)
local RUNS = { Falls = true, Rain = true, Bubble = true }
local FLASH = { Bolt = true } -- lightning is allowed to be sudden
local FIELDS = { "x", "y", "z", "rx", "ry", "rz", "w", "h" }
local CALM = { near = 0, keen = 0, yaw = 0 }

local function ids(): { string }
	local out: { string } = {}
	for id in Spec.PODS do
		table.insert(out, id)
	end
	table.sort(out)
	return out
end

local function snap(pod: any, rig: any): { number }
	local out: { number } = {}
	local function add(o: any)
		-- a part shrunk to nothing may move house: nobody sees it go
		local gone = o.w < 0.05 or o.h < 0.05
		for _, f in FIELDS do
			table.insert(out, if gone and f ~= "w" and f ~= "h" then 0 else o[f])
		end
	end
	add(rig.root)
	for _, p in pod.parts do
		if not RUNS[p.id] and not FLASH[p.id] then
			for _, o in rig.parts[p.id] do
				add(o)
			end
		end
	end
	return out
end

-- whole turns are no change at all
local function gap(a: number, b: number, field: string): number
	local d = math.abs(a - b)
	if string.sub(field, 1, 1) == "r" then
		d = d % (2 * math.pi)
		d = math.min(d, 2 * math.pi - d)
	end
	return d
end

t.test("the loop never shows: the end of a story runs into its start", function()
	for _, id in ids() do
		local pod = Spec.PODS[id]
		local rig = Logic.rig(pod)
		for round = 1, 3 do
			local at = pod.period * round
			Logic.pose(id, pod, rig, at - 0.0005, CALM)
			local a = snap(pod, rig)
			Logic.pose(id, pod, rig, at + 0.0005, CALM)
			local b = snap(pod, rig)
			for i, v in a do
				local f = FIELDS[(i - 1) % #FIELDS + 1]
				t.ok(gap(v, b[i], f) < 0.02, string.format("%s jumps at the loop: value %d (%s) %.3f to %.3f", id, i, f, v, b[i]))
			end
		end
	end
end)

t.test("nothing snaps, nothing is NaN, every part stays in its room", function()
	for _, id in ids() do
		local pod = Spec.PODS[id]
		local rig = Logic.rig(pod)
		local last: { number }? = nil
		for n = 0, math.floor(pod.period * 2 / STEP) do
			local at = n * STEP
			Logic.pose(id, pod, rig, at, CALM)
			local now = snap(pod, rig)
			for i, v in now do
				t.ok(v == v and math.abs(v) < 1e4, id .. " has a bad number")
				local f = FIELDS[(i - 1) % #FIELDS + 1]
				if last then
					local d = gap(v, last[i], f)
					-- a hammer blow and a clap are fast, but never a cut: under half a stud or 30 degrees a frame
					local most = if f == "x" or f == "y" or f == "z" then 0.5 elseif f == "w" or f == "h" then 0.35 else 0.55
					local hidden = (now[i - (i - 1) % 8 + 6] < 0.09) or (last[i - (i - 1) % 8 + 6] < 0.09)
					t.ok(d < most or hidden, string.format("%s cuts at %.2f s: value %d (%s) by %.2f", id, at % pod.period, i, f, d))
				end
				if f == "y" then
					t.ok(v > -7 and v < 6, string.format("%s: a part is %.1f studs from home", id, v))
				elseif f == "w" or f == "h" then
					t.ok(v > 0 and v < 2, string.format("%s: scale %.2f at %.2f", id, v, at))
				end
			end
			t.ok(rig.root.w > 0.8 and rig.root.w < 1.25 and rig.root.h > 0.7 and rig.root.h < 1.25, id .. ": the egg is squashed out of shape")
			last = now
		end
	end
end)

-- how much a pod moves over a stretch of time
local function energy(id: string, m: any): number
	local pod = Spec.PODS[id]
	local rig = Logic.rig(pod)
	local sum = 0
	local last: { number }? = nil
	for n = 0, 60 * 24 do
		Logic.pose(id, pod, rig, n * STEP, m)
		local r = rig.root
		local now = { r.x, r.y, r.z, r.rx, r.ry, r.rz, r.w, r.h }
		for _, p in pod.parts do
			for _, o in if RUNS[p.id] then {} else rig.parts[p.id] do
				table.insert(now, o.y)
				table.insert(now, o.rx)
				table.insert(now, o.rz)
				table.insert(now, o.h)
				table.insert(now, o.lit)
			end
		end
		if last then
			for i, v in now do
				sum += math.abs(v - last[i])
			end
		end
		last = now
	end
	return sum
end

t.test("a near player wakes the egg, and one who can pay makes it keener", function()
	for _, id in ids() do
		local calm = energy(id, CALM)
		local near = energy(id, { near = 1, keen = 0, yaw = 0 })
		local keen = energy(id, { near = 1, keen = 1, yaw = 0 })
		t.ok(near > calm * 1.02, string.format("%s does not notice anyone (%.1f, %.1f)", id, calm, near))
		t.ok(keen > near, string.format("%s is not keener for a buyer (%.1f, %.1f)", id, near, keen))
	end
end)

t.test("every pod has a story of its own, at least three layers deep, and no two alike", function()
	local seen: { [any]: string } = {}
	local clocks: { [string]: string } = {}
	for _, id in ids() do
		local pod = Spec.PODS[id]
		local story = Logic.STORY[id]
		t.ok(story ~= nil, id .. " has no story")
		t.ok(seen[story] == nil, id .. " shares its story with " .. tostring(seen[story]))
		seen[story] = id
		local clock = pod.period .. "/" .. pod.knock
		t.ok(clocks[clock] == nil, id .. " keeps the same time as " .. tostring(clocks[clock]))
		clocks[clock] = id
		t.ok(pod.period >= 4 and pod.period <= 14, id .. ": 4 to 14 seconds")
		-- layers: how many different things move at all
		local rig = Logic.rig(pod)
		local moved: { [string]: boolean } = {}
		local n = 0
		local base: { [string]: number } = {}
		for k = 0, 400 do
			Logic.pose(id, pod, rig, k * pod.period / 400, { near = 1, keen = 1, yaw = 0 })
			local function look(name: string, o: any)
				for _, f in FIELDS do
					local key = name .. f
					if k == 0 then
						base[key] = o[f]
					elseif not moved[key] and math.abs(o[f] - base[key]) > 0.02 then
						moved[key] = true
						n += 1
					end
				end
			end
			look("root", rig.root)
			for _, p in pod.parts do
				look(p.id, rig.parts[p.id][1])
			end
		end
		t.ok(n >= 6, id .. " moves in only " .. n .. " ways")
	end
end)

t.test("the still pose (far away, Reduce motion) is a finished picture", function()
	for _, id in ids() do
		local pod = Spec.PODS[id]
		local rig = Logic.rig(pod)
		Logic.still(id, pod, rig)
		t.ok(math.abs(rig.root.y) < 0.2 and math.abs(rig.root.rz) < 0.05, id .. " stands straight")
		if rig.parts.Up then
			t.ok(rig.eyes.lit == 0, id .. ": eyes away")
		end
	end
end)

t.test("a pod with no story still lives: the shared one works for any parts list", function()
	local pod = { period = 9, knock = 3, radius = 2, seam = 2.5, eyes = { 2.5, -1 }, parts = { { id = "Low", joint = { 0, 0, 0 } }, { id = "Up", joint = { 0, 2.5, 0 } }, { id = "Wand", joint = { 0, 5, 0 }, copies = { {}, {} } } } }
	local rig = Logic.rig(pod)
	local moved = false
	for n = 0, 540 do
		Logic.pose("SomeNewPod", pod, rig, n / 60, { near = 1, keen = 1, yaw = 0 })
		t.ok(rig.root.y == rig.root.y)
		moved = moved or rig.root.y > 0.2
	end
	t.ok(moved, "it hops")
	t.eq(#rig.parts.Wand, 2)
end)

t.test("noticing: near is 0 far off and 1 close by; turning takes the short way; the beat fires once", function()
	t.eq(Logic.nearness(200), 0)
	t.eq(Logic.nearness(5), 1)
	t.near(Logic.facing(0, -10), 0, 1e-9, "someone in front")
	t.near(math.abs(Logic.facing(0, 10)), math.pi, 1e-9, "someone behind")
	t.near(Logic.facing(-10, 0), math.pi / 2, 1e-9, "a quarter turn towards -X")
	local v = Logic.easeAngle(3, -3, 0.1, 5)
	t.ok(v > 3, "over the back, not all the way round")
	t.ok(math.abs(Logic.ease(0, 1, 10, 5) - 1) < 1e-6 and Logic.ease(0, 1, 0, 5) == 0)
	local pod = Spec.PODS.AnvilPod
	local fired = 0
	for n = 1, 60 * 12 do
		if Logic.crossed(pod, (n - 1) / 60, n / 60) then
			fired += 1
		end
	end
	t.eq(fired, 2, "two stories, two sparks")
	t.ok(not Logic.crossed(pod, 0, 86399), "no burst when the day turns over")
end)

return t.finish()
