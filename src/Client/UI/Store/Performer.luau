--!strict
-- A shop animal that can move without the server, an Animator or the licensed kit: a copy of its template, loose and
-- anchored, that plays its own Idle and Trick through the game's clip player (Fx/RareSetClip). The podiums stand one
-- on their stage, AnimalView one in a ViewportFrame; both step it from the World's one ShowLoop.
--   local a = Performer.new(template, inWorld)     nil when there is nothing to show
--   a.step(base, now, dt, near)                    base: the floor point under it
--   a.still(base)                                  Idle's first pose, whole and unveiled (asleep, or Reduce motion)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UI = script.Parent.Parent
local Fx = UI.Parent:WaitForChild("Fx")
local RareSetClip = require(Fx:WaitForChild("RareSetClip")) :: any
local TrickLogic = require(Fx:WaitForChild("TrickLogic"))
local StandInPose = require(UI.StandInPose)
local ClipLib = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Clips"):WaitForChild("ClipLib")) :: any

local Performer = {}

local LOOKS = 16 -- moments of the Trick looked at to see how far it goes

export type Performer = {
	model: Model,
	trick: TrickLogic.State,
	reach: number, -- studs from the middle to the furthest part's middle, in the Trick
	travel: number, -- studs the body itself moves from where it stands, in the Trick
	size: number, -- set below 1 to stand it smaller; never above (the templates are at their finished size)
	step: (base: CFrame, now: number, dt: number, near: boolean) -> (),
	still: (base: CFrame) -> (),
}

function Performer.new(template: Model, inWorld: boolean): Performer?
	local model = template:Clone()
	-- the joints and the coats are read first, then prepare leaves loose anchored parts that only we move
	local rig = RareSetClip.capture(model, ClipLib.source(template), nil)
	local rest = model:GetPivot()
	local at, box = model:GetBoundingBox()
	-- templates have their pivot on the floor; one that does not is lifted, and a hovering one keeps its height
	local foot = math.max(0, rest.Position.Y - (at.Position.Y - box.Y / 2))
	if not StandInPose.prepare(model) then
		model:Destroy()
		return nil
	end
	local idle, trick = RareSetClip.get(rig, "Idle"), RareSetClip.get(rig, "Trick")
	local a: Performer
	local function pose(base: CFrame, clip: string?, t: number, dt: number)
		RareSetClip.pose(rig, base * CFrame.new(0, foot * a.size, 0), clip, t, { dt = dt, scale = a.size, direct = not inWorld })
	end
	a = {
		model = model, trick = TrickLogic.new(if idle then idle.len else 0, if trick then trick.len else 0), reach = 0, travel = 0, size = 1,
		step = function(base: CFrame, now: number, dt: number, near: boolean)
			local clip, t = TrickLogic.step(a.trick, now, near, math.random())
			pose(base, clip, t, dt)
		end,
		still = function(base: CFrame)
			TrickLogic.stop(a.trick)
			pose(base, "Idle", 0, 1) -- dt 1: no fade, it may be the only frame drawn
		end,
	}
	if trick then
		local from: Vector3? = nil
		for i = 0, LOOKS do
			RareSetClip.pose(rig, CFrame.identity, "Trick", trick.len * i / LOOKS, { dt = 1, direct = true })
			for n, part in rig.parts do
				local p: Vector3 = rig.cfs[n].Position
				if part.Name ~= "Root" then
					a.reach = math.max(a.reach, math.sqrt(p.X * p.X + p.Z * p.Z))
				end
				if part.Name == "Body" then
					local start = from or p
					from = start
					a.travel = math.max(a.travel, (p - start).Magnitude)
				end
			end
		end
	end
	a.still(CFrame.identity)
	return a
end

return Performer
