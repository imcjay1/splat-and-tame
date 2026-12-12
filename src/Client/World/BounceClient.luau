--!strict
-- Applies bounce pad launches on the owning client. The server validates the touch (on the pad,
-- cooldown) and sends BounceLaunch; the client owns its character's physics, so it writes the
-- velocity, forces a Freefall/Jumping state so ground friction and the walk controller do not eat
-- it, and re-applies the horizontal part each physics step until landing or about 1.5 s. Roblox runtime.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Contracts = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Contracts")
local Net = require(Contracts:WaitForChild("Net")) :: any

local BounceArc = require(script.Parent.BounceArc)

local BounceClient = {}

local player = Players.LocalPlayer
local conn: RBXScriptConnection? = nil
local started = false

local function stopHold()
	if conn then
		conn:Disconnect()
		conn = nil
	end
end

local function launch(raw: Vector3)
	local v = BounceArc.clamp({ x = raw.X, y = raw.Y, z = raw.Z })
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not v or not root or not root:IsA("BasePart") or not hum or hum.Health <= 0 then
		return
	end
	stopHold()
	hum:ChangeState(Enum.HumanoidStateType.Jumping)
	root.AssemblyLinearVelocity = Vector3.new(v.x, v.y, v.z)
	local t0 = os.clock()
	conn = RunService.Stepped:Connect(function()
		local live = player.Character
		local r = live and live:FindFirstChild("HumanoidRootPart")
		local h = live and live:FindFirstChildOfClass("Humanoid")
		if live ~= char or not r or not r:IsA("BasePart") or not h or h.Health <= 0 then
			stopHold()
			return
		end
		local cur = r.AssemblyLinearVelocity
		local grounded = h.FloorMaterial ~= Enum.Material.Air
		local nextV = BounceArc.step(v, { x = cur.X, y = cur.Y, z = cur.Z }, os.clock() - t0, grounded)
		if not nextV then
			stopHold()
			return
		end
		r.AssemblyLinearVelocity = Vector3.new(nextV.x, nextV.y, nextV.z)
	end)
end

function BounceClient.start()
	if started then
		return
	end
	started = true
	Net.onEvent("BounceLaunch", function(velocity: any)
		if typeof(velocity) == "Vector3" then
			launch(velocity)
		end
	end)
	player.CharacterRemoving:Connect(stopHold)
end

return BounceClient
