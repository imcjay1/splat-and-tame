--!strict
-- Puts EggLogic's numbers on real parts. Used by the world (EggShow) and by the hatch screen (UI/HatchEgg), so an egg is
-- the same egg in both. Roblox runtime; nothing here keeps time or listens to anything.
--
-- The parts come from tools/studio/world/EggsBuild: MeshParts named by their KitId, attributes Part (EggSpec part id,
-- or "Eyes", "Podium"), Copy (1..n), Neon (glows), Paint (the tintable puddle). Templates of whole eggs, without
-- podiums, sit in ReplicatedStorage.EggTemplates.<egg id>.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Spec = require(script.Parent.EggSpec) :: any
local Logic = require(script.Parent.EggLogic) :: any

local EggRig = {}

local A = CFrame.Angles
local FLIP = 0.012 -- a size change smaller than this is not worth writing

type Bone = { part: BasePart, def: any, copy: number, turn: CFrame, joint: Vector3, relPos: Vector3, relRot: CFrame, size: Vector3, neon: boolean, base: number, w: number, h: number, lit: number }
export type Bound = { id: string, pod: any, rig: any, bones: { Bone }, byId: { [string]: Bone }, eyes: { Bone }, podium: { BasePart }, paint: { BasePart }, glow: { BasePart }, root: BasePart? }

function EggRig.c3(hex: number): Color3
	return Color3.fromRGB(bit32.extract(hex, 16, 8), bit32.extract(hex, 8, 8), bit32.extract(hex, 0, 8))
end

local function v3(t: { number }?): Vector3
	return if t then Vector3.new(t[1], t[2], t[3]) else Vector3.zero
end

local function copyTurn(def: any, copy: number): CFrame
	local c = def.copies and def.copies[copy]
	if not c then
		return CFrame.identity
	end
	local at = v3(def.centre)
	return CFrame.new(at) * A(0, math.rad(c.yaw or 0), math.rad(c.roll or 0)) * CFrame.new(-at)
end

-- A fresh copy of a pod's template, or nil when it is not in the place (yet).
function EggRig.clone(id: string): Model?
	local folder = ReplicatedStorage:FindFirstChild("EggTemplates")
	local src = folder and folder:FindFirstChild(id)
	return if src and src:IsA("Model") then src:Clone() else nil
end

-- Reads a model's parts (template copy, or an altar's art) at their built places. base: the egg's own CFrame (its base
-- centre, front -Z) in the space the parts are in now. Parts it does not know stay where they are.
function EggRig.bind(id: string, model: Instance, base: CFrame): Bound?
	local pod = Spec.PODS[id]
	if not pod then
		return nil
	end
	local defs: { [string]: any } = {}
	for _, d in pod.parts do
		defs[d.id] = d
	end
	local b: Bound = { id = id, pod = pod, rig = Logic.rig(pod), bones = {}, byId = {}, eyes = {}, podium = {}, paint = {}, glow = {}, root = nil }
	local inv = base:Inverse()
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			local key = p:GetAttribute("Part")
			local def = if type(key) == "string" then defs[key] else nil
			local copy = p:GetAttribute("Copy")
			local n = if type(copy) == "number" then copy else 1
			if key == "Podium" then
				table.insert(b.podium, p)
				if p:GetAttribute("Paint") then
					table.insert(b.paint, p)
				elseif p:GetAttribute("Neon") then
					table.insert(b.glow, p)
				end
			elseif def or (key == "Eyes" and pod.eyes) then
				local joint = if def then v3(def.joint) else Vector3.new(0, pod.eyes[1], pod.eyes[2])
				local turn = if def then copyTurn(def, n) else CFrame.identity
				local built = p:GetAttribute("Built") -- its place in the egg: said by the builder, so an egg caught mid-hop binds right
				local cf = if typeof(built) == "CFrame" then built else turn:Inverse() * inv * p.CFrame
				local size = p:GetAttribute("BuiltSize")
				local bone: Bone = {
					part = p, def = def, copy = n, turn = turn, joint = joint, relPos = cf.Position - joint, relRot = cf.Rotation,
					size = if typeof(size) == "Vector3" then size else p.Size, neon = p:GetAttribute("Neon") == true, base = tonumber(p:GetAttribute("BuiltClear")) or p.Transparency, w = 1, h = 1, lit = 1,
				}
				if def then
					table.insert(b.bones, bone)
					if n == 1 and not b.byId[key :: string] then
						b.byId[key :: string] = bone
					end
				else
					table.insert(b.eyes, bone)
				end
			end
		end
	end
	return if #b.bones > 0 then b else nil
