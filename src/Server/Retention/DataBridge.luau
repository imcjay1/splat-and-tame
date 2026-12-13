--!strict
-- Retention's one door into player data: econ4's DataService pass 4 APIs (design section 10), plus
-- DataService.act for the retention-only fields that have no setter. Every write goes through Data's session, so
-- saves and StatePatch stay Data's job. Roblox runtime.

local ServerScriptService = game:GetService("ServerScriptService")

local DataService: any = require(ServerScriptService:WaitForChild("Server"):WaitForChild("Data"):WaitForChild("DataService"))

local DataBridge = {}

DataBridge.DataService = DataService

-- Read-only live profile (never mutate it). DataService.get, not getProfileView: the unlock and rush checks run
-- on every tame, and getProfileView deep-copies the whole save.
function DataBridge.view(player: Player): any?
	return DataService.get(player)
end

function DataBridge.waitForData(player: Player): any?
	return DataService.waitForData(player)
end

function DataBridge.getLevel(player: Player): number
	local level = DataService.getLevel(player)
	return if type(level) == "number" then level else 1
end

-- Retention-only fields with no DataService setter (rush, weekly, unlockSeen, the index set step keys): runs
-- fn(data) inside Data's own transaction (DataService.act) and marks `paths` dirty so they reach the client and
-- the save. Returns fn's result, or nil when the profile is not loaded.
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

-- econ4's grantReward: coins (with `reason`), xp (levels up and sends LevelUp), luckMinutes, points, pod.
function DataBridge.grantReward(player: Player, reward: { coins: number?, xp: number?, luckMinutes: number?, pod: string?, points: number? }, reason: string): any
	return DataService.grantReward(player, reward, reason)
end

-- true the first time; false when already claimed.
function DataBridge.markMilestone(player: Player, id: string): boolean
	return DataService.markMilestone(player, id) == true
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
