--!strict
-- Plays an animal's own clips straight onto an ANCHORED copy of it, with no Animator, server or licensed kit: every part
-- is placed from its joint each frame. This is what lets the unlock's stand-in move (its joints are stripped once they
-- have been read here, so nothing else can fight over the parts).
--
--   local rig = RareSetClip.capture(copy, clips, reveal)   while the copy still has its joints
--   RareSetClip.pose(rig, base, "Run", 0.4, opts)          base: the floor point it stands on, facing forward
--
-- Clip sources: the template's clips (Shared/Clips/ClipLib: packed strings or a Clips folder), read the first time a
-- clip is asked for and kept; and Fx/RareReveals/<Id>.json for the first six rares, whose models have no Reveal clip.

local ClipLib = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Clips"):WaitForChild("ClipLib")) :: any

local Veil = require(script.Parent.Veil)

local RareSetClip = {}

type Track = { times: { number }, cfs: { CFrame } }
export type Clip = { len: number, tracks: { [string]: Track } }
type Node = {
	part: BasePart, parent: number, -- index of the part it hangs from, 0 = the root
	a: CFrame, b: CFrame, -- joint C0 and C1 inverse
	flip: boolean, -- the joint runs from child to parent
	bone: string?, -- a Motor6D: the clip track that drives it
	head: boolean,
	size: Vector3, turn: CFrame, -- rest size, and rest rotation in the base's space (for squash and stretch)
	fixed: boolean, -- its size is left alone (a mesh child would not follow it)
}
export type Rig = {
	model: Model, nodes: { Node }, scale: number,
	rootAt: CFrame, rootPart: BasePart?, -- where the root part sits from the base
	source: Instance?, reveal: any, clips: { [string]: Clip | false },
	parts: { BasePart }, cfs: { CFrame },
	last: string?, lastT: number, from: string?, fromT: number, mix: number, -- the crossfade
	sized: number, -- the last squash written, so sizes are only touched when they change
	veil: Veil.Veil?, -- Blendle: his skin fades with his Trick and Reveal, and is whole in every other clip
}
export type Opts = { tall: number?, scale: number?, glanceYaw: number?, glancePitch: number?, dt: number?, direct: boolean? } -- direct: the copy is not in the Workspace (a ViewportFrame)

RareSetClip.FADE = 0.14 -- seconds between two clips
local IDENT = CFrame.identity

local cache: { [Instance]: Clip } = setmetatable({}, { __mode = "k" }) :: any
local jsonCache: { [any]: Clip } = {}

local function readSequence(ks: Instance): Clip
	local have = cache[ks]
	if have then
		return have
	end
	local parsed = ClipLib.parse(ks)
	local clip: Clip = { len = parsed.length, tracks = {} }
	for bone, keys in parsed.tracks do
		local tr: Track = { times = {}, cfs = {} }
		for _, k in keys do
			table.insert(tr.times, k.time)
			table.insert(tr.cfs, k.cf)
		end
		clip.tracks[bone] = tr
	end
	cache[ks] = clip
	return clip
end

-- { len, n, tracks = { bone = { {x, y, z, qx, qy, qz, qw} per frame } } }
local function readJson(data: any): Clip
	local have = jsonCache[data]
	if have then
		return have
	end
	local clip: Clip = { len = data.len, tracks = {} }
	for bone, frames in data.tracks do
		local tr: Track = { times = {}, cfs = {} }
		for i, k in frames do
			table.insert(tr.times, data.len * (i - 1) / data.n)
			table.insert(tr.cfs, CFrame.new(k[1], k[2], k[3], k[4], k[5], k[6], k[7]))
		end
		clip.tracks[bone] = tr
	end
	jsonCache[data] = clip
	return clip
end

-- The clip of this name, or nil. Looks again only for clips it has not looked for yet.
function RareSetClip.get(rig: Rig, name: string): Clip?
	local c = rig.clips[name]
	if c == nil then
		local found: Clip | false = false
		if name == "Reveal" and rig.reveal then
			found = readJson(rig.reveal)
		elseif rig.source then
			local ks = rig.source:FindFirstChild(name)
			if ks then
				found = readSequence(ks)
			end
		end
		if found and (found.len <= 0 or next(found.tracks) == nil) then
			found = false
		end
		rig.clips[name] = found
		c = found
	end
	return if c then c else nil
