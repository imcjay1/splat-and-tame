--!strict
-- Away earnings as the player is shown them (display9): the rate and the hours the pen earns while away, summed
-- the way Data pays them (Engine E.offlineRules: Retention.offline with the late fall past Candy_10, the tree's
-- Night Shift and Long Nap, and the streak tier while the streak holds). Pure: Logic/Design4 and Logic/Daily are
-- passed in (pure modules never require), so the client, the server and Lune share one sum.

local AwayRules = {}

export type Rules = { rate: number, capSeconds: number }

local function positive(v: any): number
	if type(v) == "number" and v == v and v > 0 and v ~= math.huge then
		return v
	end
	return 0
end

-- The streak tier's extra hours while the streak holds (Engine E.streakTier): none once a day has been missed
-- beyond the grace day.
function AwayRules.streakHours(L: any, retention: any, daily: any, now: number): number
	if type(daily) ~= "table" or (daily.streak or 0) <= 0 then
		return 0
	end
	local today = L.Daily.dayOf(now)
	if daily.lastClaimDay ~= today and L.Daily.status(daily, today, retention.streak).newStreak <= 1 then
		return 0
	end
	local tier = L.Design4.streakTier(retention, daily.streak)
	return if tier then tier.offlineCapHours or 0 else 0
end

-- L = { Design4, Daily }; config = the whole Config (Retention, StatTree); data = a save or the client state
-- (highestStage, tree.ranks, daily). now = os.time().
function AwayRules.rules(L: any, config: any, data: any, now: number): Rules
	local ret = config.Retention
	local ranks = if type(data.tree) == "table" and type(data.tree.ranks) == "table" then data.tree.ranks else {}
	local stats = L.Design4.treeStats(config.StatTree, ranks)
	local _, _, capSeconds, rate = L.Design4.offlineCoins(ret, 0, 0, positive(stats.OfflineRate), positive(stats.OfflineHours),
		AwayRules.streakHours(L, ret, data.daily, now), data.highestStage)
	return { rate = rate, capSeconds = capSeconds }
end

return AwayRules
