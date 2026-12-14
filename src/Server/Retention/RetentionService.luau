--!strict
-- Retention loop on the server (design section 5): milestones, index set steps, rush quests, weekly quests and the
-- welcome-back summary. Every handler: rate limit (Net), validate, UnlockService.isUnlocked where the feature is
-- gated, then act. Rewards are shares of the next gate, paid through DataBridge.grantReward. The client never
-- decides a reward: it asks, the server checks the saved progress. Roblox runtime; the maths is Logic/Retention4.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Contracts = Shared:WaitForChild("Contracts")
local Net = require(Contracts:WaitForChild("Net")) :: any
local Events = require(Contracts:WaitForChild("Events")) :: any
local Config = require(Shared:WaitForChild("Config")) :: any
local Design4 = require(Shared:WaitForChild("Logic"):WaitForChild("Design4")) :: any
local R = require(Shared:WaitForChild("Logic"):WaitForChild("Retention4")) :: any

local DataBridge = require(script.Parent.DataBridge)
local ComebackService = require(script.Parent.ComebackService)
local UnlockService = require(script.Parent.UnlockService)

local RetentionService = {}

local Ret = Config.Retention
local N = Events.Names
local stagesByOrder: { [number]: any } = {}
local lastOrder = 0
for _, st in Config.Stages do
	stagesByOrder[st.order] = st
	lastOrder = math.max(lastOrder, st.order)
end

local SHINY_ID = Config.RarityTables.shinyFinishId or "WetPaint"
local GOLD_ID = Config.RarityTables.goldFinishId or "Prism"
-- "Shiny or better" for the shinies milestone: every variant rarer than plain paint
local shinyOrBetter: { [string]: boolean } = { [SHINY_ID] = true, [GOLD_ID] = true, Aurora = true, Stormglass = true }

local function fail(code: string, data: any?): any
	return { ok = false, code = code, data = data }
end
local function ok(data: any): any
	return { ok = true, code = "Ok", data = data }
end

local function gateCoins(player: Player): number
	return DataBridge.nextGateCoins(player, stagesByOrder, lastOrder)
end

local function rewardCoins(player: Player, fraction: number): number
	return math.floor(gateCoins(player) * math.max(0, fraction))
end

-- StatTreeService is optional until stattree4 merges.
local function treeStat(player: Player, stat: string): number
	local folder = ServerScriptService:FindFirstChild("Server")
	local tree = folder and folder:FindFirstChild("StatTree")
	local mod = tree and tree:FindFirstChild("StatTreeService")
	if not mod then
		return 0
	end
	local okReq, svc = pcall(require, mod)
	if not okReq or type(svc) ~= "table" or type((svc :: any).getStat) ~= "function" then
		return 0
	end
	local okGet, v = pcall((svc :: any).getStat, player, stat)
	return if okGet and type(v) == "number" then v else 0
end

------------------------------------------------------------------------ milestones
local function claimMilestone(player: Player, id: any): any
	local track, need, reward = R.parseMilestone(Ret, id)
	if not track then
		return fail("Invalid")
	end
	local d = DataBridge.view(player)
	if not d then
		return fail("NotReady")
	end
	if d.milestones and d.milestones[id] then
		return fail("AlreadyClaimed")
	end
	local counts = R.milestoneCounts(d, shinyOrBetter)
	if (counts[track :: string] or 0) < (need :: number) then
		return fail("NotReady")
	end
	if not DataBridge.markMilestone(player, id) then
		return fail("AlreadyClaimed")
	end
	local coins = rewardCoins(player, reward.gateFraction)
	DataBridge.grantReward(player, { coins = coins, xp = reward.xp }, "Milestone")
	Events.server:emit(N.MilestoneClaimed, { player = player, milestoneId = id })
	return ok({ milestoneId = id, coins = coins, xp = reward.xp })
end

------------------------------------------------------------------------ index sets
-- Data's income maths counts every true entry of indexRewards as a full island set (Logic/IndexSets.totalBoost).
-- Until econ4 teaches it to skip the "<island>:<step>" keys (and add Retention4.indexSetBonus), writing a step key
-- would pay +10% income for a +2% step, so the claim stays closed.
local IndexSetsLogic = require(Shared:WaitForChild("Logic"):WaitForChild("IndexSets")) :: any
local function stepKeysSafe(): boolean
	local okCall, v = pcall(IndexSetsLogic.totalBoost, { ["Meadow:25"] = true }, 1)
	return okCall and v == 0
