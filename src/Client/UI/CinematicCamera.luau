--!strict
-- The stage's camera (Legendary and up): one angle picked before the first frame, a small arc and a slow push from
-- there, and a clear line to the animal. The animal never follows the camera; the camera moves round the animal.
-- Roblox runtime; the maths is CameraRig, CineTarget and CinematicTimeline (pure, tested). The camera itself is held
-- through CameraLease and always handed back.
--
--   local cam = CinematicCamera.take(subject, size, model)   -- subject: the middle of the planted animal
--   cam.yaw                                                  -- where it will look from; plant the animal by this
--   cam.step(dt, t, frame, layout, blend, lean)              -- every frame
--   cam.release()                                            -- idempotent

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local BlasterLink = require(script.Parent.BlasterLink)
local CameraClear = require(script.Parent.CameraClear)
local CameraLease = require(script.Parent.CameraLease)
local CameraRig = require(script.Parent.CameraRig)
local CineTarget = require(script.Parent.CineFrame)
local Deps = require(script.Parent.Deps)
local StandIn = require(script.Parent.StandIn)

local CinematicCamera = {}

local World = Deps.World
local localPlayer = Players.LocalPlayer
local LOCK = "cinematic"

export type Rig = {
	yaw: number,
	step: (dt: number, t: number, frame: any, layout: any, blend: number, lean: Vector3) -> (),
	release: () -> (),
}

-- What a camera ray never counts: the player, creatures, effects.
local function ignored(model: Model?): { Instance }
	local ex: { Instance } = {}
	if localPlayer.Character then
		table.insert(ex, localPlayer.Character)
	end
	for _, name in { World.Folders.Creatures, World.Folders.PenCreatures, "BlasterEffects", "SplatGuide", "ClientFx", "RevealStage" } do
		local f = Workspace:FindFirstChild(name)
		if f then
			table.insert(ex, f)
		end
	end
	if model then
		table.insert(ex, model)
	end
	return ex
end

-- Distance from `from` to the first solid thing on the way to `to`, or nil when the way is clear. See-through parts are
-- skipped by casting again past them.
local function hitLen(from: Vector3, to: Vector3, ex: { Instance }): number?
	local total = (to - from).Magnitude
	if total < 0.1 then
		return nil
	end
	local unit = (to - from).Unit
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = true
	local skip = table.clone(ex)
	local origin, travelled = from, 0
	for _ = 1, 6 do
		params.FilterDescendantsInstances = skip
		local res = Workspace:Raycast(origin, unit * (total - travelled), params)
		if not res then
			return nil
		end
		travelled = (res.Position - from).Magnitude
		if res.Instance.Transparency < 0.5 then
			return travelled
		end
		table.insert(skip, res.Instance)
		origin = res.Position
		if travelled >= total then
			return nil
		end
	end
	return nil
end

-- The camera is a sphere, not a point: one ray per CameraRig.RAY_OFFSETS entry, the shortest hit wins.
local function hitLenWide(from: Vector3, to: Vector3, ex: { Instance }): number?
	local dir = to - from
	if dir.Magnitude < 0.1 then
		return nil
	end
	local unit = dir.Unit
	local right = unit:Cross(Vector3.yAxis)
	if right.Magnitude < 0.05 then
		right = unit:Cross(Vector3.xAxis)
	end
	right = right.Unit
	local up = right:Cross(unit).Unit
	local best: number? = nil
	for _, o in CameraRig.RAY_OFFSETS do
		local off = right * (o[1] * CameraRig.RADIUS) + up * (o[2] * CameraRig.RADIUS)
		local hit = hitLen(from + off, to + off, ex)
		if hit and (best == nil or hit < best) then
			best = hit
		end
	end
	return best
end

local function insideScenery(at: Vector3, ex: { Instance }): boolean
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	op.FilterDescendantsInstances = ex
	op.MaxParts = 8
	for _, p in Workspace:GetPartBoundsInRadius(at, CameraRig.RADIUS, op) do
		if p.Transparency < 0.5 then
			return true
		end
	end
	return false
end

