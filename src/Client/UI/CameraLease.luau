--!strict
-- The one way client code scripts the camera (QA pass 10, v156; rules in CameraLeaseLogic). Roblox runtime.
--   local token = CameraLease.take("cinematic", 12)   -- Scriptable now; released by itself after 12 s at most
--   CameraLease.release("cinematic", token)           -- the last release puts Custom and the Humanoid back
-- The watchdog is event-driven: a change of CameraType (or of CurrentCamera) to Scriptable or Fixed with no live
-- lease is checked again after CameraLeaseLogic.WATCH seconds and restored if nothing took it meanwhile.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Logic = require(script.Parent.CameraLeaseLogic)

local CameraLease = {}

local state = Logic.new()
local started = false

local function restore()
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	cam.CameraType = Enum.CameraType.Custom
	local char = Players.LocalPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum and cam.CameraSubject ~= hum then
		cam.CameraSubject = hum
	end
end

local function check(since: number?)
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	local verdict = Logic.watch(state, cam.CameraType.Name, since, os.clock())
	if verdict == "restore" then
		warn("CameraLease: the camera was scripted with no lease: restored")
		restore()
	elseif verdict == "wait" then
		local at = since or os.clock()
		task.delay(Logic.WATCH + 0.02, function()
			check(at)
		end)
	end
end

-- Takes the camera for `owner` (Scriptable at once) for at most `timeout` seconds. Returns the lease token.
function CameraLease.take(owner: string, timeout: number): number
	CameraLease.start()
	local token = Logic.take(state, owner, os.clock(), timeout)
	local cam = Workspace.CurrentCamera
	if cam then
		cam.CameraType = Enum.CameraType.Scriptable
	end
	task.delay(timeout + 0.05, function()
		-- the lease ran out without a release: end it (restores Custom if it was the last)
		if state.leases[owner] and state.leases[owner].token == token then
			CameraLease.release(owner, token)
		end
	end)
	return token
end

-- Ends the lease; Custom and the Humanoid come back when no other lease is live.
function CameraLease.release(owner: string, token: number?)
	if Logic.release(state, owner, token) then
		restore()
	end
end

function CameraLease.held(owner: string?): boolean
	if owner then
		return state.leases[owner] ~= nil and Logic.active(state, os.clock()) and state.leases[owner] ~= nil
	end
	return Logic.active(state, os.clock())
end

function CameraLease.start()
	if started then
		return
	end
	started = true
	local conn: RBXScriptConnection? = nil
	local function hook()
		if conn then
			conn:Disconnect()
		end
		local cam = Workspace.CurrentCamera
		if cam then
			conn = cam:GetPropertyChangedSignal("CameraType"):Connect(function()
				check(nil)
			end)
			check(nil)
		end
	end
	Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(hook)
	hook()
end

return CameraLease