end

local function claimIndexSet(player: Player, islandId: any, step: any): any
	if type(islandId) ~= "string" or Config.IslandById[islandId] == nil or type(step) ~= "string" then
		return fail("Invalid")
	end
	if not UnlockService.isUnlocked(player, "Index") then
		return fail("Locked", { featureId = "Index" })
	end
	if not stepKeysSafe() then
		return fail("NotReady", { reason = "Pending" })
	end
	local d = DataBridge.view(player)
	if not d then
		return fail("NotReady")
	end
	local found: any = nil
	for _, s in R.indexSetSteps(Ret, Config.Creatures, islandId, d.index or {}, d.indexRewards or {}, SHINY_ID, GOLD_ID) do
		if s.step == step then
			found = s
		end
	end
	if not found then
		return fail("Invalid")
	end
	if found.claimed then
		return fail("AlreadyClaimed")
	end
	if not found.ready then
		return fail("NotReady")
	end
	local key = islandId .. ":" .. step
	local first = DataBridge.mutate(player, { "indexRewards" }, function(data: any)
		if data.indexRewards[key] then
			return false
		end
		data.indexRewards[key] = true
		return true
	end)
	if first ~= true then
		return fail("AlreadyClaimed")
	end
	DataBridge.grantReward(player, { xp = Ret.milestones.speciesReward.xp }, "Milestone")
	return ok({ islandId = islandId, step = step, bonus = found.bonus })
end

------------------------------------------------------------------------ weekly
local function weeklyTouch(player: Player, kind: string?, n: number?)
	if not UnlockService.isUnlocked(player, "WeeklyQuests") then
		return
	end
	DataBridge.mutate(player, { "weekly" }, function(data: any)
		local st, reset = R.weeklyNormalise(data.weekly, os.time())
		if reset then
			data.weekly = st
		end
		if kind then
			R.weeklyAdd(Ret, data.weekly, kind, n or 1)
		end
		return nil
	end)
end

local function claimWeekly(player: Player, objectiveId: any): any
	if type(objectiveId) ~= "string" or #objectiveId > 24 then
		return fail("Invalid")
	end
	if not UnlockService.isUnlocked(player, "WeeklyQuests") then
		return fail("Locked", { featureId = "WeeklyQuests" })
	end
	weeklyTouch(player, nil)
	local isChest = objectiveId == "Chest"
	local objective: any = nil
	if not isChest then
		for _, o in Ret.weekly.objectives do
			if o.id == objectiveId then
				objective = o
			end
		end
		if not objective then
			return fail("Invalid")
		end
	end
	local code = DataBridge.mutate(player, { "weekly" }, function(data: any)
		local w = data.weekly
		if w.claimed[objectiveId] then
			return "AlreadyClaimed"
		end
		if isChest then
			if not R.weeklyChestReady(Ret, w) then
				return "NotReady"
			end
		elseif (w.progress[objectiveId] or 0) < objective.target then
			return "NotReady"
		end
		w.claimed[objectiveId] = true
		return "Ok"
	end)
	if code ~= "Ok" then
		return fail(code or "NotReady")
	end
	if isChest then
		local chest = Ret.weekly.chest
		DataBridge.grantReward(player, { points = chest.points, pod = "GoldChance" }, "Milestone")
		return ok({ objectiveId = objectiveId, pod = "GoldChance", points = chest.points })
	end
	local each = Ret.weekly.eachReward
	local coins = rewardCoins(player, each.gateFraction)
	DataBridge.grantReward(player, { coins = coins, xp = each.xp }, "Milestone")
	return ok({ objectiveId = objectiveId, coins = coins, xp = each.xp })
end

------------------------------------------------------------------------ rush
local rushCount: { [Player]: number } = {}

local function rushReset(data: any, now: number)
	data.rush = { def = "", target = 0, progress = 0, endsAt = 0, nextAt = now + Ret.rush.everyMinutes * 60, accepted = false }
end

