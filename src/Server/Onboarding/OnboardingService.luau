--!strict
-- ServerScriptService.Server.Onboarding.OnboardingService (owner: onboarding4). Runtime half of the first-10-minutes
-- flow; the rules are OnboardingMachine (pure, tested).
--
-- The server owns the step: it listens to the Events bus (tames, paint, upgrades, gates, stage entries, pets, the
-- tree), re-resolves the machine and, on any change, saves PlayerData.onboarding, sends OnboardingStep and emits
-- OnboardingAdvanced. The client only draws and may send just PopupClosed and PanelOpened:<Quests|Skills|Pets>,
-- accepted only for the step it is on. Nothing here grants coins or unlocks anything early.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Contracts = Shared:WaitForChild("Contracts")
local Net = require(Contracts:WaitForChild("Net")) :: any
local Events = require(Contracts:WaitForChild("Events")) :: any
local Config = require(Shared:WaitForChild("Config")) :: any
local ServerFolder = ServerScriptService:WaitForChild("Server")
local DataService = require(ServerFolder:WaitForChild("Data"):WaitForChild("DataService")) :: any

local Machine = require(script.Parent.OnboardingMachine)
local UnlockGate = require(script.Parent.UnlockGate)

local OnboardingService = {}

local STEPS: { Machine.Step } = Config.Onboarding.steps
local N = #STEPS
local RECHECK_SECONDS = 2 -- level-ups and unlocks that arrive without an event we hear

type Session = {
	seen: { [string]: boolean },
	completed: { [string]: boolean },
	sentStep: number?,
	sentDone: boolean?,
	active: number?,
	ready: boolean,
	lastTames: number,
	lastSaved: number,
}
local sessions: { [Player]: Session } = {}
local started = false

local function progressOf(data: any): Machine.Progress
	local stats = if type(data.stats) == "table" then data.stats else {}
	local pets = if type(data.pets) == "table" then data.pets else {}
	local tree = if type(data.tree) == "table" then data.tree else {}
	return {
		tames = stats.tames or 0,
		stage = data.highestStage or 1,
		level = data.level or 1,
		nodes = Machine.countNodes(tree.ranks),
		equipped = if type(pets.equipped) == "table" then #pets.equipped else 0,
		upgrades = if type(data.upgrades) == "table" then data.upgrades else {},
	}
end

-- Saving goes through DataService.setOnboarding when econ4 adds it (requested); until then through DataService.act,
-- which flushes the StatePatch for `onboarding` like any other change.
local function persist(player: Player, step: number, done: boolean)
	if type(DataService.setOnboarding) == "function" then
		pcall(DataService.setOnboarding, player, step, done)
		return
	end
	pcall(DataService.act, player, function(s: any)
		local d = s.data
		if type(d) ~= "table" then
			return
		end
		d.onboarding = { step = step, done = done }
		if type(s.queue) == "table" and type(s.queue.dirty) == "table" then
			s.queue.dirty.onboarding = true
		end
	end)
end

local function analytics(player: Player, stepIndex: number, id: string)
	local folder = ServerFolder:FindFirstChild("Analytics")
	local mod = folder and folder:FindFirstChild("AnalyticsService")
	if not mod then
		return
	end
	local ok, svc = pcall(require, mod)
	if ok and type(svc) == "table" and type((svc :: any).custom) == "function" then
		pcall((svc :: any).custom, player, "OnboardingStep", stepIndex, { id })
	end
end

local function resetSession(sess: Session)
	sess.seen = {}
	sess.completed = {}
	sess.active = nil
	sess.sentStep = nil
	sess.sentDone = nil
	sess.lastTames = 0
	sess.lastSaved = 0
end

-- Re-resolves and publishes the step; sends nothing when the shown step has not changed.
local function refresh(player: Player)
	local sess = sessions[player]
	if not sess or not sess.ready then
		return
	end
	local data = DataService.get(player)
	if not data then
		return
	end
	local ob = if type(data.onboarding) == "table" then data.onboarding else { step = 1, done = false }
	local p = progressOf(data)
	-- The profile went back (DevHooks reset, QA B16): the events remembered this session belong to the old run.
	if p.tames < sess.lastTames or ((ob.step or 1) < sess.lastSaved and ob.done ~= true) then
		resetSession(sess)
	end
	sess.lastTames = p.tames
	local r = Machine.resolve(STEPS, ob.step or 1, ob.done == true, p, sess.seen, sess.completed, function(featureId: string): boolean
		return UnlockGate.isUnlocked(player, data, featureId)
	end)
	if r.saved ~= ob.step or r.done ~= (ob.done == true) then
		persist(player, r.saved, r.done)
	end
	sess.lastSaved = r.saved
	sess.active = r.active
	local show = r.active or r.waiting or (N + 1)
	if show == sess.sentStep and r.done == sess.sentDone then
		return
	end
	sess.sentStep = show
	sess.sentDone = r.done
	local id = if r.done then "Done" else STEPS[show].id
	Net.fire("OnboardingStep", player, show, id, r.done)
	Events.server:emit(Events.Names.OnboardingAdvanced, { player = player, step = show, id = id, done = r.done })
	analytics(player, show, id)
