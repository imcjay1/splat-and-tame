--!strict
-- ServerScriptService.Server.Data.DataService
-- Runtime half of Economy and data: loading and saving profiles, replication, the income tick and
-- the public API other roles call (see Contracts/Services.luau). All rules live in Engine (pure,
-- tested in Lune); this module only wires them to Players, DataStores, remotes and attributes.

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local BadgeService = game:GetService("BadgeService")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Contracts = Shared:WaitForChild("Contracts")
local Net = require(Contracts:WaitForChild("Net"))
local Events = require(Contracts:WaitForChild("Events"))
local PlayerData = require(Contracts:WaitForChild("PlayerData"))
local World = require(Contracts:WaitForChild("World"))
local AnalyticsContract = require(Contracts:WaitForChild("Analytics"))
local Config = require(Shared:WaitForChild("Config"))
local LogicFolder = Shared:WaitForChild("Logic")

local Engine = require(script.Parent.Engine)
local Retry = require(script.Parent.Retry)
local SaveGate = require(script.Parent.SaveGate)
local SessionLock = require(script.Parent.SessionLock)
local StoreAdapter = require(script.Parent.StoreAdapter)

local Logic = {
	Rolls = require(LogicFolder:WaitForChild("Rolls")),
	Luck = require(LogicFolder:WaitForChild("Luck")),
	Costs = require(LogicFolder:WaitForChild("Costs")),
	Income = require(LogicFolder:WaitForChild("Income")),
	Pen = require(LogicFolder:WaitForChild("Pen")),
	Daily = require(LogicFolder:WaitForChild("Daily")),
	IndexSets = require(LogicFolder:WaitForChild("IndexSets")),
	EggShop = require(LogicFolder:WaitForChild("EggShop")),
	EggValue = require(LogicFolder:WaitForChild("EggValue")),
	PodOdds = require(LogicFolder:WaitForChild("PodOdds")),
	Prng = require(LogicFolder:WaitForChild("Prng")),
	Gates = require(LogicFolder:WaitForChild("Gates")),
	PetMath = require(LogicFolder:WaitForChild("PetMath")),
	Progress = require(LogicFolder:WaitForChild("Progress")),
	Quests = require(LogicFolder:WaitForChild("Quests")),
	Design4 = require(LogicFolder:WaitForChild("Design4")),
	StageStamps = require(LogicFolder:WaitForChild("StageStamps")), -- pass 9, R5
	EconBudget = require(LogicFolder:WaitForChild("EconBudget")), -- pass 9 reward budget (session reward decay)
	StorePod = require(LogicFolder:WaitForChild("StorePod")), -- robux12 premium pod
	StoreHaul = require(LogicFolder:WaitForChild("StoreHaul")), -- robux12 coin amounts
}

-- A species whose model is not in the place yet is never rolled (pods, rare upgrades, the ceiling backstop).
-- An empty or absent folder is a bare dev place: allow everything, as Creatures/ArtReady does.
local warnedNoModel = false
local function hasModel(creature: any): boolean
	local folder = game:GetService("ReplicatedStorage"):FindFirstChild("CreatureModels")
	if folder == nil or #folder:GetChildren() == 0 then
		return true
	end
	local model = folder:FindFirstChild(creature.modelKey)
	if model ~= nil and model:IsA("Model") then
		return true
	end
	if not warnedNoModel then
		warnedNoModel = true
		warn("DataService: no model for " .. creature.id .. "; species without one are left out of every roll")
	end
	return false
end

local E = Engine.create({
	IsReady = hasModel,
	Config = Config, Logic = Logic, PlayerData = PlayerData, QuestFlow = require(script.Parent.QuestFlow),
	Pass4 = require(script.Parent.Pass4),
	LuckTier = require(script.Parent.LuckTier), -- pass 11 luck tiers
	StoreRules = require(script.Parent.StoreRules), -- robux12: the Robux store on a save
})

local AUTOSAVE_SECONDS = 60 -- also the session-lock heartbeat (SessionLock.HEARTBEAT_SECONDS)
assert(AUTOSAVE_SECONDS <= SessionLock.HEARTBEAT_SECONDS, "autosave must refresh the session lock at least every HEARTBEAT_SECONDS")
local LOAD_ATTEMPTS = 6
local SAVE_ATTEMPTS = 5
local CLOSE_WAIT_SECONDS = 25
local KICK_MESSAGE = "We could not load your save, so we stopped you playing on unsaved progress. Nothing was lost. Please rejoin in a minute."

local JOB_ID: string = if game.JobId ~= "" then game.JobId else "studio_" .. HttpService:GenerateGUID(false)
local JOB_SHORT = string.sub(string.gsub(JOB_ID, "[^%w]", ""), 1, 6)

local DataService = {}

