--!strict
-- The stat tree's only door to saved data (Roblox runtime). econ4 lands the DataService additions of
-- docs/pass4_design.md section 10: getPoints(player) -> total, spent, left; setTreeRanks(player, ranks);
-- trySpend(player, coins, reason) -> boolean; getProfileView(player). Until they exist, each call below falls back
-- to a stub built on what DataService has today (get and act), so the tree works on main as it is and switches
-- to the real functions the moment they appear, with no change here.
--
-- STUB, to delete once econ/pass4 is merged: every `else` branch that calls DataService.act.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Logic = Shared:WaitForChild("Logic")
local Design4 = require(Logic:WaitForChild("Design4")) :: any
local Progress = require(Logic:WaitForChild("Progress")) :: any
local DataService = require(
	ServerScriptService:WaitForChild("Server"):WaitForChild("Data"):WaitForChild("DataService")
) :: any

local DataBridge = {}

DataBridge.DataService = DataService

local warned: { [string]: boolean } = {}
local function has(name: string): boolean
	if type(DataService[name]) == "function" then
		return true
	end
	if not warned[name] then
		warned[name] = true
		warn("StatTree: DataService." .. name .. " is not available yet, using the local stub")
	end
	return false
end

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
	if has("getPoints") then
		local ok, total, spent, left = pcall(DataService.getPoints, player)
		if ok and type(total) == "number" and type(spent) == "number" and type(left) == "number" then
			return total, spent, left
		end
	end
	local p = DataBridge.profile(player)
	if not p then
		return 0, 0, 0
	end
	local total = Design4.pointsTotal(Config.Progression, p.level, p.rebirths, p.bonusPoints)
	local spent = Design4.pointsSpent(Config.StatTree, p.ranks)
	return total, spent, math.max(0, total - spent)
end

-- Writes straight into the session through DataService.act and marks `tree` dirty so a StatePatch goes out.
local function writeTree(player: Player, ranks: { [string]: number }?, meta: { respecs: number?, lastRespecAt: number? }?): boolean
	local ok, res = pcall(DataService.act, player, function(s: any, _ctx: any)
		local tree = s.data.tree
		if ranks then
			tree.ranks = table.clone(ranks)
		end
		if meta then
			if meta.respecs ~= nil then
				tree.respecs = meta.respecs
			end
			if meta.lastRespecAt ~= nil then
				tree.lastRespecAt = meta.lastRespecAt
			end
		end
		s.queue.dirty.tree = true
		return true
	end)
	return ok and res == true
end

-- Saves the ranks (and, on a respec, the respec count and time). Returns false when nothing was saved.
-- Contract request to econ4: setTreeRanks(player, ranks, { respecs?, lastRespecAt? }). If the third argument is
-- not taken, the count and time are written here so a paid respec can never read as free.
function DataBridge.setTreeRanks(player: Player, ranks: { [string]: number }, meta: { respecs: number?, lastRespecAt: number? }?): boolean
	if has("setTreeRanks") then
		local ok, res = pcall(DataService.setTreeRanks, player, table.clone(ranks), meta)
		if not ok or res == false then
			return false
		end
		if meta then
			local d = DataBridge.data(player)
			local t = if d then d.tree else nil
			if not t then
				return false
			end
			if (meta.respecs ~= nil and t.respecs ~= meta.respecs) or (meta.lastRespecAt ~= nil and t.lastRespecAt ~= meta.lastRespecAt) then
				return writeTree(player, nil, meta)
			end
		end
		return true
	end
	return writeTree(player, ranks, meta)
end

function DataBridge.trySpend(player: Player, coins: number, reason: string): boolean
	if coins <= 0 then
		return true
	end
	if has("trySpend") then
		local ok, res = pcall(DataService.trySpend, player, coins, reason)
		return ok and res == true
	end
	local ok, res = pcall(DataService.act, player, function(s: any, _ctx: any)
		local d = s.data
		if type(d.coins) ~= "number" or d.coins < coins then
			return false
		end
		d.coins -= coins
		s.queue.dirty.coins = true
		table.insert(s.queue.events, { name = "CoinsChanged", payload = { coins = d.coins, delta = -coins, reason = reason } })
		return true
	end)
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