end

local function onEvent(player: Player?, key: string, fromClient: boolean)
	if not player then
		return
	end
	local sess = sessions[player]
	if not sess or not sess.ready then
		return
	end
	Machine.apply(STEPS, sess.active, key, fromClient, sess.seen, sess.completed)
	refresh(player)
end

local function begin(player: Player)
	if sessions[player] then
		return
	end
	local sess: Session = { seen = {}, completed = {}, sentStep = nil, sentDone = nil, active = nil, ready = false, lastTames = 0, lastSaved = 0 }
	sessions[player] = sess
	task.spawn(function()
		local data = DataService.waitForData(player)
		if not data or sessions[player] ~= sess then
			return
		end
		sess.ready = true
		refresh(player)
	end)
end

function OnboardingService.start()
	if started then
		return
	end
	started = true
	local on = function(name: string, fn: (any) -> ())
		Events.server:on(name, function(payload: any)
			if type(payload) == "table" and typeof(payload.player) == "Instance" then
				fn(payload)
			end
		end)
	end
	local N_ = Events.Names
	on(N_.CreaturePainted, function(e)
		onEvent(e.player, "CreaturePainted", false)
	end)
	on(N_.CreatureTamed, function(e)
		onEvent(e.player, "CreatureTamed", false)
	end)
	on(N_.StageEntered, function(e)
		onEvent(e.player, Machine.eventKey("StageEntered", e.stageId), false)
	end)
	on(N_.StageUnlocked, function(e)
		onEvent(e.player, Machine.eventKey("StageUnlocked", e.stageId), false)
	end)
	on(N_.UpgradeBought, function(e)
		onEvent(e.player, "UpgradeBought", false)
	end)
	on(N_.NodeBought, function(e)
		onEvent(e.player, "NodeBought", false)
	end)
	on(N_.PetEquipped, function(e)
		if e.equipped ~= false then
			onEvent(e.player, "PetEquipped", false)
		end
	end)
	on(N_.PetHit, function(e)
		onEvent(e.player, "PetHit", false)
	end)
	on(N_.PetUpgraded, function(e)
		onEvent(e.player, "PetUpgraded", false)
	end)
	for _, name in { N_.PlayerLevelUp, N_.FeatureUnlocked } do
		on(name, function(e)
			refresh(e.player)
		end)
	end
	on(N_.PlayerDataLoaded, function(e)
		-- a re-fire for a player already here is a fresh profile: start the session over
		local old = sessions[e.player]
		if old and old.ready then
			resetSession(old)
			refresh(e.player)
		else
			begin(e.player)
		end
	end)

	-- A pet hit also arrives through CombatService.onDamaged (kind 'pet') until pets4-server emits PetHit.
	task.spawn(function()
		local creatures = ServerFolder:WaitForChild("Creatures", 30)
		local mod = creatures and creatures:WaitForChild("CombatService", 30)
		if not mod then
			return
		end
		local ok, Combat = pcall(require, mod)
		if ok and type(Combat) == "table" and type((Combat :: any).onDamaged) == "function" then
			(Combat :: any).onDamaged(function(info: any)
				if type(info) == "table" and info.kind == "pet" and typeof(info.player) == "Instance" then
					onEvent(info.player, "PetHit", false)
				end
			end)
		end
	end)

	Net.onEvent("OnboardingEvent", function(player: Player, event: string)
		-- Only the two client completions, and PanelOpened only for the three screens the flow opens.
		if event ~= "PopupClosed" and event ~= "PanelOpened:Quests" and event ~= "PanelOpened:Skills" and event ~= "PanelOpened:Pets" then
			return
		end
		onEvent(player, event, true)
	end)
	Net.onEvent("SkipOnboarding", function(player: Player)
		local sess = sessions[player]
		if not sess or not sess.ready or not DataService.get(player) then
			return
		end
		persist(player, N + 1, true)
		refresh(player)
	end)

	for _, p in Players:GetPlayers() do
		begin(p)
	end
	Players.PlayerAdded:Connect(begin)
	Players.PlayerRemoving:Connect(function(player)
		sessions[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(RECHECK_SECONDS)
			for player in sessions do
				if player.Parent then
					refresh(player)
				end
			end
		end
	end)
end

-- Read-only view for other systems (retention4's goal chip uses the client copy; this is for server checks).
function OnboardingService.current(player: Player): { step: number, id: string, done: boolean }?
	local sess = sessions[player]
	if not sess or sess.sentStep == nil then
		return nil
	end
	local done = sess.sentDone == true
	return { step = sess.sentStep :: number, id = if done then "Done" else STEPS[sess.sentStep :: number].id, done = done }
end

return OnboardingService
