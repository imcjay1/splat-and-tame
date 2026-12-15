--!strict
-- Puts the player's paint blaster in their right hand. Built on the server, so every player sees everyone's.
--
-- Pass 9 (blasters9): the held model is the player's equipped tier (player attribute BlasterTier, set by
-- BlasterTierService; Config.Blasters), a voxel paint blaster instead of the old grey box:
--   * art: the uploaded W_ MeshParts when the kit manifest has their mesh ids (KitLoader, ServerStorage.Kit), else
--     Parts from BlasterArt's merged boxes (the same voxel shapes), so it never falls back to a square;
--   * the tank glows Neon in the tier's paint colour;
--   * a Motor6D "BlasterGrip" joins the Handle (at the model's grip socket) to the hand at the rig's own
--     RightGripAttachment (R15 RightHand, R6 Right Arm), the way Roblox tools are held: the nozzle runs along the
--     hand's -Y, so with the arm raised by the client's HoldPose it points forward;
--   * Attachment "Muzzle" at the nozzle mouth: BlasterController fires paint from it.
-- An art override still works: a Model named BlasterModel in ReplicatedStorage (with a Part "Handle" and an
-- Attachment "Muzzle") is used for every tier.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World")) :: any
local BlasterBuild = require(Shared:WaitForChild("Art"):WaitForChild("BlasterBuild"))
local BlasterTiers = require(Shared:WaitForChild("Logic"):WaitForChild("BlasterTiers"))

local BlasterRig = {}

local GRIP_NAME = "BlasterGrip"
local HUB_PALETTE = "hub" -- every W_ piece is painted from the hub atlas
-- R15 rigs without a RightGripAttachment (custom avatars): the attachment Roblox ships, in RightHand space
local R15_GRIP = CFrame.new(0, -0.15, 0) * CFrame.Angles(-math.pi / 2, 0, 0)
local R6_TURN = CFrame.Angles(-math.pi / 2, 0, 0)
local R6_GRIP = CFrame.new(0, -1, 0) * R6_TURN

local kit: { loader: any, manifest: any }? = nil
local kitTried = false

local function colour3(hex: number): Color3
	return Color3.fromRGB(bit32.extract(hex, 16, 8), bit32.extract(hex, 8, 8), bit32.extract(hex, 0, 8))
end

local function kitModules(): { loader: any, manifest: any }?
	if kitTried then
		return kit
	end
	kitTried = true
	local folder = ServerStorage:FindFirstChild("Kit")
	local loader = folder and folder:FindFirstChild("KitLoader")
	local manifest = folder and folder:FindFirstChild("Manifest")
	if loader and manifest and loader:IsA("ModuleScript") and manifest:IsA("ModuleScript") then
		local ok, res = pcall(function()
			return { loader = require(loader) :: any, manifest = require(manifest) :: any }
		end)
		if ok then
			kit = res
		end
	end
	return kit
end

-- The uploaded meshes for a W_ piece, scaled and welded to a Handle at the grip; nil while any part has no mesh.
local function fromMeshes(kitId: string, paint: Color3, scale: number): Model?
	local k = kitModules()
	if not k then
		return nil
	end
	local ok, asset = pcall(k.loader.asset, k.manifest, kitId)
	if not ok or asset == nil or type(asset.parts) ~= "table" then
		return nil
	end
	for _, p in asset.parts do
		if not p.meshId then
			return nil
		end
	end
	local holder = Instance.new("Folder")
	local built: any = nil
	local okSpawn = pcall(function()
		built = k.loader.spawn(k.manifest, kitId, HUB_PALETTE, CFrame.new(), holder, { collision = false })
	end)
	if not okSpawn or built == nil or built:GetAttribute("Placeholder") then
		holder:Destroy()
		return nil
	end
	local model = built :: Model
	model.Parent = nil
	holder:Destroy()
	model.Name = "Blaster"
	if scale ~= 1 then
		model:ScaleTo(scale) -- about the WorldPivot, the footprint's bottom centre (= the sockets' origin)
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.Material == Enum.Material.Neon then
			d.Color = paint
		end
	end
	BlasterBuild.handle(kitId, scale, model)
	BlasterBuild.weld(model, false)
	return model
