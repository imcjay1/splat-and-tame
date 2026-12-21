--!strict
-- What the revealed animal does, as pure maths: where it is in its own planted space, how it is turned and squashed, and
-- which of its clips plays, at time t of a CinematicTimeline plan. No requires and no Roblox types, so Lune tests it.
--
-- Space: x to the animal's right, y up from the floor, f forward (the way it faces, roughly the camera), in studs.
-- yaw is positive to its left, pitch positive nose up, roll positive to its left; radians.
--
-- Three bodies: Walk trots in, crouches, leaps, runs a lap; Fly swoops in, dips, climbs, loops the loop; Hover floats in
-- on a curl, sinks, rises, draws a figure of eight. A pet with its own Reveal clip performs by itself: this only brings
-- it in and out. Everything starts and ends at rest in the middle, so beats always join.

local CinematicPerform = {}

export type Params = {
	move: string, -- "Walk" | "Fly" | "Hover"
	rank: number,
	stage: boolean,
	beats: any, -- CinematicTimeline.Beats
	total: number,
	w: number, -- body width and height, studs
	h: number,
	room: number, -- studs it may wander from the middle (0 = stay put)
	side: number, -- 1 or -1: which way it comes in
	own: boolean, -- has its own Reveal clip
	burst: number?, -- seconds into that clip where it opens, and where its hero pose is
	clipEnd: number?,
	reduced: boolean,
	stays: boolean?, -- something else follows on this animal: no leap away
}
export type Pose = {
	x: number, y: number, f: number,
	yaw: number, pitch: number, roll: number,
	tall: number, -- vertical stretch (1 = rest)
	scale: number, -- whole body, 0 = gone
	glance: number, -- 0..1 the head turns to the camera
}

local PI = math.pi
local TAU = PI * 2

local function seg(t: number, a: number, b: number): number
	if b <= a then
		return if t >= b then 1 else 0
	end
	return math.clamp((t - a) / (b - a), 0, 1)
end
local function smooth(x: number): number
	return x * x * (3 - 2 * x)
end
local function lerp(a: number, b: number, k: number): number
	return a + (b - a) * k
end
local function outBack(x: number): number
	return 1 + 2.70158 * (x - 1) ^ 3 + 1.70158 * (x - 1) ^ 2
end
-- A landing: squashed at once, springing back over 0.35 s.
local function land(dt: number, amount: number): number
	if dt < 0 or dt > 0.35 then
		return 0
	end
	return -amount * math.cos(dt * 22) * (1 - dt / 0.35) ^ 2
end

-- How high a flyer or floater hangs above its spot at rest.
function CinematicPerform.altitude(move: string, h: number): number
	if move == "Fly" then
		return math.clamp(h * 0.32, 0.8, 5)
	elseif move == "Hover" then
		return math.clamp(h * 0.18, 0.5, 3)
	end
	return 0
end

local function rest(): Pose
	return { x = 0, y = 0, f = 0, yaw = 0, pitch = 0, roll = 0, tall = 1, scale = 1, glance = 0 }
end

-- The way in, 0..1. Ends at rest.
local function arrive(q: Pose, p: Params, u: number)
	local r = p.room * p.side
	if p.own then
		q.scale = math.clamp(outBack(math.min(1, u * 2)), 0.01, 1.1)
		return
	end
	local e = 1 - (1 - u) ^ 2
	if p.move == "Walk" then
		q.x, q.f = r * 1.5 * (1 - e), -p.room * 0.7 * (1 - e)
		q.y = p.h * 0.16 * math.abs(math.sin(u * PI * 3)) * (1 - u * 0.4)
		q.yaw = math.atan2(p.side * 1.5, 0.7) * (1 - smooth(seg(u, 0.6, 1)))
	elseif p.move == "Fly" then
		q.x, q.f = r * 2.2 * (1 - e), -p.room * 1.8 * (1 - e)
		q.y = p.h * 0.9 * (1 - e) ^ 1.5
		q.yaw = math.atan2(p.side * 2.2, 1.8) * (1 - smooth(seg(u, 0.5, 1)))
		q.roll = p.side * 0.5 * math.sin(u * PI)
		q.pitch = -0.35 * math.sin(math.min(1, u * 1.4) * PI)
	else
		local a = (1 - e) * PI * 1.25
		q.x, q.f = r * (1 - e) * math.cos(a), -p.room * (1 - e) * math.abs(math.sin(a))
		q.y = p.h * 0.5 * (1 - e)
		q.yaw = p.side * a * 0.8
		q.roll = p.side * 0.25 * math.sin(u * PI)
	end
	q.scale = math.clamp(0.25 + 0.75 * smooth(math.min(1, u * 2.5)), 0.01, 1)