end

function RareSetClip.lengths(rig: Rig): { [string]: number }
	local out: { [string]: number } = {}
	for _, n in { "Idle", "Walk", "Run", "Spawn", "Celebrate", "Reveal" } do
		local c = RareSetClip.get(rig, n)
		if c then
			out[n] = c.len
		end
	end
	return out
end

-- Reads the joints of a copy. Call before they are stripped. source: a folder of clips; reveal: the json.
function RareSetClip.capture(model: Model, source: Instance?, reveal: any): Rig
	local root = model.PrimaryPart
	local base = model:GetPivot()
	type Link = { other: BasePart, a: CFrame, b: CFrame, flip: boolean, bone: string? }
	local links: { [BasePart]: { Link } } = {}
	local function link(from: BasePart, l: Link)
		local list = links[from]
		if not list then
			list = {}
			links[from] = list
		end
		table.insert(list, l)
	end
	for _, j in model:GetDescendants() do
		if j:IsA("JointInstance") then
			local p0, p1 = j.Part0, j.Part1
			if p0 and p1 then
				local bone = if j:IsA("Motor6D") then p1.Name else nil
				link(p0, { other = p1, a = j.C0, b = j.C1:Inverse(), flip = false, bone = bone })
				link(p1, { other = p0, a = j.C0, b = j.C1:Inverse(), flip = true, bone = bone })
			end
		elseif j:IsA("WeldConstraint") then
			local p0, p1 = j.Part0, j.Part1
			if p0 and p1 then
				link(p0, { other = p1, a = p0.CFrame:ToObjectSpace(p1.CFrame), b = IDENT, flip = false, bone = nil })
				link(p1, { other = p0, a = p0.CFrame:ToObjectSpace(p1.CFrame), b = IDENT, flip = true, bone = nil })
			end
		end
	end
	local rig: Rig = {
		model = model, nodes = {}, scale = model:GetScale(), rootAt = if root then base:ToObjectSpace(root.CFrame) else IDENT, rootPart = root,
		source = source, reveal = reveal, clips = {}, parts = {}, cfs = {}, last = nil, lastT = 0, from = nil, fromT = 0, mix = 1, sized = 1,
		veil = Veil.bind(model),
	}
	local index: { [BasePart]: number } = {}
	local rest: { CFrame } = {} -- rest pose from the base, for the squash
	local function add(part: BasePart, parent: number, a: CFrame, b: CFrame, flip: boolean, bone: string?)
		local l = a * b
		local at = (if parent == 0 then rig.rootAt else rest[parent]) * (if flip then l:Inverse() else l)
		table.insert(rig.nodes, {
			part = part, parent = parent, a = a, b = b, flip = flip, bone = bone, head = part.Name == "Head" or part.Name == "HeadC",
			size = part.Size, turn = at.Rotation, fixed = part:FindFirstChildWhichIsA("DataModelMesh") ~= nil,
		})
		table.insert(rest, at)
		table.insert(rig.parts, part)
		table.insert(rig.cfs, part.CFrame)
		index[part] = #rig.nodes
	end
	if root then
		index[root] = 0
		local open: { BasePart } = { root }
		while #open > 0 do
			local p = table.remove(open, 1) :: BasePart
			for _, l in links[p] or {} do
				if index[l.other] == nil and l.other:IsDescendantOf(model) then
					add(l.other, index[p], l.a, l.b, l.flip, l.bone)
					table.insert(open, l.other)
				end
			end
		end
	end
	-- a part no joint reaches keeps its place on the body
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and index[d] == nil then
			add(d, 0, rig.rootAt:Inverse() * base:ToObjectSpace(d.CFrame), IDENT, false, nil)
		end
	end
	return rig
end

