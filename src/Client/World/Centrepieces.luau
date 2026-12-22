--!strict
-- Runs the show on each island's centrepiece (Workspace.Islands.<Island>.Centrepiece, sculpted by
-- tools/studio/world/Centrepieces.luau). Every client poses its own copy from the shared server clock, so nothing
-- replicates and everyone still sees the same moment. Stepped by WorldLife's one loop.
-- Cost control: all parts of a centrepiece move in one BulkMoveTo; the island you are on is posed every frame, the
-- others less often the further off they are, and hardly at all behind the camera.

local Workspace = game:GetService("Workspace")

local Spec = require(script.Parent.CentrepieceSpec)
local FxKit = require(script.Parent.Parent:WaitForChild("Fx"):WaitForChild("FxKit")) :: any

local Centrepieces = {}

type Mover = { part: BasePart, rel: CFrame, joint: Vector3, piece: string, index: number }
type Limb = { part: BasePart, rel: CFrame, wing: number }
type Rig = { limbs: { Limb }, home: CFrame, index: number, piece: string }
type Scene = {
	id: string, model: Model, origin: Vector3, base: CFrame, movers: { Mover }, rigs: { Rig },
	parts: { BasePart }, cfs: { CFrame }, due: number, beat: number, emitter: ParticleEmitter?, ring: BasePart?, ringSize: Vector3,
	beams: { Beam }, bolts: { [number]: boolean }, rockets: { [number]: boolean }, ready: boolean,
}

local scenes: { [string]: Scene } = {}
local A = CFrame.Angles
local rad, sin, cos, pi = math.rad, math.sin, math.cos, math.pi

local STILL = { Trunk = true, Branches = true, Cake = true, Stick = true, Circlet = true, Anvil = true, Forge = true }
local SPARK = {
	Meadow = { Color3.fromRGB(255, 157, 196), Color3.fromRGB(255, 241, 160), Vector3.new(0, 158, -3) },
	Candy = { Color3.fromRGB(255, 111, 168), Color3.fromRGB(143, 240, 208), Vector3.new(0, 134, 0) },
	Crystal = { Color3.fromRGB(154, 216, 255), Color3.fromRGB(255, 156, 224), Vector3.new(0, 142, 0) },
	Storm = { Color3.fromRGB(255, 225, 77), Color3.fromRGB(63, 224, 208), Vector3.new(6, 83, 0) },
}

local function collect(id: string, model: Model): Scene?
	local origin = model:GetAttribute("Origin")
	if typeof(origin) ~= "Vector3" then
		return nil
	end
	local yaw = model:GetAttribute("Yaw") -- degrees: the island's turn (ring12)
	local base = CFrame.new(origin) * CFrame.Angles(0, rad(if type(yaw) == "number" then yaw else 0), 0)
	local sc: Scene = {
		id = id, model = model, origin = origin, base = base, movers = {}, rigs = {}, parts = {}, cfs = {}, due = 0, beat = -1,
		emitter = nil, ring = nil, ringSize = Vector3.zero, beams = {}, bolts = {}, rockets = {}, ready = true,
	}
	for _, c in model:GetChildren() do
		local piece = c:GetAttribute("Piece")
		if type(piece) == "string" then
			local word, num = string.match(piece, "^(%a+)(%d*)$")
			local index = tonumber(num) or 0
			if c:IsA("BasePart") and word and not STILL[word] then
				local joint = c:GetAttribute("Joint") :: Vector3
				if word == "Shock" then
					sc.ring, sc.ringSize = c, c.Size
					c.Transparency = 1
				else
					table.insert(sc.movers, { part = c, rel = CFrame.new(-joint) * base:Inverse() * c.CFrame, joint = joint, piece = word, index = index })
				end
				if word == "Rocket" or word == "Bolt" then
					c.Transparency = 1
				end
			elseif c:IsA("Model") and word then
				local home = c:GetPivot()
				local rig: Rig = { limbs = {}, home = base:Inverse() * home, index = index, piece = word }
				for _, d in c:GetDescendants() do
					if d:IsA("BasePart") and d.Transparency < 1 then
						local rel = home:Inverse() * d.CFrame
						local wing = 0
						if word == "Guardian" and (string.find(d.Name, "^Wing") or string.find(d.Name, "^Fin") or string.find(d.Name, "^Aurora") or string.find(d.Name, "^Tail[LR]")) then
							wing = if rel.X > 0 then 1 else -1
						end
						table.insert(rig.limbs, { part = d, rel = rel, wing = wing })
					end
				end
				table.insert(sc.rigs, rig)
			end
		end
	end
	return sc
