--!strict
-- The animal's own part of its unlock, in the world round the stand-in: paint, voxels, light. For every species, scaled
-- by rank (RareSetSpec.layer) and coloured by the pet (RareSetData). Started by the CinematicStarted event; it reads the
-- same beats as the camera and the card, and never touches either, or the animal.
--   wind    rings tick like a heartbeat, sparkles are drawn in; on the stage voxels spiral up round it and shafts of
--           light climb a step on every beat
--   burst   paint and cubes fly, shock rings, one soft light. A Secret holds still for a breath first
--   trick   on the stage the same voxels fly back and build the pet's emblem behind it
--   finale  its own beat: petals, leaves, sparkle, moondust, comets, geysers, sunrise, three paints, an eclipse
--   out     the emblem lifts away, a last splash where it leapt
-- Nothing here is taller than one and a half animals and nothing touches the sky or the ground's colour.
-- Every particle goes through FxKit's budget. Low effects: particles only. Reduced motion: no spiral, no cubes.
--
--   RareSetFx.pop(creatureId, floor, height, rank)   the short version, for a repeat catch

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Data = require(script.Parent.RareSetData)
local FxKit = require(script.Parent.FxKit)
local Spec = require(script.Parent.RareSetSpec)

local UI = script.Parent.Parent:WaitForChild("UI")
local Perform = require(UI:WaitForChild("CinematicPerform"))
local State = require(UI:WaitForChild("CinematicState"))
local StandIn = require(UI:WaitForChild("StandIn"))

local RareSetFx = {}
local STEP = "RareSetFx"
local rng = Random.new()
local stopLive: (() -> ())? = nil
local c3 = FxKit.c3
local ease = Spec.ease

local function with(o: any): any
	o.priority = "cinematic"
	return o
end

-- Neon washes out to white: pale colours lean towards the pet's main colour, all are a touch deeper.
local function glow(col: number, main: number): Color3
	local c = c3(col)
	local _, s0 = c:ToHSV()
	if s0 < 0.3 then
		c = c:Lerp(c3(main), 0.45)
	end
	local h, s, v = c:ToHSV()
	return Color3.fromHSV(h, math.min(1, s * 1.15), v * 0.88)
end

local function voxel(col: Color3, neon: boolean): Part
	local p = FxKit.quietPart("PaintVoxel")
	p.Size = Vector3.one * 0.05
	p.Color = col
	p.Material = if neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
	p.Transparency = 0
	p.Parent = FxKit.folder()
	return p
end