type Session = { [string]: any }
local sessions: { [Player]: Session } = {}
type PassState = { owned: boolean, active: boolean, unsure: boolean? }
local pendingPasses: { [Player]: { [string]: PassState } } = {}
-- robux12: Commerce has asked Roblox about every pass of this player. A returning player's load waits for it (briefly), so
-- 2x Coins and VIP count in the coins earned while away, as their cards say.
local passesChecked: { [Player]: boolean } = {}
local PASS_WAIT_SECONDS = 4
local loadFailed: { [Player]: boolean } = {}
local plotTaken: { [number]: Player } = {}
local colourTaken: { [number]: Player } = {}
local uidCounter = 0
local paintStormActive = false
-- pass 9 server events (Retention's SessionService): luck and live pen income multipliers while one runs
local eventLuck, eventCoins = 1, 1
local storeCoins = 1 -- robux12: a bought Coin Rush. The larger of the two counts; they never multiply each other
local started = false
-- robux12: runs just before the closing saves (ServerBoosts hands unused bought minutes back). Must not yield.
local beforeClose: { () -> () } = {}
function DataService.addBeforeClose(fn: () -> ())
	table.insert(beforeClose, fn)
end

local funnelNames: { [number]: string } = {}
for _, f in AnalyticsContract.Funnel do
	funnelNames[f.step] = f.name
end

------------------------------------------------------------------------------- helpers
local analyticsModule: any = nil
local function analytics(): any
	if analyticsModule ~= nil then
		return analyticsModule
	end
	local folder = ServerScriptService:FindFirstChild("Server")
	local analyticsFolder = folder and folder:FindFirstChild("Analytics")
	local mod = analyticsFolder and analyticsFolder:FindFirstChild("AnalyticsService")
	if mod then
		local ok, res = pcall(require, mod)
		if ok then
			analyticsModule = res
			return res
		end
	end
	return nil
end

local function makeCtx(): { [string]: any }
	return {
		now = os.time(),
		rng = math.random,
		paintStorm = paintStormActive,
		eventLuck = eventLuck,
		eventCoins = math.max(eventCoins, storeCoins),
		nextUid = function(): string
			uidCounter += 1
			return string.format("c_%s_%d", JOB_SHORT, uidCounter)
		end,
	}
end

local function deepCopy(v: any): any
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	for k, x in v do
		out[k] = deepCopy(x)
	end
	return out
end

local function loadedSession(player: Player): Session?
	local s = sessions[player]
	if s ~= nil and s.loaded == true then
		return s
	end
	return nil
end

local function announceTame(player: Player, result: { [string]: any })
	local rarity = Config.RarityById[result.rarity]
	if not rarity or rarity.announce ~= "Server" then
		return
	end
	Net.fireAll("Announcement", Events.Announcements.RareTame, {
		userId = player.UserId, displayName = player.DisplayName, creatureId = result.creatureId,
		rarity = result.rarity, finish = result.finish, oddsOneIn = result.oddsOneIn,
	})
	if result.rarity == "Secret" then
		Net.fireAll("Announcement", Events.Announcements.SkyTakeover, {
			userId = player.UserId, creatureId = result.creatureId,
			palette = { rarity.colour, 0x3FE0D0 }, duration = rarity.cinematicSeconds,
		})
	end
end
DataService.announceTame = announceTame

local function pushEggShop(player: Player, s: Session)
	local state = E.eggShopState(s, makeCtx())
	s.shopRestockId = Logic.EggShop.restockId(os.time(), Config.Eggs.Shop)
	local wire = E.eggShopWire(state)
	Net.fire("EggShopState", player, wire.slots, wire.restockAt)
end

-- Pass 4: player XP, level-ups and reward tames queued by the Engine. XpGained is batched to at most one send
-- per XP_BATCH_SECONDS per player (gains inside the window are summed; the reason of the largest gain wins).
-- LevelUp and reward TameResults wait for the first snapshot, so a level gained during load is not lost.
local XP_BATCH_SECONDS = 0.25
local function sendXp(player: Player, s: Session)
	local pending = s.xpPending
	s.xpPending = nil
	s.xpTimer = nil
	if pending == nil or sessions[player] ~= s then
		return
	end
	local level, xp, xpToNext = E.level(s)
	Net.fire("XpGained", player, pending.amount, pending.reason, level, xp, xpToNext)
end

local function flushProgress(player: Player, s: Session)
	local q = s.queue
	if #q.xp > 0 then
		local list = q.xp
		q.xp = {}
		local pending = s.xpPending or { amount = 0, reason = "Tame", biggest = 0 }
		for _, g in list do
			pending.amount += g.amount
			if g.amount > pending.biggest then
				pending.biggest, pending.reason = g.amount, g.reason
			end
		end
		s.xpPending = pending
		if not s.xpTimer then
			s.xpTimer = true
			task.delay(XP_BATCH_SECONDS, sendXp, player, s)
		end
	end
	if not s.snapshotSent then
		return
	end
	if #q.levelUps > 0 then
		local ups = q.levelUps
		q.levelUps = {}
		for _, up in ups do
			Net.fire("LevelUp", player, up.level, up.points, up.rewards)
		end
	end
	if #q.tames > 0 then
		local tames = q.tames
		q.tames = {}
		for _, tame in tames do
			Net.fire("TameResult", player, tame)
			announceTame(player, tame)
		end
	end
end

-- Notify gate (pass 4, retention4): a player never hears about a feature before its unlock moment. The gate
-- returns true to send now; false means it has taken the notice and will send it after the unlock.
local notifyGate: ((Player, string, any) -> boolean)? = nil
function DataService.setNotifyGate(fn: (Player, string, any) -> boolean)
	notifyGate = fn
end
local function sendNotify(player: Player, key: string, params: any)
	local gate = notifyGate
	if gate then
		local ok, send = pcall(gate, player, key, params)
		if ok and send == false then
			return
		end
	end
	Net.fire("Notify", player, key, params)
end

-- Emits queued events, notifies and funnel steps. Patches are batched by the Heartbeat loop.
local function flushQueue(player: Player, s: Session)
	local q = s.queue
	-- Attribute for quick reads by World and others (PlayerData.highestStage); setting an equal value is free.
	player:SetAttribute(World.PlayerAttributes.HighestStage, s.data.highestStage)
	local events, notifies, funnel = q.events, q.notifies, q.funnel
	q.events, q.notifies, q.funnel = {}, {}, {}
	flushProgress(player, s)
	for _, n in notifies do
		if s.snapshotSent then
			sendNotify(player, n.key, n.params)
		else
			table.insert(s.heldNotifies, n)
		end
	end
	for _, step in funnel do
		local a = analytics()
		local name = funnelNames[step]
		if a ~= nil and name ~= nil then
			pcall(a.funnel, player, name)
		end
	end
	for _, e in events do
		if e.name == "IslandUnlocked" or e.name == "StageUnlocked" or e.name == "Rebirth" or e.name == "EggBought" then
			s.shopDirty = true
		end
		local payload = e.payload
		payload.player = player
		Events.server:emit(e.name, payload)
	end
	if s.shopDirty and s.snapshotSent then
		s.shopDirty = false
		pushEggShop(player, s)
	end
end

-- Runs fn(session, ctx) against a loaded profile, then flushes. Returns fn's result, or an
-- ActionResult with NotReady when the profile is not loaded.
function DataService.act(player: Player, fn: (Session, { [string]: any }) -> any): any
	local s = loadedSession(player)
	if not s then
		return { ok = false, code = "NotReady" }
	end
	local result = fn(s, makeCtx())
	flushQueue(player, s)
	return result
end

local function mustAct(player: Player, fn: (Session, { [string]: any }) -> any): any
	local s = loadedSession(player)
	if not s then
		error("DataService: no loaded profile for " .. player.Name, 3)
	end
	local result = fn(s, makeCtx())
	flushQueue(player, s)
	return result
end

------------------------------------------------------------------------------- plot and colour
local function assignSlot(player: Player)
	for i = 1, World.MaxPlayers do
		if plotTaken[i] == nil then
			plotTaken[i] = player
			player:SetAttribute(World.PlayerAttributes.PlotIndex, i)
			break
		end
	end
	if player:GetAttribute(World.PlayerAttributes.PlotIndex) == nil then
		warn("DataService: more than " .. World.MaxPlayers .. " players, reusing plot 1 for " .. player.Name)
		player:SetAttribute(World.PlayerAttributes.PlotIndex, 1)
	end
	for i, colour in Config.Economy.paintColours do
		if colourTaken[i] == nil then
			colourTaken[i] = player
			player:SetAttribute(World.PlayerAttributes.PaintColour, colour)
			break
		end
	end
	if player:GetAttribute(World.PlayerAttributes.PaintColour) == nil then
		player:SetAttribute(World.PlayerAttributes.PaintColour, Config.Economy.paintColours[1])
	end
	player:SetAttribute(World.PlayerAttributes.DataReady, false)
end

local function setRespawn(player: Player)
	local idx = player:GetAttribute(World.PlayerAttributes.PlotIndex)
	local plots = Workspace:FindFirstChild(World.Folders.Plots)
	local plot = plots and plots:FindFirstChild("Plot" .. tostring(idx))
	local spawn = plot and plot:FindFirstChild(World.PlotParts.SpawnLocation)
	if spawn and spawn:IsA("SpawnLocation") then
		player.RespawnLocation = spawn
		return
	end
	-- The map may still be streaming in: try again shortly, once.
	task.spawn(function()
		local p = Workspace:WaitForChild(World.Folders.Plots, 10)
		local pl = p and p:WaitForChild("Plot" .. tostring(idx), 10)
		local sp = pl and pl:WaitForChild(World.PlotParts.SpawnLocation, 10)
		if sp and sp:IsA("SpawnLocation") and player.Parent then
			player.RespawnLocation = sp
		end
	end)
end

local function freeSlot(player: Player)
	for i, p in plotTaken do
		if p == player then
			plotTaken[i] = nil
		end
	end
	for i, p in colourTaken do
		if p == player then
			colourTaken[i] = nil
		end
	end
end

------------------------------------------------------------------------------- save and load
local function keyFor(player: Player): string
	return "u_" .. tostring(player.UserId)
end

-- Writes the profile. release = true clears the session lock (final save). Returns success.
local function saveSession(player: Player, s: Session, release: boolean): boolean
	if s.lockLost or s.loaded ~= true then
		return false
	end
	while s.saving do
		task.wait(0.1)
	end
	s.saving = true
	local data = s.data
	data.lastOnlineAt = os.time()
	local snapshot = deepCopy(data)
	local grantSeq = s.grantSeq or 0 -- robux12: every paid grant up to this one is inside the snapshot
	local ok, err = Retry.run(SAVE_ATTEMPTS, 1, task.wait, function()
		local reason: string? = nil
		local success, e = StoreAdapter.update(keyFor(player), function(old: any)
			local rec, why = SessionLock.save(old, snapshot, JOB_ID, os.time(), release)
			reason = why
			return rec
		end)
		if not success then
			return false, e
		end
		if reason == "LockLost" then
			return false, "Fatal: lock lost"
		end
		return true, nil
	end)
	s.saving = false
	if ok then
		s.savedGrantSeq = math.max(s.savedGrantSeq or 0, grantSeq)
	end
	if not ok then
		warn(string.format("DataService: save failed for %s: %s", player.Name, tostring(err)))
		if err == "Fatal: lock lost" then
			s.lockLost = true
			-- Another server owns this profile now; stop this session so nothing is overwritten.
			player:Kick("Your save is open on another server. Please rejoin.")
		end
	end
	return ok
end

local function kickUnloaded(player: Player, why: string)
	warn(string.format("DataService: could not load %s: %s", player.Name, why))
	loadFailed[player] = true
	if player.Parent then
		player:Kick(KICK_MESSAGE)
	end
end

local function releaseLockOnly(player: Player, rec: any)
	-- Player left or the record was unusable: hand the lock back without touching the data.
	Retry.run(3, 1, task.wait, function()
		local success, e = StoreAdapter.update(keyFor(player), function(old: any)
			if old == nil or old.lockJobId ~= JOB_ID then
				return nil
			end
			local out = table.clone(old)
			out.lockJobId = nil
			out.lockTime = nil
			return out
		end)
		return success, e
	end)
end

local function startOfflineTimer(player: Player, s: Session)
	if s.offlineTimer or s.data.offline.pendingCoins <= 0 then
		return
	end
	s.offlineTimer = true
	task.delay(Config.Economy.offlineAutoClaimSeconds, function()
		if sessions[player] == s and s.data.offline.pendingCoins > 0 then
			DataService.act(player, function(sess, ctx)
				return E.claimOffline(sess, ctx)
			end)
		end
	end)
end

local function loadProfile(player: Player)
	local loaded: any = nil
	-- A live lock from another server (usually one that crashed) is waited out: retry until the lock is
	-- stale (SessionLock.LOAD_WAIT_SECONDS outlasts STALE_SECONDS), instead of kicking after ~30 s.
	local deadline = os.time() + SessionLock.LOAD_WAIT_SECONDS
	local ok, err
	while true do
		local lockedRec: any = nil
		ok, err = Retry.run(LOAD_ATTEMPTS, 1, task.wait, function()
			if not player.Parent then
				return false, "Fatal: player left"
			end
			local reason: string? = nil
			local success, e = StoreAdapter.update(keyFor(player), function(old: any)
				local rec, why = SessionLock.acquire(old, JOB_ID, os.time())
				reason = why
				if rec then
					loaded = rec
				else
					lockedRec = old
				end
				return rec
			end)
			if not success then
				return false, e
			end
			if reason == "Locked" then
				return false, "Fatal: locked by another server"
			end
			return true, loaded
		end)
		if ok or err ~= "Fatal: locked by another server" or os.time() >= deadline or not player.Parent then
			break
		end
		task.wait(SessionLock.retryAfter(lockedRec, os.time()))
	end

	if not ok then
		if err ~= "Fatal: player left" then
			kickUnloaded(player, tostring(err))
		end
		return
	end
	if not player.Parent then
		releaseLockOnly(player, loaded)
		return
	end

	local migrated, data = pcall(PlayerData.migrate, loaded and loaded.data, os.time())
	if not migrated then
		-- Typically a profile saved by a NEWER build: never play on it and never overwrite it.
		releaseLockOnly(player, loaded)
		kickUnloaded(player, tostring(data))
		return
	end

	local s = Engine.newSession(data, player.UserId)
	s.player = player
	s.loaded = false
	s.heldNotifies = {}
	s.saveGate = SaveGate.new()
	s.snapshotSent = false
	s.shopDirty = false
	sessions[player] = s
	if data.lastOnlineAt > 0 then
		local waitUntil = os.clock() + PASS_WAIT_SECONDS
		while passesChecked[player] ~= true and os.clock() < waitUntil and player.Parent ~= nil do
			task.wait(0.1)
		end
	end
	local ctx = makeCtx()
	for productId, p in pendingPasses[player] or {} do
		E.setPassState(s, productId, p.owned, p.active, ctx, p.unsure)
	end
	E.refreshPasses(s, ctx) -- gifts are in the save, so they count even if Roblox could not be asked
	pendingPasses[player] = nil

	E.onLoad(s, ctx)
	s.loaded = true
	setRespawn(player)

	-- Funnel: Joined belongs to Analytics itself; DataLoaded is ours.
	E.funnel(s, 1)
	E.funnel(s, 2)
	s.lastDailyDay = Logic.Daily.dayOf(ctx.now)
	if E.dailyStatus(s, ctx.now).claimable then
		table.insert(s.heldNotifies, { key = "DailyGiftReady" })
	end
	-- Pass 4: the welcome-back card is Retention's (OfflineSummary, sent from PlayerDataLoaded). Data no longer
	-- sends the old "OfflineEarnings" toast as well, which queued the old panel and a second coin shower.
	flushQueue(player, s)
	Events.server:emit(Events.Names.PlayerDataLoaded, { player = player, data = s.data })
	-- DataReady is the client's cue to draw. It is set AFTER PlayerDataLoaded so every listener (the Unlock_
	-- attributes, pets, the tree) has published its state first and locks do not flicker on join.
	if player.Parent then
		player:SetAttribute(World.PlayerAttributes.DataReady, true)
	end
