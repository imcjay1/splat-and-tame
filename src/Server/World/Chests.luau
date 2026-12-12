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
	local res = DataBridge.claimChest(player, stageId)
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

function Chests.start()
	if started then
		return
	end
	started = true
	for _, chest in CollectionService:GetTagged(World.Tags.StageChest) do
		hookChest(chest)
	end
	CollectionService:GetInstanceAddedSignal(World.Tags.StageChest):Connect(hookChest)
	game:GetService("Players").PlayerRemoving:Connect(function(player)
		Cooldown.forget(debounce, player.UserId)
	end)
end

return Chests