end

-- Has a part gone (streamed out, destroyed)?
function EggRig.alive(b: Bound): boolean
	local first = b.bones[1]
	return first ~= nil and first.part.Parent ~= nil
end

local function write(bone: Bone, w: number, h: number, lit: number, fine: number)
	if math.abs(w - bone.w) > fine or math.abs(h - bone.h) > fine or ((w == 1 and h == 1) and (bone.w ~= 1 or bone.h ~= 1)) then
		bone.w, bone.h = w, h
		local s = bone.size
		bone.part.Size = Vector3.new(math.max(0.05, s.X * w), math.max(0.05, s.Y * h), math.max(0.05, s.Z * w))
	end
	if bone.neon and math.abs(lit - bone.lit) > 0.03 then
		bone.lit = lit
		-- a dimmed glow lets the dark shell through it: cheaper than a light, and it reads on every phone
		bone.part.Transparency = bone.base + (1 - bone.base) * 0.85 * (1 - lit)
	end
end

-- Moves every part to rig's pose. base: the egg's CFrame, yaw already in it. move(part, cframe): ShowLoop.move in the
-- world, a plain write in the hatch. fine: smallest size change worth a write (a far egg can take 0.04).
-- lift(partId) -> CFrame?: the hatch's own shove on a part, in egg space, before the egg's motion.
function EggRig.apply(b: Bound, base: CFrame, move: (BasePart, CFrame) -> (), fine: number?, lift: ((string) -> CFrame?)?)
	local rig = b.rig
	local eps = fine or FLIP
	local r = rig.root
	local rootCf = base * CFrame.new(r.x, r.y, r.z) * A(r.rx, r.ry, r.rz)
	for _, bone in b.bones do
		local def = bone.def
		local o = rig.parts[def.id][bone.copy]
		-- 1. the part about its own joint, scaled
		local rel = bone.relPos
		local at = bone.joint + Vector3.new(o.x, o.y, o.z)
		local cf = CFrame.new(at) * A(o.rx, o.ry, o.rz) * CFrame.new(rel.X * o.w, rel.Y * o.h, rel.Z * o.w) * bone.relRot
		local w, h = o.w, o.h
		-- 2. the copy's place in its ring
		if def.copies then
			cf = bone.turn * cf
		end
		if lift then
			local push = lift(def.id)
			if push then
				cf = push * cf
			end
		end
		-- 3. the part it rides on
		local on = def.on
		if on and rig.parts[on] then
			local c = rig.parts[on][1]
			local carrier = b.byId[on]
			local cj = if carrier then carrier.joint else Vector3.zero
			local p = cf.Position - cj
			cf = CFrame.new(cj.X + c.x, cj.Y + c.y, cj.Z + c.z) * A(c.rx, c.ry, c.rz) * CFrame.new(p.X * c.w, p.Y * c.h, p.Z * c.w) * cf.Rotation
			w *= c.w
			h *= c.h
			if lift then
				local push = lift(on)
				if push then
					cf = push * cf
				end
			end
		end
		-- 4. the egg itself
		if def.free then
			move(bone.part, base * cf)
		else
			local p = cf.Position
			move(bone.part, rootCf * CFrame.new(p.X * r.w, p.Y * r.h, p.Z * r.w) * cf.Rotation)
			w *= r.w
			h *= r.h
		end
		write(bone, w, h, o.lit, eps)
	end
	local e = rig.eyes
	for _, bone in b.eyes do
		local seen = e.lit > 0
		local t = if seen then bone.base else 1
		if bone.part.Transparency ~= t then
			bone.part.Transparency = t
		end
		if seen then
			local at = bone.joint + Vector3.new(e.x, e.y, e.z)
			local rel = bone.relPos
			move(bone.part, rootCf * CFrame.new(at.X * r.w, at.Y * r.h, at.Z * r.w) * A(e.rx, e.ry, e.rz) * CFrame.new(rel.X, rel.Y * e.h, rel.Z) * bone.relRot)
			write(bone, 1, e.h, 1, eps)
		end
	end
end

-- The podium's puddle and lamps in the pod's own paint. bright 0..1.
function EggRig.paint(b: Bound, bright: number)
	local c = EggRig.c3(b.pod.paint)
	for _, p in b.paint do
		p.Color = c
	end
	local dim = c:Lerp(Color3.new(0.13, 0.13, 0.2), 0.55 * (1 - math.clamp(bright, 0, 1)))
	for _, p in b.glow do
		p.Color = dim
	end
end

return EggRig
