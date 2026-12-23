--!strict
-- The stat tree's client state and actions (Roblox runtime). One place that knows the ranks, the points and the
-- lock, so the tree screen, the XP bar, the HUD slot and the shrine prompt all read the same thing.
--
--   TreeController.ctx()            -> what TreeModel.view needs, plus coins, respecs and the totals
--   TreeController.onChanged(fn)    -> disconnect; fires after anything in ctx changed
--   TreeController.buy(nodeId)      -> ActionResult (yields: one server call)
--   TreeController.respec()         -> ActionResult (yields)
--   TreeController.open(branch?)    -> opens the Skills panel (through the lock)
--
-- The server decides everything; a successful BuyNode is held here as an override until the StatePatch with the
-- new ranks arrives, so the node never flickers back for a frame.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UI = script.Parent.Parent:WaitForChild("UI")
local ClientState = require(UI:WaitForChild("ClientState"))
local Deps = require(UI:WaitForChild("Deps"))
local FeatureGateClient = require(UI:WaitForChild("FeatureGateClient")) :: any
local Locks = require(UI:WaitForChild("Locks"))

local Design4 = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Logic"):WaitForChild("Design4")) :: any

local TreeController = {}

local Config: any = Deps.Config
local TREE: any = Config.StatTree
local FEATURE = "StatTree"
local player = Players.LocalPlayer

TreeController.Design4 = Design4
TreeController.tree = TREE
TreeController.feature = FEATURE

local listeners: { () -> () } = {}
local override: { [string]: number } = {} -- nodeId -> rank the server confirmed, until state catches up
local wiped = false -- a respec was confirmed and the patch has not arrived yet
local serverStats: { [string]: number }? = nil
local pending: { [string]: boolean } = {}
for _, stat in TREE.pendingCombatStats or {} do
	pending[stat] = true
end
local fireQueued = false
local started = false
local unlockRule: any = nil
for _, f in Config.Unlocks do
	if f.id == FEATURE then
		unlockRule = f
	end
end

local function fire()
	if fireQueued then
		return
	end
	fireQueued = true
	task.defer(function()
		fireQueued = false
		for _, fn in table.clone(listeners) do
			task.spawn(fn)
		end
	end)
end

function TreeController.onChanged(fn: () -> ()): () -> ()
	table.insert(listeners, fn)
	return function()
		local i = table.find(listeners, fn)
		if i then
			table.remove(listeners, i)
		end
	end
end

local function state(): any
	return ClientState.get() or {}
end

-- The ranks to draw: saved state with confirmed purchases laid over it.
local function ranksNow(): { [string]: number }
	local s = state()
	local saved = if type(s.tree) == "table" and type(s.tree.ranks) == "table" then s.tree.ranks else {}
	local out: { [string]: number } = if wiped then {} else table.clone(saved)
	for id, rank in override do
		if (out[id] or 0) < rank then
			out[id] = rank
		end
	end
	return out
end

local function tames(s: any): number
	return if type(s.stats) == "table" and type(s.stats.tames) == "number" then s.stats.tames else 0
end

-- The lock the server publishes (Unlock_StatTree, read by Locks). Before retention's UnlockService is in a build the
-- attribute is missing, so the same rule is worked out here and handed to Locks: the padlock shows either way.
local function refreshLock()
	local attr = player:GetAttribute("Unlock_" .. FEATURE)
	if attr ~= nil or unlockRule == nil then
		return
	end
	local s = state()
	local open = Design4.featureUnlocked(Config.Unlocks, FEATURE, s.highestStage or 1, s.level or 1, tames(s))
	if open then
		Locks.set(FEATURE, false, nil)
	elseif unlockRule.level then
		Locks.set(FEATURE, true, { kind = "Level", value = unlockRule.level } :: any)
	else
		Locks.set(FEATURE, true, nil)
	end
end

function TreeController.featureOpen(): boolean
	-- onb7: both locks. Skills passed the level lock at level 3 while the panel host still held it shut until the first
	-- gate, so the badge counted points and a tap on it did nothing at all
	return not Locks.isLocked(FEATURE) and FeatureGateClient.panelAllowed("skills")
end

