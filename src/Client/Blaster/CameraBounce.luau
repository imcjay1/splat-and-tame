--!strict
-- A tiny camera bounce on each shot (Cameron, 14 Dec: "remove recoil but still make the camera bounce a bit").
-- The camera is TRANSLATED a few hundredths of a stud along its own up axis and back within about 0.1 s; it is
-- never rotated and the field of view never changes, so every aim direction (crosshair, reticle, camera ray)
-- stays exactly where it was. Applied after the camera scripts each frame, so it never accumulates. Off with
-- reduced motion, and paused while a cinematic owns the camera (CameraType Scriptable).

local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Combat = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Combat")) :: any
local FeelMath = require(script.Parent.FeelMath)
local FxSettings = require(script.Parent.FxSettings)

local CameraBounce = {}

local FB = Combat.feedback
local startedAt = -1
local amp = 0
local started = false

function CameraBounce.add(crit: boolean?)
	if FxSettings.reduced() then
		startedAt = -1
		return
	end
	local a = if crit then FB.cameraBounceCritStuds else FB.cameraBounceStuds
	-- a shot during a bounce restarts it (never stacks into a bigger move)
	amp = if startedAt >= 0 and os.clock() - startedAt < FB.cameraBounceSeconds then math.max(amp, a) else a
	startedAt = os.clock()
end

local function step()
	if startedAt < 0 then
		return
	end
	local t = os.clock() - startedAt
	if t >= FB.cameraBounceSeconds then
		startedAt = -1
		return
	end
	local cam = Workspace.CurrentCamera
	if not cam or cam.CameraType == Enum.CameraType.Scriptable or FxSettings.reduced() then
		return
	end
	local dip = FeelMath.bounceAt(t, FB.cameraBounceSeconds, amp)
	-- translation only: orientation untouched, so the aim point does not move
	cam.CFrame = cam.CFrame - cam.CFrame.UpVector * dip
end

function CameraBounce.start()
	if started then
		return
	end
	started = true
	RunService:BindToRenderStep("SplatBlasterBounce", Enum.RenderPriority.Camera.Value + 1, step)
end

return CameraBounce