-- Nothing but the animal: the player and creatures standing near it are not drawn on this client, and walk-up cards are
-- put away, until undo is called. again() repeats it (creatures walk in, and Roblox re-shows the player).
local function clearView(centre: Vector3, model: Model?, radius: number): (() -> (), () -> (), (BasePart) -> ())
	local unseen: { [BasePart]: boolean } = {}
	local quiet: { [Instance]: boolean } = {}
	local docked: { ScreenGui } = {}
	local function hide(root: Instance?)
		if root then
			for _, d in root:GetDescendants() do
				if d:IsA("BasePart") and d.LocalTransparencyModifier < 1 then
					d.LocalTransparencyModifier = 1
					unseen[d] = true
				elseif (d:IsA("ParticleEmitter") or d:IsA("Light") or d:IsA("Beam") or d:IsA("Trail") or d:IsA("Highlight")) and d.Enabled then
					-- a creature's aura as well: the full-size Secret the server swaps in left a 17-stud ball of haze and
					-- its light burning over the reveal, with nothing in it (seen in Studio)
					d.Enabled = false
					if d:IsA("ParticleEmitter") then
						d:Clear()
					end
					quiet[d] = true
				end
			end
		end
	end
	local function again()
		hide(localPlayer.Character)
		for _, m in StandIn.host():GetChildren() do
			if m ~= model then
				hide(m) -- another reward's stand-in
			end
		end
		for _, name in { World.Folders.Creatures, World.Folders.PenCreatures } do
			local f = Workspace:FindFirstChild(name)
			if f then
				for _, m in f:GetDescendants() do
					if m:IsA("Model") and m ~= model and m.PrimaryPart and (m:GetPivot().Position - centre).Magnitude < radius then
						hide(m)
					end
				end
			end
		end
	end
	local gui = localPlayer:FindFirstChild("PlayerGui")
	for _, name in CineTarget.DOCKED do
		local sg = gui and gui:FindFirstChild(name)
		if sg and sg:IsA("ScreenGui") and sg.Enabled then
			sg.Enabled = false
			table.insert(docked, sg)
		end
	end
	again()
	return function()
		for _, sg in docked do
			sg.Enabled = true
		end
		table.clear(docked)
		for p in unseen do
			if p.Parent then
				p.LocalTransparencyModifier = 0
			end
		end
		table.clear(unseen)
		for d in quiet do
			if d.Parent then
				(d :: any).Enabled = true
			end
		end
		table.clear(quiet)
	end, again, function(p: BasePart)
		if p.LocalTransparencyModifier < 1 then
			p.LocalTransparencyModifier = 1
			unseen[p] = true
		end
	end
end