end

local function effects(sc: Scene, folder: Instance)
	local look = SPARK[sc.id]
	local p = Instance.new("Part")
	p.Name = "CentrepieceFx_" .. sc.id
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.Transparency = true, false, false, false, 1
	p.Size = Vector3.new(16, 6, 16)
	p.CFrame = sc.base * CFrame.new(look[3])
	p.Parent = folder
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Color = ColorSequence.new(look[1], look[2])
	e.LightEmission = 0.6
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 7), NumberSequenceKeypoint.new(1, 0) })
	e.Lifetime = NumberRange.new(1.6, 3)
	e.Speed = NumberRange.new(45, 95)
	e.Drag = 1.1
	e.Acceleration = Vector3.new(0, -22, 0)
	e.SpreadAngle = Vector2.new(75, 75)
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-120, 120)
	e.Parent = p
	sc.emitter = e
	if sc.id == "Crystal" then
		-- three curtains of northern lights round the heart
		for i = 1, 3 do
			local a = rad(i * 120)
			local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
			a0.Position = Vector3.new(cos(a) * 130, 40 + i * 14, sin(a) * 130)
			a1.Position = Vector3.new(cos(a + 1.9) * 130, 54 + i * 10, sin(a + 1.9) * 130)
			a0.Parent, a1.Parent = p, p
			local b = Instance.new("Beam")
			b.Attachment0, b.Attachment1 = a0, a1
			b.Width0, b.Width1 = 30, 30
			b.Segments = 14
			b.LightEmission, b.LightInfluence = 1, 0
			b.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(63, 224, 208)), ColorSequenceKeypoint.new(0.5, Color3.fromRGB(154, 160, 255)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 130, 220)),
			})
			b.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.8), NumberSequenceKeypoint.new(0.7, 0.8), NumberSequenceKeypoint.new(1, 1) })
			b.Parent = p
			table.insert(sc.beams, b)
		end
	end
end

