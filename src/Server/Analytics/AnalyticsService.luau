--!strict
-- ServerScriptService.Server.Analytics.AnalyticsService
-- Runtime half of Monetisation and analytics (public API in Contracts/Services.luau). Rules live in
-- AnalyticsLogic (pure, tested in Lune); this module wires them to Roblox AnalyticsService, the
-- Events bus and the TutorialStep / ClientEvent remotes.
--
-- Hard rule: nothing here may throw into gameplay. Every Roblox analytics call and every bus handler
-- goes through pcall, and a failure only warns (once per call site).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Contracts = Shared:WaitForChild("Contracts")
local Net = require(Contracts:WaitForChild("Net"))
local Events = require(Contracts:WaitForChild("Events"))
local Contract = require(Contracts:WaitForChild("Analytics"))
local Config = require(Shared:WaitForChild("Config"))
local Logic = require(script.Parent.AnalyticsLogic)

local AnalyticsService = {}

local started = false
local rbx: any = nil -- Roblox AnalyticsService instance; nil if unavailable
local dataService: any = nil

local batcher = Logic.newBatcher(Contract.Economy.batchedSources, Contract.Economy.batchSeconds)
local funnelGate = Logic.newFunnelGate()

-- ClientEvent limits sit on top of Net's per-remote bucket: per event name, and per player overall.
local perNameLimiter = Logic.newLimiter(0.5, 6)
local perPlayerLimiter = Logic.newLimiter(1, 12)

local funnelByName: { [string]: any } = {}
local funnelByStep: { [number]: any } = {}
for _, f in Contract.Funnel do
	funnelByName[f.name] = f
	funnelByStep[f.step] = f
end

local sessionStart: { [number]: number } = {} -- userId -> os.clock() at join
local sessionBucket: { [number]: number } = {} -- userId -> highest session-length bucket already logged
local glideConn: { [number]: RBXScriptConnection } = {}
local sessionTames: { [number]: number } = {}
local sessionEnded: { [number]: boolean } = {}

local warned: { [string]: boolean } = {}
local function warnOnce(key: string, msg: string)
	if not warned[key] then
		warned[key] = true
		warn("AnalyticsService: " .. msg)
	end
end

-- Calls fn under pcall; a failure warns once per key and never propagates.
local function safe(key: string, fn: () -> ())
	local ok, err = pcall(fn)
	if not ok then
		warnOnce(key, key .. " failed: " .. tostring(err))
	end
end

local function getData(): any
	if dataService == nil then
		local ok, res = pcall(function()
			return require(script.Parent.Parent.Data.DataService)
		end)
		if ok then
			dataService = res
		end
	end
	return dataService
end

-- Pass 10: how long the player was the only one here (Social/AloneState). Nil-safe: a missing module logs zeros.
local aloneState: any = nil
local function getAlone(): any
	if aloneState == nil then
		local ok, res = pcall(function()
			return require(script.Parent.Parent.Social.AloneState)
		end)
		if ok then
			aloneState = res
		end
	end
	return aloneState
end

local function sessionMinutes(player: Player): number
	local t0 = sessionStart[player.UserId]
	return if t0 then Logic.minutes(os.clock() - t0) else 0
end