-- Paint cubes that burst up, fall, bounce once or twice and shrink away. Runs itself; returns a stop.
local function throwCubes(from: Vector3, floorY: number, n: number, spec: Spec.Spec, size: number, power: number, seconds: number): () -> ()
	type Cube = { part: Part, pos: Vector3, vel: Vector3, spin: Vector3, size: number }
	local cubes: { Cube } = {}
	for i = 1, n do
		local a = i / n * math.pi * 2 + rng:NextNumber(-0.3, 0.3)
		local out = rng:NextNumber(0.35, 0.75)
		table.insert(cubes, {
			part = voxel(c3(spec.paints[(i - 1) % #spec.paints + 1]), false), pos = from,
			vel = Vector3.new(math.cos(a) * out, rng:NextNumber(0.8, 1.2), math.sin(a) * out) * power,
			spin = Vector3.new(rng:NextNumber(-9, 9), rng:NextNumber(-9, 9), rng:NextNumber(-9, 9)), size = size * rng:NextNumber(0.7, 1.2),
		})
	end
	local gone = false
	local function stop()
		if not gone then
			gone = true
			for _, c in cubes do
				c.part:Destroy()
			end
		end
	end
	local gravity = power * 2.9
	FxKit.every(function(dt, age)
		if gone then
			return false
		elseif age >= seconds then
			stop()
			return false
		end
		local step = math.min(dt, 1 / 30)
		local k = ease(age / 0.08) * (1 - ease((age - seconds * 0.62) / (seconds * 0.38)))
		for _, c in cubes do
			c.vel -= Vector3.new(0, gravity * step, 0)
			c.pos += c.vel * step
			local low = floorY + c.size / 2
			if c.pos.Y < low and c.vel.Y < 0 then
				c.pos = Vector3.new(c.pos.X, low, c.pos.Z)
				c.vel = Vector3.new(c.vel.X * 0.6, -c.vel.Y * 0.4, c.vel.Z * 0.6)
				c.spin *= 0.5
			end
			c.part.Size = Vector3.one * math.max(c.size * k, 0.05)
			c.part.CFrame = CFrame.new(c.pos) * CFrame.Angles(c.spin.X * age, c.spin.Y * age, c.spin.Z * age)
		end
		return true
	end)
	return stop
end

-- A splat of its paint on the ground, under everything: opens fast, stays, fades when told to. Returns that.
local function floorSplat(at: Vector3, colour: Color3, across: number): (seconds: number) -> ()
	local p = FxKit.quietPart("PaintSplat")
	p.Transparency = 1
	p.Size = Vector3.new(0.05, 0.05, 0.05)
	local spin = CFrame.new(at) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
	p.CFrame = spin
	local d = Instance.new("Decal")
	d.Face = Enum.NormalId.Top
	d.Texture = FxKit.texture("vfx_splat_decal_" .. rng:NextInteger(1, 4))
	d.Color3 = colour
	d.Transparency = 0.08
	d.Parent = p
	p.Parent = FxKit.folder()
	FxKit.every(function(_dt, age)
		local k = math.clamp(age / 0.24, 0, 1)
		local s = math.max(across * (1 + 2.7 * (k - 1) ^ 3 + 1.7 * (k - 1) ^ 2), 0.05)
		p.Size = Vector3.new(s, 0.05, s)
		p.CFrame = spin
		return k < 1 and p.Parent ~= nil
	end)
	local going = false
	return function(seconds: number)
		if going then
			return
		end
		going = true
		FxKit.every(function(_dt, age)
			local k = math.clamp(age / math.max(seconds, 0.01), 0, 1)
			d.Transparency = 0.08 + 0.92 * k
			if k >= 1 then
				p:Destroy()
				return false
			end
			return true
		end)
	end
end

-- Streaks of light flung out of the burst: long at first, gone in a third of a second.
local function throwStreaks(from: Vector3, view: Vector3, R: number, n: number, spec: Spec.Spec)
	local right = Vector3.yAxis:Cross(view)
	local list: { { rig: any, dir: Vector3, far: number } } = {}
	for i = 1, n do
		local a = i / n * math.pi * 2 + rng:NextNumber(-0.12, 0.12)
		local dir = (right * math.cos(a) + Vector3.yAxis * math.sin(a) - view * rng:NextNumber(-0.1, 0.35)).Unit
		local c = c3(spec.paints[(i - 1) % #spec.paints + 1])
		table.insert(list, { rig = FxKit.beam(from, from + dir * 0.1, "glow_soft", ColorSequence.new(c, c3(spec.light)), 0.05, 0.05, 0.9), dir = dir, far = rng:NextNumber(0.8, 1.2) })
	end
	FxKit.every(function(_dt, age)
		local k = math.clamp(age / 0.34, 0, 1)
		local head, tail = 1 - (1 - k) ^ 3, k * k
		for _, s in list do
			s.rig.a.CFrame = CFrame.new(from + s.dir * R * (0.4 + 2.5 * tail * s.far))
			s.rig.b.CFrame = CFrame.new(from + s.dir * R * (0.6 + 2.6 * head * s.far))
			s.rig.beam.Width0 = R * 0.03
			s.rig.beam.Width1 = R * 0.16 * (1 - k) + 0.02
			s.rig.beam.Transparency = NumberSequence.new(1, 0.1 + 0.9 * k)
		end
		if k >= 1 then
			for _, s in list do
				FxKit.releaseBeam(s.rig)
			end
			return false
		end
		return true
	end)
end

local function geyser(at: Vector3, col: number, power: number)
	FxKit.burst(at, { tex = "vfx_paint_droplet", size = { 0.3 + power * 0.6, 0.15 }, alpha = { 0, 0.3 }, life = { 0.6, 1.0 }, speed = { 13 * power, 24 * power },
		accel = { 0, -38 * power, 0 }, spread = 15, rot = { 0, 360 } }, 12, with({ colour = col }))
	FxKit.burst(at, { tex = "vfx_splat_burst", size = { 0.6 * power, 3 * power }, alpha = { 0.1, 1 }, life = { 0.35, 0.45 }, speed = { 0, 0 } }, 1, with({ colour = col }))
end

-- One puff of the pet's finale. k: size of the animal against a ten-stud one. n: particles.
local function finalePuff(name: string, spec: Spec.Spec, centre: Vector3, floor: Vector3, R: number, H: number, k: number, n: number)
	local above = centre + Vector3.new(0, H * 0.75, 0)
	local wide = Vector3.new(R * 2.6, 0.5, R * 2.6)
	if name == "petals" or name == "leaves" then
		local colours = if name == "petals" then { spec.accent, spec.light } else { spec.accent, spec.main }
		FxKit.burst(above, { tex = "amb_petal", size = { 0.35 + 0.45 * k, 0.25 + 0.3 * k }, alpha = { 0, 0.6 }, life = { 1.5, 2.3 }, speed = { 1 + 2 * k, 2 + 4 * k },
			accel = { 1.2, -2.5, 0.6 }, drag = 0.6, rot = { 0, 360 }, rotSpeed = { -140, 140 } }, n, with({ colour = colours, perParticle = true, box = wide }))
	elseif name == "moondust" then
		FxKit.burst(above, { tex = "sparkle_4pt", size = { 0.3 + 0.4 * k, 0.08 }, life = { 1.2, 1.9 }, speed = { 1 + k, 2 + 3 * k }, accel = { 0, -3 * k, 0 }, light = 0.8 },
			n, with({ colour = { spec.light, spec.main }, box = wide }))
	elseif name == "sunrise" then
		FxKit.burst(floor, { tex = "glow_soft", size = { 0.3 + 0.6 * k, 0 }, life = { 0.9, 1.5 }, speed = { 4 + 4 * k, 8 + 7 * k }, accel = { 0, 5 * k, 0 }, light = 1, spread = 14, shape = "Disc" },
			n, with({ colour = spec.paints, perParticle = true, radius = R }))
	elseif name == "comets" then
		FxKit.burst(centre, { tex = "sparkle_4pt", size = { 0.25 + 0.4 * k, 0 }, life = { 0.7, 1.2 }, speed = { 0, 1 }, light = 0.9, shape = "Sphere" },
			n, with({ colour = { spec.light, spec.main, spec.accent }, radius = R * 1.3 }))
	elseif name == "eclipse" then
		FxKit.burst(centre, { tex = "sparkle_4pt", size = { 0.3 + 0.5 * k, 0 }, life = { 0.6, 1.0 }, speed = { R * 0.6, R * 1.1 }, light = 0.9, surface = true, shape = "Sphere" },
			n, with({ colour = { spec.main, spec.accent }, radius = H * 0.5 }))
	else -- sparkle
		FxKit.burst(centre, { tex = "sparkle_4pt", size = { 0.35 + 0.5 * k, 0 }, life = { 0.5, 0.9 }, speed = { R * 0.4, R * 0.9 }, drag = 1.5, light = 0.8, surface = true, shape = "Sphere" },
			n, with({ colour = { spec.accent, spec.light, spec.main }, perParticle = true, radius = R * 0.9 }))
	end
end

-- The paint itself, on the burst frame.
local function splash(spec: Spec.Spec, layer: Spec.Layer, centre: Vector3, floor: Vector3, R: number, H: number, view: Vector3?)
	local ground = floor + Vector3.new(0, 0.12, 0)
	local tones = { spec.light, spec.accent, spec.main, spec.deep }
	for i = 1, layer.rings do
		FxKit.ring(ground, c3(tones[i]), R * 0.3, R * (1.9 + i * 0.6), 0.42 + i * 0.14, nil, 0.15)
	end
	if view and layer.emblem then
		FxKit.ring(centre, c3(spec.light), 1, R * 2.3, 0.6, CFrame.lookAt(centre, centre + view) * CFrame.Angles(math.rad(90), 0, 0), 0.3)
	end
	local k = math.clamp(H / 9, 0.35, 1.3)
	FxKit.burst(centre, { tex = "vfx_paint_droplet", size = { 0.35 + 0.6 * k, 0.15 }, alpha = { 0, 0.3 }, life = { 0.5, 0.95 }, speed = { R * 1.6, R * 3 }, accel = { 0, -34 * k, 0 }, drag = 1.2, spread = 180 },
		layer.drops, with({ colour = spec.paints, perParticle = true }))
	FxKit.burst(centre, { tex = "sparkle_4pt", size = { 0.4 + 0.9 * k, 0 }, life = { 0.45, 0.9 }, speed = { R, R * 2.2 }, drag = 2.5, light = 0.9, spread = 180 }, layer.sparks, with({ colour = { spec.light, spec.main } }))
	FxKit.burst(centre, { tex = "glow_soft", size = { H * 0.6, H * 1.5 }, alpha = { 0.35, 1 }, life = { 0.25, 0.35 }, light = 0.8 }, 1, with({ colour = spec.light }))
	if layer.light > 0 then
		FxKit.flash(centre, c3(spec.light), layer.light, math.clamp(H * 2.5, 12, 40), 0.5)
	end
end

function RareSetFx.pop(creatureId: any, floor: Vector3, height: number, rank: number)
	local spec = Data.get(creatureId)
	local low, reduced = FxKit.low(), FxKit.reduced()
	local layer = Spec.layer(math.min(rank, 3), false, true, low, reduced)
	local H = math.clamp(height, 2, 14)
	local R = math.clamp(H * 0.5, 1.6, 7)
	local centre = floor + Vector3.new(0, H * 0.5, 0)
	layer.rings = 1
	splash(spec, layer, centre, floor, R, H, nil)
	if layer.cubes > 0 then
		throwCubes(centre, floor.Y, layer.cubes, spec, math.clamp(H * 0.09, 0.22, 0.7), math.clamp(9 + H * 0.9, 11, 22), 0.8)
	end
end

-- p: the CinematicStarted payload. t0: os.clock() when it started.
function RareSetFx.play(p: any, t0: number)
	local model, actor = StandIn.get(p.uid), StandIn.actor(p.uid)
	if not model or not actor then
		return
	end
	if stopLive then
		stopLive()
	end
	local spec = Data.get(p.creatureId)
	local b = p.beats
	local total: number = p.total
	local low, reduced = FxKit.low(), FxKit.reduced()
	local phone = FxKit.form() == "phone"
	local layer = Spec.layer(p.rank, p.stage == true, phone, low, reduced)
	local H, W = actor.size.Y, math.max(actor.size.X, actor.size.Z)
	local R = math.clamp(W * 0.62, 1.8, 24)
	local k = math.clamp(H / 10, 0.3, 1.2)
	local floor = actor.base.Position
	local lift: number = p.lift or 0
	local depth: number = p.depth or 0
	local centre = floor + Vector3.new(0, H * 0.5 + lift, 0)
	local view: Vector3 = p.view or Vector3.new(0, 0, 1)
	local right = Vector3.yAxis:Cross(view) -- the viewer's right
	local back = -view
	-- a pet with its own clip has its own moments in it (wing beats, stamps); a gust goes out on each
	local ownClip = actor.lengths.Reveal ~= nil and spec.burst ~= nil and spec.clipEnd ~= nil

	------------------------------------------------------------------ the voxels that become the emblem
	type Vox = { part: Part, col: number, row: number, a: number, h: number, out: Vector3, lag: number, spin: number }
	local vox: { Vox } = {}
	local parts: { BasePart }, cfs: { CFrame } = {}, {}
	local cell = math.clamp(H * 1.5 / 9, 0.3, 6)
	if layer.emblem then
		local cells = Spec.cells(spec)
		for i, c in cells do
			local dir = rng:NextUnitVector()
			dir -= view * (math.max(dir:Dot(view), 0) * 1.6) -- never at the lens
			table.insert(vox, {
				part = voxel(glow(c[3], spec.main), true), col = c[1], row = c[2], a = i / #cells * math.pi * 10, h = (i * 0.618) % 1,
				out = Vector3.new(dir.X, math.abs(dir.Y) * 0.7 + 0.2, dir.Z) * R * rng:NextNumber(1.1, 1.9), lag = (i % 9) * 0.03, spin = rng:NextNumber(-5, 5),
			})
			parts[i] = vox[i].part
			cfs[i] = CFrame.new(centre)
		end
	end
	local shafts: { { rig: any, foot: Vector3, lag: number } } = {}
	for i = 1, layer.shafts do
		local a = i / layer.shafts * math.pi * 2 + 0.3
		local foot = floor + Vector3.new(math.cos(a), 0, math.sin(a)) * R * 1.12
		local c = c3(spec.paints[(i - 1) % #spec.paints + 1])
		table.insert(shafts, { rig = FxKit.beam(foot, foot + Vector3.yAxis, "glow_soft", ColorSequence.new(c, c3(spec.light)), 0.05, 0.05, 0.85), foot = foot, lag = (i * 0.618) % 1 })
	end
	local charge = 0 -- how far the shafts have climbed, 0..1
	local fadeSplat: ((number) -> ())? = nil
	local rays: { any } = {}
	local core: any = nil
	if layer.core then
		core = FxKit.beam(floor, floor + Vector3.new(0, H * 1.5, 0), "glow_soft", ColorSequence.new(c3(spec.main), c3(spec.light)), 0.05, 0.05, 0.6)
	end
	local grade: ColorCorrectionEffect? = nil
	if spec.finale == "eclipse" and p.stage and not low then
		local g = Instance.new("ColorCorrectionEffect")
		g.Name = "RareSetEclipse"
		g.Parent = Lighting
		grade = g
	end
	local orbs: { any } = {}
	local stopCubes: (() -> ())? = nil
	local hearts: { number } = p.hearts or {}
	local beatI, puffs, heartI, trickle = 1, 0, 1, 0
	local flashed, pulsed, waved, done = false, false, false, false

	local function stop()
		if done then
			return
		end
		done = true
		RunService:UnbindFromRenderStep(STEP)
		for _, v in vox do
			v.part:Destroy()
		end
		for _, r in rays do
			FxKit.releaseBeam(r)
		end
		for _, s in shafts do
			FxKit.releaseBeam(s.rig)
		end
		if fadeSplat then
			fadeSplat(0.3)
		end
		if core then
			FxKit.releaseBeam(core)
		end
		for _, o in orbs do
			FxKit.releaseOrb(o)
		end
		if stopCubes and not flashed then
			stopCubes()
		end
		if grade then
			grade:Destroy()
		end
		if stopLive == stop then
			stopLive = nil
		end
	end
	stopLive = stop

	local function burstNow()
		flashed = true
		splash(spec, layer, centre, floor + Vector3.new(0, lift * 0.2, 0), R, H, if p.stage then view else nil)
		if layer.cubes > 0 then
			stopCubes = throwCubes(centre, floor.Y, layer.cubes, spec, math.clamp(H * 0.08, 0.2, 0.9), math.clamp(10 + H * 0.9, 12, 26), math.min(1.15, total - b.flash))
		end
		if layer.floor then
			fadeSplat = floorSplat(floor + Vector3.new(0, 0.07, 0), c3(spec.main), R * (if p.stage then 4.4 else 3.2))
		end
		if layer.streaks > 0 then
			throwStreaks(centre, view, R, layer.streaks, spec)
		end
		if p.stage and not reduced then
			-- the second wave: the ground answers a moment later
			task.delay(0.16, function()
				if not done then
					FxKit.ring(floor + Vector3.new(0, 0.16, 0), c3(spec.light), R * 0.5, R * 3.4, 0.55, nil, 0.1)
				end
			end)
		end
		-- the emblem must fit the picture: on a phone held upright that is much less than it could be
		local cam = Workspace.CurrentCamera
		if cam and layer.emblem then
			local v = cam.ViewportSize
			local dist = (cam.CFrame.Position - centre).Magnitude + W + depth
			cell *= dist / math.max(dist - depth, 1) -- further back, drawn bigger to look the same
			local wide = 2 * dist * math.tan(math.rad(cam.FieldOfView) / 2) * v.X / math.max(v.Y, 1)
			cell = math.min(cell, wide * 0.86 / 9)
		end
		for _ = 1, layer.rays do
			table.insert(rays, FxKit.beam(centre, centre + Vector3.yAxis, "glow_soft", ColorSequence.new(c3(spec.main)), 0.05, 0.05, 0.7))
		end
		local own = spec.finale == "comets" or spec.finale == "trio"
		if p.stage and not low and (own or layer.orbs > 0) then
			for i = 1, if own then 3 else layer.orbs do
				local col = spec.paints[(i - 1) % #spec.paints + 1]
				table.insert(orbs, FxKit.orb(centre, math.clamp(H * 0.05, 0.25, 1.2), glow(col, spec.main), c3(col), math.clamp(H * 0.04, 0.2, 1), 0.45, 0))
			end
		end
	end

	if p.stage then
		-- covers the cut: the animal goes up in a puff where it was caught and comes back in from the side
		FxKit.burst(centre, { tex = "vfx_smoke_puff", size = { 0.8 + 1.6 * k, 1.4 + 3 * k }, alpha = { 0.25, 1 }, life = { 0.35, 0.6 }, speed = { R * 0.4, R * 0.9 }, drag = 3 }, 10, with({ colour = { spec.light, spec.main }, radius = R * 0.5 }))
	end

	RunService:BindToRenderStep(STEP, Enum.RenderPriority.Camera.Value + 2, function(dt: number)
		local now = os.clock()
		local t = now - t0
		local left = State.left()
		local gone = if left then now - left else -1 -- seconds since it began to leave (its end, or Skip)
		if gone > 0.5 or t >= total + 0.5 or not model.Parent then
			stop()
			return
		end
		local after = t - b.flash
		-- the Secret's held breath: everything here stops with the animal
		local pt = if after < 0 and p.hush > 0 then math.min(t, b.flash - p.hush) else t
		local pre = ease((pt - b.wind * 0.3) / math.max(b.flash - b.wind * 0.3, 0.05))
		local outK = if gone >= 0 then ease(gone / 0.42) else 0
		if after >= 0 and not flashed and gone < 0 then
			burstNow()
		end
		local plane = centre + back * (W * 0.55 + cell * 1.5 + depth) -- clear of the lap or loop it does in front of it

		if layer.heart and not flashed and pt == t and heartI <= #hearts and t >= hearts[heartI] then
			heartI += 1
			FxKit.ring(floor + Vector3.new(0, 0.12, 0), c3(if pre > 0.6 then spec.light else spec.main), R * (1.6 - 0.5 * pre), R * 0.3, 0.42, nil, 0.35)
			FxKit.burst(centre, { tex = "sparkle_4pt", size = { 0.25 + 0.6 * k, 0.1 }, life = { 0.35, 0.5 }, speed = { R * 1.8, R * 2.2 }, light = 0.8, inward = true, surface = true, shape = "Sphere" },
				4 + math.floor(8 * pre), with({ colour = { spec.main, spec.light }, radius = R }))
		end
		if #shafts > 0 then
			-- a step up on every beat, eased, so the light climbs in time with the thump
			local want = if flashed then 1 else math.clamp((heartI - 1) / math.max(#hearts, 1), 0, 1)
			charge += (want - charge) * math.min(1, dt * 14)
			local fade = if flashed then ease(after / 0.45) else 0
			for i, s in shafts do
				local tall = H * (0.12 + 0.95 * charge + (if flashed then 0.35 * ease(after / 0.2) else 0.05 * math.sin(t * 9 + i * 1.9))) * (0.75 + 0.35 * s.lag)
				s.rig.a.CFrame = CFrame.new(s.foot)
				s.rig.b.CFrame = CFrame.new(s.foot + Vector3.new(0, tall, 0))
				local w = R * (0.1 + 0.16 * charge) * (1 - outK) * (1 - fade) + 0.02
				s.rig.beam.Width0, s.rig.beam.Width1 = w, w * 0.7
				s.rig.beam.Transparency = NumberSequence.new(math.clamp(1 - 0.75 * charge * (1 - fade) * (1 - outK), 0, 1), 1)
			end
		end
		if core then
			local w = if flashed then math.max(0, 1 - after * 3.5) * R * 0.5 else R * 0.45 * pre * pre
			core.beam.Width0, core.beam.Width1 = w + 0.02, w * 0.5 + 0.02
			core.beam.Transparency = NumberSequence.new(0.6, 1)
		end
		for i, r in rays do
			local a = (i - 1) / #rays * math.pi * 2 + (if reduced then 0 else t * 0.18)
			local d = right * math.cos(a) + Vector3.yAxis * math.sin(a)
			local open = ease((after - 0.1) / 0.6) * (1 - outK)
			r.a.CFrame = CFrame.new(plane + d * H * 0.2)
			r.b.CFrame = CFrame.new(plane + d * H * (0.75 + 0.3 * open + 0.06 * math.sin(t * 1.7 + i * 1.7)))
			r.beam.Width1 = H * 0.26 * open + 0.02
			r.beam.Transparency = NumberSequence.new(1 - 0.34 * open, 1)
		end

		if #vox > 0 then
			local breathe = 1 + 0.035 * math.sin(t * 2.6)
			if p.rank >= 7 and t >= b.hero then
				breathe += 0.12 * math.max(0, 1 - (t - b.hero) / 0.5) -- one more beat of the heart on the hero pose
			end
			local full = cell * 0.92
			for i, v in vox do
				local pos: Vector3, sz: number, rot: number
				if reduced then
					pos, rot = plane + right * v.col * cell + Vector3.yAxis * (v.row - 4) * cell, 0
					sz = if flashed then full * ease(after / 0.4) * (1 - outK) else 0.05
				elseif not flashed then
					local a = v.a + pt * (0.9 + 5.5 * pre * pre)
					local r = R * (1.75 - 0.95 * pre) * (0.75 + 0.25 * v.h)
					pos = floor + Vector3.new(math.cos(a) * r, lift + H * (0.05 + 1.05 * ((v.h + pt * 0.18 * (1 + pre * 2)) % 1)), math.sin(a) * r)
					sz, rot = cell * 0.26 * pre * (1 - outK), pt * v.spin
				else
					local k1 = 1 - (1 - math.clamp(after / 0.45, 0, 1)) ^ 3
					local k2 = ease((t - b.trick - v.lag) / 0.6)
					local home = plane + right * v.col * cell * breathe + Vector3.yAxis * ((v.row - 4) * cell * breathe + H * 0.16 + math.sin(t * 2 + v.col * 0.6) * cell * 0.1)
					pos = (centre + v.out * k1):Lerp(home, k2) + Vector3.yAxis * outK * (H * 0.7 + v.lag * H * 4)
					rot = t * v.spin * (1 - k2)
					sz = (cell * 0.3 + (full - cell * 0.3) * k2) * (1 - outK)
				end
				v.part.Size = Vector3.one * math.max(sz, 0.05)
				cfs[i] = CFrame.lookAt(pos, pos + view) * CFrame.Angles(rot, rot * 0.7, 0)
			end
			Workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
		end
		if p.rank >= 7 and p.stage and t >= b.hero and not pulsed and gone < 0 then
			pulsed = true
			FxKit.ring(floor + Vector3.new(0, 0.14, 0), c3(spec.accent), R * 0.4, R * 2.6, 0.8, nil, 0.2)
		end

		if ownClip and flashed and gone < 0 then
			local ct = Perform.revealTime(spec.burst :: number, spec.clipEnd :: number, b.flash, b.out, t)
			while beatI <= #spec.beats and ct >= spec.beats[beatI] do
				FxKit.ring(floor + Vector3.new(0, 0.2, 0), c3(if beatI % 2 == 0 then spec.accent else spec.light), R * 0.4, R * 2, 0.6, nil, 0.3)
				FxKit.burst(floor, { tex = "vfx_smoke_puff", size = { 0.4 + 0.8 * k, 0.8 + 1.6 * k }, alpha = { 0.5, 1 }, life = { 0.4, 0.7 }, speed = { R, R * 1.5 }, drag = 3, shape = "Disc", surface = true }, 8, with({ colour = 0xFFFFFF, radius = 1 }))
				beatI += 1
			end
		end

		-- the finale, for as long as this rank has one
		if flashed and gone < 0 and after > 0.12 and after < layer.finale + 0.12 and t < b.out - 0.2 then
			trickle += dt
			local f = spec.finale
			if f == "geysers" or f == "trio" then
				local most = if p.stage then 12 else 2 + p.rank
				if trickle >= (if f == "trio" then 0.36 else 0.2) and puffs < most then
					trickle = 0
					puffs += 1
					local n = math.max(#spec.paints, 3)
					local i = (puffs - 1) % n
					local a = math.pi * (0.08 + 0.84 * i / (n - 1)) -- a half ring behind it
					geyser(floor + (right * math.cos(a) + back * math.sin(a)) * R * 1.1, spec.paints[i % #spec.paints + 1], k * (if low then 0.7 else 1))
				end
			elseif trickle >= 0.14 then
				trickle = 0
				finalePuff(f, spec, centre, floor, R, H, k, if p.stage then 5 else 3)
			end
		end
		for i, o in orbs do
			local a = t * 2.8 + i / #orbs * math.pi * 2
			local close = if spec.finale == "trio" then ease((t - b.hero) / 1.2) else 0 -- the three paints wind into one
			local r = R * (1.3 - 1.1 * close)
			local y = if spec.finale == "comets" then math.sin(a + i * 2.1) * H * 0.35 else H * (0.7 * close - 0.1)
			o.part.CFrame = CFrame.new(centre + Vector3.new(math.cos(a) * r, y, math.sin(a) * r))
			if outK > 0 then
				o.part.Transparency = outK
			end
		end
		if grade then
			local w = ease(t / 1.2) * (1 - outK)
			grade.Brightness = (if flashed then 0.015 else -0.025) * w
			grade.TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(222, 212, 238), 0.18 * w)
		end

		-- where it leapt from
		if gone >= 0.1 and not waved then
			waved = true
			FxKit.burst(centre, { tex = "vfx_paint_droplet", size = { 0.3 + 0.4 * k, 0.1 }, alpha = { 0, 0.4 }, life = { 0.4, 0.7 }, speed = { R, R * 2 }, accel = { 0, -20 * k, 0 }, spread = 60 }, 6 + p.rank * 2, with({ colour = spec.paints, perParticle = true }))
			FxKit.ring(floor + Vector3.new(0, 0.12, 0), c3(spec.main), R * 0.3, R * 1.4, 0.4, nil, 0.35)
		end
	end)
end

function RareSetFx.stop()
	if stopLive then
		stopLive()
	end
end

-- Follows the reveal's own events: one starts, it plays; the next one or the end stops it.
function RareSetFx.start()
	local Events = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Contracts"):WaitForChild("Events")) :: any
	Events.client:on(Events.Names.CinematicStarted, function(p: any)
		if type(p) ~= "table" or type(p.uid) ~= "string" or type(p.beats) ~= "table" then
			return
		end
		local ok, err = pcall(RareSetFx.play, p, os.clock())
		if not ok then
			warn("RareSetFx: " .. tostring(err))
			RareSetFx.stop()
		end
	end)
	Events.client:on(Events.Names.CinematicEnded, function()
		RareSetFx.stop()
	end)
end

return RareSetFx
