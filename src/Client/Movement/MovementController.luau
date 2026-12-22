--!strict
-- Sprint and auto-run on the client (14 Dec, owner: "Allow players to sprint, and have a auto run for phone and tablet
-- players"). Roblox runtime; the rules are SprintLogic and AutoRunLogic, the button spots MovementLayout.
--
-- Sprint (no stamina): PC holds LeftShift (Roblox's shift lock moves to Config.Movement.shiftLockKeys); console clicks
-- L3 (sprints until the stick rests); touch taps the sprint tile; Settings has "Always sprint" (the same flag as the
-- touch tile). On PC there are no on-screen buttons (design note docs/ui_polish8.md). The client only asks: the
-- server writes WalkSpeed (SetSprint). Firing never cancels sprint. While sprinting on the ground the camera widens by
-- sprintFovKick (eased, skipped with Reduce motion) and a light dust puff trails the feet (skipped with Low effects).
--
-- Auto-run: a tap on the touch tile or R (never a join; the Settings row only remembers the feature and lights the
-- tile, and turning it off stops a run). The character runs along the camera's flat forward
-- while the stick is released; any stick or key input steers; jump works as normal. A panel, popup, centre moment or
-- cinematic pauses it; being blocked on the ground for over wallSeconds stops it; dying stops it.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local AutoRunLogic = require(script.Parent.AutoRunLogic)
local MovementSettings = require(script.Parent.MovementSettings)
local SettingSync = require(script.Parent.SettingSync)
local SprintLogic = require(script.Parent.SprintLogic)
local TouchButtons = require(script.Parent.TouchButtons)

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Net = require(Shared:WaitForChild("Contracts"):WaitForChild("Net")) :: any

local UI = script.Parent.Parent:WaitForChild("UI")
local BlasterLink = require(UI:WaitForChild("BlasterLink")) :: any
local Motion = require(UI:WaitForChild("Motion")) :: any

local MovementController = {}

local cfg = Config.Movement
local player = Players.LocalPlayer

local started = false
local keyHeld = false
local pad = SprintLogic.newPad()
local sender = SprintLogic.newSender()
local auto = AutoRunLogic.new()
local controls: any = nil
local fovApplied = 0
local dust: ParticleEmitter? = nil
local lastButtons = -10
-- PlayerData v4: settings.alwaysSprint (the sprint toggle) and settings.autoRun ("uses auto-run": a highlighted tile,
-- never a run on join) are restored on join and saved on change
local SAVE_INTERVAL = 0.6 -- SetSetting allows 2/s (burst 4), shared with the other settings
local sync: SettingSync.State? = nil -- nil until the saved values have been restored
local ClientState: any = nil
do
	local mod = UI:FindFirstChild("ClientState")
	if mod and mod:IsA("ModuleScript") then
		local ok, m = pcall(require, mod)
		if ok then
			ClientState = m
		end
	end
end

-- A tap on the tile or R: the only ways a run starts. Starting one also remembers that the player uses auto-run.
local function toggleAutoRun()
	AutoRunLogic.toggle(auto)
	local on = AutoRunLogic.isOn(auto)
	MovementSettings.set("autoRun", on)
	if on then
		MovementSettings.set("autoRunUsed", true)
	end
end

-- Roblox's shift lock listens to a BoundKeys StringValue under its MouseLockController; moving it off LeftShift
-- frees the key for sprint. If the PlayerModule is forked or missing, sprint still wins (its action sinks LeftShift).
local function moveShiftLock()
	local ps = player:WaitForChild("PlayerScripts", 15)
	local pm = ps and ps:WaitForChild("PlayerModule", 15)
	local cm = pm and pm:WaitForChild("CameraModule", 15)
	local mlc = cm and cm:WaitForChild("MouseLockController", 15)
	local bk = mlc and mlc:WaitForChild("BoundKeys", 15)
	if bk and bk:IsA("StringValue") then
		bk.Value = cfg.shiftLockKeys
	end
end

local function findControls()
	local ps = player:WaitForChild("PlayerScripts", 15)
	-- (newer Roblox keeps the module in StarterPlayer; without it auto-run never saw the stick)
	local pm: Instance? = game:GetService("StarterPlayer"):FindFirstChild("PlayerModule") or (ps and ps:WaitForChild("PlayerModule", 15))
	if pm and pm:IsA("ModuleScript") then
		local ok, mod = pcall(require, pm)
		if ok and type(mod) == "table" and mod.GetControls then
			local ok2, c = pcall(function()
				return mod:GetControls()
			end)
			if ok2 then
				controls = c
			end
		end
	end
end

local function moveVector(): Vector3
	if controls then
		local ok, v = pcall(function()
			return controls:GetMoveVector()
		end)
		if ok and typeof(v) == "Vector3" then
			return v
		end
	end
	return Vector3.zero
end

local function buildDust(char: Model)
	dust = nil
	if not cfg.sprintDust then
		return
	end
	local root = char:WaitForChild("HumanoidRootPart", 10)
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not root or not root:IsA("BasePart") or not hum then
		return
	end
	local att = Instance.new("Attachment")
	att.Name = "SprintDust"
	att.Position = Vector3.new(0, -(root.Size.Y / 2 + hum.HipHeight) + 0.3, 0)
	att.Parent = root
	local e = Instance.new("ParticleEmitter")
	e.Name = "SprintDust"
	e.Texture = "rbxasset://textures/particles/smoke_main.dds" -- engine built-in, nothing to upload
	e.Color = ColorSequence.new(Color3.fromRGB(240, 232, 214))
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) })
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1.6) })
	e.Lifetime = NumberRange.new(0.3, 0.5)
	e.Rate = 14
	e.Speed = NumberRange.new(1.5, 3)
	e.SpreadAngle = Vector2.new(70, 20)
	e.EmissionDirection = Enum.NormalId.Top
	e.Drag = 4
	e.LightInfluence = 1
	e.Enabled = false
	e.Parent = att
	dust = e
