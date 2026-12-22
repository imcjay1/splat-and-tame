--!strict
-- How every pod moves (premium12 eggs). Pure: no requires, no Roblox globals. The spec comes in as an argument, so the
-- tests and the filmstrips (tools/voxel/defs/eggs/_film.py) run exactly this file.
--
--   local rig = EggLogic.rig(pod)                       buffers for one pod, made once
--   EggLogic.pose(podId, pod, rig, t, mood)             fills rig for the moment t; nothing accumulates
--
-- rig.root and rig.parts[id][copy] are { x, y, z, rx, ry, rz, w, h, lit }: shift in studs, turn in radians about the
-- part's joint, width and height scale (1 = built size), lit = glow 0..1. rig.eyes is the shared pair of eyes.
-- mood: near 0..1 (a player is close), keen 0..1 (and can pay), yaw (radians to face them), all smoothed by the caller.
--
-- Each pod's story loops every pod.period seconds and starts and ends at rest, so the loop never shows. On top of it:
-- a breath, a knock from inside when someone is near (each pod knocks in its own way), and a higher spirit when keen.

local EggLogic = {}

export type Pose = { x: number, y: number, z: number, rx: number, ry: number, rz: number, w: number, h: number, lit: number }
export type Rig = { root: Pose, eyes: Pose, parts: { [string]: { Pose } } }
export type Mood = { near: number, keen: number, yaw: number }

local TAU = math.pi * 2
local sin, cos, exp, abs, floor, max, min = math.sin, math.cos, math.exp, math.abs, math.floor, math.max, math.min

------------------------------------------------------------------------ curves
local function clamp01(v: number): number
	return if v < 0 then 0 elseif v > 1 then 1 else v
end
-- smooth 0 to 1 between a and b
local function ramp(s: number, a: number, b: number): number
	local k = clamp01((s - a) / (b - a))
	return k * k * (3 - 2 * k)
end
-- up between a and b, held, down between c and d
local function hold(s: number, a: number, b: number, c: number, d: number): number
	return ramp(s, a, b) * (1 - ramp(s, c, d))
end
-- a struck thing: starts at the moment k = 0, `hz` swings a second, dies away at `damp`
local function ring(k: number, hz: number, damp: number): number
	return if k <= 0 then 0 else exp(-damp * k) * sin(TAU * hz * k)
end
-- 0 to 1 with overshoot, from k = 0
local function spring(k: number, hz: number, damp: number): number
	return if k <= 0 then 0 else 1 - exp(-damp * k) * cos(TAU * hz * k)
end
-- a thrown thing's height between a and b, h at the top
local function arc(s: number, a: number, b: number, h: number): number
	if s <= a or s >= b then
		return 0
	end
	local k = (s - a) / (b - a)
	return 4 * h * k * (1 - k)
end
-- a fall and its bounces: 1 at the top, 0 on the ground; lands at `land` seconds, each bounce a third of the last
local function fall(k: number, land: number): number
	if k <= 0 then
		return 1
	elseif k < land then
		return 1 - (k / land) ^ 2
	end
	local t, w, h = k - land, land * 1.1, 0.3
	for _ = 1, 3 do
		if t < w then
			local u = t / w
			return 4 * h * u * (1 - u)
		end
		t -= w
		w *= 0.6
		h *= 0.3
	end
	return 0
end
-- squash that keeps its volume: a > 0 is short and wide
local function squash(o: Pose, a: number)
	local h = 1 - a
	o.h *= h
	o.w *= 1 / math.sqrt(max(0.2, h))
end
EggLogic.curves = { clamp01 = clamp01, ramp = ramp, hold = hold, ring = ring, spring = spring, arc = arc, fall = fall, squash = squash }

------------------------------------------------------------------------ rigs
local function still(): Pose
	return { x = 0, y = 0, z = 0, rx = 0, ry = 0, rz = 0, w = 1, h = 1, lit = 1 }
end
local function clear(o: Pose)
	o.x, o.y, o.z, o.rx, o.ry, o.rz, o.w, o.h, o.lit = 0, 0, 0, 0, 0, 0, 1, 1, 1
end

function EggLogic.rig(pod: any): Rig
	local parts: { [string]: { Pose } } = {}
	for _, p in pod.parts do
		local list: { Pose } = {}
		for i = 1, if p.copies then #p.copies else 1 do
			list[i] = still()
		end
		parts[p.id] = list
	end
	return { root = still(), eyes = still(), parts = parts }
end

-- Everything back to the built pose, eyes away.
function EggLogic.clear(rig: Rig)
	clear(rig.root)
	clear(rig.eyes)
	rig.eyes.lit = 0
	for _, list in rig.parts do
		for _, o in list do
			clear(o)
		end
	end
end

-- The top half swings open at the front about its back edge, and the eyes come up behind it.
local EYES_DOWN = 1.15
local function peep(rig: Rig, pod: any, open: number, blink: number)
	local up = rig.parts.Up[1]
	local a = 0.5 * open
	up.rx += a
	up.y += pod.radius * 0.8 * sin(a)
	up.z += pod.radius * 0.8 * (1 - cos(a))
	rig.eyes.y = -EYES_DOWN * (1 - clamp01(open * 1.6)) + 0.3 * open
	rig.eyes.h = max(0.12, 1 - blink)
	rig.eyes.lit = if open > 0.04 then 1 else 0 -- drawn only while they show
end
EggLogic.peep = peep
-- 1 for the moment of a blink at each time given
local function blinks(s: number, a: number, b: number): number
	return max(hold(s, a, a + 0.06, a + 0.09, a + 0.17), hold(s, b, b + 0.06, b + 0.09, b + 0.17))
end

------------------------------------------------------------------------ the stories, one a pod
-- s: seconds into the story; t: the steady clock (for things that never stop, always whole turns per period);
-- m: mood; k: seconds since the last knock; a: how hard that knock is (0 when nobody is near)
type Story = (rig: Rig, pod: any, s: number, t: number, m: Mood, k: number, a: number) -> ()
local STORY: { [string]: Story } = {}
EggLogic.STORY = STORY

-- The ladybird dashes round in three legs; the clover leans after it, late, and jumps when the egg hiccups.
function STORY.MeadowPod(rig, _pod, s, _t, _m, k, a)
	local bug, sprout, root = rig.parts.Bug[1], rig.parts.Sprout[1], rig.root
	local function run(x: number): number
		return 0.3 * ramp(x, 0.6, 1.5) + 0.35 * ramp(x, 2.1, 3) + 0.35 * ramp(x, 3.9, 4.9)
	end
	local lap = TAU * run(s)
	-- the bug's joint is on the shell at the front: carry it round the middle of the egg
	bug.ry = -lap
	bug.x, bug.z = 2.2 * sin(lap), 2.2 * (1 - cos(lap))
	local going = hold(s, 0.6, 0.7, 1.4, 1.5) + hold(s, 2.1, 2.2, 2.9, 3) + hold(s, 3.9, 4, 4.8, 4.9)
	bug.rz = 0.16 * going * sin(s * 40)
	local late = TAU * run(s - 0.35)
	local lean = 0.3 * hold(s, 0.7, 1.2, 5, 5.6)
	sprout.rx, sprout.rz = -lean * cos(late), -lean * sin(late)
	-- the hiccup: gather, jump, land
	local hic = s - 6
	squash(root, 0.09 * hold(s, 5.6, 5.95, 6, 6.08) - 0.08 * ring(hic, 1.6, 4))
	root.y += arc(s, 6.02, 6.4, 0.55)
	sprout.h *= 1 + 0.3 * ring(hic, 2.2, 3.6)
	sprout.rx += 0.25 * ring(hic - 0.1, 2.6, 3.4)
	bug.y += arc(s, 6.05, 6.62, 1.1)
	bug.z -= arc(s, 6.05, 6.62, 0.5)
	-- knock: a rock from side to side
	root.rz += a * 0.13 * ring(k, 1.9, 3.4)
	sprout.rz -= a * 0.3 * ring(k - 0.08, 1.9, 2.6)