-- The turn (and shift) of one piece about its joint. t: shared clock, s: seconds into the show, since: after the beat.
local function pose(id: string, m: Mover, t: number, s: number, since: number): CFrame
	local p, i = m.piece, m.index
	if id == "Meadow" then
		if p == "PetalOuter" or p == "PetalInner" then
			local outer = p == "PetalOuter"
			local open = Spec.bloom(s)
			local yaw = rad((i - 1) * 45 + (if outer then 0 else 22.5))
			local rest = if outer then 6 else 34
			local shut = if outer then 78 else 84
			local up = shut + (rest - shut) * open + 2 * sin(t * 1.1 + i)
			return A(0, yaw, 0) * A(rad(-up), 0, 0) * A(0, -yaw, 0)
		elseif p == "Canopy" then
			local j = Spec.jolt(since - i * 0.04)
			return CFrame.new(0, 1.1 * sin(t * 0.8 + i * 1.3) + 6 * j, 0) * A(rad(1.6) * sin(t * 0.6 + i), 0, rad(1.6) * cos(t * 0.7 + i * 2))
		elseif p == "Heart" then
			return CFrame.new(0, 1.5 * sin(t * 1.4) + 5 * Spec.jolt(since), 0) * A(0, t * 0.7, 0)
		elseif p == "Lanterns" then
			return CFrame.new(0, 2.5 * sin(t * 0.9), 0) * A(0, t * 0.1, 0)
		elseif p == "Islet" then
			return CFrame.new(0, 5 * sin(t * 0.5 + i * 2), 0) * A(0, t * 0.05, 0)
		end
	elseif id == "Candy" then
		if p == "Carousel" or p == "Bulbs" then
			return A(0, t * 0.35 + Spec.gallop(s, 3), 0)
		elseif p == "Lollipop" then
			local face = A(0, math.atan2(-800, 1168), 0)
			return A(0, rad(14) * sin(t * 0.4), 0) * face * A(0, 0, -t * 0.55 - Spec.gallop(s, 4)) * face:Inverse()
		elseif p == "Gumball" then
			return CFrame.new(0, 6 * sin(t * 0.9 + i * 1.26), 0) * A(0, -t * 0.22, 0)
		elseif p == "Rocket" then
			local u = Spec.rocket(s, i)
			if u then
				local a = rad(i * 36)
				return CFrame.new(cos(a) * 85 * u, 110 * u - 90 * u * u, sin(a) * 85 * u) * A(u * 9, u * 7, 0)
			end
		end
	elseif id == "Crystal" then
		local e = Spec.shatter(s)
		if p == "Shard" then
			local sy = if i <= 4 then 1 else -1
			local q = (i - 1) % 4
			local sx, sz = if q == 0 or q == 3 then 1 else -1, if q < 2 then 1 else -1
			return CFrame.new(0, 3 * sin(t * 0.8), 0) * A(0, t * 0.18 + e * 0.9, 0) * CFrame.new(sx * 34 * e, sy * 26 * e, sz * 34 * e) * A(e * 0.5 * sz, 0, -e * 0.5 * sx)
		elseif p == "Core" then
			return CFrame.new(0, 3 * sin(t * 0.8), 0) * A(0, -t * (0.6), 0)
		elseif p == "Ring" then
			local tilt = ({ 32, -48, 68 })[i] * (1 - Spec.align(s))
			local way = if i == 2 then -1 else 1
			return CFrame.new(0, 3 * sin(t * 0.8), 0) * A(0, t * (0.12 + i * 0.05), 0) * A(rad(tilt * 0.4), 0, rad(tilt)) * A(0, way * t * (0.5 - i * 0.08), 0)
		elseif p == "Spike" then
			local a = rad(i * 45)
			return A(0, -a, 0) * A(0, 0, rad(-9 * math.max(e, 0) - 1.2 * sin(t * 0.7 + i))) * A(0, a, 0)
		elseif p == "Floe" then
			return CFrame.new(0, 7 * sin(t * 0.55 + i * 0.8), 0) * A(0, t * 0.09, 0)
		end
	elseif id == "Storm" then
		if p == "Hammer" or p == "Rune" then
			local h = Spec.hammer(s)
			return CFrame.new(0, 92 * h, 0) * A(rad(10) * sin(t * 1.3) * h, 2 * pi * Spec.smooth(h), 0)
		elseif p == "Cloud" then
			return CFrame.new(0, 3 * sin(t * 0.4 + i), 0) * A(rad(6) * sin(t * 0.21 + i * 1.4), 0, rad(6) * cos(t * 0.19 + i * 1.4)) * A(0, -t * (0.62 - i * 0.09), 0)
		end
	end
	return CFrame.identity
end

local FLAP = { Meadow = { 5.2, 34 }, Crystal = { 1.6, 17 }, Storm = { 1.1, 15 } } -- beats a second (radians), degrees
local ORBIT = { Meadow = 0.17, Crystal = 0.12, Storm = 0.08 }

local function rigPose(id: string, r: Rig, t: number, s: number): (CFrame, number)
	if r.piece == "Pony" then
		local lively = 1 + 1.3 * Spec.excite(s)
		return A(0, t * 0.35 + Spec.gallop(s, 3), 0) * r.home * CFrame.new(0, 3 * lively * sin(t * 2.2 + r.index * pi / 3), 0), 0
	end
	local f = FLAP[id]
	local bob = sin(t * 0.7)
	return A(0, t * ORBIT[id], 0) * r.home * CFrame.new(0, 7 * bob, 0) * A(rad(5) * cos(t * 0.7), 0, rad(9)), rad(f[2]) * sin(t * f[1])
end