end

-- The trick, 0..1. Starts and ends at rest, facing the same way.
local function trick(q: Pose, p: Params, u: number)
	if p.own then
		return
	end
	local e = smooth(u)
	if p.rank <= 3 or (p.move == "Walk" and p.room < 0.5) then
		-- no time or no room to run: a glad hop or two on the spot
		local n = if p.rank >= 3 then 2 else 1
		q.y += p.h * 0.26 * math.abs(math.sin(u * PI * n))
		q.x = math.min(p.room, p.w * 0.25) * math.sin(u * TAU) * p.side
		if p.rank == 2 then
			q.yaw = p.side * 0.5 * math.sin(u * TAU)
		end
	elseif p.move == "Fly" then
		-- a loop the loop, and for a Secret a barrel roll out of it
		local second = p.rank >= 7
		local k = if second then seg(u, 0, 0.62) else u
		local a = TAU * smooth(k)
		local r = math.min(math.max(p.room, p.h * 0.2), p.h * 0.55) * 0.8
		q.f = r * math.sin(a) * 0.8
		q.y += r * (1 - math.cos(a))
		q.pitch = a
		if second then
			local b = smooth(seg(u, 0.62, 1))
			q.roll = -p.side * TAU * b
			q.y += p.h * 0.18 * math.sin(b * PI)
		end
	elseif p.move == "Hover" then
		local a = TAU * e
		q.x = p.room * 0.9 * math.sin(a) * p.side
		q.f = -p.room * 0.45 * math.sin(a * 2)
		q.y += p.h * 0.14 * math.sin(a * 2)
		q.roll = -p.side * 0.32 * math.cos(a) * math.sin(u * PI)
		q.yaw = -p.side * TAU * smooth(seg(u, 0.3, 0.95))
	else
		-- a lap: out to the side, round the back, home again
		local a = TAU * e
		local r = p.room * 0.55
		q.x, q.f = r * math.sin(a) * p.side, -r * (1 - math.cos(a))
		local heading = -p.side * (PI / 2 + a)
		local yaw = lerp(0, heading, smooth(seg(u, 0, 0.16)))
		q.yaw = lerp(yaw, -p.side * TAU, smooth(seg(u, 0.84, 1)))
		q.y += p.h * 0.07 * math.abs(math.sin(u * PI * (5 + p.rank)))
		q.roll = p.side * 0.12 * math.sin(u * PI)
	end
end

function CinematicPerform.sample(p: Params, tIn: number): Pose
	local t = math.max(0, tIn)
	local b = p.beats
	local q = rest()
	local alt = CinematicPerform.altitude(p.move, p.h)
	if p.reduced then
		-- it fades up in place, breathes, and fades away
		q.y = alt
		q.scale = math.max(0.01, smooth(seg(t, 0, 0.2)))
		q.tall = 1 + 0.015 * math.sin(t * 2.4)
		q.glance = smooth(seg(t, b.hero, b.hero + 0.4))
		if t >= b.out and not p.stays then
			q.scale = math.max(0.01, 1 - smooth(seg(t, b.out, p.total - 0.05)))
		end
		return q
	end
	-- the hover never stops, so it is under every beat
	local bob = if alt > 0 then alt * 0.16 * math.sin(t * 2.6) else 0
	q.y = alt + bob
	local spinIn = 0.5 + 0.06 * p.rank -- how long the burst leap lasts
	spinIn = math.min(spinIn, b.trick - b.flash) -- down again before the trick

	if t < b.wind then
		if p.stage then
			local base = q.y
			q.y = 0
			arrive(q, p, seg(t, 0, b.wind))
			q.y += base
		end
	elseif t < b.flash then
		-- the held breath
		local k = smooth(seg(t, b.wind, b.flash))
		local still = p.rank >= 7 and t > b.flash - 0.14
		q.tall = 1 - 0.17 * k + (if still then 0 else 0.012 * k * math.sin(t * 55))
		q.y -= alt * 0.45 * k
		q.pitch = if p.move == "Fly" then 0.12 * k else 0
	elseif t < b.trick then
		-- the burst: up, stretched, once round
		local dt = t - b.flash
		local u = seg(dt, 0, spinIn)
		q.y -= alt * 0.45 * (1 - smooth(math.min(1, u * 3))) -- back up from the dip
		if not p.own then
			local hop = if p.stage then 0.5 else 0.42
			q.y += p.h * hop * math.sin(u * PI)
			q.tall = lerp(0.83, 1, math.min(1, u * 5)) + 0.16 * math.sin(math.min(1, u * 1.5) * PI)
			if p.rank >= 3 then
				q.yaw = p.side * TAU * smooth(u)
			end
		else
			q.tall = lerp(0.83, 1, outBack(math.min(1, u * 1.6)))
		end
	elseif t < b.hero then
		trick(q, p, seg(t, b.trick, b.hero))
	end
	-- the landing after the leap, and after the trick (walkers only: the rest never touch down)
	if alt == 0 and not p.own then
		q.tall += land(t - b.trick, 0.14) + (if t >= b.hero then land(t - b.hero, 0.12) else 0)
	end
	if t >= b.hero then
		q.tall += 0.014 * math.sin((t - b.hero) * 2.6)
	end
	q.glance = smooth(seg(t, b.hero + 0.1, b.hero + 0.45)) * (1 - smooth(seg(t, b.out - 0.15, b.out)))
	if t >= b.out and not p.stays then
		-- gather, then away
		local dur = p.total - b.out
		local g = seg(t, b.out, b.out + dur * 0.3)
		local u = seg(t, b.out + dur * 0.3, p.total - 0.03)
		q.tall = lerp(1, 0.78, smooth(g)) + 0.4 * u
		q.y += p.h * 1.1 * (1 - (1 - u) ^ 2)
		q.yaw += p.side * PI * u
		q.scale = math.max(0.01, 1 - u ^ 1.6)
		if p.move ~= "Walk" then
			q.pitch = 0.6 * u
		end
	end
	return q
