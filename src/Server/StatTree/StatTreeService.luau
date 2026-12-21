--!strict
-- ServerScriptService.Server.StatTree.StatTreeService (owner: stat tree builder). Contracts/Services.StatTreeService:
--   getStats(player) -> StatTotals   -- summed Config.StatTree effects; every stat present, 0 when nothing feeds it
--   getStat(player, stat) -> number
--   pendingCombatStats: { string }   -- Config.StatTree.pendingCombatStats; nodes on these stats cannot be bought
--   getPoints(player) -> total, spent, left
-- and emits Events.server NodeBought, TreeRespec and TreeStatsChanged.
--
-- What the server does for the tree, and only this:
--   * BuyNode / RespecTree: check the unlock, the rules (TreeLogic) and persist through DataService (DataBridge).
--   * TreeState to the owner on join and after every change (stats and unspent points).
--   * The "StatTree" stat provider for CombatService: PaintDamage, FireRate and Range as percent, CritChance and
--     CritDamage as flat, plus the per-target stats combat reads (tamePower, alphaDamage, splash, fleeSlow,
--     paintHold, dodgeDown).
-- The client never decides a rank, a point or a price.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Contracts = Shared:WaitForChild("Contracts")
local Net = require(Contracts:WaitForChild("Net")) :: any
local Events = require(Contracts:WaitForChild("Events")) :: any
local Config = require(Shared:WaitForChild("Config")) :: any
local Design4 = require(Shared:WaitForChild("Logic"):WaitForChild("Design4")) :: any

local DataBridge = require(script.Parent.DataBridge)
local TreeLogic = require(script.Parent.TreeLogic)

local StatTreeService = {}

local TREE: any = Config.StatTree
local CFG: TreeLogic.Cfg = { D = Design4, tree = TREE, progression = Config.Progression }
local FEATURE = "StatTree"
local POLL_SECONDS = 3 -- catches points from sources with no event (weekly chest, summit) and out-of-band resets

StatTreeService.pendingCombatStats = table.clone(TREE.pendingCombatStats or {}) :: { string }

type Cache = { sig: string, stats: { [string]: number }, mods: any, sentPoints: number, sentSig: string? }
local cache: { [Player]: Cache } = {}
local busy: { [Player]: boolean } = {}
local started = false

local ZERO_STATS: { [string]: number } = Design4.treeStats(TREE, {})

------------------------------------------------------------------------ unlock
-- retention4 owns UnlockService. Until it is in the tree (or if it fails to load) the same rule is applied here
-- from the live profile, so the lock is enforced either way.
local unlockService: any = nil
local function isUnlocked(player: Player): boolean
	if unlockService == nil then
		local server = ServerScriptService:FindFirstChild("Server")
		local folder = if server then server:FindFirstChild("Retention") else nil
		local mod = if folder then folder:FindFirstChild("UnlockService") else nil
		if mod and mod:IsA("ModuleScript") then
			local ok, res = pcall(require, mod)
			if ok and type(res) == "table" and type(res.isUnlocked) == "function" then
				unlockService = res
			end
		end
	end
	if unlockService ~= nil then
		local ok, open = pcall(unlockService.isUnlocked, player, FEATURE)
		if ok then
			return open == true
		end
	end
	local p = DataBridge.profile(player)
	return p ~= nil and Design4.featureUnlocked(Config.Unlocks, FEATURE, p.highestStage, p.level, p.tames)
end

------------------------------------------------------------------------ stats
local function entry(player: Player): Cache?
	local d = DataBridge.data(player)
	if not d then
		return nil
	end
	local sig = TreeLogic.signature(TREE, d.tree.ranks)
	local c = cache[player]
	if c and c.sig == sig then
		return c
	end
	local stats = Design4.treeStats(TREE, TreeLogic.cleanRanks(TREE, d.tree.ranks))
	local fresh: Cache = {
		sig = sig, stats = stats, mods = TreeLogic.combatMods(stats),
		sentPoints = if c then c.sentPoints else -1, sentSig = if c then c.sentSig else nil,
	}
	cache[player] = fresh
	return fresh
end

function StatTreeService.getStats(player: Player): { [string]: number }
	local c = entry(player)
	return table.clone(if c then c.stats else ZERO_STATS)
end

function StatTreeService.getStat(player: Player, stat: string): number
	local c = entry(player)
	local v = if c then c.stats[stat] else nil
	return if type(v) == "number" then v else 0
end

-- Pass 11 (W3 contract): the tree's Luck as a fraction (0.15 = +15%), from Config.StatTree.luckStat. Engine
-- already folds the same stat into every luck roll; the tier upgrade roll (Luck.roll) can read it here too.
function StatTreeService.getLuck(player: Player): number
	return StatTreeService.getStat(player, TREE.luckStat or "Luck")
end

function StatTreeService.getPoints(player: Player): (number, number, number)
	return DataBridge.getPoints(player)
end