end

-- Sails: wind back a little, go with the gust, overrun and swing home. The cap turns into the wind and creaks back.
function STORY.WindmillPod(rig, _pod, s, _t, _m, k, a)
	local sails, up, root = rig.parts.Sails[1], rig.parts.Up[1], rig.root
	local g = clamp01((s - 1.7) / 4.4)
	local go = 1 - (1 - g) ^ 2.6
	sails.rz = -0.42 * hold(s, 0.7, 1.55, 1.68, 1.95) + TAU * 3 * go + 0.2 * ring(s - 6.1, 0.8, 1.9)
	up.ry = 0.2 * hold(s, 0.9, 1.9, 4.6, 5.6) + 0.05 * ring(s - 5.6, 1.5, 2.4)
	root.rx += 0.055 * hold(s, 1.5, 2.1, 3.6, 5.4) + 0.012 * hold(s, 1.7, 2, 3.8, 4.6) * sin(s * 21)
	squash(root, -0.03 * hold(s, 1.6, 2, 3, 4.6))
	-- knock: the whole mill jumps on the spot and the sails kick
	root.y += arc(k, 0.02, 0.3, a * 0.32)
	squash(root, a * 0.08 * ring(k - 0.28, 2.4, 6))
	sails.rz += a * 0.5 * ring(k, 0.9, 2.6)
	up.rz += a * 0.05 * ring(k - 0.05, 3, 4)
end

-- The leaves rustle, the apple swings, drops, bounces off the podium, winks out, and a new one grows.
function STORY.OrchardPod(rig, _pod, s, _t, m, k, a)
	local up, apple, worm, root = rig.parts.Up[1], rig.parts.Apple[1], rig.parts.Worm[1], rig.root
	local rustle = hold(s, 1.6, 2.2, 3, 3.4)
	up.rz = 0.035 * rustle * sin(s * 23) + 0.03 * ring(s - 3.4, 1.6, 2.4)
	up.ry = 0.05 * rustle * sin(s * 17)
	squash(up, 0.03 * ring(s - 3.4, 2, 3))
	local k2 = s - 3.4
	if k2 < 0 then
		apple.rz = 0.35 * rustle * sin(s * 11)
	elseif s < 6.5 then
		apple.y = -3.1 * (1 - fall(k2, 0.46)) -- the podium's top is this far below where it hangs
		apple.x, apple.z = 0.35 * clamp01(k2 / 1.6), -0.3 * clamp01(k2 / 1.6)
		apple.rx = -2.6 * clamp01(k2 / 1.7)
		squash(apple, 0.2 * ring(k2 - 0.46, 3, 9))
	end
	local size = if s < 6.5 then (1 + 0.25 * hold(s, 5.5, 5.7, 5.7, 5.9)) * (1 - ramp(s, 5.7, 6)) else spring(s - 6.9, 1.3, 4.2)
	apple.w *= max(0.02, size)
	apple.h *= max(0.02, size)
	-- the worm pops out to look at the apple, down, then up; and stays out to look at a player
	local out = max(hold(s, 3.7, 3.95, 6.1, 6.3), hold(s, 7.4, 7.65, 8.8, 9.1), m.near * hold(s, 0.4, 0.7, 2.6, 3))
	worm.x, worm.z = -0.65 * out, -0.83 * out
	worm.y = 0.08 * sin(s * 9) * out
	worm.rx = -0.25 * hold(s, 4, 4.3, 5.3, 5.6) + 0.4 * hold(s, 7.6, 7.9, 8.5, 8.8)
	worm.rz = 0.2 * sin(s * 5) * out
	root.rz += 0.02 * ring(k2, 1.4, 2.4)
	-- knock: the crown shakes as if someone kicked the trunk
	up.rz += a * 0.09 * ring(k, 3.1, 4)
	up.y += a * 0.12 * max(0, ring(k, 2, 5))
	apple.rz += a * 0.5 * ring(k - 0.05, 2, 3)
	root.rx += a * 0.06 * ring(k, 1.6, 4)
end

-- Water always falls. The top eases off its ledge, floats, turns right round, hangs, and drops with a thump that sends
-- the islets out.
function STORY.BluffPod(rig, pod, s, t, _m, k, a)
	local up, root = rig.parts.Up[1], rig.root
	rig.parts.Falls[1].y = -((t * 2.5) % 1) -- one repeat of the strip is a stud
	local lift = ramp(s, 2, 3.4) * (1 - clamp01((s - 7.75) / 0.35) ^ 2)
	up.y = 1.15 * lift + 0.08 * hold(s, 3.2, 3.8, 7, 7.6) * sin((s - 3.2) * 3)
	up.ry = TAU * ramp(s, 3.6, 7)
	up.rx = 0.07 * hold(s, 3, 3.8, 6.6, 7.4) * sin(s * 2.1)
	up.rz = 0.03 * hold(s, 1.5, 1.7, 1.9, 2.1) * sin(s * 50) -- it works itself loose
	local thump = s - 8.1
	squash(root, 0.09 * ring(thump, 1.7, 4.4))
	rig.eyes.y = -1.15 + 1.25 * hold(s, 4, 4.5, 6.8, 7.2)
	rig.eyes.ry = 0.5 * hold(s, 4.6, 4.9, 5.4, 5.7) - 0.5 * hold(s, 5.7, 6, 6.4, 6.7)
	rig.eyes.h = max(0.12, 1 - blinks(s, 4.7, 6.05))
	rig.eyes.lit = if lift > 0.3 then 1 else 0
	local g = TAU * t / pod.period -- one lap a story
	for i, is in rig.parts.Islet do
		local out = 3.5 + 0.45 * max(0, ring(thump - 0.08, 0.7, 1.7))
		-- the copy already stands 70 degrees round; turn it about the middle of the egg
		is.ry = g
		is.x, is.z = -out * sin(g), 3.5 - out * cos(g)
		is.y = 0.35 * sin(2 * g + i * 2.6) + (if i == 1 then 0.5 else -1.2) + 0.5 * max(0, ring(thump - 0.05, 1.1, 2))
		is.rz = 0.09 * sin(3 * g + i)
	end
	-- knock: pushed up from below, the lid lifts a crack and claps
	up.y += a * 0.4 * abs(ring(k, 1.7, 4))
	up.rx += a * 0.12 * abs(ring(k, 1.7, 4))
	root.y += a * 0.07 * max(0, ring(k, 3, 6))
