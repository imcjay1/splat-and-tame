--!strict
-- premium12: the signs of the world, alive (docs/signs12.md). Finds the Models tools/studio/world/SignsBuild.luau placed
-- (tag Sign12, attributes Kind and SignId), and gives each a show on the one shared loop (ShowLoop). Kinds: Hub (the
-- nine name signs), Board (a leaderboard's medal), Group (two hands), Plot (paws on the name plate), Stake (a waypoint's
-- signpost), Post (a plot's finger post), Trail (the paw prints). Gate boards live in GateBoards. Client only, cosmetic:
-- with nothing placed it does nothing, and every sign stands finished where it was built when it is asleep.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Boards = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Boards")
local World = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Contracts"):WaitForChild("World")) :: any
local SignSpec = require(Boards:WaitForChild("SignSpec"))
local ShowLoop = require(script.Parent.Parent.ShowLoop)
local FxKit = require(script.Parent.Parent.Parent:WaitForChild("Fx"):WaitForChild("FxKit")) :: any
local GateBoards = require(script.Parent.GateBoards)
local Motion = require(script.Parent.SignMotion)
local Rig = require(script.Parent.Rig)

local Signs = {}
Signs.TAG = "Sign12"

local NOTICE, FORGET = 52, 62 -- studs along the ground at which a hub sign notices a player, and loses interest

-- One small, budgeted burst on the beat that deserves it: at = seconds into the story, p = where (reader's frame).
local BEATS: { [string]: { at: number, p: Vector3, count: number, colour: { number } } } = {
	Storm = { at = Motion.STRIKE, p = Vector3.new(6, 11, 3), count = 10, colour = { 0xFFF6B0, 0x3FE0D0 } },
	Fuse = { at = Motion.SLAM, p = Vector3.new(0, 12, 2), count = 12, colour = { 0xFF8CC6, 0x62C0FF, 0xFFE76A } },
	Crystal = { at = 4.85, p = Vector3.new(16, 12, 2), count = 8, colour = { 0xFFFFFF, 0xC9B6FF } },
	Skills = { at = 5.8, p = Vector3.new(0, 10, 2), count = 10, colour = { 0xFFF3B0, 0xB79BFF } },
}
local SPARK = { tex = "sparkle_4pt", size = { 1.6, 0 }, life = { 0.5, 1 }, speed = { 8, 18 }, drag = 2, light = 0.7, accel = { 0, -14, 0 }, rotSpeed = { -120, 120 } }

local removers: { [Instance]: () -> () } = {}

-- Where the player is; the camera when there is no character yet.
local function eye(): Vector3?
	local char = Players.LocalPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root.Position
	end
	local cam = Workspace.CurrentCamera
	return if cam then cam.CFrame.Position else nil
end

local function attrNumber(inst: Instance, name: string, default: number): number
	local v = inst:GetAttribute(name)
	return if type(v) == "number" then v else default
end

------------------------------------------------------------------------ the nine
local function hub(model: Model, id: string): (() -> ())?
	local spec = SignSpec[id]
	if not spec then
		return nil
	end
	local frame = model:GetPivot() -- the reader's frame
	local rig = Rig.new(model)
	local pose: Rig.Pose = {}
	local period = Motion.PERIOD[id]
	-- how much it has noticed the player: eased from the moment that changed, so the pose stays a function of time
	local aware, since, from = false, -100, 0
	local function near(t: number): number
		return from + ((if aware then 1 else 0) - from) * Motion.smooth((t - since) / 0.8)
	end
	local beat = BEATS[id]
	local last = -1
	return ShowLoop.add({
		at = function()
			return frame.Position
		end,
		radius = spec.radius,
		cost = spec.cost,
		wake = function()
			rig:collect()
			aware, since, from, last = false, -100, 0, -1
		end,
		step = function(t: number, _dt: number)
			local s = t % period
			if s < last then
				rig:collect() -- once a story: a piece that streamed in late joins the next one
			end
			local aim = 0
			local p = eye()
			if p then
				local at = frame:PointToObjectSpace(p)
				local flat = math.sqrt(at.X * at.X + at.Z * at.Z)
				local now = at.Z > -4 and flat < (if aware then FORGET else NOTICE)
				if now ~= aware then
					from = near(t)
					aware, since = now, t
				end
				aim = math.clamp(at.X / 26, -1, 1)
			end
			Motion.pose(id, t, near(t), aim, pose)
			rig:apply(pose)
			if beat and last >= 0 and last < beat.at and s >= beat.at and not FxKit.low() then
				FxKit.burst(frame * beat.p, SPARK, beat.count, { colour = beat.colour, perParticle = true, priority = "ambient", radius = 1.5 })
			end
			last = s
		end,
		rest = function()
			rig:rest()
		end,
	})
end

------------------------------------------------------------------------ one motion each
type Small = { [string]: { fn: string, seed: number, mirror: boolean? } }

-- A sign whose pieces each run one of SignMotion.SMALL.
local function small(model: Model, moves: Small, radius: number, active: (() -> boolean)?): () -> ()
	local at = model:GetPivot().Position
	local rig = Rig.new(model)
	local pose: Rig.Pose = {}
	for name in moves do
		pose[name] = { 0, 0, 0, 0, 0, 0, 1 }
	end
	return ShowLoop.add({
		at = function()
			return at
		end,
		radius = radius,
		cost = 1,
		wake = function()
			rig:collect()
		end,
		step = function(t: number, _dt: number)
			local go = active == nil or active()
			for name, m in moves do
				local o = pose[name]
				if go then
					o[1], o[2], o[3], o[4], o[5], o[6] = Motion.SMALL[m.fn](t, m.seed)
					if m.mirror then
						o[1], o[5], o[6] = -o[1], -o[5], -o[6]
					end
				else
					o[1], o[2], o[3], o[4], o[5], o[6] = 0, 0, 0, 0, 0, 0
				end
			end
			rig:apply(pose)
		end,
		rest = function()
			rig:rest()
		end,
	})
end

-- The stage's number on both plates of a waypoint post: the plates are the art's own front and back faces.
local INK = Color3.fromRGB(27, 29, 66)
local HERO = Font.new("rbxasset://fonts/families/LuckiestGuy.json", Enum.FontWeight.Regular)
local function number(model: Model)
	local n = model:GetAttribute("Number")
	if type(n) ~= "number" then
		return
	end
	local function on(d: Instance)
		if not d:IsA("MeshPart") or d.Name ~= "S_Way_Stake" or d:FindFirstChild("NumberFront") then
			return
		end
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
			local gui = Instance.new("SurfaceGui")
			gui.Name = "Number" .. face.Name
			gui.Face = face
			gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			gui.PixelsPerStud = 16
			gui.LightInfluence = 0
			gui.MaxDistance = 110
			local l = Instance.new("TextLabel")
			l.Name = "Stage"
			l.BackgroundTransparency = 1
			l.Position = UDim2.fromScale(0.1, 0.27) -- the plate is 10 to 18 of the post's 24 voxels
			l.Size = UDim2.fromScale(0.8, 0.32)
			l.FontFace = HERO
			l.TextColor3 = INK
			l.TextScaled = true
			l.Text = tostring(n)
			l.Parent = gui
			gui.Parent = d
		end
	end
	for _, d in model:GetDescendants() do
		on(d)
	end
	model.DescendantAdded:Connect(on)
end

------------------------------------------------------------------------ the paw trail
local function trail(model: Model): () -> ()
	type Print = { part: BasePart, home: CFrame, along: number, up: boolean }
	local prints: { Print } = {}
	local seen: { [BasePart]: boolean } = {}
	local function collect()
		for _, c in model:GetChildren() do
			local along = c:GetAttribute("Along")
			if type(along) == "number" then
				for _, d in c:GetDescendants() do
					if d:IsA("BasePart") and not seen[d] then
						seen[d] = true
						table.insert(prints, { part = d, home = d.CFrame, along = along, up = false })
					end
				end
			end
		end
	end
	collect()
	return ShowLoop.add({
		-- the nearest print to the camera, so the trail wakes wherever along the street you are
		at = function()
			local cam = Workspace.CurrentCamera
			local from = if cam then cam.CFrame.Position else Vector3.zero
			local best, bestD = nil :: Vector3?, math.huge
			for _, p in prints do
				local d = (p.home.Position - from).Magnitude
				if d < bestD then
					best, bestD = p.home.Position, d
				end
			end
			return best
		end,
		radius = 90,
		cost = 2,
		wake = collect,
		step = function(t: number, _dt: number)
			for _, p in prints do
				local lift = Motion.trail(t, p.along)
				-- only the two or three prints under the step are touched
				if lift > 0 or p.up then
					p.up = lift > 0
					ShowLoop.move(p.part, p.home + Vector3.new(0, lift, 0))
				end
			end
		end,
		rest = function()
			for _, p in prints do
				p.up = false
				p.part.CFrame = p.home
			end
		end,
	})
end

------------------------------------------------------------------------ wiring
local function add(inst: Instance)
	if removers[inst] or not inst:IsA("Model") or not inst:IsDescendantOf(Workspace) then
		return
	end
	local kind = inst:GetAttribute("Kind")
	local seed = attrNumber(inst, "Seed", 0)
	local remove: (() -> ())? = nil
	if kind == "Hub" then
		local id = inst:GetAttribute("SignId")
		remove = if type(id) == "string" then hub(inst, id) else nil
	elseif kind == "Gate" then
		remove = GateBoards.add(inst)
	elseif kind == "Board" then
		remove = small(inst, { Medal = { fn = "Medal", seed = seed } }, 130)
	elseif kind == "Group" then
		remove = small(inst, { HandL = { fn = "Clap", seed = 0 }, HandR = { fn = "Clap", seed = 0, mirror = true } }, 110)
	elseif kind == "Plot" then
		-- the paws pat only while the owner's pets are earning; an empty plot is still
		remove = small(inst, { PawL = { fn = "Pat", seed = seed }, PawR = { fn = "Pat", seed = seed + 2.5, mirror = true } }, 100, function()
			local plot = inst:FindFirstAncestorOfClass("Model")
			return plot ~= nil and attrNumber(plot, World.PlotAttributes.Income, 0) > 0
		end)
	elseif kind == "Stake" then
		number(inst)
		remove = small(inst, { Vane = { fn = "Vane", seed = seed } }, 80)
	elseif kind == "Post" then
		remove = small(inst, { ArmCatch = { fn = "Nudge", seed = seed }, ArmPods = { fn = "Nudge", seed = seed + 1.8 } }, 90)
	elseif kind == "Trail" then
		remove = trail(inst)
	end
	if remove then
		removers[inst] = remove
	end
end

local function drop(inst: Instance)
	local remove = removers[inst]
	if remove then
		removers[inst] = nil
		remove()
	end
end

function Signs.start()
	GateBoards.start()
	CollectionService:GetInstanceAddedSignal(Signs.TAG):Connect(add)
	CollectionService:GetInstanceRemovedSignal(Signs.TAG):Connect(drop)
	for _, inst in CollectionService:GetTagged(Signs.TAG) do
		add(inst)
	end
end

return Signs
