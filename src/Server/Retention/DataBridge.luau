--!strict
-- Retention's one door into player data. Uses econ4's DataService additions (design section 10) when they exist
-- and falls back to DataService.act (the Data role's own transaction: mutate, mark the path dirty, flush) for the
-- retention-only fields until they land. Every write goes through Data's session, so saves and StatePatch stay
-- Data's job. Roblox runtime.

local ServerScriptService = game:GetService("ServerScriptService")

local DataService: any = require(ServerScriptService:WaitForChild("Server"):WaitForChild("Data"):WaitForChild("DataService"))

local DataBridge = {}

DataBridge.DataService = DataService

local function engine(): any
	return DataService.engine
end

-- Read-only view of the profile (never mutate it).
function DataBridge.view(player: Player): any?
	if type(DataService.getProfileView) == "function" then
		return DataService.getProfileView(player)
	end
	return DataService.get(player)
end

function DataBridge.waitForData(player: Player): any?
	return DataService.waitForData(player)
end

function DataBridge.getLevel(player: Player): number
	if type(DataService.getLevel) == "function" then
		local level = DataService.getLevel(player)
		return if type(level) == "number" then level else 1
	end
	local d = DataService.get(player)
	return if d and type(d.level) == "number" then d.level else 1
end

-- Runs fn(data) inside Data's transaction and marks `paths` dirty so they reach the client and the save.
-- Returns fn's result, or nil when the profile is not loaded.
function DataBridge.mutate(player: Player, paths: { string }, fn: (data: any, s: any, ctx: any) -> any): any
	local out: any = nil
	local ran = false
	DataService.act(player, function(s: any, ctx: any)
		ran = true
		out = fn(s.data, s, ctx)
		for _, p in paths do
			s.queue.dirty[p] = true
		end
		return nil
	end)
	return if ran then out else nil
end

-- Coins and XP (and the other reward kinds econ4's grantReward will cover). Stub: coins through the engine, XP
-- through addPlayerXp when it exists (else it is dropped and reported), points into bonusPoints, luck as a boost.
function DataBridge.grantReward(player: Player, reward: { coins: number?, xp: number?, luckMinutes: number?, pod: string?, points: number? }, reason: string)
	if type(DataService.grantReward) == "function" then
		DataService.grantReward(player, reward, reason)
		return
	end
	local coins = reward.coins or 0
	local points = reward.points or 0
	if coins > 0 or points > 0 then
		DataBridge.mutate(player, if points > 0 then { "bonusPoints" } else {}, function(data: any, s: any, ctx: any)
			if coins > 0 then
				engine().addCoins(s, ctx, coins, reason)
			end
			if points > 0 then
				data.bonusPoints = (data.bonusPoints or 0) + points
			end
			return nil
		end)
	end
	if (reward.xp or 0) > 0 and type(DataService.addPlayerXp) == "function" then
		DataService.addPlayerXp(player, reward.xp, reason)
	end
	if (reward.luckMinutes or 0) > 0 then
		DataService.addBoost(player, "Luck", (reward.luckMinutes :: number) * 60)
	end
	if reward.pod == "GoldChance" then
		DataBridge.mutate(player, { "pods" }, function(data: any)
			data.pods.goldChance = (data.pods.goldChance or 0) + 1
			return nil
		end)
	end
end

-- true the first time; false when already claimed.
function DataBridge.markMilestone(player: Player, id: string): boolean
	if type(DataService.markMilestone) == "function" then
		return DataService.markMilestone(player, id) == true
	end
	return DataBridge.mutate(player, { "milestones" }, function(data: any)
		if data.milestones[id] then
			return false
		end
		data.milestones[id] = true
		return true
	end) == true
end

-- Coins of the next gate the player faces (rewards are shares of it). Uses the live gate status so econ4's fold
-- is picked up automatically; past the last stage, the last gate.
function DataBridge.nextGateCoins(player: Player, stagesByOrder: { [number]: any }, lastOrder: number): number
	local d = DataService.get(player)
	local highest = if d then d.highestStage or 1 else 1
	local order = math.min(highest + 1, lastOrder)
	local st = stagesByOrder[order]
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

return DataBridge