end

-- The petals fold in, the crown comes down on the head and is worn for a moment, then everything opens at once.
function STORY.CrownPod(rig, pod, s, t, m, k, a)
	local crown, up, root = rig.parts.Crown[1], rig.parts.Up[1], rig.root
	local g = TAU * t / pod.period
	local since = s - 7.2
	local shut = ramp(s, 2.6, 5.4) * (1 - spring(since, 0.95, 3.6))
	for i, p in rig.parts.Petal do
		-- positive leans the petal in over the egg
		p.rx = 0.27 * shut - 0.08 + 0.03 * sin(2 * g + i * 1.05) + 0.02 * hold(s, 5.6, 6, 7, 7.2) * sin(s * 44 + i)
		p.rx += m.near * 0.05 * sin(4 * g + i * 2.1) - a * 0.12 * ring(k - i * 0.03, 1.6, 3.6)
	end
	local worn = ramp(s, 4, 5.6)
	local y: number
	if since < 0 then
		y = -1.35 * worn + 0.12 * (1 - worn) * sin(3 * g)
	else
		y = -1.35 * exp(-since * 1.5) * cos(since * 3) + arc(since, 0, 1.5, 1.6) + 0.12 * ramp(s, 9.5, 11) * sin(3 * g)
	end
	crown.y = y
	crown.ry = TAU * (ramp(s, 0, 5) * 0.5 + (if since > 0 then (1 - (1 - clamp01(since / 4.2)) ^ 3) * 1.5 else 0))
	crown.rz = 0.08 * sin(2 * g) * (1 - worn) + 0.16 * ring(since - 1.4, 1.2, 1.8)
	squash(root, 0.09 * hold(s, 5.3, 6.6, 7.1, 7.25) - 0.1 * ring(since, 1.2, 3.4))
	peep(rig, pod, 0.55 * hold(s, 8.3, 8.6, 10.2, 10.6), blinks(s, 9, 9.8))
	-- knock: the pearl hops in its flower
	up.ry += a * 0.1 * ring(k, 2.2, 4)
	root.y += arc(k, 0, 0.42, a * 0.3)
	crown.y += a * 0.35 * max(0, ring(k - 0.06, 1.1, 3))
end

-- The wrapper twists tighter in three clicks, the egg is squeezed tall and thin, then it all lets go.
function STORY.CandyPod(rig, _pod, s, _t, _m, k, a)
	local l, r, root = rig.parts.WrapL[1], rig.parts.WrapR[1], rig.root
	local function click(at: number): number
		return ramp(s, at, at + 0.22) + 0.12 * ring(s - at - 0.2, 3, 8)
	end
	local wound = (click(1) + click(2) + click(3)) / 3
	local free = spring(s - 4.3, 1.15, 2.1)
	local turn = 2.3 * wound * (1 - free)
	l.rx, r.rx = turn, -turn
	local tight = wound * (1 - clamp01(free))
	squash(root, -0.1 * tight - 0.11 * ring(s - 4.3, 1.5, 3))
	root.rz += 0.012 * hold(s, 3.3, 3.8, 4.2, 4.35) * sin(s * 55)
	for _, w in { l, r } do -- the wings pinch as they wind and flare when they go
		w.w *= 1 - 0.12 * tight + 0.14 * max(0, ring(s - 4.3, 1.5, 2.6))
		w.h *= 1 - 0.3 * tight + 0.2 * max(0, ring(s - 4.3, 1.5, 2.6))
	end
	l.rz, r.rz = 0.3 * ring(s - 4.35, 2.4, 2.4), -0.3 * ring(s - 4.35, 2.4, 2.4)
	-- knock: the wrapper wings flap, the sweet tugs left and right in it
	root.x += a * 0.22 * ring(k, 2, 4.4)
	root.ry += a * 0.16 * ring(k, 2, 4.4)
	l.rz += a * 0.4 * ring(k, 2, 3)
	r.rz += a * 0.4 * ring(k, 2, 3)
end

-- Crouch, bounce, and the hat goes over in a full somersault and lands squarely on the way down.
function STORY.GumdropPod(rig, _pod, s, _t, m, k, a)
	local hat, root = rig.parts.Hat[1], rig.root
	squash(root, 0.2 * hold(s, 1.4, 1.95, 1.98, 2.1) - 0.13 * hold(s, 2.05, 2.15, 2.25, 2.45) + 0.2 * ring(s - 2.55, 1.5, 3.4))
	root.y += arc(s, 2.02, 2.55, 0.8)
	hat.y += arc(s, 2.1, 3.5, 3)
	hat.rx = -TAU * ramp(s, 2.2, 3.4)
	squash(hat, -0.12 * hold(s, 2.1, 2.3, 3.1, 3.5) + 0.32 * ring(s - 3.5, 1.7, 3.6))
	squash(root, 0.1 * ring(s - 3.55, 1.7, 3.6)) -- and the big one feels it land
	hat.rz = 0.09 * hold(s, 4.4, 4.8, 5.8, 6.4) * sin(s * 4)
	-- knock: a fat double bulge from inside
	squash(root, a * 0.1 * ring(k, 2.1, 4))
	hat.y += a * 0.5 * max(0, ring(k - 0.08, 1.6, 4)) + a * m.keen * arc(k, 0.5, 0.95, 0.5)
	hat.rz += a * 0.2 * ring(k - 0.08, 2.4, 3.4)
end

-- The bear swims a figure of eight, bumps the wall, and the wobble it starts runs through the whole jelly.
function STORY.JellyPod(rig, pod, s, t, m, k, a)
	local up, bear, root = rig.parts.Up[1], rig.parts.Bear[1], rig.root
	local g = TAU * t / pod.period
	local bump = s - 5.2
	bear.x = 0.42 * sin(g * 2 + 0.6) * (1 - 0.7 * hold(s, 4.6, 5, 5.6, 6.6))
	bear.y = 0.32 * sin(g + 1) + 0.25 + 0.15 * m.near
	bear.z = 0.22 * cos(g * 2) - 0.5 * hold(s, 4.7, 5.2, 5.24, 5.9)
	bear.ry = 0.7 * cos(g * 2 + 0.6) * (1 - hold(s, 4.4, 5, 5.8, 6.8))
	bear.rz = 0.22 * sin(g * 4)
	bear.rx = -0.35 * hold(s, 4.8, 5.2, 5.25, 5.7)
	squash(bear, 0.15 * ring(bump, 2.4, 4))
	-- two wobbles a beat apart: the foot first, the cream late
	local w = 0.03 * sin(g * 4) + 0.16 * ring(bump, 1.7, 1.6) + a * 0.15 * ring(k, 1.9, 2)
	local late = 0.03 * sin(g * 4 - 1.1) + 0.16 * ring(bump - 0.12, 1.7, 1.6) + a * 0.15 * ring(k - 0.12, 1.9, 2)
	squash(root, w * 0.6)
	up.rz = late * 0.62
	up.x = -late * 0.55
	up.rx = 0.3 * late
	root.rz += w * 0.16
end

