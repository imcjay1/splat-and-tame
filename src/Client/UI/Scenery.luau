--!strict
-- live11: where the kit art stands, as boxes. The art is CanQuery off and most of it has no collision, so no raycast or
-- overlap test can find it: in Studio the first-session jackpot stood its bunny inside the Paint Nest's pedestal and the
-- camera sat behind it, a brown slab across the frame. near() is asked by StandIn (is this spot free?) and CameraClear
-- (what is between the camera and the animal?). Positions are read once, a few hundred a frame after joining, and kept
-- by the tag signals; a box is measured only when something asks near it.

local CollectionService = game:GetService("CollectionService")

local Logic = require(script.Parent.CameraClearLogic)

local Scenery = {}

export type Piece = { model: Model, pos: Vector3, cf: CFrame, size: Vector3, measured: boolean, solid: boolean }
local pieces: { [Model]: Piece } = {}
local started = false
local CHUNK = 400

local function add(inst: Instance)
	if inst:IsA("Model") and pieces[inst] == nil and not Logic.skipPiece(inst.Name) then
		pieces[inst] = { model = inst, pos = inst:GetPivot().Position, cf = CFrame.identity, size = Vector3.zero, measured = false, solid = false }
	end
end

function Scenery.start()
	if started then
		return
	end
	started = true
	CollectionService:GetInstanceAddedSignal("KitPiece"):Connect(add)
	CollectionService:GetInstanceRemovedSignal("KitPiece"):Connect(function(inst)
		pieces[inst :: any] = nil
	end)
	task.spawn(function()
		for i, inst in CollectionService:GetTagged("KitPiece") do
			if inst.Parent then
				add(inst)
			end
			if i % CHUNK == 0 then
				task.wait()
			end
		end
	end)
end

-- The stand-sized pieces (Logic.isBlocker) whose pivot is within `radius` of a point, measured.
function Scenery.near(at: Vector3, radius: number): { Piece }
	local out: { Piece } = {}
	for m, p in pieces do
		if (p.pos - at).Magnitude <= radius then
			if not p.measured then
				p.measured = true
				local ok, cf, size = pcall(function()
					return m:GetBoundingBox()
				end)
				if ok then
					p.cf, p.size = cf, size
					p.solid = Logic.isBlocker(size.X, size.Y, size.Z)
				end
			end
			if p.solid then
				table.insert(out, p)
			end
		end
	end
	return out
end

return Scenery