end

local function onPlayerAdded(player: Player)
	assignSlot(player)
	setRespawn(player)
	task.spawn(loadProfile, player)
end

local function onPlayerRemoving(player: Player)
	local s = sessions[player]
	if s ~= nil and s.loaded then
		s.leaving = true
		Events.server:emit(Events.Names.PlayerDataReleasing, { player = player, data = s.data })
		saveSession(player, s, true)
	end
	sessions[player] = nil
	pendingPasses[player] = nil
	passesChecked[player] = nil
	loadFailed[player] = nil
	freeSlot(player)
end

------------------------------------------------------------------------------- start
local function snapshotFor(player: Player, s: Session): { [string]: any }
	return E.clientState(s, os.time())
end

-- Called by the RequestSnapshot handler. Also releases held toasts and starts the offline timer.
function DataService.snapshot(player: Player): { [string]: any }?
	local s = loadedSession(player)
	if not s then
		return nil
	end
	local cs = snapshotFor(player, s)
	if not s.snapshotSent then
		s.snapshotSent = true
		for _, n in s.heldNotifies do
			sendNotify(player, n.key, n.params)
		end
		s.heldNotifies = {}
		pushEggShop(player, s)
		startOfflineTimer(player, s)
		flushProgress(player, s)
	end
	return cs