-- Shudders harder and harder, the cap rattles, foam climbs under it, and it comes back down on to the neck.
function STORY.FizzPod(rig, pod, s, t, m, k, a)
	local cap, foam, root = rig.parts.Cap[1], rig.parts.Foam[1], rig.root
	local shake = ramp(s, 1.4, 4.5) * (1 - ramp(s, 4.5, 4.62))
	root.rz += 0.05 * shake * sin(s * 34)
	root.x += 0.05 * shake * sin(s * 41)
	squash(root, 0.05 * shake - 0.12 * ring(s - 4.6, 1.8, 4))
	cap.y = 0.12 * shake * abs(sin(s * 27))
	cap.rz = 0.16 * shake * sin(s * 31)
	local k2 = s - 4.6
	local rise = spring(k2, 0.9, 3) * (1 - ramp(s, 6.4, 7.3))
	foam.h *= max(0.02, rise)
	foam.w *= max(0.02, min(1, max(0, rise) * 1.6)) * (1 + 0.05 * sin(s * 19))
	-- the cap rides the top of the foam, then drops the last bit
	cap.y += 3.0 * max(0, rise) + arc(s, 4.62, 5.9, 0.8)
	cap.ry = TAU * 3 * (1 - (1 - clamp01(k2 / 2.6)) ^ 2)
	cap.rx = 0.22 * hold(s, 4.7, 5, 6.4, 7.2) * sin(s * 6)
	cap.rz += 0.14 * ring(s - 7.3, 2.6, 4)
	squash(root, 0.05 * ring(s - 7.3, 2, 5))
	for i, b in rig.parts.Bubble do
		-- each climbs, swells and pops; the pace of all five fits the loop
		local u = (t * 3 / pod.period + i * 0.382) % 1
		b.y = 4.6 * u
		b.x = 0.28 * sin(u * 9 + i)
		b.z = 0.9 * u - 0.1
		local size = (0.35 + 0.65 * u) * ramp(u, 0, 0.12) * (1 - ramp(u, 0.93, 1)) * (1 + 0.35 * ramp(u, 0.88, 0.95))
		b.w *= max(0.02, size)
		b.h *= max(0.02, size)
	end
	-- knock: pops against the cap
	cap.y += a * 0.45 * max(0, ring(k, 1.8, 4)) + a * m.keen * arc(k, 0.55, 0.9, 0.35)
	cap.rz += a * 0.25 * ring(k, 2.6, 4)
	root.y += a * 0.08 * max(0, ring(k, 3, 6))
end

-- The carousel turns, winds up and gallops; the top tier rises and turns against it; the cherry is thrown and caught.
function STORY.SugarloafPod(rig, pod, s, t, m, k, a)
	local canes, up, cherry, root = rig.parts.Canes[1], rig.parts.Up[1], rig.parts.Cherry[1], rig.root
	local g = TAU * t / pod.period
	canes.ry = -g - TAU * 2 * ramp(s, 4.6, 10.6) + 0.22 * hold(s, 3.7, 4.5, 4.6, 5.3)
	canes.y = 0.12 * hold(s, 5.2, 6.4, 9, 10.4) * abs(sin(7 * g))
	local lift = spring(s - 5.4, 0.7, 3) * (1 - ramp(s, 9.6, 10.6))
	up.y = 0.62 * lift
	up.ry = TAU * ramp(s, 5.6, 9.8)
	squash(up, 0.09 * ring(s - 10.6, 1.7, 3.6))
	squash(root, 0.05 * hold(s, 4.8, 5.3, 5.38, 5.55) + 0.05 * ring(s - 10.6, 1.7, 3.6))
	cherry.y = arc(s, 6.6, 7.6, 1.5) + arc(s, 7.7, 9.2, 3) + arc(s, 9.26, 9.75, 0.35)
	cherry.rx = -TAU * ramp(s, 6.7, 7.5) - TAU * 2 * ramp(s, 7.8, 9.1)
	squash(cherry, 0.2 * ring(s - 7.6, 2.4, 9) + 0.25 * ring(s - 9.2, 2.2, 5))
	for i, f in rig.parts.Flame do
		local flick = 0.14 * sin(31 * g + i * 1.9) + 0.1 * sin(47 * g + i * 0.7)
		f.h *= 1 + flick + 0.4 * hold(s, 5.4, 6, 9, 10) + 0.3 * m.keen
		f.w *= 1 - 0.4 * flick
		f.rz = 0.12 * flick - 0.3 * hold(s, 5.8, 6.4, 9, 9.8)
		f.lit = clamp01(0.8 + flick)
	end
	-- knock: each tier jumps, bottom first
	root.y += arc(k, 0, 0.26, a * 0.18)
	up.y += arc(k, 0.12, 0.48, a * 0.42)
	cherry.y += arc(k, 0.22, 0.8, a * 0.8)
	cherry.rz = a * 0.3 * ring(k - 0.2, 2, 3)
end

-- Clusters push out one after another with a bright overshoot, hum together, and draw back all at once.
local SHARDS = { "ShardC", "ShardB", "ShardA" }
function STORY.CrystalPod(rig, pod, s, _t, m, k, a)
	local root = rig.root
	for i, id in SHARDS do
		local p = rig.parts[id][1]
		local at = 1.2 + (i - 1) * 0.95
		local size = 0.6 + 0.4 * spring(s - at, 1.7, 5) * (1 - ramp(s, 7.2, 7.6)) + 0.1 * m.near * (0.5 + 0.5 * m.keen)
		p.w *= size
		p.h *= size * (1 + a * 0.12 * ring(k, 4.6, 5))
		p.rz = 0.03 * hold(s, 4.2, 4.6, 6.8, 7.2) * sin(s * 30 + i)
		root.rz += 0.05 * ring(s - at, 2.2, 5) * (if i == 2 then -1 else 1)
		root.rx += 0.04 * ring(s - at, 2.2, 5) * (if i == 1 then 1 else 0)
	end
	squash(root, 0.06 * hold(s, 0.6, 1.1, 1.15, 1.3) - 0.07 * ring(s - 7.55, 1.5, 3.4))
	peep(rig, pod, 0.5 * m.near * hold(s, 8, 8.2, 8.9, 9.1), blinks(s, 8.4, 8.6))
	-- knock: a hard, glassy tick: fast and quickly over
	root.ry += a * 0.14 * ring(k, 4.6, 6.5)
	root.y += a * 0.12 * max(0, ring(k, 2.4, 6))
end

