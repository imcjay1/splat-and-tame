--!strict
-- 14 Dec movement: speed resolution (base x Speed pets x sprint, clamps), the sanity check, the sprint input rules,
-- the auto-run state machine, the Movement config and the SetSprint remote contract.
local t = require("./lib/t")
local Movement = require("../src/Shared/Config/Movement")
local Pets = require("../src/Shared/Config/Pets")
local Schema = require("../src/Shared/Config/Schema")
local Remotes = require("../src/Shared/Contracts/Remotes")
local MovementLogic = require("../src/Server/World/MovementLogic")
local SprintLogic = require("../src/Client/Movement/SprintLogic")
local AutoRunLogic = require("../src/Client/Movement/AutoRunLogic")

local cap = Pets.caps.Speed

t.test("config: base 20, sprint 1.5x, the cap covers max pets x sprint, Schema passes", function()
	t.eq(Movement.baseWalkSpeed, 20)
	t.eq(Movement.sprintMultiplier, 1.5)
	t.ok(Movement.maxWalkSpeed >= 20 * (1 + cap) * 1.5)
	local errs: { string } = {}
	Schema.validateMovement(Movement, cap, function(fmt: string, ...)
		table.insert(errs, string.format(fmt, ...))
	end)
	t.eq(#errs, 0, table.concat(errs, "; "))
	for _, change in { { "maxWalkSpeed", 30 }, { "sprintMultiplier", 0.8 }, { "baseWalkSpeed", 0 } } do
		local bad = table.clone(Movement) :: any
		bad[change[1]] = change[2]
		local n = 0
		Schema.validateMovement(bad, cap, function()
			n += 1
		end)
		t.ok(n >= 1, change[1] .. " = " .. tostring(change[2]) .. " is caught")
	end
end)

t.test("resolve: base x (1 + Speed pets) x sprint", function()
	t.eq(MovementLogic.resolve(Movement, 0, cap, false), 20)
	t.eq(MovementLogic.resolve(Movement, 0, cap, true), 30)
	t.eq(MovementLogic.resolve(Movement, 0.25, cap, false), 25)
	t.eq(MovementLogic.resolve(Movement, 0.25, cap, true), 37.5)
	t.eq(MovementLogic.resolve(Movement, cap, cap, false), 28)
	t.eq(MovementLogic.resolve(Movement, cap, cap, true), 42)
end)

t.test("resolve: clamps the buff and the result; junk buffs count as none", function()
	t.eq(MovementLogic.resolve(Movement, 5, cap, true), 42, "buff over the pet cap")
	t.eq(MovementLogic.resolve(Movement, -1, cap, false), 20, "negative buff")
	t.eq(MovementLogic.resolve(Movement, 0 / 0, cap, false), 20, "NaN")
	t.eq(MovementLogic.resolve(Movement, math.huge, cap, false), 20, "inf")
	t.eq(MovementLogic.resolve(Movement, nil, cap, false), 20)
	t.eq(MovementLogic.resolve(Movement, "fast", cap, true), 30)
	local tight = table.clone(Movement) :: any
	tight.maxWalkSpeed = 26
	tight.minWalkSpeed = 22
	t.eq(MovementLogic.resolve(tight, 0, cap, true), 26, "max clamp")
	t.eq(MovementLogic.resolve(tight, 0, cap, false), 22, "min clamp")
	t.eq(MovementLogic.resolve(Movement, 0.123, cap, false), 22.5, "rounded to 0.1")
end)

t.test("sanity: walking and sprinting pass; only a sustained over-limit run logs, then cools down", function()
	local st = MovementLogic.newSanity()
	local allowed = MovementLogic.resolve(Movement, 0, cap, true) -- 30
	local function s(dist: number, extra: any?): any
		local x = { dx = dist, dy = 0, dz = 0, dt = 1, allowed = allowed }
		for k, v in extra or {} do
			x[k] = v
		end
		return x
	end
	t.eq((MovementLogic.sanityStep(st, s(30), 0, Movement)), "Ok")
	t.eq((MovementLogic.sanityStep(st, s(30 * 1.6 + 8), 1, Movement)), "Ok", "exactly the slack")
	t.eq((MovementLogic.sanityStep(st, s(60), 2, Movement)), "Over")
	t.eq((MovementLogic.sanityStep(st, s(60), 3, Movement)), "Over")
	local v, speed = MovementLogic.sanityStep(st, s(60), 4, Movement)
	t.eq(v, "Log")
	t.eq(speed, 60)
	for i = 1, 3 do
		t.eq((MovementLogic.sanityStep(st, s(60), 4 + i, Movement)), "Over", "cooldown")
	end
	t.eq((MovementLogic.sanityStep(st, s(60), 40, Movement)), "Log", "after the cooldown")
	-- a normal sample resets the strike run
	t.eq((MovementLogic.sanityStep(st, s(60), 41, Movement)), "Over")
	t.eq((MovementLogic.sanityStep(st, s(10), 42, Movement)), "Ok")
	t.eq(st.strikes, 0)
end)

t.test("sanity: air, teleports, skips and bad data are ignored", function()
	local st = MovementLogic.newSanity()
	local base = { dx = 60, dy = 0, dz = 0, dt = 1, allowed = 30 }
	local function with(k: string, v: any): any
		local x = table.clone(base) :: any
		x[k] = v
		return x
	end
	t.eq((MovementLogic.sanityStep(st, with("dy", 10), 0, Movement)), "Skip", "rose or fell")
	t.eq((MovementLogic.sanityStep(st, with("dx", 200), 0, Movement)), "Skip", "teleport")
	t.eq((MovementLogic.sanityStep(st, with("skip", true), 0, Movement)), "Skip")
	t.eq((MovementLogic.sanityStep(st, with("dt", 0), 0, Movement)), "Skip")
	t.eq((MovementLogic.sanityStep(st, with("dx", 0 / 0), 0, Movement)), "Skip")
	t.eq(st.strikes, 0)
	-- diagonal: horizontal distance, not the sum of axes
	t.eq((MovementLogic.sanityStep(st, { dx = 30, dy = 0, dz = 30, dt = 1, allowed = 30 }, 0, Movement)), "Ok")
end)

t.test("sprint: any source sprints; gamepad latch lets go after the stick rests", function()
	t.eq(SprintLogic.wants({ keyHeld = false, toggle = false, padLatch = false }), false)
	t.eq(SprintLogic.wants({ keyHeld = true, toggle = false, padLatch = false }), true)
	t.eq(SprintLogic.wants({ keyHeld = false, toggle = true, padLatch = false }), true)
	t.eq(SprintLogic.wants({ keyHeld = false, toggle = false, padLatch = true }), true)
	local p = SprintLogic.newPad()
	SprintLogic.padClick(p)
	t.ok(p.latch)
	SprintLogic.padStep(p, true, 5, 0.4)
	t.ok(p.latch, "moving keeps it")
	SprintLogic.padStep(p, false, 0.3, 0.4)
	t.ok(p.latch, "a short rest keeps it")
	SprintLogic.padStep(p, true, 0.1, 0.4)
	SprintLogic.padStep(p, false, 0.3, 0.4)
	t.ok(p.latch, "moving again reset the rest")
	SprintLogic.padStep(p, false, 0.15, 0.4)
	t.ok(not p.latch, "rested 0.45 s")
	SprintLogic.padClick(p)
	SprintLogic.padClick(p)
	t.ok(not p.latch, "a second click turns it off")
end)

t.test("sprint: the client sends only changes, at most every interval", function()
	local s = SprintLogic.newSender()
	t.eq(SprintLogic.shouldSend(s, false, 0, 0.25), false, "server starts not sprinting")
	t.eq(SprintLogic.shouldSend(s, true, 0, 0.25), true)
	t.eq(SprintLogic.shouldSend(s, true, 0.05, 0.25), false, "no change")
	t.eq(SprintLogic.shouldSend(s, false, 0.1, 0.25), false, "too soon")
	t.eq(SprintLogic.shouldSend(s, false, 0.3, 0.25), true, "sent once the interval passed")
	-- tapping Shift as fast as possible stays inside the remote's limit (5/s, burst 10)
	local sent, flip = 0, false
	local s2 = SprintLogic.newSender()
	for i = 1, 600 do -- 10 s at 60 fps, a new state every frame
		flip = not flip
		if SprintLogic.shouldSend(s2, flip, i / 60, Movement.sendInterval) then
			sent += 1
		end
	end
	t.ok(sent <= 10 * (Remotes.SetSprint.limit :: any).perSecond, "within the rate limit: " .. sent)
end)

t.test("sprint: the camera kick shows only when running fast on the ground, and eases", function()
	t.ok(SprintLogic.showFeel(true, true, 30, 10))
	t.ok(not SprintLogic.showFeel(true, true, 2, 10), "standing still with Always sprint")
	t.ok(not SprintLogic.showFeel(true, false, 30, 10), "in the air")
	t.ok(not SprintLogic.showFeel(false, true, 30, 10))
	local v = 0
	for _ = 1, 15 do -- 0.25 s at 60 fps
		v = SprintLogic.ease(v, 6, 1 / 60, Movement.sprintFovSeconds)
	end
	t.ok(v > 5.6 and v <= 6, "about 95 % there in sprintFovSeconds: " .. v)
	t.eq(SprintLogic.ease(5.995, 6, 1 / 60, 0.25), 6, "snaps when close")
	t.eq(SprintLogic.ease(0, 6, 0.1, 0), 6)
end)

local CFG = Movement.autoRun
local function input(over: any?): any
	local i = { blocked = false, steering = false, grounded = true, speed = 20, walkSpeed = 20, dt = 1 / 60 }
	for k, v in over or {} do
		i[k] = v
	end
	return i
end

t.test("auto-run: toggle on and off; forward with the stick released, steer with it", function()
	local s = AutoRunLogic.new()
	t.eq(AutoRunLogic.step(s, input(), CFG), "None", "off by default")
	AutoRunLogic.toggle(s)
	t.eq(s.mode, "Running")
	t.eq(AutoRunLogic.step(s, input(), CFG), "Forward")
	t.eq(AutoRunLogic.step(s, input({ steering = true }), CFG), "Steer")
	t.eq(s.mode, "Running", "steering keeps it on")
	t.eq(AutoRunLogic.step(s, input(), CFG), "Forward", "released: forward again")
	AutoRunLogic.toggle(s)
	t.eq(s.mode, "Off")
	t.eq(s.reason, "Toggle")
	t.eq(AutoRunLogic.step(s, input(), CFG), "None")
end)

t.test("auto-run: a panel or centre moment pauses it, closing resumes; toggling while paused turns it off", function()
	local s = AutoRunLogic.new()
	AutoRunLogic.toggle(s)
	t.eq(AutoRunLogic.step(s, input({ blocked = true }), CFG), "None")
	t.eq(s.mode, "Paused")
	t.ok(AutoRunLogic.isOn(s), "paused still shows on")
	t.eq(AutoRunLogic.step(s, input({ blocked = true }), CFG), "None")
	t.eq(AutoRunLogic.step(s, input(), CFG), "Forward", "resumed")
	t.eq(s.mode, "Running")
	AutoRunLogic.step(s, input({ blocked = true }), CFG)
	AutoRunLogic.toggle(s)
	t.eq(s.mode, "Off")
	t.eq(AutoRunLogic.step(s, input(), CFG), "None", "does not resume once off")
end)

t.test("auto-run: blocked by a wall for over wallSeconds stops it; shorter bumps, air and steering do not", function()
	local s = AutoRunLogic.new()
	AutoRunLogic.toggle(s)
	local wall = input({ speed = 1, dt = 0.1 })
	for _ = 1, 10 do -- exactly 1.0 s
		t.eq(AutoRunLogic.step(s, wall, CFG), "Forward")
	end
	t.eq(s.mode, "Running", "1.0 s is not over 1 s")
	t.eq(AutoRunLogic.step(s, wall, CFG), "None")
	t.eq(s.mode, "Off")
	t.eq(s.reason, "Wall")

	AutoRunLogic.toggle(s)
	for _ = 1, 8 do
		AutoRunLogic.step(s, wall, CFG)
	end
	AutoRunLogic.step(s, input({ dt = 0.1 }), CFG) -- free again: the timer resets
	for _ = 1, 8 do
		AutoRunLogic.step(s, wall, CFG)
	end
	t.eq(s.mode, "Running", "two short bumps")
	for _ = 1, 30 do
		AutoRunLogic.step(s, input({ speed = 0, grounded = false, dt = 0.1 }), CFG)
	end
	t.eq(s.mode, "Running", "in the air (a jump at the wall) does not count")
	for _ = 1, 30 do
		AutoRunLogic.step(s, input({ speed = 0, steering = true, dt = 0.1 }), CFG)
	end
	t.eq(s.mode, "Running", "the player steering into a wall is their choice")
	-- the threshold is a share of the player's own WalkSpeed (sprint or pets)
	t.eq(AutoRunLogic.step(s, input({ speed = 6, walkSpeed = 30, dt = 0.1 }), CFG), "Forward")
	t.ok(s.wallTime > 0, "6 of 30 studs/s is blocked")
	t.eq(AutoRunLogic.step(s, input({ speed = 6, walkSpeed = 20, dt = 0.1 }), CFG), "Forward")
	t.eq(s.wallTime, 0, "6 of 20 is moving")
end)

t.test("auto-run: stop() on death or respawn; steering past the deadzone only", function()
	local s = AutoRunLogic.new()
	AutoRunLogic.toggle(s)
	AutoRunLogic.stop(s, "Died")
	t.eq(s.mode, "Off")
	t.eq(s.reason, "Died")
	AutoRunLogic.stop(s, "Respawn")
	t.eq(s.reason, "Died", "stopping an off state keeps the first reason")
	t.ok(not AutoRunLogic.steering(0.1, 0.05, CFG.stickDeadzone))
	t.ok(AutoRunLogic.steering(0, -1, CFG.stickDeadzone))
	t.ok(AutoRunLogic.steering(0.12, 0.12, CFG.stickDeadzone))
end)

t.test("SetSprint remote: C2S boolean, rate-limited, owned by World", function()
	local r = Remotes.SetSprint :: any
	t.ok(r ~= nil)
	t.eq(r.kind, "Event")
	t.eq(r.dir, "C2S")
	t.eq(#r.args, 1)
	t.eq(r.args[1].type, "boolean")
	t.ok(r.limit and r.limit.perSecond >= 1 / Movement.sendInterval, "the client's send rate fits the limit")
	t.eq(r.owner, "World")
end)

t.test("ring12: a bridge is a run, and the maximum still holds", function()
	t.near(MovementLogic.resolve(Movement, 0, cap, false, true), Movement.baseWalkSpeed * Movement.bridgeMultiplier, 1e-9)
	t.eq(MovementLogic.resolve(Movement, cap, cap, true, true), Movement.maxWalkSpeed)
end)

return t.finish()
