--!strict
-- Controller for the loading screen and title intro (Roblox runtime). Intro.client starts it as early as it can.
-- Flow: build the screen -> preload real assets while tips rotate -> the player's data arrives (ClientState) or the
-- 8 s timeout passes -> "Tap to play" -> whoosh, logo slides up, iris closes on the sky -> IntroSignal fires.
-- Skip rules (IntroModel.mode): skipCinematics or a rejoin in the same server fades out fast; reducedMotion crossfades.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local UI = script.Parent.Parent:WaitForChild("UI")
local Audio = require(UI:WaitForChild("Audio"))
local Motion = require(UI:WaitForChild("Motion"))

local IntroCopy = require(script.Parent.IntroCopy)
local IntroLoader = require(script.Parent.IntroLoader)
local IntroModel = require(script.Parent.IntroModel)
local IntroSignal = require(script.Parent.IntroSignal)
local IntroView = require(script.Parent.IntroView)

local IntroRun = {}

local player = Players.LocalPlayer
local started = false

-- A rejoin in the same server cannot be seen from the client alone: the server (or a teleport) marks the player.
-- Request to the orchestrator: set player attribute "SplatRejoin" = true when a userId joins a server it already joined.
local function isRejoin(): boolean
	if player:GetAttribute("SplatRejoin") == true then
		return true
	end
	local ok, data = pcall(function()
		return game:GetService("TeleportService"):GetLocalPlayerTeleportData()
	end)
	return ok and type(data) == "table" and (data :: any).skipIntro == true
end

function IntroRun.start()
	if started then
		return
	end
	started = true
	IntroSignal.set("active")

	local flags: IntroModel.Flags = {
		skipCinematics = false,
		reducedMotion = false,
		systemReduced = (function(): boolean
			local ok, v = pcall(function()
				return (GuiService :: any).ReducedMotionEnabled
			end)
			return ok and v == true
		end)(),
		rejoin = isRejoin(),
	}

	local view = IntroView.new(player:WaitForChild("PlayerGui"), IntroModel.mode(flags))
	local loader = IntroLoader.start()
	local tips = IntroModel.newTips(#IntroCopy.tips, os.time() % 100000)
	local progress = IntroModel.newProgress()
	local t0 = os.clock()
	local dataReady = false
	local promptShown = false
	local finished = false
	local conn: RBXScriptConnection? = nil

	view.setTip(IntroCopy.tips[IntroModel.currentTip(tips)], true)
	view.playIn()

	local function release()
		if finished then
			return
		end
		finished = true
		if conn then
			conn:Disconnect()
			conn = nil
		end
		local kind = IntroModel.mode(flags)
		view.exit(kind, function()
			IntroSignal.set("revealing")
		end, function()
			IntroSignal.set("done")
		end)
	end

	-- the player's data: also where skipCinematics and reducedMotion come from
	task.spawn(function()
		local ok, state = pcall(function()
			local ClientState = require(UI:WaitForChild("ClientState")) :: any
			return ClientState.waitForReady()
		end)
		if not ok or type(state) ~= "table" then
			return -- the timeout still lets the player in
		end
		local s: any = state.settings
		if type(s) == "table" then
			flags.skipCinematics = s.skipCinematics == true
			flags.reducedMotion = s.reducedMotion == true
			if flags.reducedMotion then
				Motion.setReduced(true)
			end
		end
		dataReady = true
		if not finished and not IntroModel.needsTap(IntroModel.mode(flags)) then
			-- skipped: let the pop-in read for a beat, then fade
			task.delay(math.max(0, 0.5 - (os.clock() - t0)), release)
		end
	end)

	-- a rejoin skips straight away, without waiting for data
	if not IntroModel.needsTap(IntroModel.mode(flags)) then
		task.delay(0.4, release)
	end

	local lastShown = -1
	conn = RunService.Heartbeat:Connect(function(dt: number)
		if finished then
			return
		end
		local elapsed = os.clock() - t0
		local target = IntroModel.target(loader.fraction(), dataReady)
		local shown = IntroModel.stepProgress(progress, dt, target, elapsed)
		if math.abs(shown - lastShown) >= 0.002 or shown >= 1 then
			lastShown = shown
			view.setProgress(shown)
		end
		if not promptShown and IntroModel.stepTips(tips, dt) then
			view.setTip(IntroCopy.tips[IntroModel.currentTip(tips)])
		end
		if not promptShown and IntroModel.needsTap(IntroModel.mode(flags)) and IntroModel.ready({ elapsed = elapsed, shown = shown, dataReady = dataReady }) then
			promptShown = true
			view.showPrompt(function()
				Audio.play("uiClick", 0.5)
				if IntroModel.mode(flags) == "full" then
					Audio.play("orbitWhoosh", 0.8)
				end
				release()
			end)
		end
	end)
end

return IntroRun
