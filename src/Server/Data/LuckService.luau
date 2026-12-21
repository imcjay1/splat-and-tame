--!strict
-- Pass 11 luck tiers runtime (W3): the BuyLuckStand remote, LuckState pushes to the odds panel, and walk-up Luck
-- stands (any part tagged "LuckStand" gets a prompt that opens the odds panel, where the stand level is sold).
-- The rules live in Server/Data/LuckTier (pure); this only wires Roblox to them. No per-frame work: one loop every
-- Config.LuckTiers.pushSeconds that sends only when a player's tier luck changed.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Contracts = Shared:WaitForChild("Contracts")
local Net = require(Contracts:WaitForChild("Net"))
local Events = require(Contracts:WaitForChild("Events"))
local Config = require(Shared:WaitForChild("Config"))
local FeatureGate = require(Shared:WaitForChild("Logic"):WaitForChild("FeatureGate"))
local DataService = require(script.Parent.DataService)

local LuckService = {}

local STAND_TAG = "LuckStand"
local lastLuck: { [Player]: number } = {}

local function push(player: Player, open: boolean?)
	local st = DataService.luckState(player)
	if st == nil then
		return
	end
	lastLuck[player] = st.luck
	Net.fire("LuckState", player, st, open == true)
end
LuckService.push = push

-- spawn11: the stand is absent on the client until the odds unlock; the server says no as well
local function standOpen(player: Player): boolean
	local data = DataService.get(player)
	return data ~= nil and FeatureGate.isUnlocked(data, "luck_odds")
end

local function wireStand(part: Instance)
	if not part:IsA("BasePart") or part:FindFirstChild("LuckStandPrompt") then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "LuckStandPrompt"
	prompt.ActionText = "" -- wordless: the client draws the clover icon prompt (UI copy owns any text)
	prompt.ObjectText = ""
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = part
	prompt.Triggered:Connect(function(player: Player)
		if standOpen(player) then
			push(player, true)
		end
	end)
end

function LuckService.start()
	local cfg = (Config :: any).LuckTiers
	if cfg == nil then
		return
	end
	Net.onInvoke("BuyLuckStand", function(player: Player)
		if not standOpen(player) then
			return { ok = false, code = "Locked", data = { featureId = "luck_odds" } }
		end
		local res = DataService.buyLuckStand(player)
		if type(res) == "table" and res.ok then
			push(player)
		end
		return res
	end)
	Events.server:on(Events.Names.CreatureTamed, function(p: any)
		if type(p) == "table" and typeof(p.player) == "Instance" and p.player:IsA("Player") then
			-- after the tame is applied (upgrades counter, jackpot flag)
			task.defer(push, p.player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		lastLuck[player] = nil
	end)
	for _, part in CollectionService:GetTagged(STAND_TAG) do
		wireStand(part)
	end
	CollectionService:GetInstanceAddedSignal(STAND_TAG):Connect(wireStand)
	task.spawn(function()
		while true do
			task.wait(cfg.pushSeconds)
			for _, player in Players:GetPlayers() do
				local st = DataService.luckState(player)
				if st ~= nil and (lastLuck[player] == nil or math.abs(st.luck - lastLuck[player]) > 1e-6) then
					lastLuck[player] = st.luck
					Net.fire("LuckState", player, st, false)
				end
			end
		end
	end)
end

return LuckService