export type Ctx = {
	ranks: { [string]: number }, level: number, xp: number, highestStage: number, pointsLeft: number, pointsTotal: number,
	pointsSpent: number, featureOpen: boolean, pending: { [string]: boolean }, coins: number, respecs: number,
	lastRespecAt: number, unlockLevel: number,
}
function TreeController.ctx(): Ctx
	local s = state()
	local ranks = ranksNow()
	local level = if type(s.level) == "number" then s.level else 1
	local total = Design4.pointsTotal(Config.Progression, level, s.rebirths or 0, s.bonusPoints or 0)
	local spent = Design4.pointsSpent(TREE, ranks)
	local tree = if type(s.tree) == "table" then s.tree else {}
	return {
		ranks = ranks, level = level, xp = if type(s.xp) == "number" then s.xp else 0,
		highestStage = if type(s.highestStage) == "number" then s.highestStage else 1,
		pointsLeft = math.max(0, total - spent), pointsTotal = total, pointsSpent = spent,
		featureOpen = TreeController.featureOpen(), pending = pending, coins = ClientState.coinsNow(),
		respecs = if wiped then (tree.respecs or 0) + 1 else (tree.respecs or 0),
		lastRespecAt = if wiped then ClientState.serverNow() else (tree.lastRespecAt or 0),
		unlockLevel = if unlockRule and unlockRule.level then unlockRule.level else 0,
	}
end

function TreeController.pointsLeft(): number
	return TreeController.ctx().pointsLeft
end

-- Summed stats: the server's TreeState when it has arrived, else the same sum worked out here.
function TreeController.stats(): { [string]: number }
	return serverStats or Design4.treeStats(TREE, ranksNow())
end

function TreeController.nextGateCoins(): number
	local s = state()
	local ok, coins = pcall(Deps.Progress.nextGateCoins, Config.Stages, s.highestStage or 1, Config.Economy)
	return if ok and type(coins) == "number" then coins else 0
end

function TreeController.stageName(order: number): string
	local stage = Config.Stages[order]
	return if stage and stage.displayName then stage.displayName else ("stage " .. tostring(order))
end

------------------------------------------------------------------------ actions
function TreeController.buy(nodeId: string): any
	local res = Deps.Net.invoke("BuyNode", nodeId)
	if type(res) == "table" and res.ok and type(res.data) == "table" and type(res.data.rank) == "number" then
		override[nodeId] = res.data.rank
		serverStats = nil
		fire()
	end
	return res
end

function TreeController.respec(): any
	local res = Deps.Net.invoke("RespecTree")
	if type(res) == "table" and res.ok then
		table.clear(override)
		wiped = true
		serverStats = nil
		fire()
	end
	return res
end

local opener: ((string?, boolean?) -> ())? = nil
-- `button`: the HUD's own Skills button. It is at the side of the screen, so a press on it is never one that slipped off
-- the buy card; without this it did nothing, silently, at every upgrade stand (23 Dec).
function TreeController.open(branch: string?, button: boolean?)
	local fn = opener
	if fn then
		fn(branch, button)
	end
end

------------------------------------------------------------------------ start
function TreeController.start()
	if started then
		return
	end
	started = true
	ClientState.waitForReady()

	-- The panel host is required late: it pulls in the whole interface, which must finish starting first.
	local openPanel = Locks.guard(FEATURE, function(branch: string?)
		local ok, Panels = pcall(require, UI:WaitForChild("Panels"))
		if not ok or type(Panels) ~= "table" then
			return
		end
		local tab: number? = nil
		for i, b in TREE.branches do
			if b == branch then
				tab = i
			end
		end
		local okO, errO = pcall(Panels.open, "skills", if tab then { tab = tab, branch = branch } else nil)
		if not okO then
			warn("TreeController: opening the skill tree failed: " .. tostring(errO))
		end
	end)
	-- QA4: every opener (XP bar, HUD Skills button, shrine) goes through OpenGuard: never over another panel or the
	-- walk-up BuyPanel, and never from a tap that fell through a BuyPanel that just showed, hid or bought.
	local OpenGuard = require(UI:WaitForChild("OpenGuard"))
	opener = function(branch: string?, button: boolean?)
		if not button and not OpenGuard.tapMayOpen("skills") then
			return
		end
		openPanel(branch)
	end

	ClientState.onChanged("tree", function()
		-- the saved ranks are here: drop every override they now cover
		local s = state()
		local saved = if type(s.tree) == "table" and type(s.tree.ranks) == "table" then s.tree.ranks else {}
		if wiped then
			wiped = false
		end
		for id, rank in override do
			if (saved[id] or 0) >= rank then
				override[id] = nil
			end
		end
		fire()
	end)
	for _, path in { "level", "xp", "bonusPoints", "rebirths", "highestStage" } do
		ClientState.onChanged(path, function()
			refreshLock()
			fire()
		end)
	end
	ClientState.onChanged("stats", refreshLock)
	player:GetAttributeChangedSignal("Unlock_" .. FEATURE):Connect(fire)
	Locks.onChanged(FEATURE, function()
		fire()
	end)
	Deps.Net.onEvent("TreeState", function(stats: any, _pointsLeft: number)
		if type(stats) == "table" then
			serverStats = stats
			fire()
		end
	end)
	refreshLock()
	fire()
end

return TreeController
