--!strict
-- Puts a blaster in every player's hand on spawn. Built on the server so every player sees it.
-- Art can drop a Model named BlasterModel (with a Part "Handle" and an Attachment "Muzzle") into
-- ReplicatedStorage and it is used instead of the grey-box.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BlasterRig = {}

local function colour3(hex: number): Color3
	return Color3.fromRGB(bit32.extract(hex, 16, 8), bit32.extract(hex, 8, 8), bit32.extract(hex, 0, 8))
end

local function build(paintColour: number): Model
	local art = ReplicatedStorage:FindFirstChild("BlasterModel")
	if art and art:IsA("Model") then
		local m = art:Clone()
		m.Name = "Blaster"
		return m
	end
	local model = Instance.new("Model")
	model.Name = "Blaster"
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.5, 0.7, 2)
	handle.Color = Color3.fromRGB(60, 60, 70)
	handle.Material = Enum.Material.SmoothPlastic
	handle.Parent = model
	local tank = Instance.new("Part")
	tank.Name = "Tank"
	tank.Size = Vector3.new(0.7, 0.7, 0.9)
	tank.Color = colour3(paintColour)
	tank.Material = Enum.Material.Neon
	tank.CFrame = handle.CFrame * CFrame.new(0, 0.6, 0.2)
	tank.Parent = model
	local tankWeld = Instance.new("WeldConstraint")
	tankWeld.Part0 = handle
	tankWeld.Part1 = tank
	tankWeld.Parent = tank
	local muzzle = Instance.new("Attachment")
	muzzle.Name = "Muzzle"
	muzzle.Position = Vector3.new(0, 0, -1.2)
	muzzle.Parent = handle
	model.PrimaryPart = handle
	return model
end

local function equip(player: Player, character: Model)
	local existing = character:FindFirstChild("Blaster")
	if existing then
		existing:Destroy()
	end
	local hand = character:WaitForChild("RightHand", 5) or character:WaitForChild("Right Arm", 5)
	if not hand or not hand:IsA("BasePart") then
		return
	end
	local colour = player:GetAttribute("PaintColour")
	local model = build(if type(colour) == "number" then colour else 0xFF4F6D)
	local handle = model.PrimaryPart
	if not handle then
		model:Destroy()
		return
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
			d.Anchored = false
		end
	end
	-- sits in the palm, barrel pointing along the character's facing
	handle.CFrame = (hand :: BasePart).CFrame * CFrame.new(0, -0.6, -0.4)
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = hand :: BasePart
	weld.Part1 = handle
	weld.Parent = handle
	model.Parent = character
	character:SetAttribute("BlasterEquipped", true) -- debug aid: visible in Studio's Explorer
end

function BlasterRig.start()
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(function(character)
			task.spawn(equip, player, character)
		end)
		if player.Character then
			task.spawn(equip, player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, p in Players:GetPlayers() do
		onPlayer(p)
	end
end

return BlasterRig
