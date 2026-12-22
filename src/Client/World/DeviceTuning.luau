--!strict
-- Keeps slow phones playable without the player finding Settings (22 Dec, Cameron: "ensure they can play").
--   * watches the frame rate for the first minutes (SlowLogic) and, on a device that cannot keep up, switches Low
--     effects on for THIS visit only: the saved setting is not touched, so the same account on a PC keeps its effects;
--   * a player who touches the Low effects switch has decided: it is left alone for the rest of the visit;
--   * with Low effects on, shadows go off, and animals far off or behind the camera move less often.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local SlowLogic = require(script.Parent.SlowLogic)
local ClipLib = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Clips"):WaitForChild("ClipLib")) :: any
local Client = script.Parent.Parent
local ClientState = require(Client:WaitForChild("UI"):WaitForChild("ClientState")) :: any
local FxSettings = require(Client:WaitForChild("Blaster"):WaitForChild("FxSettings")) :: any

local DeviceTuning = {}

local auto = false -- this visit was found slow
local chosen = false -- the player set the switch by hand
local shadows: boolean? = nil -- what the island lighting asked for
local kit: any = nil

local function savedLow(): boolean
	local s = ClientState.get()
	return s ~= nil and type(s.settings) == "table" and s.settings.lowEffects == true
end

local function apply()
	local low = savedLow()
	if low then
		if shadows == nil then
			shadows = Lighting.GlobalShadows
		end
		Lighting.GlobalShadows = false
	elseif shadows ~= nil then
		Lighting.GlobalShadows = shadows
		shadows = nil
	end
	if not kit then
		local mod = ClipLib.kitModule()
		local ok, m = pcall(require, mod)
		kit = if mod and ok then m else nil
	end
	if kit and type(kit.Settings) == "table" then
		local d = SlowLogic.detail(FxSettings.form(), low)
		kit.Settings.AnimateDistance = d.distance
		local detail = type(kit.Animator) == "table" and kit.Animator.Detail
		if type(detail) == "table" then
			detail.near, detail.mid = d.near, d.mid
			detail.midStep, detail.farStep, detail.unseenStep = d.midStep, d.farStep, d.unseenStep
		end
	end
end

-- Settings calls this when the player flips Low effects.
function DeviceTuning.userChose()
	chosen, auto = true, false
end

function DeviceTuning.isAuto(): boolean
	return auto
end

local function goLow()
	if chosen or savedLow() then
		return
	end
	auto = true
	ClientState.setLocal("settings.lowEffects", true)
end

function DeviceTuning.start()
	ClientState.waitForReady()
	apply()
	ClientState.onChanged("settings", function()
		if auto and not savedLow() then
			-- the server sent the saved settings again (another switch was flipped): this visit stays on Low
			task.defer(goLow)
			return
		end
		apply()
	end)
	local watch = SlowLogic.new()
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function(dt: number)
		if SlowLogic.frame(watch, dt) then
			goLow()
		end
		if watch.done then
			conn:Disconnect()
		end
	end)
	-- a rotated phone, a resized window or a tablet split view changes the device form
	while true do
		task.wait(5)
		apply()
	end
end

return DeviceTuning
