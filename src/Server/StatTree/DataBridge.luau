--!strict
-- The stat tree's only door to saved data (Roblox runtime): the DataService calls of docs/pass4_design.md
-- section 10 (getPoints, setTreeRanks with the respec meta, trySpend), each behind a pcall so a save that is
-- still loading reads as "not now" and never as an error.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Logic = Shared:WaitForChild("Logic")
local Progress = require(Logic:WaitForChild("Progress")) :: any
local DataService = require(
	ServerScriptService:WaitForChild("Server"):WaitForChild("Data"):WaitForChild("DataService")
) :: any

local DataBridge = {}

DataBridge.DataService = DataService

-- Read-only saved data, or nil while the profile is loading. Never mutate the result.
function DataBridge.data(player: Player): any?
	local ok, data = pcall(DataService.get, player)
	return if ok and type(data) == "table" and type(data.tree) == "table" then data else nil
end

export type Profile = {
	level: number, rebirths: number, bonusPoints: number, highestStage: number, tames: number, coins: number,
	ranks: { [string]: number }, respecs: number, lastRespecAt: number,
}

function DataBridge.profile(player: Player): Profile?
	local d = DataBridge.data(player)
	if not d then
		return nil
	end
	local tree = d.tree
	return {
		level = d.level or 1,
		rebirths = d.rebirths or 0,
		bonusPoints = d.bonusPoints or 0,
		highestStage = d.highestStage or 1,
		tames = if type(d.stats) == "table" and type(d.stats.tames) == "number" then d.stats.tames else 0,
		coins = d.coins or 0,
		ranks = if type(tree.ranks) == "table" then tree.ranks else {},
		respecs = tree.respecs or 0,
		lastRespecAt = tree.lastRespecAt or 0,
	}
end

-- total, spent, left
function DataBridge.getPoints(player: Player): (number, number, number)
	local ok, total, spent, left = pcall(DataService.getPoints, player)
	if ok and type(total) == "number" and type(spent) == "number" and type(left) == "number" then
		return total, spent, left
	end
	return 0, 0, 0
end

-- Saves the ranks (and, on a respec, the respec count and time). False when DataService refused or is not ready.
function DataBridge.setTreeRanks(player: Player, ranks: { [string]: number }, meta: { respecs: number?, lastRespecAt: number? }?): boolean
	local ok, res = pcall(DataService.setTreeRanks, player, table.clone(ranks), meta)
	return ok and res == true
end

function DataBridge.trySpend(player: Player, coins: number, reason: string): boolean
	if coins <= 0 then
		return true
	end
	local ok, res = pcall(DataService.trySpend, player, coins, reason)
	return ok and res == true
end

function DataBridge.refund(player: Player, coins: number, reason: string)
	if coins > 0 then
		pcall(DataService.addCoins, player, coins, reason)
	end
end

-- The gate a respec is priced from: the next one after the player's highest stage.
function DataBridge.nextGateCoins(player: Player): number
	local p = DataBridge.profile(player)
	local order = if p then p.highestStage else 1
	local ok, coins = pcall(Progress.nextGateCoins, Config.Stages, order, Config.Economy)
	return if ok and type(coins) == "number" and coins == coins then coins else 0
end

return DataBridge