local function rushTick(player: Player)
	local d = DataBridge.view(player)
	if not d or type(d.rush) ~= "table" then
		return
	end
	local now = os.time()
	local unlocked = UnlockService.isUnlocked(player, "RushQuests")
	if d.rush.def == "" and d.rush.nextAt <= 0 then
		if unlocked then
			DataBridge.mutate(player, { "rush" }, function(data: any)
				rushReset(data, now)
				return nil
			end)
		end
		return
	end
	local step = R.rushStep(d.rush, now, unlocked)
	if step == "offer" then
		local n = (rushCount[player] or 0) + 1
		rushCount[player] = n
		local def = R.rushPick(Ret, n - 1 + (d.stats and d.stats.sessions or 0))
		local target = R.rushTarget(def, gateCoins(player))
		local coins = rewardCoins(player, Ret.rush.gateFraction)
		local offerEndsAt = now + Ret.rush.offerSeconds
		DataBridge.mutate(player, { "rush" }, function(data: any)
			data.rush = { def = def.id, target = target, progress = 0, endsAt = offerEndsAt, nextAt = data.rush.nextAt, accepted = false }
			return nil
		end)
		Net.fire("RushOffer", player, def.id, target, Ret.rush.seconds, offerEndsAt, coins)
	elseif step == "expireOffer" or step == "fail" then
		local defId = d.rush.def
		DataBridge.mutate(player, { "rush" }, function(data: any)
			rushReset(data, now)
			return nil
		end)
		if step == "fail" then
			Events.server:emit(N.RushFinished, { player = player, def = defId, success = false })
		end
	end
end

local function rushProgress(player: Player, kind: string, amount: number, rank: number?)
	local d = DataBridge.view(player)
	if not d or type(d.rush) ~= "table" or d.rush.def == "" or not d.rush.accepted then
		return
	end
	local def = R.rushDef(Ret, d.rush.def)
	if not def or def.kind ~= kind or os.time() > d.rush.endsAt or d.rush.progress >= d.rush.target then
		return
	end
	if def.minRank and (rank or 0) < def.minRank then
		return
	end
	DataBridge.mutate(player, { "rush" }, function(data: any)
		data.rush.progress = math.min(data.rush.target, data.rush.progress + amount)
		return nil
	end)
end

local function rushQuest(player: Player, action: any): any
	if action ~= "Accept" and action ~= "Claim" then
		return fail("Invalid")
	end
	if not UnlockService.isUnlocked(player, "RushQuests") then
		return fail("Locked", { featureId = "RushQuests" })
	end
	local d = DataBridge.view(player)
	if not d or type(d.rush) ~= "table" or d.rush.def == "" then
		return fail("NotReady")
	end
	local now = os.time()
	local def = R.rushDef(Ret, d.rush.def)
	if not def then
		return fail("Invalid")
	end
	if action == "Accept" then
		if d.rush.accepted then
			return fail("AlreadyClaimed")
		end
		if now > d.rush.endsAt then
			return fail("NotReady")
		end
		local endsAt = now + Ret.rush.seconds
		DataBridge.mutate(player, { "rush" }, function(data: any)
			data.rush.accepted = true
			data.rush.endsAt = endsAt
			data.rush.progress = 0
			return nil
		end)
		return ok({ def = def.id, target = d.rush.target, endsAt = endsAt })
	end
	if not d.rush.accepted or d.rush.progress < d.rush.target then
		return fail("NotReady")
	end
	local claimedDef = DataBridge.mutate(player, { "rush" }, function(data: any)
		if data.rush.def == "" or data.rush.progress < data.rush.target then
			return nil
		end
		local id = data.rush.def
		rushReset(data, now)
		return id
	end)
	if claimedDef == nil then
		return fail("AlreadyClaimed")
	end
	local coins = rewardCoins(player, Ret.rush.gateFraction)
	local xp = Config.Progression.rushXp or 90
	DataBridge.grantReward(player, { coins = coins, xp = xp }, "Rush")
	Events.server:emit(N.RushFinished, { player = player, def = claimedDef, success = true })
	return ok({ def = claimedDef, target = d.rush.target, endsAt = now, coins = coins, xp = xp })
end

