--!strict
-- The owner's view of the Summit glide. The server sets GlideStart / GlideDuration / GlideFrom /
-- GlideTo on the player, holds the root still, and teleports to the landing at the end. Here the
-- local character just swoops along the curve for those seconds. If this script is absent the
-- player still arrives, only without the swoop. Roblox runtime.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GlideMotion = require(script.Parent.GlideMotion)

local GliderClient = {}

local player = Players.LocalPlayer
-- Same names as the server's Glider.Attributes (contract request: move into World.PlayerAttributes).
local A_START, A_DURATION, A_FROM, A_TO = "GlideStart", "GlideDuration", "GlideFrom", "GlideTo"

local conn: RBXScriptConnection? = nil

local function stop()
	if conn then
		conn:Disconnect()
		conn = nil
	end
end

local function begin()
	stop()
	local start = player:GetAttribute(A_START)
	local dur = player:GetAttribute(A_DURATION)
	local from = player:GetAttribute(A_FROM)
	local to = player:GetAttribute(A_TO)
	if type(start) ~= "number" or type(dur) ~= "number" or dur <= 0 or typeof(from) ~= "Vector3" or typeof(to) ~= "Vector3" then
		return
	end
	local f = { x = from.X, y = from.Y, z = from.Z }
	local t = { x = to.X, y = to.Y, z = to.Z }
	conn = RunService.RenderStepped:Connect(function()
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if not root or not root:IsA("BasePart") then
			return
		end
		local progress = (Workspace:GetServerTimeNow() - start) / dur
		local pos, dir = GlideMotion.sample(f, t, progress)
		local p = Vector3.new(pos.x, pos.y, pos.z)
		root.CFrame = CFrame.lookAt(p, p + Vector3.new(dir.x, dir.y, dir.z))
		if progress > 1.5 then
			stop() -- the server should have moved us by now; do not fight it
		end
	end)
end

function GliderClient.start()
	player:GetAttributeChangedSignal(A_START):Connect(function()
		if player:GetAttribute(A_START) == nil then
			stop()
		else
			begin()
		end
	end)
	if player:GetAttribute(A_START) ~= nil then
		begin()
	end
end

return GliderClient