end

-- The "Perks" combat stat provider (design section 10): damage percent from the rebirth Paint perk and the
-- Gold Index sets. CombatService requires DataService, so it is looked up after start, never at require time.
local function registerPerks()
	task.spawn(function()
		local folder = ServerScriptService:WaitForChild("Server", 30)
		local creatures = folder and folder:WaitForChild("Creatures", 30)
		local mod = creatures and creatures:WaitForChild("CombatService", 30)
		if not mod then
			warn("DataService: CombatService not found, the Perks stat provider is not registered")
			return
		end
		local ok, combat = pcall(require, mod)
		if not ok or type(combat) ~= "table" or type(combat.registerStatProvider) ~= "function" then
			warn("DataService: CombatService has no registerStatProvider, the Perks stat provider is not registered")
			return
		end
		combat.registerStatProvider("Perks", function(player: Player): any
			local s = loadedSession(player)
			local bonus = if s then E.damageBonus(s) else 0
			return if bonus > 0 then { damage = { percent = bonus } } else nil
		end)
	end)
end

function DataService.start()
	if started then
		return
	end
	started = true
	registerPerks()
	StoreAdapter.start(PlayerData.DATASTORE_NAME)

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, p in Players:GetPlayers() do
		onPlayerAdded(p)
	end

	-- Patches: batched per player, at most one send every Config.Perf.statePatchMinInterval (pass 9 perf; it was
	-- once per frame). The first change after a quiet spell still goes on the next frame, so a purchase is instant;
	-- a burst of tames, XP, quests and pen changes inside the window is merged into one send of the latest values.
	local patchInterval = if Config.Perf then Config.Perf.statePatchMinInterval else 0
	RunService.Heartbeat:Connect(function()
		local clock = os.clock()
		for player, s in sessions do
			if s.loaded and next(s.queue.dirty) ~= nil and clock - (s.lastPatchAt or -math.huge) >= patchInterval then
				local patches = E.takePatches(s, os.time())
				if #patches > 0 then
					s.lastPatchAt = clock
					Net.fire("StatePatch", player, patches)
				end
			end
		end
	end)

	-- Income tick, coin sync, restock and daily-day rollover checks, once a second.
	task.spawn(function()
		local last = os.clock()
		while true do
			task.wait(Config.Economy.incomeTickSeconds)
			local t = os.clock()
			local dt = math.min(t - last, 5)
			last = t
			local ctx = makeCtx()
			for player, s in sessions do
				if s.loaded and not s.leaving then
					E.tick(s, ctx, dt)
					flushQueue(player, s)
					Net.fire("CoinsSync", player, s.data.coins, E.incomePerSecond(s, ctx.now) * (ctx.eventCoins or 1), Workspace:GetServerTimeNow())
					if s.snapshotSent then
						if Logic.EggShop.restockId(ctx.now, Config.Eggs.Shop) ~= s.shopRestockId then
							pushEggShop(player, s)
						end
						local day = Logic.Daily.dayOf(ctx.now)
						if day ~= s.lastDailyDay then
							s.lastDailyDay = day
							if E.dailyStatus(s, ctx.now).claimable then
								sendNotify(player, "DailyGiftReady", nil)
							end
						end
					end
				end
			end
		end
	end)

	-- Autosave, staggered so one frame never fires every DataStore call.
	task.spawn(function()
		while true do
			task.wait(AUTOSAVE_SECONDS)
			local list = {}
			for player, s in sessions do
				if s.loaded and not s.leaving then
					table.insert(list, { player, s })
				end
			end
			for _, pair in list do
				if sessions[pair[1]] == pair[2] and not pair[2].leaving then
					task.spawn(saveSession, pair[1], pair[2], false)
					task.wait(0.2)
				end
			end
		end
	end)

	game:BindToClose(function()
		for _, fn in beforeClose do
			local okB, errB = pcall(fn)
			if not okB then
				warn("DataService: beforeClose failed: " .. tostring(errB))
			end
		end
		local pending = 0
		for player, s in sessions do
			if s.loaded and not s.leaving then
				pending += 1
				s.leaving = true
				task.spawn(function()
					saveSession(player, s, true)
					pending -= 1
				end)
			end
		end
		local deadline = os.clock() + CLOSE_WAIT_SECONDS
		while pending > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

------------------------------------------------------------------------------- public API (Services.DataService)
function DataService.waitForData(player: Player): any?
	while player.Parent ~= nil and not loadFailed[player] do
		local s = loadedSession(player)
		if s then
			return s.data
		end
		task.wait(0.1)
	end
	return nil
end

function DataService.get(player: Player): any?
	local s = loadedSession(player)
	return if s then s.data else nil
end

function DataService.getLuck(player: Player, extra: number?): number
	local s = loadedSession(player)
	if not s then
		return 1
	end
	return E.luck(s, makeCtx(), extra)
end

function DataService.getUpgradeValue(player: Player, upgradeId: string): number
	local s = loadedSession(player)
	if not s then
		return Logic.Costs.upgradeValue(Config.UpgradeById[upgradeId], 1)
	end
	return E.getUpgradeValue(s, upgradeId)
end

function DataService.isIslandUnlocked(player: Player, islandId: string): boolean
	local s = loadedSession(player)
	return s ~= nil and E.isIslandUnlocked(s, islandId)
end

-- Island status (kept for older callers): unlocked when its <id>_01 stage is; coins = that gate's cost.
function DataService.getIslandStatus(player: Player, islandId: string): { [string]: any }?
	local s = loadedSession(player)
	return if s then E.islandStatus(s, islandId) else nil
end

-- Pass 4: Economy makes the authoritative rolls of every wild tame here (input.rollBand): the island band's
-- own Mythic and Secret odds, its ceiling, and the island's Shiny and Gold odds, whatever the caller rolled. A
-- caller that already used the band rolls (Logic/Rolls.rollTameUpgradeAt, rollTameVariant) passes
-- bandRolled = true and is taken at its word except for the ceiling. When Economy's roll turned the tame into a
-- Mythic or Secret the server-wide banner is sent from here, because the caller's own plan did not know.
function DataService.grantTame(player: Player, input: { [string]: any }): { [string]: any }
	local result = mustAct(player, function(s, ctx)
		local given = table.clone(input)
		if given.source ~= "Egg" then
			given.rollBand = given.bandRolled ~= true
			-- Studio's forceRare dev hook may show a Mythic anywhere; a live server never can.
			given.allowAboveCeiling = RunService:IsStudio() and (given.rarity == "Mythic" or given.rarity == "Secret")
		end
		return E.grantTame(s, ctx, given)
	end)
	if result.bandUpgraded then
		announceTame(player, result)
	end
	return result
end

-- Onboarding only: saves the step machine's place (never back; done never reopens). true when accepted.
function DataService.setOnboarding(player: Player, step: number, done: boolean): boolean
	return DataService.act(player, function(s)
		return E.setOnboarding(s, step, done)
	end) == true
end

-- Pets server reads this: the pet Damage boost is NOT inside getUpgradeValue("PaintStrength") any more (it
-- reaches the blaster only through the "Pets" combat stat provider), so the provider adds all of it.
DataService.petPaintInUpgradeValue = false

-- "Legendary" when the player's pity is due where they stand (Config.RarityTables.pity: per island and band,
-- off in early Puffmeadow), else nil. Creatures spawns the reserved creature.
function DataService.pityDue(player: Player): string?
	local s = loadedSession(player)
	return if s then E.pityDue(s) else nil