------------------------------------------------------------------------ welcome back
-- Sent once on join when the stay was long enough: what the pen earned (already in offline.pendingCoins; the
-- existing ClaimOfflineEarnings pays it), how long they were away, the cap and whether it cut the stay short.
-- Returns true when the card was sent (pass 9: the welcome-back boost row rides on it, else it gets a toast).
local function sendOfflineSummary(player: Player, data: any): boolean
	if not UnlockService.isUnlocked(player, "OfflineEarnings") then
		return false
	end
	local o = data.offline
	if type(o) ~= "table" or (o.pendingCoins or 0) <= 0 or (o.pendingSeconds or 0) < Ret.offline.welcomeBackMinSeconds then
		return false
	end
	local away = if (data.lastOnlineAt or 0) > 0 then math.max(o.pendingSeconds, os.time() - data.lastOnlineAt) else o.pendingSeconds
	local _, streakHours = R.streakBonus(Ret, data.daily and data.daily.streak or 0)
	local _, _, capSeconds, rate = Design4.offlineCoins(Ret, 0, 0, treeStat(player, "OfflineRate"), treeStat(player, "OfflineHours"), streakHours)
	-- Until econ4 folds the new cap into Data the old, longer cap may still be paying: never show a cap shorter
	-- than the time actually paid for.
	if o.pendingSeconds > capSeconds + 1 then
		capSeconds = math.max(o.pendingSeconds, Config.Economy.offlineCapSeconds or 0)
		rate = Config.Economy.offlineRate or rate
	end
	Net.fire("OfflineSummary", player, o.pendingCoins, away, capSeconds, rate, away > capSeconds + 1)
	return true
end

-- Studio test hook (DevCommands "offline"): the welcome-back card for the profile as it stands. Pass 9: "offline
-- 259200" (3 days) also runs the welcome-back boost check, so R6 can be tried without waiting two days.
function RetentionService.devOfflineSummary(player: Player)
	local d = DataBridge.view(player)
	if d then
		local comeback = ComebackService.grant(player, d.lastOnlineAt)
		if not sendOfflineSummary(player, d) and comeback then
			Net.fire("Notify", player, "ComebackBoost", { minutes = Config.Boosts.comeback.doubleMinutes })
		end
	end
end

------------------------------------------------------------------------ start
function RetentionService.start()
	Net.onInvoke("ClaimMilestone", claimMilestone)
	Net.onInvoke("ClaimIndexSet", claimIndexSet)
	Net.onInvoke("RushQuest", rushQuest)
	Net.onInvoke("ClaimWeekly", claimWeekly)

	local function onLoaded(player: Player, data: any)
		-- the save's lastOnlineAt from before this session (the first save of the session rewrites it)
		local lastOnlineAt = data.lastOnlineAt
		-- a rush never survives a session (its clock is play time); the next one comes everyMinutes into this one
		DataBridge.mutate(player, { "rush" }, function(d: any)
			if type(d.rush) == "table" then
				rushReset(d, os.time())
			end
			return nil
		end)
		weeklyTouch(player, nil)
		-- pass 9 welcome-back boost: granted before the card so the card shows its row (one card, not two)
		local comeback = ComebackService.grant(player, lastOnlineAt)
		local card = sendOfflineSummary(player, data)
		if comeback and not card then
			Net.fire("Notify", player, "ComebackBoost", { minutes = Config.Boosts.comeback.doubleMinutes })
		end
	end
	Events.server:on(N.PlayerDataLoaded, function(p: any)
		onLoaded(p.player, p.data)
	end)
	-- players who loaded before this service started (review #5)
	for _, player in Players:GetPlayers() do
		local d = DataBridge.view(player)
		if d then
			task.spawn(onLoaded, player, d)
		end
	end

	Events.server:on(N.CreatureTamed, function(p: any)
		local result = p.result or {}
		local rarity = Config.RarityById[result.rarity]
		local rank = if rarity then rarity.rank else 0
		rushProgress(p.player, "Tame", 1, rank)
		weeklyTouch(p.player, "Tame", 1)
	end)
	Events.server:on(N.CoinsChanged, function(p: any)
		if (p.delta or 0) > 0 and R.RUSH_COUNTED_REASONS[p.reason] then
			rushProgress(p.player, "EarnCoins", p.delta, nil)
		end
	end)
	Events.server:on(N.QuestClaimed, function(p: any)
		weeklyTouch(p.player, "QuestClaim", 1)
	end)
	Events.server:on(N.StageUnlocked, function(p: any)
		weeklyTouch(p.player, "StageUnlock", 1)
	end)
	Events.server:on(N.PetFused, function(p: any)
		weeklyTouch(p.player, "Fuse", 1)
	end)
	Events.server:on(N.DailyGiftClaimed, function(p: any)
		weeklyTouch(p.player, "DailyClaim", 1)
	end)

	Players.PlayerRemoving:Connect(function(player)
		rushCount[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(2)
			for _, player in Players:GetPlayers() do
				local okTick, err = pcall(rushTick, player)
				if not okTick then
					warn("Retention: rush tick failed: " .. tostring(err))
				end
			end
		end
	end)
end

return RetentionService