end

------------------------------------------------------------------------ clips
export type ClipAt = { name: string, t: number, loop: boolean }

-- Seconds into the pet's own Reveal clip: the burst lands exactly on the plan's, and it never runs so fast or so slow
-- that it looks wrong; a short plan simply starts later in the clip and stops sooner.
function CinematicPerform.revealTime(burst: number, clipEnd: number, flash: number, out: number, t: number): number
	if t <= flash then
		local rate = math.clamp(burst / math.max(flash, 0.01), 0.6, 1.6)
		return math.max(0, burst - (flash - t) * rate)
	end
	local rate = math.clamp((clipEnd - burst) / math.max(out - flash, 0.1), 0.7, 1.5)
	return math.min(clipEnd, burst + (t - flash) * rate)
end

-- Which clip plays at t. has: clip name -> seconds (nil = this model has no such clip).
function CinematicPerform.clip(p: Params, has: { [string]: number }, t: number): ClipAt?
	local b = p.beats
	if p.own and p.burst and p.clipEnd then
		return { name = "Reveal", t = CinematicPerform.revealTime(p.burst, p.clipEnd, b.flash, b.out, t), loop = false }
	end
	local function pick(...: string): string?
		for _, n in { ... } do
			if has[n] then
				return n
			end
		end
		return nil
	end
	local name: string?, t0, loop = nil, 0, true
	if p.reduced then
		name = pick("Idle", "Walk")
	elseif t >= b.out then
		name, t0 = pick("Run", "Walk", "Idle"), b.out
	elseif p.stage and t < b.wind then
		name = pick("Run", "Walk", "Idle")
	elseif t < b.flash then
		name = pick("Idle", "Walk")
	elseif t < b.trick then
		-- the pack animals' own pop: Spawn on the stage, Celebrate for the small ones
		name = if p.stage then pick("Spawn", "Celebrate", "Idle") else pick("Celebrate", "Idle")
		t0, loop = b.flash, false
	elseif t < b.hero then
		if not p.stage and p.rank <= 3 and has.Celebrate then
			name, t0, loop = "Celebrate", b.flash, false
		else
			name, t0 = pick("Run", "Walk", "Idle"), b.trick
		end
	else
		local celebrate = has.Celebrate
		if p.stage and celebrate and t < b.hero + celebrate then
			name, t0, loop = "Celebrate", b.hero, false
		else
			name = pick("Idle", "Walk")
		end
	end
	if not name then
		return nil
	end
	local len = math.max(has[name], 0.01)
	local at = t - t0
	if not loop and at > len then
		-- the one-off is over: idle until the next beat
		local idle = pick("Idle")
		if idle then
			return { name = idle, t = t % math.max(has[idle], 0.01), loop = true }
		end
		return { name = name, t = len, loop = false }
	end
	return { name = name, t = if loop then at % len else at, loop = loop }
end

return CinematicPerform