end

-- Stage Stamps (pass 9, R5): the stamp hint for a stage, for the gate approach card and anything server-side that
-- wants to say "catch 2 species here for a stamp". { stageId, need, have, total, missing: { CreatureId }, stamped }
-- or nil (no profile, unknown stage, or a stage with no stamp set). The client has the same answer in
-- UI/StageStamps.nextHint (it reads the patched index and stamps).
function DataService.stampHint(player: Player, stageId: string): { [string]: any }?
	local s = loadedSession(player)
	if not s or type(stageId) ~= "string" then
		return nil
	end
	return E.stampHint(s, stageId)
end

-- { rate, capSeconds } of the player's offline earnings now (tree and streak included).
function DataService.getOfflineRules(player: Player): { [string]: number }
	local s = loadedSession(player)
	if not s then
		return { rate = Config.Retention.offline.rate, capSeconds = Config.Retention.offline.capHours * 3600 }
	end
	return E.offlineRules(s, os.time())
end

function DataService.addCoins(player: Player, amount: number, reason: string)
	local s = loadedSession(player)
	if s then
		DataService.act(player, function(sess, ctx)
			E.addCoins(sess, ctx, amount, reason)
		end)
	end
end

-- Lifetime Robux spend for stats. Ignores non-positive and non-finite amounts.
function DataService.addRobuxSpent(player: Player, robux: number)
	if not SaveGate.validRobux(robux) then
		return
	end
	DataService.act(player, function(s)
		s.data.stats.robuxSpent += robux
	end)
end

-- Forces a save now through the normal store, lock and retry path. true = saved. At most one forced
-- save starts per player per SaveGate.MIN_INTERVAL: a save already running is awaited and its result
-- shared; a call that is too soon returns false and queues one trailing save, so a purchase burst
-- still reaches the store within the window without exceeding DataStore budgets.
function DataService.saveNow(player: Player): boolean
	local s = loadedSession(player)
	if not s or s.leaving or s.lockLost then
		return false
	end
	local gate = s.saveGate
	local d = SaveGate.decide(gate, os.clock())
	if d.action == "coalesce" then
		while gate.pending do
			task.wait(0.05)
		end
		return gate.lastOk
	elseif d.action == "defer" then
		if SaveGate.claimTrailing(gate) then
			task.delay(d.wait, function()
				SaveGate.clearTrailing(gate)
				if sessions[player] == s and s.loaded and not s.leaving then
					DataService.saveNow(player)
				end
			end)
		end
		return false
	end
	SaveGate.begin(gate, os.clock())
	local ok = saveSession(player, s, false)
	SaveGate.finish(gate, ok)
	return ok
end

function DataService.addBoost(player: Player, boost: string, seconds: number)
	DataService.act(player, function(s, ctx)
		E.addBoost(s, ctx, boost, seconds)
	end)
end

function DataService.recordShot(player: Player, hit: boolean)
	DataService.act(player, function(s)
		E.recordShot(s, hit)
	end)
end

function DataService.setPass(player: Player, productId: string, owned: boolean)
	DataService.setPassState(player, productId, owned, owned)
end

-- robux12. owned = bought; active = owned, or running as a free trial (MarketplaceService:GetPassOwnershipAsync). Queued
-- until the profile is loaded.
function DataService.setPassState(player: Player, productId: string, owned: boolean, active: boolean, unsure: boolean?)
	if not loadedSession(player) then
		pendingPasses[player] = pendingPasses[player] or {}
		pendingPasses[player][productId] = { owned = owned, active = active, unsure = unsure }
		return
	end
	DataService.act(player, function(sess, ctx)
		E.setPassState(sess, productId, owned, active, ctx, unsure)
	end)
end

function DataService.setPassesChecked(player: Player)
	if player.Parent ~= nil then
		passesChecked[player] = true
	end
end

-- Really bought or gifted, never a trial. hasPass answers for benefits, this one for anything permanent.
function DataService.ownsPass(player: Player, productId: string): boolean
	local s = loadedSession(player)
	return s ~= nil and s.passOwned ~= nil and s.passOwned[productId] == true
end

-- robux12: the one way a receipt reaches a save (Server/Data/StoreRules.storeGrant: the grant and the purchase id in one
-- step). ActionResult; code Already when this receipt was granted before.
function DataService.storeGrant(player: Player, productId: string, opts: { [string]: any }): { [string]: any }
	return DataService.act(player, function(s, ctx)
		local r = E.storeGrant(s, ctx, productId, opts)
		if r.ok and r.code == "Ok" then
			s.grantSeq = (s.grantSeq or 0) + 1
		end
		return r
	end)
end

-- robux12: true once a save that STARTED after the player's latest paid grant has succeeded (a save already running may
-- hold an older copy, so its success proves nothing). Keeps trying for `seconds`. The final save on leaving counts.
function DataService.saveConfirmed(player: Player, seconds: number): boolean
	local s = sessions[player]
	if s == nil then
		return false
	end
	local want = s.grantSeq or 0
	local deadline = os.clock() + seconds
	while (s.savedGrantSeq or 0) < want do
		if os.clock() >= deadline or s.lockLost then
			return false
		end
		if not s.leaving then
			DataService.saveNow(player)
		end
		if (s.savedGrantSeq or 0) < want then
			task.wait(0.5)
		end
	end
	return true
end

function DataService.hasPass(player: Player, productId: string): boolean
	local s = loadedSession(player)
	if s then
		return s.passes[productId] == true
	end
	local pending = pendingPasses[player]
	local p = if pending then pending[productId] else nil
	return p ~= nil and p.active
end

function DataService.markReceipt(player: Player, purchaseId: string): boolean
	local s = loadedSession(player)
	if not s then
		return false
	end
	return E.markReceipt(s, makeCtx(), purchaseId)
end

