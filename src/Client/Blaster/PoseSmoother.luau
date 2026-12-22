--!strict
-- Smooths creature movement on the client. The server writes each creature root CFrame at about
-- 20 Hz (pen creatures about 10 Hz). Every render step this module eases the locally displayed
-- pose towards the last replicated one, so motion looks continuous on phones. Display only:
-- gameplay reads (aim point) use the smoothed pose, which is within a frame of the server's.
--
-- How it tells a new server pose from its own write: it remembers the CFrame it last wrote. If the
-- root's CFrame differs from that, replication has just overwritten it, so that is the new target.

local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World")) :: any
local Smoothing = require(script.Parent.Smoothing)
local HitStop = require(script.Parent.HitStop)

local RATE = 18
local SNAP_DISTANCE = 20
local FAR = 160 -- studs from the camera

local PoseSmoother = {}

type Entry = { root: BasePart, shown: CFrame, target: CFrame }

local entries: { [BasePart]: Entry } = {}
local started = false

local function track(model: Instance)
	if not model:IsA("Model") then
		return
	end
	local root = model.PrimaryPart
	if not root then
		-- PrimaryPart can replicate a moment after the model; try once more shortly
		task.defer(function()
			if model.Parent and model.PrimaryPart then
				track(model)
			end
		end)
		return
	end
	if entries[root] then
		return
	end
	entries[root] = { root = root, shown = root.CFrame, target = root.CFrame }
	root.Destroying:Connect(function()
		entries[root] = nil
	end)
end

local function untrack(model: Instance)
	if model:IsA("Model") and model.PrimaryPart then
		entries[model.PrimaryPart] = nil
	end
end

local function step(dt: number)
	local a = Smoothing.alpha(dt, RATE)
	local camera = Workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else Vector3.zero
	for root, e in entries do
		if not root.Parent then
			entries[root] = nil
		else
			local current = root.CFrame
			-- big1: compare with a tolerance. The engine can hand back our own write with float noise (the CFrame is
			-- re-orthonormalised on set); an exact ~= then mistook it for a new server pose, dropped the real target
			-- and the creature crawled and then snapped, which reads as violent jitter on a model that fills the screen
			if Smoothing.differs(current, e.shown) then
				e.target = current -- replication wrote a new pose
				if Smoothing.shouldSnap((current.Position - e.shown.Position).Magnitude, SNAP_DISTANCE) then
					e.shown = current
				end
			end
			-- pass 9 crit hit-stop: the shown pose holds for a few frames, then eases on
			-- 22 Dec (phones): a creature that stands still is not written at all, and one too far off to see it step
			-- is left where the server put it. Each write re-places every part of the animal.
			if e.shown ~= e.target then
				if (e.target.Position - eye).Magnitude > FAR then
					e.shown = e.target
				elseif HitStop.scale(root.Parent) > 0 then
					e.shown = e.shown:Lerp(e.target, a)
					if not Smoothing.differs(e.shown, e.target) then
						e.shown = e.target
					end
				end
				root.CFrame = e.shown
			end
		end
	end
end

function PoseSmoother.start()
	if started then
		return
	end
	started = true
	for _, inst in CollectionService:GetTagged(World.Tags.LiveCreature) do
		track(inst)
	end
	CollectionService:GetInstanceAddedSignal(World.Tags.LiveCreature):Connect(track)
	CollectionService:GetInstanceRemovedSignal(World.Tags.LiveCreature):Connect(untrack)

	-- pen creatures: models under Workspace.PenCreatures.<userId>
	task.spawn(function()
		local pens = Workspace:WaitForChild(World.Folders.PenCreatures, 60)
		if not pens then
			return
		end
		for _, d in pens:GetDescendants() do
			if d:IsA("Model") then
				track(d)
			end
		end
		pens.DescendantAdded:Connect(function(d)
			if d:IsA("Model") then
				track(d)
			end
		end)
	end)

	-- after the character scripts but before the camera, so the camera and aim see the smoothed pose
	RunService:BindToRenderStep("CreaturePoseSmoothing", Enum.RenderPriority.Camera.Value - 1, step)
end

return PoseSmoother
