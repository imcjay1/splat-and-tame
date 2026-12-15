--!strict
-- The blaster hold pose (pass 9, blasters9). Every character holding a blaster (a "Blaster" model from BlasterRig)
-- raises its right arm straight forward, the classic Roblox tool hold, so the nozzle points where the character
-- faces instead of swinging at the hip. Walk and idle animations keep playing on everything else.
--
-- Client-only and cosmetic: each client poses every character it sees, so everyone sees everyone's hold. It writes
-- the shoulder Motor6D's Transform in Stepped (after the Animator has applied the frame's animation, before the
-- frame is drawn), eased in and out over EASE seconds when a blaster appears or goes. One Stepped handler for all
-- characters (registered in tests/perf_budget.spec.luau); characters are found by events, never by a scan.
-- R15: RightUpperArm.RightShoulder, raised about the torso's X axis. R6: Torso["Right Shoulder"], whose joint
-- frame is turned 90 degrees, so the same raise is about its Z axis (what the old toolnone pose did).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local HoldPose = {}

local RAISE = math.rad(88) -- arm out level with the shoulder (a touch under, so it reads as relaxed)
local EASE = 0.15

type Entry = { character: Model, motor: Motor6D?, r6: boolean, weight: number }

local entries: { [Model]: Entry } = {}
local started = false

local function shoulderOf(character: Model): (Motor6D?, boolean)
	local upper = character:FindFirstChild("RightUpperArm")
	local m = upper and upper:FindFirstChild("RightShoulder")
	if m and m:IsA("Motor6D") then
		return m, false
	end
	local torso = character:FindFirstChild("Torso")
	local m6 = torso and torso:FindFirstChild("Right Shoulder")
	if m6 and m6:IsA("Motor6D") then
		return m6, true
	end
	return nil, false
end

local function track(character: Model)
	if entries[character] then
		return
	end
	local e: Entry = { character = character, motor = nil, r6 = false, weight = 0 }
	entries[character] = e
	character.Destroying:Connect(function()
		entries[character] = nil
	end)
	character.AncestryChanged:Connect(function(_, parent)
		if parent == nil then
			entries[character] = nil
		end
	end)
end

local function step(dt: number)
	for character, e in entries do
		local holding = character:FindFirstChild("Blaster") ~= nil
		local hum = character:FindFirstChildOfClass("Humanoid")
		if hum and hum.Health <= 0 then
			holding = false
		end
		local target = if holding then 1 else 0
		if e.weight == 0 and target == 0 then
			continue
		end
		local motor = e.motor
		if motor == nil or motor.Parent == nil then
			motor, e.r6 = shoulderOf(character)
			e.motor = motor
			if motor == nil then
				continue
			end
		end
		local s = math.min(1, dt / EASE)
		e.weight = if target > e.weight then math.min(1, e.weight + s) else math.max(0, e.weight - s)
		local a = RAISE * e.weight
		local raise = if e.r6 then CFrame.Angles(0, 0, a) else CFrame.Angles(a, 0, 0)
		-- the animation's shoulder swing fades out as the hold fades in
		local m = motor :: Motor6D
		m.Transform = m.Transform:Lerp(CFrame.identity, e.weight) * raise
	end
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
	RunService.Stepped:Connect(function(_t: number, dt: number)
		step(dt)
	end)
end

return HoldPose