local function sample(tr: Track, t: number): CFrame
	local times = tr.times
	local n = #times
	if n == 1 or t <= times[1] then
		return tr.cfs[1]
	elseif t >= times[n] then
		return tr.cfs[n]
	end
	-- frames are close to evenly spaced: guess, then walk
	local i = math.clamp(math.floor((t - times[1]) / (times[n] - times[1]) * (n - 1)) + 1, 1, n - 1)
	while i > 1 and times[i] > t do
		i -= 1
	end
	while i < n - 1 and times[i + 1] < t do
		i += 1
	end
	local a, b = times[i], times[i + 1]
	return tr.cfs[i]:Lerp(tr.cfs[i + 1], if b > a then (t - a) / (b - a) else 0)
end

local function boneAt(clip: Clip?, bone: string, t: number): CFrame
	local tr = if clip then clip.tracks[bone] else nil
	return if tr then sample(tr, t) else IDENT
end

-- How much a part's own axes stretch when the whole body is stretched by (wide, tall, wide).
local function stretched(turn: CFrame, wide: number, tall: number): Vector3
	local function along(v: Vector3): number
		return math.sqrt((v.X * wide) ^ 2 + (v.Y * tall) ^ 2 + (v.Z * wide) ^ 2)
	end
	return Vector3.new(along(turn.XVector), along(turn.YVector), along(turn.ZVector))
end

-- Poses every part. base: the floor point, facing forward. clip nil = the rest pose.
function RareSetClip.pose(rig: Rig, base: CFrame, clip: string?, t: number, o: Opts)
	if clip ~= rig.last then
		-- a new clip: fade from wherever the old one was
		rig.from, rig.fromT, rig.mix = rig.last, rig.lastT, if rig.last then 0 else 1
	end
	rig.last, rig.lastT = clip, t
	rig.mix = math.min(1, rig.mix + (o.dt or 1 / 60) / RareSetClip.FADE)
	local now = if clip then RareSetClip.get(rig, clip) else nil
	local before = if rig.mix < 1 and rig.from then RareSetClip.get(rig, rig.from) else nil
	local fading = rig.mix < 1
	local scale = o.scale or 1
	local tall = scale * (o.tall or 1)
	local wide = scale / math.sqrt(math.max(o.tall or 1, 0.2)) -- the volume stays about the same
	local sized = tall * 1000 + wide
	local resize = math.abs(sized - rig.sized) > 10 or (scale == 1 and (o.tall or 1) == 1 and sized ~= rig.sized)
	if resize then
		rig.sized = sized
	end
	local flex = Vector3.new(wide, tall, wide)
	local at: { CFrame } = {}
	for i, n in rig.nodes do
		local j = IDENT
		local bone = n.bone
		if bone then
			j = boneAt(now, bone, t)
			if fading then
				j = boneAt(before, bone, rig.fromT):Lerp(j, rig.mix)
			end
			if rig.scale ~= 1 then
				j = j.Rotation + j.Position * rig.scale
			end
		end
		local l = n.a * j * n.b
		if n.flip then
			l = l:Inverse()
		end
		local parent = if n.parent == 0 then rig.rootAt else at[n.parent]
		local cf = parent * l
		if n.head and not n.flip and (o.glanceYaw or o.glancePitch) then
			-- a look to the side turns about the neck in the body's own axes, whatever way the rig's bones point
			local neck = CFrame.new((parent * n.a * j).Position)
			cf = neck * CFrame.Angles(o.glancePitch or 0, o.glanceYaw or 0, 0) * neck:Inverse() * cf
		end
		at[i] = cf
		rig.cfs[i] = base * (cf.Rotation + cf.Position * flex)
		if resize and not n.fixed then
			n.part.Size = n.size * stretched(n.turn, wide, tall)
		end
	end
	if rig.rootPart then
		rig.rootPart.CFrame = base * rig.rootAt
	end
	if o.direct then
		for i, part in rig.parts do
			part.CFrame = rig.cfs[i]
		end
	else
		workspace:BulkMoveTo(rig.parts, rig.cfs, Enum.BulkMoveMode.FireCFrameChanged)
	end
	if rig.veil then
		rig.veil.at(if now then clip else nil, t)
	end
end

return RareSetClip
