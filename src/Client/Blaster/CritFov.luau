--!strict
-- The crit FOV punch (pass 9 game feel): on a crit the camera widens by Config.Combat.feedback.critFovPunch degrees
-- at once and eases back over critFovSeconds. Kept apart from CameraBounce, which only ever translates the camera.
-- Additive (it adds and removes only its own offset, so Movement's sprint kick and the cinematics keep theirs);
-- the screen centre's ray never moves, and the touch crosshair just above centre drifts by a fraction of a degree
-- for 0.2 s. Off with reduced motion; paused while a cinematic owns the camera (CameraType Scriptable).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Combat = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Combat")) :: any
local FxSettings = require(script.Parent.FxSettings)
local JuiceMath = require(script.Parent.JuiceMath)

local CritFov = {}

local FB = Combat.feedback
local startedAt = -1
local applied = 0
local started = false

function CritFov.punch()
	if FxSettings.reduced() then
		return
	end
	startedAt = os.clock()
end

local function step()
	local cam = Workspace.CurrentCamera
	if not cam or cam.CameraType == Enum.CameraType.Scriptable then
		return -- the cinematic owns the FOV; our offset stays recorded and comes off afterwards
	end
	local want = 0
	if startedAt >= 0 and not FxSettings.reduced() then
		want = JuiceMath.fovPunch(os.clock() - startedAt, FB.critFovSeconds, FB.critFovPunch)
		if want <= 0 then
			startedAt = -1
		end
	end
	if want ~= applied then
		cam.FieldOfView += want - applied
		applied = want
	end
end

function CritFov.start()
	if started then
		return
	end
	started = true
	RunService:BindToRenderStep("SplatCritFov", Enum.RenderPriority.Camera.Value + 2, step)
end

return CritFov
