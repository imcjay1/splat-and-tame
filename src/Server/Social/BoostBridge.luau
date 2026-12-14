--!strict
-- Pass 9 boosts: the one door the Social boost services (Friends, Group, Codes) and Retention's ComebackService use
-- into Data and Analytics. Roblox runtime; every rule is Shared/Logic/Boosts (Lune-tested).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")) :: any
local DataService: any = require(ServerScriptService:WaitForChild("Server"):WaitForChild("Data"):WaitForChild("DataService"))

local BoostBridge = {}

BoostBridge.DataService = DataService

local stagesByOrder: { [number]: any } = {}
local lastOrder = 0
for _, st in Config.Stages do
	stagesByOrder[st.order] = st
	lastOrder = math.max(lastOrder, st.order)
end

local analyticsModule: any = nil
-- Analytics is optional: a missing or broken analytics module never stops a boost.
function BoostBridge.log(player: Player, name: string, value: number, fields: { string }?)
	if analyticsModule == nil then
		local folder = ServerScriptService:FindFirstChild("Server")
		local a = folder and folder:FindFirstChild("Analytics")
		local mod = a and a:FindFirstChild("AnalyticsService")
		if not mod then
			return
		end
		local ok, res = pcall(require, mod)
		if not ok then
			return
		end
		analyticsModule = res
	end
	pcall(analyticsModule.custom, player, name, value, fields)
end

-- Runs fn(data, session, ctx) inside Data's own transaction and marks `paths` dirty (patch and save).
-- Returns fn's result, or nil when the profile is not loaded.
function BoostBridge.mutate(player: Player, paths: { string }, fn: (data: any, s: any, ctx: any) -> any): any
	local out: any = nil
	DataService.act(player, function(s: any, ctx: any)
		out = fn(s.data, s, ctx)
		for _, p in paths do
			s.queue.dirty[p] = true
		end
		return nil
	end)
	return out
end

-- Coins of the next gate the player faces (code rewards are shares of it); past the last stage, the last gate.
function BoostBridge.nextGateCoins(player: Player): number
	local d = DataService.get(player)
	local highest = if d then d.highestStage or 1 else 1
	local st = stagesByOrder[math.min(highest + 1, lastOrder)]
	if not st then
		return 100
	end
	local ok, status = pcall(DataService.getStageStatus, player, st.id)
	if ok and type(status) == "table" and type(status.coinCost) == "number" and status.coinCost > 0 then
		return status.coinCost
	end
	for _, req in st.gate or {} do
		if req.kind == "Coins" and type(req.amount) == "number" then
			return math.max(100, req.amount)
		end
	end
	return 100
end

return BoostBridge