-- Shivers in two bouts, the cap slips forward over the brow, a pause, and one shrug throws it back.
function STORY.FrostPod(rig, pod, s, t, _m, k, a)
	local cap, scarf, up, root = rig.parts.Snowcap[1], rig.parts.Scarf[1], rig.parts.Up[1], rig.root
	local cold = hold(s, 0.8, 1.2, 1.9, 2.2) + 1.2 * hold(s, 2.7, 3.2, 4, 4.4)
	root.x += 0.045 * cold * sin(s * 62)
	root.rz += 0.02 * cold * sin(s * 53)
	squash(root, 0.035 * cold)
	local slip = 0.35 * ramp(s, 1.2, 2.2) + 0.65 * ramp(s, 2.9, 4.3)
	local on = slip * (1 - spring(s - 5.35, 1.4, 4.4))
	cap.rx = -0.34 * on
	cap.z, cap.y = -0.42 * on, -0.16 * on + arc(s, 5.35, 5.8, 0.65)
	up.rx += -0.06 * hold(s, 4.7, 5.2, 5.28, 5.36) + 0.12 * max(0, ring(s - 5.35, 1.6, 4))
	root.y += arc(s, 5.33, 5.62, 0.35)
	squash(root, 0.09 * hold(s, 4.8, 5.25, 5.3, 5.36))
	scarf.rz = 0.1 * sin(TAU * 2 * t / pod.period) + 0.45 * ring(s - 5.4, 1.5, 2) + 0.12 * cold * sin(s * 25)
	scarf.rx = -0.12 * max(0, ring(s - 5.4, 1.5, 2))
	-- knock: teeth chattering, a burst of tiny quick ones
	root.x += a * 0.09 * ring(k, 8, 4.4)
	up.y += a * 0.12 * abs(ring(k, 7, 4.4))
	scarf.rz += a * 0.3 * ring(k, 2, 3)
end

-- The hoops swing on different axes, slow, fall into one plane, and the prism inside flares.
function STORY.GlassPod(rig, pod, s, t, m, k, a)
	local h1, h2, prism, root = rig.parts.HoopA[1], rig.parts.HoopB[1], rig.parts.Prism[1], rig.root
	local g = TAU * t / pod.period
	local meet = ramp(s, 4.4, 6.4) * (1 - ramp(s, 8.2, 10.2))
	-- both turn whole laps a story, so `meet` only has to bring their tilts together
	h1.ry = g
	h1.rz = 0.55 * (1 - meet) + 0.05 * ring(s - 6.5, 1.4, 1.8)
	h1.rx = 0.35 * (1 - meet) * sin(g)
	h2.ry = g + TAU / 4 * (1 - meet) + TAU * ramp(s, 6.8, 10.4)
	h2.rz = -0.62 * (1 - meet) - 0.05 * ring(s - 6.5, 1.4, 1.8)
	h2.rx = 0.4 * (1 - meet) * cos(g * 2)
	local flare = hold(s, 6.3, 6.55, 6.9, 8)
	prism.ry = -g * 2 - TAU * ramp(s, 6, 8)
	prism.y = 0.16 * sin(g * 2) + 0.25 * flare
	prism.w *= 0.86 + 0.3 * flare + 0.12 * m.keen + 0.05 * sin(g * 5)
	prism.h *= 0.9 + 0.22 * flare + 0.1 * m.keen
	prism.lit = 0.55 + 0.45 * max(flare, m.near)
	-- knock: a lantern on a hook: a slow swing about its foot, the hoops answer late
	root.rz += a * 0.17 * ring(k, 0.9, 1.9)
	h1.rx += a * 0.36 * ring(k - 0.12, 0.9, 1.8)
	h2.rx -= a * 0.36 * ring(k - 0.2, 0.9, 1.8)
	prism.x = -a * 0.16 * ring(k - 0.1, 0.9, 1.8)
end

-- The cart laps the track and brakes at the front; the face drops on its hinge, ore fills the cart, the face slams and
-- off it goes, heavier.
function STORY.QuarryPod(rig, _pod, s, _t, m, k, a)
	local cart, face, up, root = rig.parts.Cart[1], rig.parts.Face[1], rig.parts.Up[1], rig.root
	-- one lap: leaves at 7.4, is back at 4 of the next story
	local u = clamp01((if s >= 7.4 then s - 7.4 else s + 4.6) / 8.6)
	local lap = TAU * (u * u * (3 - 2 * u))
	cart.ry = -lap
	cart.x, cart.z = 2.75 * sin(lap), 2.75 * (1 - cos(lap))
	local moving = clamp01(sin(u * math.pi) * 2)
	cart.y = 0.03 * moving * abs(sin(s * TAU * 4))
	cart.rz = 0.05 * moving * sin(s * TAU * 2) + 0.14 * ring(s - 4, 1.8, 3.4) + 0.12 * hold(s, 7.2, 7.4, 7.6, 8.2)
	-- the face: trembles, falls open, bounces on its hinge, is hauled up and slams
	local drop = spring(s - 4.7, 1.1, 3.8) * (1 - ramp(s, 6.3, 7))
	face.rx = -1.3 * max(0, drop) + 0.03 * hold(s, 4.1, 4.3, 4.65, 4.7) * sin(s * 60)
	squash(cart, 0.18 * ring(s - 5.3, 2.2, 5) + 0.12 * ring(s - 5.7, 2.2, 5)) -- two lumps land in it
	up.y = 0.07 * max(0, ring(s - 7, 2.4, 6))
	root.rz += 0.03 * ring(s - 7, 2, 4)
	up.lit = 0.5 + 0.5 * max(m.near, hold(s, 4.6, 5, 6.4, 7))
	-- knock: something heavy shifts; the face jumps on its hinge
	root.rx += a * 0.07 * ring(k, 1.3, 4.2)
	root.y += a * 0.07 * max(0, ring(k, 1.3, 4.2))
	face.rx -= a * 0.35 * abs(ring(k - 0.06, 1.8, 4))
end

-- Six shards on six lazy orbits spiral in, click home one by one, the gem lights and drops into the ring, and out again.
function STORY.CrownShardPod(rig, pod, s, t, m, k, a)
	local gem, root = rig.parts.Gem[1], rig.root
	local g = TAU * t / pod.period
	local all = hold(s, 6.7, 7, 10.4, 11)
	for i, p in rig.parts.Shard do
		local at = 4 + i * 0.42
		local home = ramp(s, at, at + 0.75) * (1 - ramp(s, 10.6 + i * 0.05, 13))
		local away = 1 - home
		-- away: drift out, down and tumble; home: the built place, all six turning together
		local turn = g + 0.9 * away * sin(i * 2.4)
		p.ry = turn
		local out = 1.9 + 1.75 * away
		p.x = -out * sin(turn)
		p.z = 1.9 - out * cos(turn)
		p.y = away * (-1.6 + 1.5 * sin(i * 2.2) + 0.3 * sin(g * 2 + i * 1.7)) + 0.18 * all * sin(g * 3) + 0.25 * max(0, ring(s - at - 0.72, 2, 6))
		p.rx = 0.5 * away * sin(g + i * 1.3)
		p.rz = 0.6 * away * cos(g + i * 0.8)
		p.w *= 1 + 0.22 * max(0, ring(s - at - 0.7, 2.6, 7))
		p.y += a * 0.45 * max(0, ring(k - 0.1 - i * 0.04, 1.3, 3)) -- they jump when it knocks
	end
	gem.y = 0.2 * sin(g * 2) - 1.05 * all + arc(s, 10.7, 12, 0.9)
	gem.ry = -g * 2 - TAU * ramp(s, 6.4, 8.4)
	gem.w *= 1 + 0.16 * ring(s - 7, 1.4, 2.4)
	gem.h *= 1 + 0.22 * ring(s - 7, 1.4, 2.4)
	squash(root, 0.05 * ring(s - 7, 1.6, 4))
	peep(rig, pod, 0.5 * hold(s, 8, 8.4, 9.9, 10.3), blinks(s, 8.8, 9.5))
	-- knock: bows its head as if the crown were heavy
	root.rx -= a * 0.17 * hold(k, 0, 0.25, 0.5, 1.1)
	root.y += a * m.keen * arc(k, 0.55, 0.95, 0.3)
	gem.y += a * 0.4 * max(0, ring(k - 0.1, 1, 3))
