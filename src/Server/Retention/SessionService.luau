--!strict
-- Pass 9 session retention on the server (Retention role): playtime gifts, the free daily spin, server events.
-- The maths is Logic/Sessions9 (Lune-tested); the numbers are Config.Sessions. Design review (docs/retention9.md
-- 3.2, 3.3): gifts pay themselves when they come due and stop at 30 minutes; the spin is free only (one a UTC day,
-- one more from the 30-minute gift), its slice rolled here; events run on a UTC schedule every server shares, plus
-- this server's own pre-rolled mini events, so the HUD can count down to the next one.
-- Roblox runtime. Rewards go through DataBridge.grantReward (Data's bundle), the wheel's counters through
-- DataBridge.mutate (PlayerData.spin), the event effects through DataService.setEventMultipliers.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Contracts = Shared:WaitForChild("Contracts")
local Net = require(Contracts:WaitForChild("Net")) :: any
local Events = require(Contracts:WaitForChild("Events")) :: any
local Config = require(Shared:WaitForChild("Config")) :: any
local S = require(Shared:WaitForChild("Logic"):WaitForChild("Sessions9")) :: any

local FeatureGate = require(Shared:WaitForChild("Logic"):WaitForChild("FeatureGate"))
local DataBridge = require(script.Parent.DataBridge)
local StarterNestLogic = require(script.Parent.StarterNestLogic)

local SessionService = {}

local Cfg = Config.Sessions
local N = Events.Names
local rng = Random.new()

local stagesByOrder: { [number]: any } = {}
local lastOrder = 0
for _, st in Config.Stages do
	stagesByOrder[st.order] = st
	lastOrder = math.max(lastOrder, st.order)
end

local analyticsModule: any = nil
local function analytics(): any
	if analyticsModule == nil then
		local folder = ServerScriptService:FindFirstChild("Server")
		local a = folder and folder:FindFirstChild("Analytics")
		local mod = a and a:FindFirstChild("AnalyticsService")
		local ok, res = false, nil
		if mod then
			ok, res = pcall(require, mod)
		end
		analyticsModule = if ok and type(res) == "table" then res else false
	end
	return if analyticsModule then analyticsModule else nil
end

local function logCustom(player: Player, name: string, value: number, fields: { string })
	local a = analytics()
	if a and type(a.custom) == "function" then
		pcall(a.custom, player, name, value, fields)
	end
end

-- display9: the pure Sessions9.gateCoins, the same function the Gifts panel shows its previews with
local function gateCoins(player: Player): number
	local d = DataBridge.view(player)
	return S.gateCoins(stagesByOrder, lastOrder, if d then d.highestStage or 1 else 1)
end

local function rewardKind(r: any): string
	if r.pod then
		return "Pod"
	elseif r.points then
		return "Point"
	elseif r.luckMinutes then
		return "Luck"
	elseif r.spins then
		return "Spin"
	end
	return "Coins"
end

-- Pays one reward (gift or wheel slice) and returns what was given.
local function pay(player: Player, reward: any, reason: string): any
	local given: any = {}
	local bundle = S.bundle(reward, gateCoins(player))
	if next(bundle) ~= nil then
		local got = DataBridge.grantReward(player, bundle, reason)
		if type(got) == "table" then
			given.coins, given.luckMinutes, given.points, given.pod = got.coins, got.luckMinutes, got.points, got.pod
		end
	end
	if type(reward.spins) == "number" and reward.spins > 0 then
		local added = DataBridge.mutate(player, { "spin" }, function(d: any)
			return S.addSpins(d.spin, reward.spins, Cfg.spin.maxExtra)
		end)
		if type(added) == "number" and added > 0 then
			given.spins = added
		end
	end
	return given
end

------------------------------------------------------------------------ playtime gifts
type Session = { startedAt: number, claimed: { [string]: boolean } }
local sessions: { [Player]: Session } = {}

local function sendGifts(player: Player, granted: any)
	local s = sessions[player]
	if s then
		Net.fire("GiftsState", player, s.startedAt, table.clone(s.claimed), granted or {})
	end
end

-- Pays every gift that has come due (normally one; after a stall, all of them in order).
local function giftTick(player: Player)
	local s = sessions[player]
	if not s or not DataBridge.view(player) then
		return
	end
	local now = Workspace:GetServerTimeNow()
	for _, v in S.due(Cfg, s.startedAt, now, s.claimed) do
		s.claimed[v.id] = true -- first, so a slow grant can never pay twice
		local g = Cfg.gifts[v.index]
		local given = pay(player, g.reward, Events.CoinReason.Gift)
		given.id = v.id
		sendGifts(player, given)
		logCustom(player, "GiftClaimed", math.floor((now - s.startedAt) / 60), { v.id, rewardKind(g.reward) })
	end
end

-- Pass 10 starter nest (Config.FirstSession.starterNest): the free Quick egg at minute 3 of the first session, then
-- the free Overnight egg once that one is collected. Once per account (milestones); the client toasts it.
local function starterNestTick(player: Player)
	local fs = Config.FirstSession
	local cfg = if fs then fs.starterNest else nil
	local s = sessions[player]
	local d = DataBridge.view(player)
	if not cfg or not cfg.enabled or not s or not d then
		return
	end
	local first = (if d.stats then d.stats.sessions or 0 else 0) <= 1
	local which = StarterNestLogic.due(d, cfg, (Workspace:GetServerTimeNow() - s.startedAt) / 60, first)
	if which == nil then
		return
	end
	local tier = DataBridge.mutate(player, { "nest", "milestones" }, function(data: any, _s: any, ctx: any)
		return StarterNestLogic.place(data, cfg, which, ctx.now)
	end)
	if type(tier) == "string" then
		logCustom(player, "StarterNestPlaced", math.floor((Workspace:GetServerTimeNow() - s.startedAt) / 60), { which, tier })
	end
end

------------------------------------------------------------------------ daily spin
local spinning: { [Player]: boolean } = {}

local function spinWheel(player: Player): any
	if spinning[player] then
		return { ok = false, code = "Busy" }
	end
	local view = DataBridge.view(player)
	if not view then
		return { ok = false, code = "NotReady" }
	end
	if not FeatureGate.isUnlocked(view, "DailyGift") then
		return { ok = false, code = "Locked", data = { featureId = "DailyGift" } } -- spawn11: the wheel is a Daily tab
	end
	spinning[player] = true
	local now = os.time()
	local kind: string? = nil
	local spinCopy: any = nil
	DataBridge.mutate(player, { "spin" }, function(d: any)
		local ok, k = S.useSpin(d.spin, now)
		if ok then
			kind = k
			spinCopy = table.clone(d.spin)
		end
		return nil
	end)
	if not kind then
		spinning[player] = nil
		return { ok = false, code = "NoSpins" }
	end
	local segs = Cfg.spin.segments
	local i = S.pickSegment(segs, rng:NextNumber())
	local seg = segs[i]
	local given = pay(player, seg.reward, Events.CoinReason.Spin)
	spinning[player] = nil
	logCustom(player, "SpinUsed", spinCopy.total, { kind :: string, seg.id })
	return {
		ok = true, code = "Ok",
		data = {
			segment = i, segmentId = seg.id, kind = kind, coins = given.coins, luckMinutes = given.luckMinutes,
			points = given.points, pod = given.pod, spin = spinCopy,
		},
	}
end

------------------------------------------------------------------------ server events
type Window = { id: string, startsAt: number, endsAt: number }
local current: Window? = nil
local currentSource = "None"
local plannedMini: Window? = nil -- this server's next mini event, rolled in advance so the HUD can count down
local nextMiniRollAt = 0

local function planMini(now: number)
	local at = now + S.miniGap(Cfg, rng:NextNumber())
	plannedMini = S.miniAt(Cfg, at, rng:NextNumber())
	if plannedMini == nil then
		nextMiniRollAt = at -- the schedule was in the way: try again from then
	end
end

local function nextWindow(now: number): Window?
	local mini: Window? = nil
	if plannedMini and (plannedMini :: Window).startsAt > now then
		mini = plannedMini
	end
	return S.sooner(S.nextGlobal(Cfg, now), mini)
end

local function sendEvent(to: Player?)
	local now = os.time()
	local nx = nextWindow(now)
	local id = if current then (current :: Window).id else ""
	local endsAt = if current then (current :: Window).endsAt else 0
	local nid = if nx then (nx :: Window).id else ""
	local nat = if nx then (nx :: Window).startsAt else 0
	if to then
		Net.fire("ServerEvent", to, id, endsAt, nid, nat, currentSource)
	else
		Net.fireAll("ServerEvent", id, endsAt, nid, nat, currentSource)
	end
end

local function applyEvent(win: Window?, source: string)
	current = win
	currentSource = if win then source else "None"
	local luck, coins = S.effects(Cfg, if win then { (win :: Window).id } else {})
	local ds = DataBridge.DataService
	if type(ds.setEventMultipliers) == "function" then
		ds.setEventMultipliers(luck, coins)
	end
	Events.server:emit(N.ServerEventChanged, { id = if win then (win :: Window).id else nil, endsAt = if win then (win :: Window).endsAt else 0, luck = luck, coins = coins })
	sendEvent(nil)
	if win then
		for _, p in Players:GetPlayers() do
			logCustom(p, "ServerEventSeen", math.ceil(((win :: Window).endsAt - os.time()) / 60), { (win :: Window).id, source })
		end
	end
end

local lastBroadcast = 0
local function eventTick()
	local now = os.time()
	local g = S.globalAt(Cfg, now)
	local want: Window? = nil
	local source = "None"
	if g then
		want, source = g, "Global"
	elseif current and currentSource == "Mini" and (current :: Window).endsAt > now then
		want, source = current, "Mini"
	elseif plannedMini and (plannedMini :: Window).startsAt <= now and (plannedMini :: Window).endsAt > now then
		want, source = plannedMini, "Mini"
		plannedMini = nil
	end
	if plannedMini == nil and source ~= "Mini" and now >= nextMiniRollAt then
		planMini(now)
	end
	local changed = (want == nil) ~= (current == nil)
		or (want ~= nil and current ~= nil and ((want :: Window).id ~= (current :: Window).id or (want :: Window).startsAt ~= (current :: Window).startsAt))
	if changed then
		applyEvent(want, source)
		lastBroadcast = now
	elseif now - lastBroadcast >= 60 then
		lastBroadcast = now
		sendEvent(nil) -- keeps the next-event countdown honest (a mini event planned meanwhile)
	end
end

------------------------------------------------------------------------ start
function SessionService.start()
	Net.onInvoke("SpinWheel", spinWheel)

	local function onLoaded(player: Player)
		if not sessions[player] then
			sessions[player] = { startedAt = Workspace:GetServerTimeNow(), claimed = {} }
		end
		sendGifts(player, nil)
		sendEvent(player)
		if current then
			logCustom(player, "ServerEventSeen", math.ceil(((current :: Window).endsAt - os.time()) / 60), { (current :: Window).id, "Join" })
		end
	end
	Events.server:on(N.PlayerDataLoaded, function(p: any)
		onLoaded(p.player)
	end)
	for _, player in Players:GetPlayers() do
		if DataBridge.view(player) then
			task.spawn(onLoaded, player)
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		sessions[player] = nil
		spinning[player] = nil
	end)

	planMini(os.time())
	task.spawn(function()
		while true do
			task.wait(1)
			local okE, errE = pcall(eventTick)
			if not okE then
				warn("Retention: event tick failed: " .. tostring(errE))
			end
			for player in sessions do
				local okG, errG = pcall(giftTick, player)
				if not okG then
					warn("Retention: gift tick failed: " .. tostring(errG))
				end
				local okN, errN = pcall(starterNestTick, player)
				if not okN then
					warn("Retention: starter nest tick failed: " .. tostring(errN))
				end
			end
		end
	end)
end

-- Studio test hooks (DevCommands may call these): move this session's clock forward, or start an event now.
function SessionService.devSkipMinutes(player: Player, minutes: number)
	local s = sessions[player]
	if s then
		s.startedAt -= minutes * 60
		sendGifts(player, nil)
	end
end

function SessionService.devStartEvent(id: string)
	local d = S.eventDef(Cfg, id)
	if d then
		local now = os.time()
		plannedMini = { id = id, startsAt = now, endsAt = now + d.minutes * 60 }
	end
end

return SessionService
