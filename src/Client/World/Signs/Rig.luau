--!strict
-- Turns SignMotion's numbers into parts that move. A sign is a Model placed by tools/studio/world/SignsBuild.luau; each
-- of its pieces is a child Model with attributes Part (its name), Joint (world CFrame of its joint, in the reader's
-- frame), Up (the piece that carries it) and Hide (not drawn at rest). Pieces may stream in late or not at all: a rig
-- moves what is there. Roblox runtime.

local ShowLoop = require(script.Parent.Parent.ShowLoop)

local Rig = {}
Rig.__index = Rig

type Mover = { part: BasePart, rel: CFrame, clear: number }
type Piece = { name: string, joint: CFrame, back: CFrame, up: string?, hide: boolean, movers: { Mover }, shown: boolean, size: number }
export type Pose = { [string]: { number } }

-- Where every part was built, kept from the first time it was seen: a sign picked up again in the middle of its story
-- must not take a posed place for its rest. A part that streams out and back is a new instance, at its built place.
local built: { [BasePart]: CFrame } = setmetatable({}, { __mode = "k" }) :: any
local builtSize: { [BasePart]: Vector3 } = setmetatable({}, { __mode = "k" }) :: any

function Rig.new(model: Instance)
	local self = setmetatable({ model = model, pieces = {} :: { [string]: Piece }, order = {} :: { Piece }, extra = {} :: { [string]: { Mover } }, count = -1 }, Rig)
	return self
end
export type Rig = typeof(Rig.new((nil :: any) :: Instance))

-- An offset from the joint when the piece is drawn at `size` of its built size.
local function scaled(rel: CFrame, size: number): CFrame
	return rel.Rotation + rel.Position * size
end

-- Looks again at what is there. Cheap when nothing has streamed since (a count of descendants).
function Rig.collect(self: Rig)
	local all = self.model:GetDescendants()
	if #all == self.count then
		return
	end
	self.count = #all
	local pieces: { [string]: Piece } = {}
	local order: { Piece } = {}
	for _, c in self.model:GetChildren() do
		local name, joint = c:GetAttribute("Part"), c:GetAttribute("Joint")
		if type(name) == "string" and typeof(joint) == "CFrame" then
			local up = c:GetAttribute("Up")
			local old = self.pieces[name]
			local p: Piece = { name = name, joint = joint, back = joint:Inverse(), up = if type(up) == "string" then up else nil,
				hide = c:GetAttribute("Hide") == true, movers = {}, shown = if old then old.shown else c:GetAttribute("Hide") ~= true, size = if old then old.size else 1 }
			for _, d in c:GetDescendants() do
				if d:IsA("BasePart") then
					local home = built[d]
					if not home then
						home = d.CFrame
						built[d], builtSize[d] = home, d.Size
						d:SetAttribute("SignClear", if p.hide then 0 else d.Transparency)
					end
					local clear = d:GetAttribute("SignClear")
					local see = if type(clear) == "number" then clear else 0
					-- a part that lands late joins its piece as the piece is now: hidden if it is hidden, and to its size
					d.Transparency = if p.shown then see else 1
					d.Size = builtSize[d] * p.size
					table.insert(p.movers, { part = d, rel = scaled(p.back * home, p.size), clear = see })
				end
			end
			pieces[name] = p
			table.insert(order, p)
		end
	end
	-- carriers first, so a carried piece finds its carrier's turn ready (one level is all the signs use, two work)
	table.sort(order, function(a, b)
		local x, y = if a.up then (if pieces[a.up] and pieces[a.up].up then 2 else 1) else 0, if b.up then (if pieces[b.up] and pieces[b.up].up then 2 else 1) else 0
		return if x == y then a.name < b.name else x < y
	end)
	self.pieces, self.order = pieces, order
end

-- A part made on this client (a face for text) that travels with a piece. rel: from the piece's joint.
function Rig.attach(self: Rig, name: string, part: BasePart, rel: CFrame)
	self.extra[name] = self.extra[name] or {}
	table.insert(self.extra[name], { part = part, rel = rel, clear = 1 })
end

-- Draws a piece at `size` of how it was built, about its joint. Its places change with the next apply.
function Rig.resize(self: Rig, name: string, size: number)
	local p = self.pieces[name]
	if not p or p.size == size then
		return
	end
	p.size = size
	for _, m in p.movers do
		m.part.Size = builtSize[m.part] * size
		m.rel = scaled(p.back * built[m.part], size)
	end
end

local function show(p: Piece, on: boolean)
	if p.shown == on then
		return
	end
	p.shown = on
	for _, m in p.movers do
		m.part.Transparency = if on then m.clear else 1
	end
end

-- Poses every piece named in `pose` ({ x, y, z, rx, ry, rz, show }); the rest stay where they are. now: write at once
-- instead of through the loop's one BulkMoveTo (for a pose set while the sign is asleep).
function Rig.apply(self: Rig, pose: Pose, now: boolean?)
	local carry: { [string]: CFrame } = {}
	local k = self.model:GetAttribute("Scale")
	local size = if type(k) == "number" then k else 1 -- hub13: a sign built smaller moves less far
	for _, p in self.order do
		local m = pose[p.name]
		if m then
			local turn = p.joint * CFrame.new(m[1] * size, m[2] * size, m[3] * size) * CFrame.Angles(m[4], m[5], m[6])
			local up = if p.up then carry[p.up] else nil
			if up then
				turn = up * turn
			end
			carry[p.name] = turn * p.back
			local on = m[7] ~= 0
			show(p, on)
			if on then
				for _, v in p.movers do
					if now then
						v.part.CFrame = turn * v.rel
					else
						ShowLoop.move(v.part, turn * v.rel)
					end
				end
				for _, v in self.extra[p.name] or {} do
					if now then
						v.part.CFrame = turn * v.rel
					else
						ShowLoop.move(v.part, turn * v.rel)
					end
				end
			end
		end
	end
end

-- Everything back to how it was built.
function Rig.rest(self: Rig)
	for _, p in self.order do
		show(p, not p.hide)
		for _, m in p.movers do
			m.part.CFrame = p.joint * m.rel
		end
		for _, m in self.extra[p.name] or {} do
			m.part.CFrame = p.joint * m.rel
		end
	end
end

return Rig