end

-- The plates float off one after the other and tilt, hang, tremble; a flash, and all four slam home.
function STORY.StormPod(rig, pod, s, t, m, k, a)
	local low, up, root = rig.parts.Low[1], rig.parts.Up[1], rig.root
	local clap = s - 5.2
	local g = TAU * t / pod.period
	local shut = if clap < 0 then 1 else (1 - clamp01(clap / 0.12)) ^ 2
	for i, p in rig.parts.Plate do
		local out = ramp(s, 0.7 + i * 0.28, 2.3 + i * 0.28) * shut
		p.z = -0.95 * out - 0.16 * max(0, ring(clap - 0.1, 2.2, 4)) - a * 0.3 * abs(ring(k - i * 0.05, 2, 4)) - 0.1 * m.keen
		p.y = out * (0.35 * sin(i * 2.3) + 0.14 * sin(g * 2 + i * 1.6))
		p.rx = 0.22 * out * cos(g * 2 + i) - a * 0.18 * abs(ring(k - i * 0.05, 2, 4))
		p.rz = 0.2 * out * sin(g + i * 2) + 0.05 * hold(s, 4.6, 4.9, 5.1, 5.2) * sin(s * 60 + i)
	end
	-- the light under them: a steady murmur, flickers before the clap, full on it
	local flash = if clap >= 0 then exp(-clap * 4) else 0
	local bright = 0.45 + 0.12 * sin(g * 5) + 0.35 * hold(s, 4.4, 5, 5.2, 5.3) * max(0, sin(s * 47)) + 0.55 * flash + 0.3 * m.near
	low.lit, up.lit = clamp01(bright), clamp01(bright)
	squash(root, 0.1 * ring(clap - 0.08, 2.2, 4.6))
	root.y += arc(clap, 0.08, 0.36, 0.3)
	peep(rig, pod, 0.45 * hold(s, 6.2, 6.4, 7.2, 7.4), blinks(s, 6.7, 6.95))
end

-- The cloud prowls round, stops dead over the front, and the egg ducks under its hat until it gives up. Its rain never
-- stops. The hat blows up on the gust and drops back.
function STORY.SquallPod(rig, pod, s, t, m, k, a)
	local cloud, rain, hat, root = rig.parts.Cloud[1], rig.parts.Rain[1], rig.parts.Hat[1], rig.root
	local g = TAU * t / pod.period
	local lap = TAU * (0.5 + 0.5 * ramp(s, 0.2, 3.8) + 0.5 * ramp(s, 6.4, 10)) -- starts behind, waits at the front
	local close = hold(s, 3.6, 4.2, 5.6, 6.4)
	local out = 3.2 - 0.9 * close - 0.2 * m.near
	for _, p in { cloud, rain } do
		p.x, p.z = -out * sin(lap), 3.2 - out * cos(lap)
		p.ry = lap
	end
	local stamping = hold(s, 4.2, 4.3, 5.3, 5.5)
	cloud.y = 0.25 * sin(2 * g) + 0.25 * close + 0.3 * abs(sin((s - 4.2) * 7)) * stamping
	squash(cloud, 0.12 * stamping * sin((s - 4.2) * 14))
	cloud.rz = 0.1 * sin(3 * g)
	rain.y = -((t * 3) % 1) -- one repeat of the drops is a stud
	-- the egg: watches it come, ducks, comes back up
	local duck = hold(s, 4, 4.35, 5.5, 5.75)
	squash(root, 0.17 * duck - 0.08 * ring(s - 5.7, 1.6, 4) + 0.012 * duck * sin(s * 40))
	root.rx += 0.09 * hold(s, 2.6, 3.4, 3.9, 4.1)
	hat.y = -0.12 * duck + arc(s, 5.6, 6.7, 1.5)
	hat.ry = TAU * ramp(s, 5.65, 6.65)
	hat.rx = -0.16 * duck + 0.3 * hold(s, 5.7, 6, 6.3, 6.7)
	hat.rz = 0.1 * ring(s - 6.7, 2, 4)
	-- knock: flips the brim up to look at you
	hat.rx += a * 0.3 * hold(k, 0, 0.2, 0.9, 1.3)
	hat.y += a * 0.25 * hold(k, 0, 0.2, 0.9, 1.3)
	root.rz += a * 0.08 * ring(k, 2.4, 4)
end

-- One heavy blow a story: a slow climb, a wait, the strike, two small bounces; the egg rings and its seam glows.
function STORY.AnvilPod(rig, pod, s, _t, m, k, a)
	local hammer, heat, up, root = rig.parts.Hammer[1], rig.parts.Heat[1], rig.parts.Up[1], rig.root
	local lift: number
	if s < 3.35 then
		lift = ramp(s, 0.5, 2.5) + 0.07 * hold(s, 2.5, 2.9, 3.2, 3.35)
	elseif s < 3.62 then
		lift = 1 - ((s - 3.35) / 0.27) ^ 2.4
	else
		lift = 0
	end
	local hit = s - 3.62
	local bounce = arc(hit, 0, 0.42, 0.2) + arc(hit, 0.42, 0.68, 0.07)
	-- the joint is at the far end of the handle: a turn about the front axis raises the head
	hammer.rz = 1.15 * lift + bounce + 0.012 * hold(s, 2.6, 2.8, 3.3, 3.35) * sin(s * 50)
	hammer.y = 0.25 * lift - 0.14 * max(0, ring(hit, 1.9, 5))
	squash(root, 0.12 * ring(hit, 1.9, 5))
	root.rz += 0.028 * ring(hit, 9, 2.6) -- the ringing: fast, small, long
	root.x += 0.03 * ring(hit, 8, 2.6)
	up.y = 0.06 * max(0, ring(hit, 3, 5))
	local hot = if hit >= 0 then exp(-hit * 1.1) else 0
	heat.lit = clamp01(0.3 + 0.7 * hot * (1 - ramp(s, 5, 6)) + 0.15 * m.near + 0.25 * m.keen)
	heat.w *= 1 + 0.025 * max(0, ring(hit, 1.9, 4))
	peep(rig, pod, 0.4 * m.near * hold(s, 0.9, 1.2, 2.6, 2.9), blinks(s, 1.6, 2.2))
	-- knock: a dull clank from inside, straight up
	root.y += arc(k, 0, 0.24, a * 0.2)
	root.rz += a * 0.03 * ring(k - 0.22, 9, 4)
end

