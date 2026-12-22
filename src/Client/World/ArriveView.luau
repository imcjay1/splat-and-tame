--!strict
-- hub13: after a portal, a map jump or the way home the camera used to keep looking where it looked before, often at a
-- wall. When the player is suddenly somewhere else, it is put behind them once, looking the way they face; from there
-- it is theirs as always. Never while a cinematic has the camera. Roblox runtime.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local World = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Contracts"):WaitForChild("World"))

local CameraLease = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("CameraLease")) :: any

local ArriveView = {}

local JUMP = 70 -- studs between two looks: no run, fall or bounce is that fast
local EVERY = 0.1
local BACK, UP = 14, 7

-- A waypoint post is only drawn (no ray finds it), and one stands beside every pad a player lands on.
local function postIn(head: Vector3, back: Vector3): boolean
	local flat = Vector3.new(back.X, 0, back.Z)
	for _, m in CollectionService:GetTagged("Sign12") do
		if m.Name == "Waypost12" and m:IsA("Model") then
			local d = m:GetPivot().Position - head
			d = Vector3.new(d.X, 0, d.Z)
			if d.Magnitude < BACK + 6 then
				local along = math.clamp(d:Dot(flat) / flat:Dot(flat), 0, 1.15)
				if along > 0.05 and (d - flat * along).Magnitude < 5 then
					return true
				end
			end
		end
	end
	return false
end

-- Behind the player, or a little to one side when a post or a tree would stand in the way.
local TURNS = { 0, 30, -30, 55, -55, 80, -80 }
local function view(head: Vector3, look: Vector3, char: Model): CFrame
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char }
	for _, turn in TURNS do
		local back = CFrame.Angles(0, math.rad(turn), 0):VectorToWorldSpace(-look) * BACK + Vector3.new(0, UP - 2, 0)
		if not Workspace:Spherecast(head, 1.5, back, params) and not postIn(head, back) then
			return CFrame.lookAt(head + back, head)
		end
	end
	return CFrame.lookAt(head - look * BACK + Vector3.new(0, UP - 2, 0), head)
end

-- Roblox's camera keeps its own direction now and a CFrame written while it runs is gone the next frame (22 Dec; it
-- lives in StarterPlayer.PlayerModule). It does take the view it finds when it is handed the camera, so it is handed it.
local function setView(cam: Camera, cf: CFrame)
	local token = CameraLease.take("arrive", 0.5)
	cam.CFrame = cf
	RunService.PreRender:Wait()
	RunService.PreRender:Wait()
	CameraLease.release("arrive", token)
end

-- Home through a portal: out of the doorway on foot, the camera straight behind (Roblox pulls it in while the arch is in
-- the way and lets it out again as the player leaves). The player's own stick, keys or jump end the steps at once.
local WALK_SECONDS = 1.5
local STAY = 0.6 -- a stick still held this long after the door takes over again (the camera is behind them by now)
local controls: any = nil
local function pushing(): boolean
	if controls == nil then
		local ps = Players.LocalPlayer:FindFirstChild("PlayerScripts")
		local pm = (ps and ps:FindFirstChild("PlayerModule")) or StarterPlayer:FindFirstChild("PlayerModule")
		local ok, c = pcall(function()
			return (require :: any)(pm):GetControls()
		end)
		controls = if ok then c else false
	end
	if not controls then
		return false
	end
	local ok, v = pcall(function()
		return controls:GetMoveVector()
	end)
	return ok and typeof(v) == "Vector3" and v.Magnitude > 0.1
end

local walking = false
local function walkOut(target: Vector3)
	local t0 = os.clock()
	local out: Vector3? = nil
	local released = false -- they walked in with the stick held: that push is not a wish to stop
	walking = true
	local turned = false
	while os.clock() - t0 < WALK_SECONDS do
		local char = Players.LocalPlayer.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if root and root:IsA("BasePart") and hum then
			local way = Vector3.new(target.X - root.Position.X, 0, target.Z - root.Position.Z)
			if way.Magnitude < 40 then -- the move has reached this machine
				out = out or way.Unit
				if way.Magnitude < 1 then
					break
				end
				local push = pushing()
				released = released or not push
				if push and (released or os.clock() - t0 > STAY) then
					break
				end
				local cam = Workspace.CurrentCamera
				if not turned and cam and cam.CameraType == Enum.CameraType.Custom then
					turned = true
					local head = root.Position + Vector3.new(0, 2, 0)
					task.spawn(setView, cam, CFrame.lookAt(head - (out :: Vector3) * BACK + Vector3.new(0, UP - 2, 0), head))
				end
				hum:MoveTo(target)
			end
		end
		task.wait()
	end
	walking = false
end

function ArriveView.start()
	local player = Players.LocalPlayer
	player:GetAttributeChangedSignal(World.PlayerAttributes.WalkOut):Connect(function()
		local target = player:GetAttribute(World.PlayerAttributes.WalkOut)
		if typeof(target) == "Vector3" then
			walkOut(target)
		end
	end)
	local last: Vector3? = nil
	while true do
		task.wait(EVERY)
		local char = Players.LocalPlayer.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local cam = Workspace.CurrentCamera
		if root and root:IsA("BasePart") and cam then
			local p = root.Position
			if last and not walking and (p - last).Magnitude > JUMP and cam.CameraType == Enum.CameraType.Custom then
				local look = root.CFrame.LookVector
				local flat = Vector3.new(look.X, 0, look.Z)
				if flat.Magnitude > 0.1 then
					setView(cam, view(p + Vector3.new(0, 2, 0), flat.Unit, char :: Model))
				end
			end
			last = p
		else
			last = nil
		end
	end
end

return ArriveView