end

local function build(tierId: string): (Model, string)
	local art = ReplicatedStorage:FindFirstChild("BlasterModel")
	if art and art:IsA("Model") and art.PrimaryPart then
		local m = art:Clone()
		m.Name = "Blaster"
		BlasterBuild.weld(m, false)
		return m, "override"
	end
	local cfg = Config.Blasters
	local tier = BlasterTiers.tier(cfg, tierId) or BlasterTiers.tier(cfg, cfg.starter)
	local paint = colour3(tier.paintColour)
	local m = fromMeshes(tier.kitId, paint, cfg.holdScale)
	if m then
		return m, "mesh"
	end
	return BlasterBuild.fromBoxes(tier.kitId, paint, cfg.holdScale, false), "boxes"
end

local function handPart(character: Model): (BasePart?, CFrame)
	local hand = character:FindFirstChild("RightHand")
	local r15 = true
	if not (hand and hand:IsA("BasePart")) then
		hand = character:FindFirstChild("Right Arm")
		r15 = false
	end
	if not (hand and hand:IsA("BasePart")) then
		return nil, CFrame.new()
	end
	local att = hand:FindFirstChild("RightGripAttachment")
	if att and att:IsA("Attachment") then
		-- R6's grip attachment points down the arm, so the nozzle pointed straight up (QA pass 9, v144: +87.9 degrees);
		-- the same turn R6_GRIP carries lays it forward
		return hand, if r15 then att.CFrame else att.CFrame * R6_TURN
	end
	return hand, if r15 then R15_GRIP else R6_GRIP
end

local equipping: { [Model]: number } = {}

local function equip(player: Player, character: Model)
	local token = (equipping[character] or 0) + 1
	equipping[character] = token
	-- wait for the hand (R15 or R6) before taking the old blaster out, so there is never a frame with none
	local hand: BasePart? = nil
	local grip = CFrame.new()
	local deadline = os.clock() + 8
	while os.clock() < deadline do
		hand, grip = handPart(character)
		if hand or character.Parent == nil then
			break
		end
		task.wait(0.1)
	end
	if not hand or equipping[character] ~= token or character.Parent == nil then
		return
	end
	local tierId = player:GetAttribute(World.PlayerAttributes.BlasterTier)
	local model, source = build(if type(tierId) == "string" then tierId else Config.Blasters.starter)
	if equipping[character] ~= token or character.Parent == nil then
		model:Destroy()
		return
	end
	local handle = model.PrimaryPart :: BasePart
	local existing = character:FindFirstChild("Blaster")
	if existing then
		existing:Destroy()
	end
	handle.CFrame = (hand :: BasePart).CFrame * grip
	local motor = Instance.new("Motor6D")
	motor.Name = GRIP_NAME
	motor.Part0 = hand
	motor.Part1 = handle
	motor.C0 = grip
	motor.C1 = CFrame.new()
	motor.Parent = handle
	model:SetAttribute("Tier", if type(tierId) == "string" then tierId else Config.Blasters.starter)
	model:SetAttribute("Source", source) -- debug aid: mesh, boxes or override (visible in Studio's Explorer)
	model.Parent = character
	character:SetAttribute("BlasterEquipped", true)
end

function BlasterRig.refresh(player: Player)
	local character = player.Character
	if character then
		task.spawn(equip, player, character)
	end
end

function BlasterRig.start()
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(function(character)
			task.spawn(equip, player, character)
		end)
		player:GetAttributeChangedSignal(World.PlayerAttributes.BlasterTier):Connect(function()
			BlasterRig.refresh(player)
		end)
		if player.Character then
			task.spawn(equip, player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, p in Players:GetPlayers() do
		onPlayer(p)
	end
	Players.PlayerRemoving:Connect(function(player)
		if player.Character then
			equipping[player.Character] = nil
		end
	end)
end

return BlasterRig
