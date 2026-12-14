--!strict
-- Social's one door into saved data (Roblox runtime): reads through DataService.get, writes to the pass 9 fields
-- (achievements, title, stats.bestCombo) inside Data's own transaction (DataService.act) with the paths marked
-- dirty, so saving and StatePatch stay Data's job. Rewards go through DataService.grantReward like every other.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Progress = require(Shared:WaitForChild("Logic"):WaitForChild("Progress")) :: any
local DataService: any = require(ServerScriptService:WaitForChild("Server"):WaitForChild("Data"):WaitForChild("DataService"))

local SocialBridge = {}

SocialBridge.DataService = DataService

-- The live profile (never mutate it), or nil while it loads.
function SocialBridge.data(player: Player): any?
	local ok, d = pcall(DataService.get, player)
	return if ok and type(d) == "table" and type(d.achievements) == "table" then d else nil
end

function SocialBridge.waitForData(player: Player): any?
	local ok, d = pcall(DataService.waitForData, player)
	return if ok then d else nil
end

-- Runs fn(data) inside Data's transaction and marks `paths` dirty. Returns fn's result, or nil when not loaded.
function SocialBridge.mutate(player: Player, paths: { string }, fn: (data: any) -> any): any
	local out: any = nil
	local ran = false
	local ok = pcall(DataService.act, player, function(s: any, _ctx: any)
		ran = true
		out = fn(s.data)
		for _, p in paths do
			s.queue.dirty[p] = true
		end
		return nil
	end)
	return if ok and ran then out else nil
end

-- Coins per second right now (derived by Economy, not saved): for the Top Income board.
function SocialBridge.incomePerSecond(player: Player): number
	local income = 0
	pcall(DataService.act, player, function(s: any, ctx: any)
		local engine = DataService.engine
		if engine and engine.incomePerSecond then
			local v = engine.incomePerSecond(s, ctx.now)
			income = if type(v) == "number" and v == v then v else 0
		end
		return nil
	end)
	return income
end

function SocialBridge.grantReward(player: Player, reward: { [string]: any }, reason: string): any
	local ok, got = pcall(DataService.grantReward, player, reward, reason)
	return if ok and type(got) == "table" then got else {}
end

-- Coins of the next gate the player faces: achievement coins are a share of it.
function SocialBridge.nextGateCoins(player: Player): number
	local d = SocialBridge.data(player)
	local order = if d then d.highestStage or 1 else 1
	local ok, coins = pcall(Progress.nextGateCoins, Config.Stages, order, Config.Economy)
	return if ok and type(coins) == "number" and coins == coins then coins else 0
end

return SocialBridge
