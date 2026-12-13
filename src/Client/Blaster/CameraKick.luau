--!strict
-- A small upward camera kick per shot that settles back (Config.Combat.feedback). Applied after the
-- camera scripts each frame, so it never accumulates or fights the player's own camera. Off with
-- reduced motion, and paused while a cinematic owns the camera (CameraType Scriptable).

local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Combat = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Combat")) :: any
local FeelMath = require(script.Parent.FeelMath)
local FxSettings = require(script.Parent.FxSettings)

local CameraKick = {}

local FB = Combat.feedback
local kick = 0
local started = false

function CameraKick.add(crit: boolean?)
	if FxSettings.reduced() then
		kick = 0
		return
	end
	kick = FeelMath.kickAdd(kick, if crit then FB.cameraKickCritDeg else FB.cameraKickDeg, FB.cameraKickMaxDeg)
end

local function step(dt: number)
	if kick <= 0 then
		return
	end
	kick = FeelMath.kickDecay(kick, dt, FB.cameraKickRecover)
	local cam = Workspace.CurrentCamera
	if not cam or cam.CameraType == Enum.CameraType.Scriptable or FxSettings.reduced() then
		return
	end
	cam.CFrame = cam.CFrame * CFrame.Angles(math.rad(kick), 0, 0)
end

function CameraKick.start()
	if started then
		return
	end
	started = true
	RunService:BindToRenderStep("SplatBlasterKick", Enum.RenderPriority.Camera.Value + 1, step)
end

return CameraKick