end

local function feel(dt: number, show: boolean)
	local cam = Workspace.CurrentCamera
	-- a cinematic owns the camera while it is Scriptable; leave its FieldOfView alone (our offset stays recorded)
	if cam and cam.CameraType ~= Enum.CameraType.Scriptable then
		local target = if show and not Motion.isReduced() then cfg.sprintFovKick else 0
		local nextFov = SprintLogic.ease(fovApplied, target, dt, cfg.sprintFovSeconds)
		if nextFov ~= fovApplied then
			-- additive: whatever else set the FieldOfView keeps it, we only add or remove our kick
			cam.FieldOfView += nextFov - fovApplied
			fovApplied = nextFov
		end
	end
	local d = dust
	if d and d.Parent then
		local on = show and not Motion.isLowEffects()
		if d.Enabled ~= on then
			d.Enabled = on
		end
	end
end

local function step(dt: number)
	local now = os.clock()
	local mv = moveVector()
	local steering = AutoRunLogic.steering(mv.X, mv.Z, cfg.autoRun.stickDeadzone)

	SprintLogic.padStep(pad, steering, dt, cfg.padLatchIdleSeconds)
	local want = SprintLogic.wants({ keyHeld = keyHeld, toggle = MovementSettings.get("sprintToggle"), padLatch = pad.latch })
	if SprintLogic.shouldSend(sender, want, now, cfg.sendInterval) then
		Net.send("SetSprint", want)
	end

	local blocked = BlasterLink.isLocked()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local grounded, horiz = false, 0
	if hum and root and root:IsA("BasePart") and hum.Health > 0 then
		local v = root.AssemblyLinearVelocity
		horiz = Vector3.new(v.X, 0, v.Z).Magnitude
		grounded = hum.FloorMaterial ~= Enum.Material.Air
		local cmd = AutoRunLogic.step(auto, {
			blocked = blocked or root.Anchored or hum.Sit, -- gliding anchors the root
			steering = steering,
			grounded = grounded,
			speed = horiz,
			walkSpeed = hum.WalkSpeed,
			dt = dt,
		}, cfg.autoRun)
		if cmd == "Forward" then
			local cam = Workspace.CurrentCamera
			if cam then
				local look = cam.CFrame.LookVector
				local flat = Vector3.new(look.X, 0, look.Z)
				if flat.Magnitude > 1e-3 then
					-- runs after Roblox's ControlModule (it moved us by the released stick, i.e. not at all)
					hum:Move(flat.Unit, false)
				end
			end
		end
	end
	MovementSettings.set("autoRun", AutoRunLogic.isOn(auto))

	feel(dt, SprintLogic.showFeel(want, grounded, horiz, cfg.baseWalkSpeed * 0.5))

	local sy = sync
	if sy then
		local key, value = SettingSync.next(sy, SettingSync.saveable({
			sprintToggle = MovementSettings.get("sprintToggle"), autoRunUsed = MovementSettings.get("autoRunUsed"),
		}), now, SAVE_INTERVAL)
		if key ~= nil and value ~= nil then
			Net.send("SetSetting", key, value)
			pcall(ClientState.setLocal, "settings." .. key, value)
		end
	end

	if now - lastButtons > 0.25 then
		lastButtons = now
		TouchButtons.update(not blocked)
	end