-- timeout: the lease's own end, whatever happens. lowEffects: no depth of field.
function CinematicCamera.take(subject: Vector3, size: Vector3, model: Model?, timeout: number, lowEffects: boolean, layout: any): Rig?
	local camera = Workspace.CurrentCamera
	if not camera then
		return nil
	end
	local fov0, cf0 = camera.FieldOfView, camera.CFrame
	local function rootPos(): Vector3?
		local ch = localPlayer.Character
		local r = ch and ch:FindFirstChild("HumanoidRootPart")
		return if r and r:IsA("BasePart") then r.Position else nil
	end
	local root0 = rootPos()
	local ex = ignored(model)
	local wide = math.max(size.X, size.Z)
	local floorLen = CameraRig.floorFor(CameraRig.boundingRadius(size.X, size.Y, size.Z))
	local tall = CineTarget.silhouette(size.X, size.Y, size.Z)
	local bottom = subject.Y - size.Y / 2

	local function distance(fov: number, push: number, l: any): number
		local v = camera.ViewportSize
		local d = CineTarget.distanceToFit(wide, tall, fov, v.X / math.max(v.Y, 1), l.fill, l.fillW)
		return math.max(d * (1.12 - 0.17 * push), floorLen)
	end
	-- look point and wanted camera spot at a yaw
	local function spot(yaw: number, lift: number, fov: number, push: number, l: any): (Vector3, Vector3)
		local dist = distance(fov, push, l)
		local lookY = CineTarget.framedLookY(subject.Y, dist, fov, l.centreY)
		local look = Vector3.new(subject.X, lookY, subject.Z)
		local ox, oz = CameraRig.orbitOffset(yaw, dist)
		return look, Vector3.new(subject.X + ox, lookY + CineTarget.cameraRise(dist, lookY, bottom) + lift, subject.Z + oz)
	end

	-- One choice, before the first frame: the angle nearest the player's own view that is clear at the widest framing
	local off = cf0.Position - subject
	local flat = Vector3.new(off.X, 0, off.Z)
	local own = if flat.Magnitude > 0.1 then math.atan2(flat.X, flat.Z) else math.atan2(-cf0.LookVector.X, -cf0.LookVector.Z)
	local cands: { CameraRig.Candidate } = {}
	for _, lift in CameraRig.LIFTS do
		local clear = false
		for _, d in CameraRig.YAW_DELTAS do
			local look, want = spot(own + d, lift, fov0, 0, layout)
			local len = (want - look).Magnitude
			local l, blocked = CameraRig.pullIn(len, hitLenWide(look, want, ex), floorLen)
			local at = look + (want - look) * (l / math.max(len, 0.001))
			local occ = CameraRig.occluded(hitLen(at, look, ex), l, insideScenery(at, ex))
			table.insert(cands, { delta = d, len = l, wantLen = len, blocked = blocked, occluded = occ, lift = lift })
			clear = clear or (not blocked and not occ)
		end
		if clear then
			break
		end
	end
	local delta, lift = CameraRig.pickView(cands, 0, 0)
	local yaw = own + delta

	local lease = CameraLease.take(LOCK, timeout)
	BlasterLink.lock(LOCK)
	CameraClear.setSubject(subject)
	local showAgain, clearAgain, hidePart = clearView(subject, model, math.max(CineTarget.CLEAR_RADIUS, wide * 3))
	local dof: DepthOfFieldEffect? = nil
	local muted: { BlurEffect } = {}
	if not lowEffects then
		local e = Instance.new("DepthOfFieldEffect")
		e.Name = "SplatCineFocus"
		e.FarIntensity, e.NearIntensity = 0, 0
		e.Parent = Lighting
		dof = e
	end
	for _, holder in { Lighting :: Instance, camera } do
		for _, b in holder:GetChildren() do
			if b:IsA("BlurEffect") and b.Enabled then
				b.Enabled = false -- a panel's blur left on would smear the whole moment
				table.insert(muted, b)
			end
		end
	end

	-- A post, a basket or a sign in front of the animal, or filling the foreground beside it, is not drawn until the
	-- moment is over. The scenery has CanQuery off, so no ray or box query ever finds it: the parts near by are listed
	-- once, a slice per frame, and tested with plain sums. Standing things only, never the ground, a cliff or a house.
	local props: { BasePart } = {}
	local released = false
	task.spawn(function()
		local seen = 0
		local skip: { [Instance]: boolean } = { [StandIn.host()] = true } -- the animal itself
		for _, e in ex do
			skip[e] = true
		end
		for _, top in Workspace:GetChildren() do
			if skip[top] or top:IsA("Camera") or top:IsA("Terrain") then
				continue
			end
			for _, d in top:GetDescendants() do
				seen += 1
				if seen % 2500 == 0 then
					task.wait()
					if released then
						return
					end
				end
				if d:IsA("BasePart") and d.Transparency < 1 then
					local s0 = d.Size
					if math.max(s0.X, s0.Y, s0.Z) < 30 and (d.Position - subject).Magnitude < 60 and d.Position.Y + s0.Y / 2 > bottom + 1.2 then
						table.insert(props, d)
					end
				end
			end
		end
	end)
	local function clearLine()
		local eye = camera.CFrame.Position
		local flat = Vector3.new(subject.X - eye.X, 0, subject.Z - eye.Z)
		local gap = flat.Magnitude - wide * 0.3
		if gap < 2 then
			return
		end
		local ahead = flat.Unit
		for _, p in props do
			local rel = p.Position - eye
			local along = rel.X * ahead.X + rel.Z * ahead.Z
			local reach = math.max(p.Size.X, p.Size.Z) * 0.5
			if along > -reach and along - reach * 0.5 < gap then
				local side = math.abs(rel.X * ahead.Z - rel.Z * ahead.X) - reach
				-- the full picture near the lens, only the animal's own width by the time it is reached
				if side < math.max(wide * 0.8, (gap - along) * 1.2) then
					hidePart(p)
				end
			end
		end
	end

	local k: number? = nil -- how much of the wanted distance is free (in at once, out eased)
	local nextClear = 0
	local lean = Vector3.zero
	local rig = { yaw = yaw } :: any

	function rig.step(dt: number, t: number, frame: any, l: any, blend: number, wantLean: Vector3)
		if released then
			return
		end
		if t >= nextClear then
			nextClear = t + 0.2
			clearAgain()
			if blend > 0.5 then
				clearLine()
			end
		end
		local fov = fov0 + frame.fovDelta
		local look, want = spot(yaw + frame.arc, lift, fov, frame.push, l)
		local wantLen = (want - look).Magnitude
		local len = CameraRig.pullIn(wantLen, hitLenWide(look, want, ex), floorLen)
		k = CameraRig.smooth(k, len / math.max(wantLen, 0.001), dt)
		-- the view leans a little after the animal, late and softly, like someone watching it
		lean += (wantLean - lean) * math.clamp(dt * 3.5, 0, 1)
		local pos = look + (want - look) * (k :: number) + lean * 0.3
		look += lean
		if frame.shake > 0 then
			local s = frame.shake * math.clamp(size.Y * 0.06, 0.15, 0.8)
			pos += Vector3.new(math.noise(t * 22, 1), math.noise(t * 22, 2), math.noise(t * 22, 3)) * s
		end
		-- the way home follows the player, who may have walked on
		local now = rootPos()
		local home = if now and root0 then cf0 + (now - root0) else cf0
		camera.CameraType = Enum.CameraType.Scriptable
		camera.FieldOfView = fov0 + (fov - fov0) * blend
		camera.CFrame = home:Lerp(CFrame.lookAt(pos, look), blend)
		if dof then
			local fd, fr = CineTarget.focus((pos - look).Magnitude, CameraRig.boundingRadius(size.X, size.Y, size.Z) * 1.4)
			dof.FocusDistance, dof.InFocusRadius = fd, fr
			dof.FarIntensity = 0.22 * blend
		end
	end

	function rig.release()
		if released then
			return
		end
		released = true
		showAgain()
		CameraClear.setSubject(nil)
		if dof then
			dof:Destroy()
		end
		for _, b in muted do
			if b.Parent then
				b.Enabled = true
			end
		end
		camera.FieldOfView = fov0
		CameraLease.release(LOCK, lease)
		BlasterLink.unlock(LOCK)
	end
	return rig
end

return CinematicCamera