------------------------------------------------------------------------------- stages and pets (Services.DataService v2)
local EMPTY_STATUS = { unlocked = false, visited = false, requirementsMet = false, coinCost = 0, missing = {} }

function DataService.getStageStatus(player: Player, stageId: string): { [string]: any }
	local s = loadedSession(player)
	local st = if s then E.stageStatus(s, stageId) else nil
	if not st then
		return table.clone(EMPTY_STATUS)
	end
	return {
		unlocked = st.unlocked, visited = st.visited, requirementsMet = st.requirementsMet,
		coinCost = st.coinCost, missing = st.missing,
	}
end

-- Same rules as the UnlockStage remote minus the distance check (the remote handler adds it).
function DataService.unlockStage(player: Player, stageId: string): { [string]: any }
	return DataService.act(player, function(s, ctx)
		return E.unlockStage(s, ctx, stageId)
	end)
end

-- World calls this on a character's first entry. Besides the grant itself, the runtime sends the TameResult of
-- a free pod to the client (like ClaimDailyGift) and awards the Roblox badge when Config.Badges has an id.
function DataService.markStageVisited(player: Player, stageId: string): { [string]: any }
	local out = DataService.act(player, function(s, ctx)
		return E.markStageVisited(s, ctx, stageId)
	end)
	if out == nil or out.firstVisit ~= true then
		return { firstVisit = false }
	end
	local reward = out.reward
	if reward.tame then
		Net.fire("TameResult", player, reward.tame)
		announceTame(player, reward.tame)
	end
	local badge = if reward.badge then Config.BadgeById[reward.badge] else nil
	if badge and badge.robloxId ~= 0 then
		task.spawn(function()
			local ok, err = pcall(BadgeService.AwardBadge, BadgeService, player.UserId, badge.robloxId)
			if not ok then
				warn("DataService: badge " .. badge.id .. " not awarded: " .. tostring(err))
			end
		end)
	end
	return { firstVisit = true, reward = reward }
end

function DataService.setCurrentStage(player: Player, stageId: string?)
	local s = loadedSession(player)
	if s then
		DataService.act(player, function(sess)
			E.setCurrentStage(sess, stageId)
		end)
	end
end

function DataService.claimChest(player: Player, stageId: string): { [string]: any }
	return DataService.act(player, function(s, ctx)
		return E.claimChest(s, ctx, stageId)
	end)
end

function DataService.claimBonusChest(player: Player, stageId: string, key: string): { [string]: any }
	return DataService.act(player, function(s, ctx)
		return E.claimBonusChest(s, ctx, stageId, key)
	end)
end

function DataService.buyStageEgg(player: Player, stageId: string): { [string]: any }
	return DataService.act(player, function(s, ctx)
		return E.buyStageEgg(s, ctx, stageId)
	end)
end

function DataService.buyStageEggs(player: Player, stageId: string, count: number): { [string]: any }
	return DataService.act(player, function(s, ctx)
		return E.buyStageEggs(s, ctx, stageId, count)
	end)
end

-- Pass 10: batch release (ids already cleared by Pets/PetBatch) and the favourite toggle.
function DataService.releaseMany(player: Player, uids: { string }): { [string]: any }
	return DataService.act(player, function(s, ctx)
		return E.releaseMany(s, ctx, uids)
	end)
end

function DataService.setPetLocked(player: Player, uid: string, locked: boolean): { [string]: any }
	return DataService.act(player, function(s, ctx)
		return E.setPetLocked(s, ctx, uid, locked)
	end)
end

function DataService.setPetEquipped(player: Player, uids: { string }): { [string]: any }
	return DataService.act(player, function(s, ctx)
		return E.setPetEquipped(s, ctx, uids)
	end)
end

-- Returns the level-ups [{ uid, level }] (an extra over the contract) so Pets can emit PetLevelUp.
function DataService.addPetXp(player: Player, amount: number): { { [string]: any } }
	local ups = DataService.act(player, function(s, ctx)
		return E.addPetXp(s, ctx, amount)
	end)
	return if ups ~= nil and ups.ok == nil then ups else {}
end

function DataService.markAlphaTamed(player: Player, stageId: string)
	if loadedSession(player) then
		DataService.act(player, function(s, ctx)
			E.markAlphaTamed(s, stageId, ctx)
		end)
	end
end

function DataService.isAlphaTamed(player: Player, stageId: string): boolean
	local s = loadedSession(player)
	return s ~= nil and E.isAlphaTamed(s, stageId)
end

function DataService.setPetBuffs(player: Player, buffs: { [string]: number })
	local s = loadedSession(player)
	if s then
		DataService.act(player, function(sess)
			E.setPetBuffs(sess, buffs)
		end)
	end
end

-- Pass 9: a standing bonus from another service (transient, never saved); 0, 0 removes it. See Contracts/Services.
function DataService.setBonusSource(player: Player, name: string, coins: number, luck: number)
	if loadedSession(player) then
		DataService.act(player, function(sess)
			E.setBonusSource(sess, name, coins, luck)
		end)
	end
end

-- Pass 11 luck tiers (Server/Data/LuckTier). luckState: what the odds panel shows (nil before the profile loads).
function DataService.luckState(player: Player): { [string]: any }?
	local s = loadedSession(player)
	return if s and E.luckState then E.luckState(s, makeCtx()) else nil
end

function DataService.buyLuckStand(player: Player): { [string]: any }
	if not E.buyLuckStand then
		return { ok = false, code = "Invalid" }
	end
	return DataService.act(player, function(s, ctx)
		return E.buyLuckStand(s, ctx)
	end)
end

-- Any system's additive tier luck (0 removes it). W4's tree can instead feed the "TierLuck" stat.
function DataService.setTierLuckSource(player: Player, name: string, amount: number)
	local s = loadedSession(player)
	if s and E.setTierLuckSource then
		E.setTierLuckSource(s, name, amount)
	end
end

function DataService.getPetBuffs(player: Player): { [string]: number }
	local s = loadedSession(player)
	return if s then E.getPetBuffs(s) else { Paint = 0, Coins = 0, Luck = 0, Speed = 0, Reach = 0 }
end

-- 12 Dec quests. Same rules as the ClaimQuest remote (Handlers.start wires that to this).
function DataService.claimQuest(player: Player, questId: string): { [string]: any }
	return DataService.act(player, function(s, ctx)
		return E.claimQuest(s, ctx, questId)
	end)
end

function DataService.getQuests(player: Player): { [string]: any }?
	local s = loadedSession(player)
	return if s then s.data.quests else nil
end

-- True the first time ever for this key (PlayerData.firsts); AnalyticsService logs each funnel step once through it.
function DataService.markFirst(player: Player, key: string): boolean
	local s = loadedSession(player)
	if not s then
		return false
	end
	return E.markFirst(s, key)
end

-- The caller (usually Analytics) logs the step itself, so it is not re-logged here.
function DataService.setFunnelStep(player: Player, step: number): boolean
	local s = loadedSession(player)
	if not s then
		return false
	end
	local moved = E.funnel(s, step)
	if moved then
		table.remove(s.queue.funnel)
	end
	return moved
end