local function step(sc: Scene, t: number, quiet: boolean, dist: number)
	local s = Spec.phase(sc.id, t)
	if quiet then
		s = if sc.id == "Storm" then 9.6 else 0 -- reduced motion: gentle turning, no show
	end
	local since = if quiet then 99 else Spec.sinceBeat(sc.id, t)
	local parts, cfs = sc.parts, sc.cfs
	table.clear(parts)
	table.clear(cfs)
	for _, m in sc.movers do
		local show = true
		if m.piece == "Rocket" then
			show = Spec.rocket(s, m.index) ~= nil
			if sc.rockets[m.index] ~= show then
				sc.rockets[m.index] = show
				m.part.Transparency = if show then 0 else 1
			end
		elseif m.piece == "Bolt" then
			local lit = not quiet and Spec.bolt(s, m.index)
			if sc.bolts[m.index] ~= lit then
				sc.bolts[m.index] = lit
				m.part.Transparency = if lit then 0 else 1
			end
			show = false
		end
		if show then
			table.insert(parts, m.part)
			table.insert(cfs, sc.base * CFrame.new(m.joint) * pose(sc.id, m, t, s, since) * m.rel)
		end
	end
	for _, r in sc.rigs do
		local g, flap = rigPose(sc.id, r, t, s)
		g = sc.base * g
		for _, l in r.limbs do
			table.insert(parts, l.part)
			table.insert(cfs, if l.wing ~= 0 then g * A(0, 0, l.wing * flap) * l.rel else g * l.rel)
		end
	end
	if #parts > 0 then
		Workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	end
	local ring = sc.ring
	if ring then
		local k = since / 1.1
		if k < 1 then
			local w = 1 + 5.5 * (1 - (1 - k) * (1 - k))
			ring.Size = Vector3.new(sc.ringSize.X * w, sc.ringSize.Y, sc.ringSize.Z * w)
			ring.Transparency = k * k
		elseif ring.Transparency < 1 then
			ring.Transparency = 1
		end
	end
	for i, b in sc.beams do
		b.CurveSize0 = 70 + 26 * sin(t * 0.3 + i)
		b.CurveSize1 = 70 + 26 * cos(t * 0.27 + i * 2)
	end
	-- the beat's burst of sparks, once, for anyone near enough to see it
	if since < 0.5 and not quiet then
		local n = math.floor((t - Spec.BEAT[sc.id]) / Spec.PERIOD[sc.id])
		if sc.beat ~= n then
			sc.beat = n
			if sc.emitter and dist < 900 then
				sc.emitter:Emit(FxKit.pick({ desktop = 70, tablet = 45, phone = 26, low = 8 }))
			end
		end
	end
end

local folder: Folder? = nil
local lookAt = 0

function Centrepieces.step(now: number)
	if now > lookAt then
		lookAt = now + 2
		local islands = Workspace:FindFirstChild("Islands")
		for _, isl in if islands then islands:GetChildren() else {} do
			local m = isl:FindFirstChild("Centrepiece")
			local sc = scenes[isl.Name]
			if m and m:IsA("Model") and Spec.PERIOD[isl.Name] and (not sc or sc.model ~= m or #m:GetChildren() == 0) then
				local made = collect(isl.Name, m)
				if made then
					if not folder then
						local f = Instance.new("Folder")
						f.Name = "CentrepieceFx"
						f.Parent = Workspace
						folder = f
					end
					effects(made, folder :: Folder)
					scenes[isl.Name] = made
				end
			end
		end
	end
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	local cf = cam.CFrame
	local t = Workspace:GetServerTimeNow() % 100000
	local quiet = FxKit.reduced()
	local low = FxKit.low()
	for _, sc in scenes do
		if now >= sc.due then
			local to = sc.origin + Vector3.new(0, 130, 0) - cf.Position
			local dist = to.Magnitude
			local every = if dist < Spec.NEAR then 0 elseif dist < Spec.MID then 1 / 30 else 1 / 15
			if FxKit.form() == "phone" then
				every = math.max(every, 1 / 30) -- half the work of a 60 fps phone, and nobody can tell at this size
			end
			if low then
				every = math.max(every, if dist < Spec.NEAR then 1 / 30 else 1 / 8)
			end
			if dist > 320 and to.Unit:Dot(cf.LookVector) < 0.1 then
				every = 0.5
			end
			sc.due = now + every
			for _, b in sc.beams do
				b.Enabled = not low and dist < 1800
			end
			step(sc, t, quiet, dist)
		end
	end
end

return Centrepieces
