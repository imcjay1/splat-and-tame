--!strict
-- The held blaster stays visible in first person (QA pass 9, v144). Roblox's camera (TransparencyController) sets
-- LocalTransparencyModifier to 1 on every part inside the character when the camera zooms in, the blaster with them.
-- Each of the local character's blaster parts puts its own modifier back to 0 when it changes: event-driven, no
-- per-frame handler (the camera only writes the modifier when the zoom crosses into or out of first person). With
-- the arm raised forward (HoldPose) the blaster sits low and to the right of the view, clear of the crosshair; the
-- arm itself still hides, as Roblox intends.

local Players = game:GetService("Players")

local FirstPersonBlaster = {}

local player = Players.LocalPlayer
local started = false

local function keepVisible(part: BasePart)
	if part:GetAttribute("FpVisible") then
		return
	end
	part:SetAttribute("FpVisible", true)
	part.LocalTransparencyModifier = 0
	part:GetPropertyChangedSignal("LocalTransparencyModifier"):Connect(function()
		if part.LocalTransparencyModifier ~= 0 then
			part.LocalTransparencyModifier = 0
		end
	end)
end

local function watchBlaster(model: Instance)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			keepVisible(d)
		end
	end
	model.DescendantAdded:Connect(function(d: Instance)
		if d:IsA("BasePart") then
			keepVisible(d)
		end
	end)
end

local function onCharacter(character: Model)
	local b = character:FindFirstChild("Blaster")
	if b then
		watchBlaster(b)
	end
	character.ChildAdded:Connect(function(c: Instance)
		if c.Name == "Blaster" then
			watchBlaster(c)
		end
	end)
end

function FirstPersonBlaster.start()
	if started then
		return
	end
	started = true
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		onCharacter(player.Character)
	end
end

return FirstPersonBlaster