end

-- On join: wait for the first snapshot and the first character, then bring back Always sprint and the auto-run
-- highlight. A run is never restored (coordinator, 14 Dec: it would run new sessions off ledges or onto the tutorial
-- bridge before the player has looked around); it starts only with a tap or R.
local function restoreSaved()
	if not ClientState then
		return
	end
	local ok, state = pcall(ClientState.waitForReady)
	if not ok or type(state) ~= "table" then
		return
	end
	while not player.Character do
		player.CharacterAdded:Wait()
	end
	task.wait() -- let onCharacter's stop run first
	local flags = SettingSync.restore(state.settings)
	MovementSettings.set("sprintToggle", flags.sprintToggle)
	MovementSettings.set("autoRunUsed", flags.autoRunUsed)
	sync = SettingSync.new(SettingSync.saveable(flags))
end

local function onCharacter(char: Model)
	AutoRunLogic.stop(auto, "Respawn")
	MovementSettings.set("autoRun", false)
	pad.latch = false
	task.spawn(buildDust, char)
	local hum = char:WaitForChild("Humanoid", 10)
	if hum and hum:IsA("Humanoid") then
		hum.Died:Connect(function()
			AutoRunLogic.stop(auto, "Died")
		end)
	end
end

function MovementController.start()
	if started then
		return
	end
	started = true

	ContextActionService:BindActionAtPriority("SplatSprint", function(_, state: Enum.UserInputState)
		if state == Enum.UserInputState.Begin then
			keyHeld = true
		elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
			keyHeld = false
		end
		return Enum.ContextActionResult.Sink -- shift lock never sees LeftShift
	end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.LeftShift)

	ContextActionService:BindAction("SplatSprintPad", function(_, state: Enum.UserInputState)
		if state == Enum.UserInputState.Begin then
			SprintLogic.padClick(pad)
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.ButtonL3)

	ContextActionService:BindAction("SplatAutoRun", function(_, state: Enum.UserInputState)
		if state == Enum.UserInputState.Begin then
			toggleAutoRun()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.R)

	TouchButtons.start(function()
		MovementSettings.set("sprintToggle", not MovementSettings.get("sprintToggle"))
	end, toggleAutoRun)
	MovementSettings.onChanged(function(key: string, on: boolean)
		if key == "autoRunUsed" then
			if not on then
				AutoRunLogic.stop(auto, "Toggle") -- the Settings row off also ends a run; on never starts one
			end
			TouchButtons.setHighlight("autoRun", on)
			return
		end
		TouchButtons.setState(if key == "sprintToggle" then "sprint" else key, on)
	end)

	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end
	task.spawn(moveShiftLock)
	task.spawn(findControls)
	task.spawn(restoreSaved)

	-- just after Roblox's ControlModule (Input priority), so an auto-run Move is the one that sticks this frame
	RunService:BindToRenderStep("SplatMovement", Enum.RenderPriority.Input.Value + 1, step)
end

return MovementController
