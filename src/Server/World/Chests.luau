--!strict
-- Paint Chests. BuildStages makes each chest a Model tagged StageChest (attribute StageId) holding a
-- ProximityPrompt; the prompt's Triggered fires on the server with the player, so no remote is
-- needed. The server re-checks everything (stage known and unlocked, player really near the chest)
-- and DataService.claimChest decides the payout and once-only rule. Roblox runtime.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Contracts = Shared:WaitForChild("Contracts")
local World = require(Contracts:WaitForChild("World"))
local Events = require(Contracts:WaitForChild("Events")) :: any
local Net = require(Contracts:WaitForChild("Net")) :: any
local Config = require(Shared:WaitForChild("Config")) :: any

local BonusChests = require(Shared:WaitForChild("Logic"):WaitForChild("BonusChests")) :: any

local Cooldown = require(script.Parent.Cooldown)
local DataBridge = require(script.Parent.DataBridge)
local Teleport = require(script.Parent.Teleport)
local WorldLookup = require(script.Parent.WorldLookup)

local Chests = {}

local SLACK = 12 -- studs beyond the prompt's own distance (latency, big chest models)
local debounce = Cooldown.new(1)
local hooked: { [Instance]: boolean } = {}
local started = false

-- Failure codes that have a toast in the UI copy table.
local TOAST_CODES: { [string]: boolean } = { AlreadyClaimed = true, Locked = true, Busy = true, NotReady = true }

local function pivotPosition(inst: Instance): Vector3?
	if inst:IsA("PVInstance") then
		return inst:GetPivot().Position
	end
	return nil
end

local function onTriggered(player: Player, chest: Instance, prompt: ProximityPrompt)
	local stageId = chest:GetAttribute(World.StageAttributes.StageId)
	if type(stageId) ~= "string" or Config.StageById[stageId] == nil then
		WorldLookup.warnOnce("chestid:" .. chest:GetFullName(), "chest " .. chest:GetFullName() .. " has no valid StageId")
		return
	end
	local data = DataBridge.get(player)
	if not data or not DataBridge.isUnlocked(data, stageId) then
		return
	end
	local _, root = Teleport.liveRoot(player)
	local at = pivotPosition(chest)
	if not root or not at or (root.Position - at).Magnitude > prompt.MaxActivationDistance + SLACK then
		return -- not really next to it: a spoofed trigger
	end
	if not (Cooldown.try(debounce, player.UserId, os.clock())) then
		return
	end
	local key = chest:GetAttribute("ChestKey")
	local res = DataBridge.claimChest(player, stageId, if type(key) == "string" then key else nil)
	if res.ok then
		local coins = 0
		if type(res.data) == "table" and type(res.data.coins) == "number" then
			coins = res.data.coins
		end
		Events.server:emit(Events.Names.ChestOpened, { player = player, stageId = stageId, coins = coins })
		-- No Notify here: Engine.claimChest already sends ChestFound { stageId, coins } (sending it twice
		-- showed the toast and burst twice at the same timestamp).
	elseif TOAST_CODES[res.code] then
		Net.fire("Notify", player, res.code, { stageId = stageId })
	end
end

local function hookPrompt(chest: Instance, prompt: ProximityPrompt)
	if hooked[prompt] then
		return
	end
	hooked[prompt] = true
	prompt.Triggered:Connect(function(player: Player)
		onTriggered(player, chest, prompt)
	end)
end

local function hookChest(chest: Instance)
	local found = false
	for _, d in chest:GetDescendants() do
		if d:IsA("ProximityPrompt") then
			found = true
			hookPrompt(chest, d)
		end
	end
	-- The prompt may be parented after the tag lands.
	chest.DescendantAdded:Connect(function(d)
		if d:IsA("ProximityPrompt") then
			hookPrompt(chest, d)
		end
	end)
	if not found then
		task.delay(10, function()
			if chest.Parent and not chest:FindFirstChildWhichIsA("ProximityPrompt", true) then
				WorldLookup.warnOnce("chestprompt:" .. chest:GetFullName(), "chest " .. chest:GetFullName() .. " has no ProximityPrompt")
			end
		end)
	end
end

-- 23 Dec, Cameron: "players are wondering why they can't open the chests". Some stages are dressed with more copies of
-- the chest model. Rather than leave props that look openable and are not, every chest-looking model on a stage that is
-- not the stage's own chest gets a prompt, a number and a small reward. Found by KitId at start, so a chest that a later
-- map edit adds works with no other step. tests/bonus_chests.spec.luau pins the naming; tools/studio/world/Audit23 checks
-- that nothing chest-shaped is left without a prompt.
local function insideStageChest(inst: Instance): boolean
	local node: Instance? = inst
	while node and node ~= workspace do
		if CollectionService:HasTag(node, World.Tags.StageChest) or CollectionService:HasTag(node, World.Tags.BonusChest) then
			return true
		end
		node = node.Parent
	end
	return false
end

local function stageOf(inst: Instance): string?
	local node: Instance? = inst.Parent
	while node and node ~= workspace do
		if Config.StageById[node.Name] ~= nil then
			return node.Name
		end
		node = node.Parent
	end
	return nil
end

local function adoptBonusChests()
	local byStage: { [string]: { BonusChests.Spot } } = {}
	for _, m in CollectionService:GetTagged(World.Tags.KitPiece) do
		if m:IsA("Model") and BonusChests.isChest(m:GetAttribute("KitId")) and not insideStageChest(m) then
			local stageId = stageOf(m)
			if stageId then
				local at = m:GetPivot().Position
				byStage[stageId] = byStage[stageId] or {}
				table.insert(byStage[stageId], { x = at.X, z = at.Z, ref = m })
			end
		end
	end
	for stageId, spots in byStage do
		for i, spot in BonusChests.order(spots) do
			local model = spot.ref :: Model
			local cf, size = model:GetBoundingBox()
			local part = Instance.new("Part")
			part.Name = "Prompt"
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.Transparency = 1
			part.Size = Vector3.one
			part.CFrame = CFrame.new(cf.Position.X, cf.Position.Y - size.Y * 0.5 + 2.5, cf.Position.Z)
			local prompt = Instance.new("ProximityPrompt")
			prompt.MaxActivationDistance = BonusChests.REACH -- the same as a stage chest: the button only shows close to it
			prompt.RequiresLineOfSight = false
			prompt.Parent = part
			part.Parent = model
			model:SetAttribute(World.StageAttributes.StageId, stageId)
			model:SetAttribute("ChestKey", BonusChests.key(stageId, i))
			CollectionService:AddTag(model, World.Tags.BonusChest)
			hookChest(model)
		end
	end
end

function Chests.start()
	if started then
		return
	end
	started = true
	for _, chest in CollectionService:GetTagged(World.Tags.StageChest) do
		hookChest(chest)
	end
	CollectionService:GetInstanceAddedSignal(World.Tags.StageChest):Connect(hookChest)
	adoptBonusChests()
	game:GetService("Players").PlayerRemoving:Connect(function(player)
		Cooldown.forget(debounce, player.UserId)
	end)
end

return Chests