-- Sends TreeState when the stats or the unspent points differ from what the client last got (or when forced).
local function push(player: Player, force: boolean)
	local c = entry(player)
	if not c then
		return
	end
	local _, _, left = DataBridge.getPoints(player)
	if not force and c.sentSig == c.sig and c.sentPoints == left then
		return
	end
	-- Economy, pets and combat re-read on this event, so it goes out on the first push of a session too
	local statsChanged = c.sentSig ~= c.sig
	c.sentSig, c.sentPoints = c.sig, left
	Net.fire("TreeState", player, table.clone(c.stats), left)
	if statsChanged then
		Events.server:emit(Events.Names.TreeStatsChanged, { player = player, stats = table.clone(c.stats) })
	end
end

------------------------------------------------------------------------ handlers
local function fail(code: string, data: any?): any
	return { ok = false, code = code, data = data }
end

local function onBuyNode(player: Player, nodeId: string): any
	if type(nodeId) ~= "string" or #nodeId == 0 or #nodeId > 40 then
		return fail("Invalid")
	end
	if busy[player] then
		return fail("Busy")
	end
	local profile = DataBridge.profile(player)
	if not profile then
		return fail("Busy")
	end
	local res = TreeLogic.buy(CFG, profile, nodeId, isUnlocked(player))
	if not res.ok then
		return fail(res.code, if res.reason then { reason = res.reason } else nil)
	end
	busy[player] = true
	local saved = DataBridge.setTreeRanks(player, res.ranks :: { [string]: number })
	busy[player] = nil
	if not saved then
		return fail("Busy")
	end
	local _, _, left = DataBridge.getPoints(player)
	Events.server:emit(Events.Names.NodeBought, { player = player, nodeId = nodeId, rank = res.rank })
	push(player, true)
	return { ok = true, code = "Ok", data = { nodeId = nodeId, rank = res.rank, pointsLeft = left } }
end

local function onRespec(player: Player): any
	if busy[player] then
		return fail("Busy")
	end
	local profile = DataBridge.profile(player)
	if not profile then
		return fail("Busy")
	end
	if not isUnlocked(player) then
		return fail("Locked", { reason = "Feature" })
	end
	local now = os.time()
	local res = TreeLogic.respec(CFG, profile, now, profile.coins, DataBridge.nextGateCoins(player))
	if not res.ok then
		return fail(res.code, if res.readyAt then { readyAt = res.readyAt } elseif res.cost then { cost = res.cost } else nil)
	end
	local cost = res.cost or 0
	busy[player] = true
	local paid = DataBridge.trySpend(player, cost, Events.CoinReason.Respec)
	local saved = paid and DataBridge.setTreeRanks(player, {}, { respecs = res.respecs, lastRespecAt = now })
	if paid and not saved then
		DataBridge.refund(player, cost, Events.CoinReason.Respec) -- the ranks did not change, so the coins go back
	end
	busy[player] = nil
	if not paid then
		return fail("NotEnoughCoins", { cost = cost })
	end
	if not saved then
		return fail("Busy")
	end
	local after = DataBridge.profile(player)
	local _, _, left = DataBridge.getPoints(player)
	Events.server:emit(Events.Names.TreeRespec, { player = player, cost = cost })
	push(player, true)
	return { ok = true, code = "Ok", data = { pointsLeft = left, coins = if after then after.coins else 0, respecs = res.respecs } }
end

------------------------------------------------------------------------ start
function StatTreeService.start()
	if started then
		return
	end
	started = true

	Net.onInvoke("BuyNode", onBuyNode)
	Net.onInvoke("RespecTree", onRespec)

	-- Combat reads the tree on every shot through this; the cache makes it a table lookup.
	local server = ServerScriptService:WaitForChild("Server")
	task.spawn(function()
		local creatures = server:WaitForChild("Creatures", 30)
		local mod = if creatures then creatures:WaitForChild("CombatService", 30) else nil
		if not mod then
			warn("StatTreeService: CombatService not found; tree stats will not reach the blaster")
			return
		end
		local ok, combat = pcall(require, mod)
		if ok and type(combat) == "table" and type(combat.registerStatProvider) == "function" then
			combat.registerStatProvider("StatTree", function(player: Player)
				local c = entry(player)
				return if c then c.mods else nil
			end)
		else
			warn("StatTreeService: CombatService failed to load: " .. tostring(combat))
		end
	end)

	local function onPoints(payload: any)
		local player = payload and payload.player
		if typeof(player) == "Instance" and player:IsA("Player") then
			push(player, false)
		end
	end
	Events.server:on(Events.Names.PlayerDataLoaded, function(payload: any)
		cache[payload.player] = nil
		push(payload.player, true)
	end)
	Events.server:on(Events.Names.PlayerLevelUp, onPoints)
	Events.server:on(Events.Names.Rebirth, onPoints)
	Events.server:on(Events.Names.MilestoneClaimed, onPoints)
	Players.PlayerRemoving:Connect(function(player)
		cache[player] = nil
		busy[player] = nil
	end)

	for _, player in Players:GetPlayers() do
		task.spawn(push, player, true)
	end
	task.spawn(function()
		while true do
			task.wait(POLL_SECONDS)
			for _, player in Players:GetPlayers() do
				push(player, false)
			end
		end
	end)
end

return StatTreeService