------------------------------------------------------------------------ raw Roblox calls (all pcall'd)
local FIELD_KEYS = { "CustomField01", "CustomField02", "CustomField03" }

local function customFieldTable(fields: { string }): { [any]: string }?
	if #fields == 0 then
		return nil
	end
	local out: { [any]: string } = {}
	for i, v in fields do
		out[(Enum :: any).AnalyticsCustomFieldKeys[FIELD_KEYS[i]]] = v
	end
	return out
end

local function rawCustom(player: Player, name: string, value: number, fields: { string })
	if rbx == nil then
		return
	end
	safe("LogCustomEvent", function()
		rbx:LogCustomEvent(player, name, value, customFieldTable(fields))
	end)
end

local function rawEconomy(player: Player, e: any, sku: string?)
	if rbx == nil then
		return
	end
	safe("LogEconomyEvent", function()
		local flow = if e.flow == "Source"
			then (Enum :: any).AnalyticsEconomyFlowType.Source
			else (Enum :: any).AnalyticsEconomyFlowType.Sink
		-- Engine signature (Creator Docs, checked 10 Dec 2026): (player, flowType, currencyType, amount, endingBalance,
		-- transactionType, itemSku, customFields). amount is always positive; flowType carries the direction.
		rbx:LogEconomyEvent(player, flow, Contract.Economy.currency, math.abs(e.amount), e.balance, e.reason, sku or e.reason)
	end)
end

local function rawProgression(player: Player, path: string, level: number, levelName: string)
	if rbx == nil then
		return
	end
	safe("LogProgressionEvent", function()
		rbx:LogProgressionEvent(player, path, (Enum :: any).AnalyticsProgressionType.Complete, level, levelName)
	end)
end

local function rawFunnel(player: Player, step: number, name: string)
	if rbx == nil then
		return
	end
	safe("LogOnboardingFunnelStepEvent", function()
		rbx:LogOnboardingFunnelStepEvent(player, step, name)
	end)
end

------------------------------------------------------------------------ public API (Services.AnalyticsService)
-- Each funnel step is logged once per player. DataService persists the highest step (so a returning
-- player never replays the funnel) and calls this for server-side steps; this is the second guard.
function AnalyticsService.funnel(player: Player, stepName: string)
	local f = funnelByName[stepName]
	if f == nil then
		warnOnce("funnel:" .. tostring(stepName), "unknown funnel step '" .. tostring(stepName) .. "'")
		return
	end
	if Logic.firstTime(funnelGate, player.UserId, f.step) then
		rawFunnel(player, f.step, f.name)
	end
end

-- Retention funnel steps (Analytics.Funnel entries with once = "firsts", 12 Dec): each is logged once per player
-- EVER, however many sessions it takes. DataService.markFirst keeps the marker in the save (PlayerData.firsts);
-- they can happen in any order, so they do not touch the ordered funnelStep high-water mark.
function AnalyticsService.first(player: Player, stepName: string)
	if not Logic.isFirstsStep(funnelByName[stepName]) then
		warnOnce("first:" .. tostring(stepName), "'" .. tostring(stepName) .. "' is not a once-ever funnel step")
		return
	end
	local ds = getData()
	if ds == nil or ds.markFirst == nil then
		return
	end
	local ok, isFirst = pcall(ds.markFirst, player, stepName)
	if ok and isFirst == true then
		AnalyticsService.funnel(player, stepName)
	end
end

function AnalyticsService.custom(player: Player, name: string, value: number, fields: { string }?)
	local spec = Contract.Custom[name]
	if spec == nil then
		warnOnce("custom:" .. tostring(name), "unknown custom event '" .. tostring(name) .. "'")
		return
	end
	local v = Logic.cleanValue(value)
	if v == nil then
		return
	end
	rawCustom(player, name, v, Logic.shapeFields(fields))
end

-- Economy flow is driven by the CoinsChanged bus event (single source of truth), so a call WITHOUT an
-- itemSku is ignored: DataService.logEconomy still makes that call and logging it too would double
-- count. A call WITH an itemSku (a purchase of a named item) is logged straight away.
function AnalyticsService.economy(player: Player, reason: string, amount: number, endingBalance: number, itemSku: string?)
	if itemSku == nil then
		return
	end
	if not Logic.cleanValue(amount) or not Logic.cleanValue(endingBalance) or amount == 0 then
		return
	end
	rawEconomy(player, { reason = reason, amount = math.abs(amount), balance = endingBalance, flow = "Sink" }, itemSku)
end

------------------------------------------------------------------------ economy batching
local function logEconEvents(player: Player?, events: { any })
	if player == nil then
		return
	end
	for _, e in events do
		rawEconomy(player, e, nil)
	end
end

local function onCoinsChanged(p: any)
	local player: Player = p.player
	logEconEvents(player, Logic.add(batcher, player.UserId, p.reason, p.delta, p.coins, os.clock()))
end

local function flushPlayer(player: Player)
	logEconEvents(player, Logic.flush(batcher, player.UserId))
end

local function flushDue()
	for _, item in Logic.due(batcher, os.clock()) do
		logEconEvents(Players:GetPlayerByUserId(item.key), { item.event })
	end
end

local function flushEverything()
	for _, item in Logic.flushAll(batcher) do
		logEconEvents(Players:GetPlayerByUserId(item.key), { item.event })
	end
end

------------------------------------------------------------------------ session end
local function endSession(player: Player)
	local uid = player.UserId
	if sessionEnded[uid] or sessionStart[uid] == nil then
		return
	end
	sessionEnded[uid] = true
	flushPlayer(player)
	local funnelStep = 0
	local ds = getData()
	if ds ~= nil then
		local ok, d = pcall(ds.get, player)
		if ok and d ~= nil then
			funnelStep = d.funnelStep or 0
		end
	end
	local minutes = sessionMinutes(player)
	AnalyticsService.custom(player, "SessionEnd", minutes, {
		tostring(sessionTames[uid] or 0),
		tostring(funnelStep),
		Logic.bucketLabel(Logic.bucketFor(minutes, Contract.SessionBuckets)),
	})
	-- pass 10: SessionEnd has no custom field left (three is the platform limit), so the empty-server numbers ride on
	-- a twin event logged with it: seconds alone this session, players in the server now, the same bucket label
	local alone = getAlone()
	local secondsAlone = 0
	if alone ~= nil then
		local okA, v = pcall(alone.secondsAlone, player)
		secondsAlone = if okA and type(v) == "number" then math.floor(v) else 0
	end
	AnalyticsService.custom(player, "SessionAlone", secondsAlone, {
		tostring(#Players:GetPlayers()),
		Logic.bucketLabel(Logic.bucketFor(minutes, Contract.SessionBuckets)),
	})
end

-- Session length buckets (Analytics.SessionBuckets): logged live as each is passed, so a crash or a closed tab
-- still leaves the length behind. Checked every 10 s; a late check logs every bucket crossed, once each.
local function checkBuckets()
	for uid, t0 in sessionStart do
		local player = Players:GetPlayerByUserId(uid)
		if player ~= nil and not sessionEnded[uid] then
			local minutes = Logic.minutes(os.clock() - t0)
			for _, b in Logic.newBuckets(minutes, sessionBucket[uid] or 0, Contract.SessionBuckets) do
				sessionBucket[uid] = b
				AnalyticsService.custom(player, "SessionBucket", b, { Logic.bucketLabel(b) })
			end
		end
	end
end

local function onPlayerAdded(player: Player)
	sessionStart[player.UserId] = os.clock()
	sessionBucket[player.UserId] = 0
	sessionTames[player.UserId] = 0
	sessionEnded[player.UserId] = nil
	-- First glider flight: World/Glider sets this attribute when a glide starts (no World edit needed).
	glideConn[player.UserId] = player:GetAttributeChangedSignal(Logic.GLIDE_ATTRIBUTE):Connect(function()
		if player:GetAttribute(Logic.GLIDE_ATTRIBUTE) ~= nil then
			safe("firstGlide", function()
				AnalyticsService.first(player, "FirstGliderFlight")
			end)
		end
	end)
end

local function onPlayerRemoving(player: Player)
	local uid = player.UserId
	safe("endSession", function()
		endSession(player)
	end)
	Logic.forgetFunnel(funnelGate, uid)
	Logic.forgetLimiter(perPlayerLimiter, uid)
	for name in Contract.Custom do
		Logic.forgetLimiter(perNameLimiter, tostring(uid) .. ":" .. name)
	end
	sessionStart[uid] = nil
	sessionBucket[uid] = nil
	sessionTames[uid] = nil
	sessionEnded[uid] = nil
	local conn = glideConn[uid]
	if conn ~= nil then
		conn:Disconnect()
		glideConn[uid] = nil
	end
end

------------------------------------------------------------------------ remotes
-- Client-only funnel steps. Only steps flagged clientReported, and only moving forward: DataService
-- owns the persisted high-water mark and says whether this step moved it.
local function onTutorialStep(player: Player, step: number)
	local f = funnelByStep[step]
	if f == nil or f.clientReported ~= true then
		return
	end
	local ds = getData()
	if ds == nil then
		return
	end
	local ok, moved = pcall(ds.setFunnelStep, player, step)
	if ok and moved then
		AnalyticsService.funnel(player, f.name)
	end
end

local function onClientEvent(player: Player, name: string, raw: string?)
	local now = os.clock()
	local uid = player.UserId
	if not Logic.take(perPlayerLimiter, uid, now) then
		return
	end
	if not Logic.take(perNameLimiter, tostring(uid) .. ":" .. name, now) then
		return
	end
	local value, fields = Contract.parseClientValue(name, raw)
	if value == nil or fields == nil then
		return -- unknown, server-only or malformed: dropped silently
	end
	AnalyticsService.custom(player, name, value, fields)
end

------------------------------------------------------------------------ bus subscriptions
local function bus(name: string, fn: (any) -> ())
	Events.server:on(name, function(payload: any)
		safe("bus:" .. name, function()
			fn(payload)
		end)
	end)
end

local function playerFromUserId(userId: any): Player?
	local n = tonumber(userId)
	return if n then Players:GetPlayerByUserId(n) else nil
end

local function subscribe()
	local N = Events.Names

	bus(N.CoinsChanged, onCoinsChanged)

	bus(N.CreatureTamed, function(p)
		local r = p.result
		local rank = Contract.RarityRank[r.rarity] or 0
		sessionTames[p.player.UserId] = (sessionTames[p.player.UserId] or 0) + 1
		AnalyticsService.custom(p.player, "Tame", rank, { r.creatureId, r.rarity, r.finish })
	end)

	bus(N.IslandUnlocked, function(p)
		local isl = (Config :: any).IslandById[p.islandId]
		rawProgression(p.player, Contract.Progression.IslandReached, if isl then isl.order else 0, tostring(p.islandId))
		local step = Logic.ISLAND_FUNNEL[tostring(p.islandId)]
		if step ~= nil then
			AnalyticsService.first(p.player, step)
		end
	end)

	-- 12 Dec retention funnel: first pet equip, first chest, first Alpha, first rebirth, first quest claimed
	-- (island 2 to 4 above, first glider flight on the player attribute in onPlayerAdded).
	bus(N.PetEquipped, function(p)
		if p.equipped == true then
			AnalyticsService.first(p.player, "FirstPetEquip")
		end
	end)
	bus(N.ChestOpened, function(p)
		AnalyticsService.first(p.player, "FirstChestFound")
	end)
	bus(N.AlphaTamed, function(p)
		AnalyticsService.first(p.player, "FirstAlphaTamed")
	end)
	bus(N.QuestClaimed, function(p)
		AnalyticsService.custom(p.player, "QuestClaimed", p.coins, { tostring(p.kind), tostring(p.tier), tostring(p.totalClaimed) })
		AnalyticsService.first(p.player, "FirstQuestClaimed")
		if type(p.claimedToday) == "number" and type(p.cap) == "number" and p.claimedToday >= p.cap then
			AnalyticsService.custom(p.player, "QuestsCompletedDay", p.claimedToday, { tostring(p.cap) })
		end
	end)

	-- World spec 7.5: every stage unlock logs a custom event, a progression event and (stage 3) the funnel
	-- step. minutesPlayed is stats.playSeconds, so pacing can be compared with Stage.reachMinutes.
	bus(N.StageUnlocked, function(p)
		local order = tonumber(p.order) or 0
		local stageId = tostring(p.stageId)
		local minutes = 0
		local ds = getData()
		if ds ~= nil then
			local ok, d = pcall(ds.get, p.player)
			if ok and d ~= nil and d.stats ~= nil then
				minutes = Logic.minutes(d.stats.playSeconds or 0)
			end
		end
		AnalyticsService.custom(p.player, "StageUnlocked", order, { stageId, tostring(minutes) })
		rawProgression(p.player, Contract.Progression.StageReached, order, stageId)
		-- Economy normally logs the funnel step through its queue; setFunnelStep says whether it still
		-- needs logging so the step is never counted twice.
		if order == Logic.STAGE3_ORDER and ds ~= nil then
			local step = funnelByName["Stage3Unlocked"]
			local ok, moved = pcall(ds.setFunnelStep, p.player, step.step)
			if ok and moved then
				AnalyticsService.funnel(p.player, "Stage3Unlocked")
			end
		end
	end)

	-- Pass 9: Stage Stamps (R5). A tame logs one StampEarned per stamp; a load that claims old stamps logs one
	-- StampsBackfilled for the lot.
	bus(N.StageStampEarned, function(p)
		if p.source == "Backfill" then
			AnalyticsService.custom(p.player, "StampsBackfilled", tonumber(p.count) or 0, { tostring(p.points), tostring(p.total) })
		else
			AnalyticsService.custom(p.player, "StampEarned", tonumber(p.total) or 0, { tostring(p.stageId), tostring(p.points) })
		end
	end)

	bus(N.Rebirth, function(p)
		AnalyticsService.first(p.player, "FirstRebirth")
		rawProgression(p.player, Contract.Progression.Rebirth, p.rebirths, "Rebirth" .. tostring(p.rebirths))
		AnalyticsService.custom(p.player, "Rebirth", p.rebirths, nil)
	end)

	bus(N.PenFull, function(p)
		AnalyticsService.custom(p.player, "PenFull", sessionMinutes(p.player), { tostring(p.capacity) })
	end)

	bus(N.EggBought, function(p)
		AnalyticsService.custom(p.player, "EggBought", p.price, { tostring(p.eggId) })
	end)

	bus(N.DailyGiftClaimed, function(p)
		AnalyticsService.custom(p.player, "DailyGiftClaimed", p.day, nil)
	end)

	bus(N.OfflineEarningsClaimed, function(p)
		AnalyticsService.custom(p.player, "OfflineClaimed", p.coins, { Logic.hoursAway(p.seconds) })
	end)

	-- FlockJoined is logged at FlockEnded for each player who tamed at least one (contract note).
	bus(N.FlockEnded, function(p)
		for userId, tames in p.tamedBy do
			local player = playerFromUserId(userId)
			if player and type(tames) == "number" and tames >= 1 then
				AnalyticsService.custom(player, "FlockJoined", tames, nil)
			end
		end
	end)

	-- pass 9 Team Tame: the finisher's TeamTame, one AssistTame per helper, one AssistDenied per turned-down player
	bus(N.TeamTame, function(p)
		local rarity, source = tostring(p.rarity), tostring(p.source)
		if #p.helpers > 0 then
			AnalyticsService.custom(p.finisher, "TeamTame", #p.helpers + 1, { rarity, source })
		end
		for _, h in p.helpers do
			AnalyticsService.custom(h.player, "AssistTame", math.floor(h.share * 100 + 0.5), { rarity, source })
		end
		for _, d in p.denied do
			local player = playerFromUserId(d.userId)
			if player then
				AnalyticsService.custom(player, "AssistDenied", math.floor(d.share * 100 + 0.5), { tostring(d.reason), rarity })
			end
		end
	end)

	bus(N.PurchaseGranted, function(p)
		AnalyticsService.custom(p.player, "PurchaseCompleted", p.robux, { tostring(p.productId), tostring(p.kind), tostring(p.source or "roblox") })
	end)
	-- robux12: every animal out of the premium pod, so its real odds can be checked against the ones shown
	bus(N.StoreGranted, function(p)
		local r = p.result
		if r.kind == "Pod" and type(r.pulls) == "table" then
			for _, pull in r.pulls do
				AnalyticsService.custom(p.player, "PodPull", tonumber(pull.number) or 1, { tostring(pull.creatureId), if r.fixed then "fixed" else "chance" })
			end
		end
	end)

	-- Data releases the profile just before the final save; Players.PlayerRemoving is the backstop.
	bus(N.PlayerDataReleasing, function(p)
		endSession(p.player)
	end)
end

------------------------------------------------------------------------ start
function AnalyticsService.start()
	if started then
		return
	end
	started = true

	local ok, svc = pcall(function()
		return game:GetService("AnalyticsService")
	end)
	rbx = if ok then svc else nil
	if rbx == nil then
		warnOnce("service", "Roblox AnalyticsService unavailable; analytics will be no-ops")
	end

	for _, p in Players:GetPlayers() do
		onPlayerAdded(p)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)

	subscribe()
	Net.onEvent("TutorialStep", onTutorialStep)
	Net.onEvent("ClientEvent", onClientEvent)

	-- Release batched income as each 60 s window ends, even if the player stops earning.
	task.spawn(function()
		while true do
			task.wait(10)
			safe("flushDue", flushDue)
			safe("sessionBuckets", checkBuckets)
		end
	end)
	game:BindToClose(function()
		safe("flushAll", flushEverything)
	end)
end

return AnalyticsService