-- Asleep, a deep breath, wing beats, up; one slow turn while the halo tips after it; down into the bed, which gives.
function STORY.NimbusPod(rig, pod, s, t, m, k, a)
	local halo, bed, wl, wr, root = rig.parts.Halo[1], rig.parts.Bed[1], rig.parts.WingL[1], rig.parts.WingR[1], rig.root
	local g = TAU * t / pod.period
	local beats = hold(s, 2.4, 2.7, 8.2, 9)
	local flap = beats * sin((s - 2.4) * 9)
	local up = ramp(s, 2.7, 5) * (1 - ramp(s, 7.6, 9.4))
	root.y += 1.5 * up - 0.1 * beats * cos((s - 2.4) * 9)
	squash(root, 0.06 * hold(s, 1.4, 2.2, 2.4, 2.7) + 0.09 * ring(s - 9.35, 1.1, 2.6) + 0.02 * sin(g * 4))
	root.ry += TAU * ramp(s, 5, 7.8)
	root.rz += 0.05 * up * sin(g * 3)
	local wing = 0.05 + 0.3 * beats + 0.75 * flap
	wr.rz, wl.rz = wing, -wing
	local late = ramp(s, 2.95, 5.3) * (1 - ramp(s, 7.9, 9.8))
	halo.y = 1.5 * late + 0.12 * sin(g * 2)
	halo.ry = g
	halo.rx = 0.14 * sin(g * 2) + 0.2 * hold(s, 5, 5.8, 7.2, 8)
	halo.rz = 0.14 * cos(g * 2) + 0.12 * ring(s - 9.6, 1.2, 2.4)
	halo.lit = 0.7 + 0.3 * max(up, m.near)
	squash(bed, 0.2 * max(0, ring(s - 9.35, 0.9, 2.4)) - 0.12 * up + 0.03 * sin(g * 4))
	for i, p in rig.parts.Puff do
		local th = if i == 2 then -g else g
		local out = 3.5 + 0.3 * up
		p.ry = th
		p.x, p.z = -out * sin(th), 3.5 - out * cos(th)
		p.y = -2 + i * 1.05 + 0.3 * sin(g * 2 + i * 2) + 0.6 * up
		squash(p, 0.1 * sin(g * 3 + i))
	end
	peep(rig, pod, 0.4 * hold(s, 10.1, 10.3, 11, 11.3), blinks(s, 10.5, 10.75))
	-- knock: a sleepy roll over
	root.rz += a * 0.16 * ring(k, 0.8, 2)
	wr.rz += a * 0.5 * ring(k, 2.4, 3)
	wl.rz -= a * 0.5 * ring(k, 2.4, 3)
end

-- A roll runs round the six drums, slow to fast (24 strokes), a breath of silence, then everything at once.
local ROLL: { number } = {}
do
	local at, gap = 1.6, 0.46
	for i = 1, 24 do
		ROLL[i] = at
		at += gap
		gap = max(0.11, gap * 0.9)
	end
