--!strict
-- hub13: after a portal, a map jump or the way home the camera used to keep looking where it looked before, often at a
-- wall. When the player is suddenly somewhere else, it is put behind them once, looking the way they face; from there
-- it is theirs as always. Never while a cinematic has the camera. Roblox runtime.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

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

function ArriveView.start()
	local last: Vector3? = nil
	while true do
		task.wait(EVERY)
		local char = Players.LocalPlayer.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local cam = Workspace.CurrentCamera
		if root and root:IsA("BasePart") and cam then
			local p = root.Position
			if last and (p - last).Magnitude > JUMP and cam.CameraType == Enum.CameraType.Custom then
				local look = root.CFrame.LookVector
				local flat = Vector3.new(look.X, 0, look.Z)
				if flat.Magnitude > 0.1 then
					cam.CFrame = view(p + Vector3.new(0, 2, 0), flat.Unit, char :: Model)
				end
			end
			last = p
		else
			last = nil
		end
	end
end

return ArriveView
