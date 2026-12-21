--!strict
-- The blaster hold pose. Every character holding a blaster (a "Blaster" model from BlasterRig) keeps its right arm
-- straight forward, so the nozzle points where the character faces. Walk and idle play on everything else.
--
-- gun11 (Cameron 21 Dec, "the gun is glitching all over the place"): the pose is an IKControl, which the engine
-- solves after the Animator. The earlier versions wrote the shoulder joint every frame (Transform, then the fixed
-- offset). Measured live on an AnimationConstraint avatar, that never reached the drawn arm (it hung 76 degrees
-- down) and, because a CFrame reads back slightly different from what was written, the raise was added on top of
-- itself again and again: up to 25 degrees of jump per frame. With IK: level, under 1 degree per frame.
-- Never write a shoulder joint here again; no per-frame handler is needed.
--
-- Client-only and cosmetic: each client poses every character it sees.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local HoldPoseLogic = require(script.Parent.HoldPoseLogic)

local HoldPose = {}

local EASE = TweenInfo.new(0.15)
local started = false

local function setHeld(character: Model, held: boolean)
	local hum = character:FindFirstChildOfClass("Humanoid")
	local ik = hum and hum:FindFirstChild("BlasterHoldIK") :: IKControl?
	if ik then
		TweenService:Create(ik, EASE, { Weight = if held then 1 else 0 }):Play()
	end
end

-- Builds the arm target once the rig is there. Sizes come from the real parts, so avatar scaling is covered.
local function build(character: Model): boolean
	local hum = character:FindFirstChildOfClass("Humanoid")
	if not hum then
		return false
	end
	if hum:FindFirstChild("BlasterHoldIK") then
		return true
	end
	local rig = HoldPoseLogic.rigOf(function(name: string): any?
		return character:FindFirstChild(name)
	end)
	if not rig then
		return false
	end
	local torso, upper, hand = rig.torso :: BasePart, rig.upper :: BasePart, rig.hand :: BasePart
	local reach = 0
	for _, p in rig.arm do
		reach += (p :: BasePart).Size.Y
	end
	local x, y, z = HoldPoseLogic.targetOffset(torso.Size.X, torso.Size.Y, upper.Size.X, upper.Size.Y, reach, rig.r6)
	local target = Instance.new("Attachment")
	target.Name = "BlasterHoldTarget"
	target.CFrame = CFrame.new(x, y, z) * CFrame.Angles(HoldPoseLogic.RAISE, 0, 0)
	target.Parent = torso
	local ik = Instance.new("IKControl")
	ik.Name = "BlasterHoldIK"
	-- R6's arm is one part: turning it is all there is to solve
	ik.Type = if rig.r6 then Enum.IKControlType.Rotation else Enum.IKControlType.Transform
	ik.ChainRoot = upper
	ik.EndEffector = hand
	ik.Target = target
	ik.SmoothTime = 0
	ik.Priority = 10
	ik.Weight = 0
	ik.Parent = hum
	hum.Died:Connect(function()
		ik.Enabled = false
	end)
	return true
end

local function track(character: Model)
	local function refresh()
		if build(character) then
			setHeld(character, character:FindFirstChild("Blaster") ~= nil)
		end
	end
	-- parts stream in one by one, so a late limb builds the pose too
	character.ChildAdded:Connect(function(child)
		if child.Name == "Blaster" or HoldPoseLogic.RIG_PARTS[child.Name] or child:IsA("Humanoid") then
			task.defer(refresh)
		end
	end)
	character.ChildRemoved:Connect(function(child)
		if child.Name == "Blaster" then
			setHeld(character, character:FindFirstChild("Blaster") ~= nil)
		end
	end)
	refresh()
end

function HoldPose.start()
	if started then
		return
	end
	started = true
	local function onPlayer(p: Player)
		p.CharacterAdded:Connect(track)
		if p.Character then
			track(p.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, p in Players:GetPlayers() do
		onPlayer(p)
	end
end

return HoldPose