end
local BOOM = 7.6
EggLogic.ROLL, EggLogic.BOOM = ROLL, BOOM
function STORY.ThunderPod(rig, pod, s, t, m, k, a)
	local hoop, low, up, root = rig.parts.Hoop[1], rig.parts.Low[1], rig.parts.Up[1], rig.root
	local since = s - BOOM
	-- on to the next drum, so every roll starts from another one
	local th = TAU / 6 * (ramp(s, 9, 11.6) + floor(t / pod.period))
	hoop.rz = th + 0.04 * ring(since, 2, 2.6)
	hoop.z = 0.14 * max(0, ring(since, 1.7, 3))
	for i, d in rig.parts.Drum do
		local struck = 0
		for n = i, 24, 6 do
			if s >= ROLL[n] then
				struck = max(struck, clamp01((s - ROLL[n]) / 0.05) * exp(-(s - ROLL[n]) * 9))
			end
		end
		local boom = if since >= 0 then clamp01(since / 0.05) * exp(-since * 3.4) * cos(since * 15) else 0
		-- ride the hoop: turn about its middle (3.4 below the drum's joint), then the stroke itself
		d.rz = th
		d.x, d.y = -3.4 * sin(th), 3.4 * (cos(th) - 1)
		d.z = 0.5 * struck + 0.8 * boom + a * 0.35 * abs(ring(k - i * 0.05, 2.4, 5))
		local size = 1 + 0.16 * struck + 0.22 * max(0, boom)
		d.w *= size
		d.h *= size
	end
	local flash = if since >= 0 then exp(-since * 2.6) * (1 - 0.8 * hold(since, 0.1, 0.13, 0.18, 0.21)) else 0
	for i, b in rig.parts.Bolt do
		local on = clamp01(flash * 1.2 + a * m.keen * 0.5 * hold(k, 0, 0.04, 0.12, 0.3))
		local size = max(0.02, min(1, on * 3))
		b.w *= size
		b.h *= size * (0.7 + 0.4 * on)
		b.y = -0.5 * (1 - on) + 0.3 * sin(i * 2)
		b.lit = on
	end
	low.lit = clamp01(0.35 + 0.65 * max(flash, m.near * 0.7) + 0.25 * hold(s, 1.6, 4, 6.4, 6.6) * abs(sin(s * 12)))
	-- the egg nods to the beat, holds its breath, and jumps
	local roll = hold(s, 1.6, 3.5, 6, 6.4)
	root.rz += 0.045 * roll * sin((s - 1.6) * 8)
	squash(root, 0.05 * roll * abs(sin((s - 1.6) * 8)) + 0.12 * hold(s, 6.7, 7.4, 7.5, 7.62) - 0.12 * ring(since, 1.5, 3.6))
	root.y += arc(since, 0, 0.55, 0.9)
	peep(rig, pod, 0.55 * hold(s, 8.8, 9.1, 10.6, 11), blinks(s, 9.5, 10.2))
	-- knock: a stamp
	root.y += arc(k, 0, 0.3, a * 0.35)
	squash(root, a * 0.1 * ring(k - 0.3, 2, 5))
	up.ry += a * 0.06 * ring(k - 0.3, 5, 5)
end

-- Eighth turns with a click: three to spoil the rainbow, a long look at the mess, three to solve it.
function STORY.PrismPod(rig, pod, s, t, m, k, a)
	local low, mid, up, star, root = rig.parts.Low[1], rig.parts.Mid[1], rig.parts.Up[1], rig.parts.Star[1], rig.root
	local function click(at: number): number -- a little back first, over, and home
		return -0.12 * hold(s, at - 0.22, at - 0.04, at, at + 0.08) + spring(s - at, 1.9, 7)
	end
	local e = TAU / 8
	up.ry = e * (2 * click(1.4) - click(5.6) - click(7.4))
	mid.ry = e * (3 * click(6.5) - 3 * click(2.3))
	low.ry = e * (click(3.2) - click(8.3)) -- the last click solves it
	local solved = s - 8.3
	root.rz += 0.09 * hold(s, 3.9, 4.3, 4.5, 4.8) - 0.09 * hold(s, 4.6, 4.9, 5, 5.3) -- tilts its head at it, both ways
	squash(root, 0.05 * ring(solved, 1.7, 3.6))
	root.y += arc(solved, 0.05, 0.5, 0.45)
	local g = TAU * t / pod.period
	star.y = 0.16 * sin(g * 2) + arc(solved, 0, 1.3, 0.9)
	star.ry = g + TAU * 2 * (1 - (1 - clamp01(solved / 2.8)) ^ 3)
	star.rz = 0.12 * sin(g * 3)
	local flare = max(0, ring(solved, 0.55, 1.6))
	star.w *= 1 + 0.45 * flare + 0.1 * m.keen
	star.h *= 1 + 0.45 * flare + 0.1 * m.keen
	star.lit = clamp01(0.7 + 0.3 * m.near + flare)
	local out = 3.5 + 0.35 * flare
	for i, p in rig.parts.Mote do
		p.ry = -g
		p.x, p.z = out * sin(g), 3.5 - out * cos(g)
		p.y = 0.8 * sin(g * 2 + i * 2.09) + 0.7 * flare
		p.rz = 0.4 * sin(g * 2 + i)
	end
	-- knock: a quick twist left, right, home
	up.ry += a * 0.3 * ring(k, 1.8, 4)
	mid.ry -= a * 0.22 * ring(k - 0.05, 1.8, 4)
	star.y += a * 0.4 * max(0, ring(k, 1.4, 3.4))
end

-- The brush floats over, dabs one corner of the frame, then the other, stands back to look, and flinches: something has
-- leaned on the canvas from behind. The frame slips crooked and is nudged straight with the brush's end.
function STORY.MasterpiecePod(rig, pod, s, t, m, k, a)
	local body, frame, cl, cr, brush, root = rig.parts.Body[1], rig.parts.Frame[1], rig.parts.Canvas_L[1], rig.parts.Canvas_R[1], rig.parts.Brush[1], rig.root
	local g = TAU * t / pod.period
	local first = hold(s, 0.6, 1.3, 3, 3.6)
	local second = hold(s, 3.2, 4, 5.6, 6.1)
	local dab = first * 0.28 * abs(sin((s - 1.3) * 7.5)) + second * 0.28 * abs(sin((s - 4) * 7.5))
	local start = ring(s - 6.6, 1.8, 2.8)
	local nudge = hold(s, 7.9, 8.4, 8.5, 9.2)
	brush.x = -0.9 * first - 6.2 * second - 1.5 * hold(s, 7.4, 8.2, 8.8, 9.8) + 0.12 * sin(3 * g)
	brush.y = 0.7 * first + 0.5 * second + 0.18 * sin(2 * g) + 0.7 * max(0, start) - 1.2 * nudge
	brush.z = 0.55 * (first + second) + dab * 0.5 - 0.7 * max(0, start) + 0.4 * nudge
	brush.rz = 0.35 * first - 0.4 * second + 0.1 * sin(g) + 0.5 * start + 1.2 * nudge
	brush.rz += a * 0.55 * ring(k - 0.05, 2, 2.2) -- it waves
	brush.rx = -0.35 * dab + 0.12 * sin(2 * g + 1)
	-- the canvas: a slow swell all the time, and one real push. The halves bow out at their meeting edge
	local push = 0.05 + 0.03 * sin(3 * g) + 0.3 * hold(s, 6.4, 6.75, 7, 7.7) + a * 0.26 * max(0, ring(k, 1.6, 3.4)) + 0.06 * m.keen
	cl.ry, cr.ry = push, -push
	-- the frame slips, hangs, and is put straight with one tap too many
	local crooked = ramp(s, 6.6, 6.85) * (1 - spring(s - 8.4, 1.5, 4.5))
	frame.rz = 0.1 * crooked + a * 0.05 * ring(k, 2.2, 4)
	squash(body, 0.02 * sin(2 * g) + 0.05 * ring(s - 6.6, 1.8, 4))
	root.y += arc(k, 0.02, 0.34, a * m.keen * 0.3)
end

-- A pod with no story of its own (a new premium egg before it gets one): breathes, hops, peeps out, and any other part
-- sways gently at its joint.
function EggLogic.plain(rig: Rig, pod: any, s: number, t: number, _m: Mood, k: number, a: number)
	local root, p = rig.root, pod.period
	squash(root, 0.09 * hold(s, p * 0.2, p * 0.25, p * 0.26, p * 0.28) + 0.09 * ring(s - p * 0.32, 1.7, 4))
	root.y += arc(s, p * 0.27, p * 0.32, 0.4)
	if pod.eyes and rig.parts.Up then
		peep(rig, pod, 0.55 * hold(s, p * 0.55, p * 0.58, p * 0.76, p * 0.8), blinks(s, p * 0.63, p * 0.7))
	end
	for id, list in rig.parts do
		if id ~= "Low" and id ~= "Up" and id ~= "Body" then
			for i, o in list do
				o.y += 0.12 * sin(TAU * 2 * t / p + i)
				o.rz += 0.08 * sin(TAU * t / p + i * 2)
			end
		end
	end
	root.rz += a * 0.12 * ring(k, 2, 3.6)
end

------------------------------------------------------------------------ the whole pose
function EggLogic.knockPower(m: Mood): number
	return clamp01(m.near) * (0.5 + 0.5 * clamp01(m.keen))
end

function EggLogic.pose(id: string, pod: any, rig: Rig, t: number, m: Mood)
	EggLogic.clear(rig)
	-- breath: twice a story, so it always closes with it
	squash(rig.root, 0.012 * sin(TAU * 2 * t / pod.period))
	local story = STORY[id] or EggLogic.plain
	story(rig, pod, t % pod.period, t, m, t % pod.knock, EggLogic.knockPower(m))
end

-- The pose far-off pods and Reduce motion show: the story's most finished moment (pod.rest seconds in, default its start).
local STILL: Mood = { near = 0, keen = 0, yaw = 0 }
function EggLogic.still(id: string, pod: any, rig: Rig)
	EggLogic.pose(id, pod, rig, pod.rest or 0, STILL)
	rig.eyes.lit = 0
end

------------------------------------------------------------------------ noticing a player
-- near: 0 beyond FAR, 1 inside CLOSE. The runtime eases towards these, so nothing snaps.
EggLogic.FAR, EggLogic.CLOSE = 34, 17
function EggLogic.nearness(distance: number): number
	return 1 - ramp(distance, EggLogic.CLOSE, EggLogic.FAR)
end
-- Eases v towards goal; frame-rate independent, never overshoots.
function EggLogic.ease(v: number, goal: number, dt: number, rate: number): number
	return goal + (v - goal) * exp(-rate * max(0, dt))
end
-- The same for an angle, the short way round.
function EggLogic.easeAngle(v: number, goal: number, dt: number, rate: number): number
	local d = (goal - v + math.pi) % TAU - math.pi
	return v + d * (1 - exp(-rate * max(0, dt)))
end
-- How far an egg turns to face someone at (dx, dz) in its own space (front is -Z).
function EggLogic.facing(dx: number, dz: number): number
	return math.atan2(-dx, -dz)
end
-- Has the story's big moment passed between two steps? (the runtime's few sparks)
function EggLogic.crossed(pod: any, t0: number, t1: number): boolean
	local b = pod.beat
	if not b or t1 <= t0 or t1 - t0 > 0.5 then
		return false
	end
	local p = pod.period
	return floor((t1 - b.at) / p) > floor((t0 - b.at) / p)
end

return EggLogic