-- Extra (not in the contract): Paint Storm is a server-wide luck event owned by whoever runs it.
function DataService.setPaintStorm(active: boolean)
	paintStormActive = active
end

-- Pass 9 (Retention's server events): luck and live pen income multipliers for everyone on this server while an
-- event runs (1, 1 = none). Pen income only: offline earnings, quest and stage rewards are never multiplied.
function DataService.setEventMultipliers(luck: number, coins: number)
	eventLuck = if type(luck) == "number" and luck >= 1 and luck <= 3 then luck else 1
	eventCoins = if type(coins) == "number" and coins >= 1 and coins <= 3 then coins else 1
end

-- robux12 (Commerce/ServerBoosts): the pen income multiplier of a bought Coin Rush; 1 = none.
function DataService.setStoreCoins(coins: number)
	storeCoins = if type(coins) == "number" and coins >= 1 and coins <= 3 then coins else 1
end

-- Dev only (Studio). Both refuse to run on a live server.
function DataService.devGrant(player: Player, coins: number)
	if not RunService:IsStudio() then
		return
	end
	DataService.act(player, function(s, ctx)
		E.addCoins(s, ctx, coins, "Purchase")
	end)
end

function DataService.devReset(player: Player)
	if not RunService:IsStudio() then
		return
	end
	DataService.act(player, function(s, ctx)
		E.devReset(s, ctx.now)
		s.shopDirty = true
	end)
end

-- target: a StageId (opens every stage up to it) or an IslandId (up to that island's stage 1).
function DataService.devUnlock(player: Player, target: string): boolean
	if not RunService:IsStudio() then
		return false
	end
	local okUnlock = false
	DataService.act(player, function(s)
		okUnlock = E.devUnlock(s, target)
		s.shopDirty = true
	end)
	return okUnlock
end

-- Pass 11 QA1 dev hooks (Studio only). Tier luck pin and forced tier live on the session (never saved).
function DataService.devLuck(player: Player, mult: number?): boolean
	if not RunService:IsStudio() then
		return false
	end
	local ok = false
	DataService.act(player, function(s)
		s.devTierLuck = mult
		ok = true
	end)
	return ok
end

function DataService.devForceTier(player: Player, tier: string?): boolean
	if not RunService:IsStudio() then
		return false
	end
	local ok = false
	DataService.act(player, function(s)
		s.devForceTier = tier
		ok = true
	end)
	return ok
end

-- Ends the wordless tutorial the way finishing it does (FeatureGate.tutorialDone reads onboarding.done).
function DataService.devTutorialDone(player: Player): boolean
	if not RunService:IsStudio() then
		return false
	end
	local ok = false
	DataService.act(player, function(s)
		ok = E.setOnboarding(s, s.data.onboarding.step or 1, true)
	end)
	return ok
end

-- QA4 dev (Studio only, DevCommands "setlevel"): raise the player level to n through E.addPlayerXp, the real XP path
-- (level-up rewards, skill points, LevelUp events and FeatureGate unlocks all fire); a lower n is written directly.
function DataService.devSetLevel(player: Player, n: number): boolean
	if not RunService:IsStudio() then
		return false
	end
	local cap = Config.Progression.levelCap
	local want = math.clamp(math.floor(n), 1, cap)
	local ok = false
	DataService.act(player, function(s, ctx)
		local d = s.data
		if want < d.level then
			d.level, d.xp = want, 0
			s.queue.dirty.level = true
			s.queue.dirty.xp = true
			ok = true
			return
		end
		local guard = 0
		while d.level < want and guard < 2000 do
			guard += 1
			local need = Logic.Design4.xpToNext(Config.Progression, d.level) - d.xp
			local mult = 1 + (if E.treeStat then E.treeStat(s, "PlayerXp") else 0)
			local res = E.addPlayerXp(s, ctx, math.max(1, math.ceil(need / math.max(mult, 0.01))), "Dev")
			if (res.amount or 0) <= 0 then
				break
			end
		end
		ok = d.level >= want
	end)
	return ok
end

-- QA4 dev (Studio only, DevCommands "setindex"): make the Index hold exactly n species (Config.Creatures order,
-- one catch each); the pen is untouched. For testing Index requirements (island portals, Index milestones show).
function DataService.devSetIndex(player: Player, n: number): number
	if not RunService:IsStudio() then
		return -1
	end
	local want = math.max(0, math.floor(n))
	local count = -1
	DataService.act(player, function(s)
		local d = s.data
		local have: { string } = {}
		for _, c in Config.Creatures do
			if d.index[c.id] ~= nil then
				table.insert(have, c.id)
			end
		end
		if #have > want then
			for i = #have, want + 1, -1 do
				d.index[have[i]] = nil
			end
		else
			local now = os.time()
			local k = #have
			for _, c in Config.Creatures do
				if k >= want then
					break
				end
				if d.index[c.id] == nil then
					d.index[c.id] = { count = 1, firstAt = now, finishes = { None = true } }
					k += 1
				end
			end
		end
		s.queue.dirty.index = true
		count = 0
		for _ in d.index do
			count += 1
		end
	end)
	return count
end

-- Dev only: plain-table summary for the tester's tooling.
function DataService.devState(player: Player): { [string]: any }?
	if not RunService:IsStudio() then
		return nil
	end
	local s = loadedSession(player)
	if not s then
		return nil
	end
	local islands = {}
	for id, on in s.data.islands do
		if on then
			table.insert(islands, id)
		end
	end
	table.sort(islands)
	return {
		coins = s.data.coins,
		penCount = #s.data.pen,
		penCapacity = E.penCapacity(s),
		islands = islands,
		highestStage = s.data.highestStage,
		lastStage = s.data.lastStage,
		petSlots = s.data.pets.slots,
		upgrades = table.clone(s.data.upgrades),
		funnelStep = s.data.funnelStep,
		rebirths = s.data.rebirths,
		tames = s.data.stats.tames,
		incomePerSecond = E.incomePerSecond(s, os.time()),
	}
end

------------------------------------------------------------------------------- 12 Dec economy rework
-- Progress for UI panels and other roles: chests per island, Index milestones, the next non-coin rewards
-- and resting (over-capacity) creatures. The client computes the same from Shared/Logic/Progress.
function DataService.getProgress(player: Player): { [string]: any }?
	local s = loadedSession(player)
	if not s then
		return nil
	end
	local d = s.data
	return {
		chests = Logic.Progress.chestCounts(Config.Stages, d.chests),
		index = Logic.Progress.indexStatus(Config.Creatures, d.index, Config.Economy),
		milestones = Logic.Progress.milestoneList(Config.Creatures, d.index, Config.Economy),
		nextRewards = Logic.Progress.nextRewards(Config.Stages, d.highestStage, 3),
		resting = E.restingUids(s),
	}
end

-- Uids resting in the pen (over capacity). Cheap: used by the pen display every sync.
function DataService.getResting(player: Player): { string }
	local s = loadedSession(player)
	if not s then
		return {}
	end
	return E.restingUids(s)
end

function DataService.getRebirthInfo(player: Player): { [string]: any }?
	local s = loadedSession(player)
	return if s then E.rebirthInfo(s) else nil
end

-- Exact coin rewards of a stage (fractions of the next gate; the same for every player).
function DataService.stageRewardCoins(stageId: string): { firstEntry: number, chest: number }
	local stage = Config.StageById[stageId]
	if not stage then
		return { firstEntry = 0, chest = 0 }
	end
	local fe = 0
	for _, r in stage.firstEntry do
		if r.kind == "Coins" then
			fe += Logic.Progress.firstEntryCoins(stage, r, Config.Stages, Config.Economy, 0)
		end
	end
	return { firstEntry = fe, chest = Logic.Progress.chestCoins(stage, Config.Stages, Config.Economy) }
end

-- Extra: Engine and context for Handlers and Travel (same role, same folder).

------------------------------------------------------------------------------- pass 4 (design section 10)
-- The stat tree's totals reach the Engine through session.treeStats. StatTreeService may not exist yet (or
-- ever, in a stripped test place), so it is looked up lazily and every failure reads as "no tree".
local statTreeModule: any = nil
local function statTree(): any
	if statTreeModule ~= nil then
		return statTreeModule
	end
	local folder = ServerScriptService:FindFirstChild("Server")
	local treeFolder = folder and folder:FindFirstChild("StatTree")
	local mod = treeFolder and treeFolder:FindFirstChild("StatTreeService")
	if mod then
		local ok, res = pcall(require, mod)
		if ok and type(res) == "table" then
			statTreeModule = res
			return res
		end
	end
	return nil
end

local function refreshTreeStats(player: Player, stats: any?)
	local s = loadedSession(player)
	if not s then
		return
	end
	local totals = stats
	if totals == nil then
		local tree = statTree()
		if tree ~= nil and type(tree.getStats) == "function" then
			local ok, res = pcall(tree.getStats, player)
			totals = if ok then res else nil
		end
	end
	if totals ~= nil then
		DataService.act(player, function(sess)
			E.setTreeStats(sess, totals)
		end)
	end
end

Events.server:on(Events.Names.TreeStatsChanged, function(p: any)
	if type(p) == "table" and typeof(p.player) == "Instance" then
		refreshTreeStats(p.player, p.stats)
	end
end)
Events.server:on(Events.Names.PlayerDataLoaded, function(p: any)
	-- Deferred: the stat tree builds its own totals from the same event.
	task.defer(refreshTreeStats, p.player, nil)
end)

-- Player XP. amount is the source's Config number BEFORE the tree's PlayerXp bonus (applied here, once).
-- reason: Tame | FirstCatch | Stage | Quest | Rush | Chest | Alpha | Daily | Milestone (the XpGained remote's
-- list). Sends XpGained (batched) and one LevelUp per level; emits PlayerXpGained and PlayerLevelUp.
-- Returns { amount, level, xp, levelsGained } (an extra over the contract).
function DataService.addPlayerXp(player: Player, amount: number, reason: string): { [string]: any }
	local res = DataService.act(player, function(s, ctx)
		return E.addPlayerXp(s, ctx, amount, reason)
	end)
	return if res ~= nil and res.ok == nil then res else { amount = 0, level = 1, xp = 0, levelsGained = 0 }
end

-- level, xp into the level, xp needed for the next (0 at the cap). 1, 0, first-level cost when not loaded.
function DataService.getLevel(player: Player): (number, number, number)
	local s = loadedSession(player)
	if not s then
		return 1, 0, Logic.Design4.xpToNext(Config.Progression, 1)
	end
	return E.level(s)
end

-- Skill points: total earned (levels, rebirths, bonus), spent in the tree, left.
function DataService.getPoints(player: Player): (number, number, number)
	local s = loadedSession(player)
	if not s then
		return 0, 0, 0
	end
	return E.points(s)
end

-- Stat tree only. Replaces the saved ranks; refuses (false) unknown nodes, ranks over a node's max and a set
-- that costs more points than the player holds. meta (an extra over the contract) carries a respec's
-- { respecs, lastRespecAt }.
function DataService.setTreeRanks(player: Player, ranks: { [string]: number }, meta: { [string]: number }?): boolean
	return DataService.act(player, function(s)
		return E.setTreeRanks(s, ranks, meta)
	end) == true
end

-- Stat tree only (named in the builder table of section 10): buys one rank of a node by Design4.canBuyNode.
-- ActionResult: data { nodeId, rank, pointsLeft }; codes Invalid, MaxLevel, NotEnoughPoints, Locked (data.reason).
function DataService.spendPoints(player: Player, nodeId: string): { [string]: any }
	return DataService.act(player, function(s)
		return E.spendPoints(s, nodeId)
	end)
end

-- Returns the species' copies after adding n (cap Config.PetPower.copiesCap). Emits CopiesChanged.
function DataService.addCopies(player: Player, creatureId: string, n: number): number
	local res = DataService.act(player, function(s)
		return E.addCopies(s, creatureId, n)
	end)
	return if type(res) == "number" then res else 0
end

-- All or nothing: true when every species held its amount and all were taken.
function DataService.spendCopies(player: Player, map: { [string]: number }): boolean
	return DataService.act(player, function(s)
		return E.spendCopies(s, map)
	end) == true
end

-- Pets server only, after its own checks. fields: { petLevel?, star?, finish? }; nothing may go down and the
-- level may not pass the cap for the pet's (new) stars. true when written.
function DataService.setPetProgress(player: Player, uid: string, fields: { [string]: any }): boolean
	return DataService.act(player, function(s)
		return E.setPetProgress(s, uid, fields)
	end) == true
end

-- Takes coins when the player holds them (reason: a CoinReason sink). false = not enough, nothing taken.
function DataService.trySpend(player: Player, coins: number, reason: string): boolean
	return DataService.act(player, function(s)
		return E.trySpend(s, coins, reason)
	end) == true
end

-- reward: { coins?, xp?, luckMinutes?, pod?, points? }. pod: "Shiny" | "GoldChance" (banked for the next pod),
-- "CurrentIsland" or an egg id (a free pod now; its TameResult is sent to the player here). reason is the
-- CoinReason for the coins and the XpGained reason. Returns what was given.
function DataService.grantReward(player: Player, reward: { [string]: any }, reason: string): { [string]: any }
	local got = DataService.act(player, function(s, ctx)
		return E.grantBundle(s, ctx, reward, reason)
	end)
	if got == nil or got.ok ~= nil then
		return {}
	end
	if got.tame ~= nil then
		Net.fire("TameResult", player, got.tame)
		announceTame(player, got.tame)
	end
	return got
end

-- true the first time for this milestone id; the caller pays the reward after a true.
function DataService.markMilestone(player: Player, id: string): boolean
	return DataService.act(player, function(s)
		return E.markMilestone(s, id)
	end) == true
end

-- A deep COPY of the save plus `derived` { level, xp, xpToNext, points { total, spent, left }, incomePerSecond,
-- penCapacity, luck, petBuffs, passes, currentStage, treeStats }. Safe to keep; never the live table.
function DataService.getProfileView(player: Player): { [string]: any }?
	local s = loadedSession(player)
	if not s then
		return nil
	end
	return E.profileView(s, makeCtx())
end

DataService.engine = E
DataService.makeCtx = makeCtx

return DataService
