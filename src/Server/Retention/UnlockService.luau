--!strict
-- Feature gating (design section 6). Unlocked is derived from progress (highest stage, player level, tames), never
-- saved. Publishes one player attribute per Config.Unlocks feature (Unlock_<featureId>: true or "Stage:Meadow_08" /
-- "Level:3" / "Tames:1", Design4.unlockAttribute) for the client's Locks, sends FeatureUnlocked once when a feature
-- opens, and records UnlockSeen. Every pass 4 C2S handler calls UnlockService.isUnlocked first. Roblox runtime.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Contracts = Shared:WaitForChild("Contracts")
local Net = require(Contracts:WaitForChild("Net")) :: any
local Events = require(Contracts:WaitForChild("Events")) :: any
local World = require(Contracts:WaitForChild("World")) :: any
local Config = require(Shared:WaitForChild("Config")) :: any
local Design4 = require(Shared:WaitForChild("Logic"):WaitForChild("Design4")) :: any
local R = require(Shared:WaitForChild("Logic"):WaitForChild("Retention4")) :: any

local DataBridge = require(script.Parent.DataBridge)

local UnlockService = {}

type Progress = { stage: number, level: number, tames: number }

local PREFIX = World.UnlockAttributePrefix or "Unlock_"
local stageIdByOrder: { [number]: string } = {}
for _, st in Config.Stages do
	stageIdByOrder[st.order] = st.id
end

local last: { [Player]: Progress } = {}
local sentThisSession: { [Player]: { [string]: boolean } } = {}
local listeners: { (Player, string) -> () } = {}

local function progressOf(player: Player): Progress?
	local d = DataBridge.view(player)
	if not d then
		return nil
	end
	return {
		stage = d.highestStage or 1,
		level = DataBridge.getLevel(player),
		tames = (d.stats and d.stats.tames) or 0,
	}
end

function UnlockService.isUnlocked(player: Player, featureId: string): boolean
	local p = progressOf(player)
	if not p then
		return false
	end
	return Design4.featureUnlocked(Config.Unlocks, featureId, p.stage, p.level, p.tames)
end

-- Fires fn(player, featureId) when a feature opens for a player (after FeatureUnlocked is sent).
function UnlockService.onUnlocked(fn: (Player, string) -> ())
	table.insert(listeners, fn)
end

local function announce(player: Player, featureId: string)
	local sent = sentThisSession[player]
	if not sent or sent[featureId] then
		return
	end
	sent[featureId] = true
	Net.fire("FeatureUnlocked", player, featureId)
	Events.server:emit(Events.Names.FeatureUnlocked, { player = player, featureId = featureId })
	for _, fn in listeners do
		task.spawn(fn, player, featureId)
	end
end

-- Re-publishes every attribute and announces what opened since the last look. Cheap; called on progress events
-- and on a slow poll as a safety net.
function UnlockService.refresh(player: Player)
	local p = progressOf(player)
	if not p then
		return
	end
	for _, f in Config.Unlocks do
		local value = Design4.unlockAttribute(f, p.stage, p.level, p.tames, stageIdByOrder)
		local name = PREFIX .. f.id
		if player:GetAttribute(name) ~= value then
			player:SetAttribute(name, value)
		end
	end
	local d = DataBridge.view(player)
	local seen = if d and type(d.unlockSeen) == "table" then d.unlockSeen else {}
	local baseline = if d and type(d.unlockBaseline) == "table" then d.unlockBaseline else nil
	local before = last[player]
	last[player] = p
	if before == nil then
		-- first look this session: anything open, never seen and not grandfathered by the baseline gets its moment
		-- (a player who unlocked something and left before seeing it)
		for _, id in R.newlyOpen(Config.Unlocks, { stage = 0, level = 0, tames = -1 }, p, seen, baseline) do
			announce(player, id)
		end
		return
	end
	for _, id in R.newlyOpen(Config.Unlocks, before, p, seen, baseline) do
		announce(player, id)
	end
end

function UnlockService.start()
	Players.PlayerAdded:Connect(function(player)
		sentThisSession[player] = {}
	end)
	for _, player in Players:GetPlayers() do
		sentThisSession[player] = sentThisSession[player] or {}
	end
	Players.PlayerRemoving:Connect(function(player)
		last[player] = nil
		sentThisSession[player] = nil
	end)

	local E = Events.Names
	Events.server:on(E.PlayerDataLoaded, function(payload: any)
		local player = payload.player
		sentThisSession[player] = sentThisSession[player] or {}
		last[player] = nil
		UnlockService.refresh(player)
	end)
	for _, name in { E.CreatureTamed, E.StageUnlocked, E.PlayerLevelUp, E.Rebirth, E.IslandUnlocked } do
		if name then
			Events.server:on(name, function(payload: any)
				if payload and payload.player then
					UnlockService.refresh(payload.player)
				end
			end)
		end
	end

	Net.onEvent("UnlockSeen", function(player: Player, featureId: string)
		if type(featureId) ~= "string" or Config.UnlockById[featureId] == nil then
			return
		end
		if not UnlockService.isUnlocked(player, featureId) then
			return
		end
		DataBridge.mutate(player, { "unlockSeen" }, function(data: any)
			data.unlockSeen[featureId] = true
			return nil
		end)
	end)

	-- Players whose data loaded before this service started never fire PlayerDataLoaded for us: publish their
	-- attributes now, and let the poll pick up anyone loaded (not only those seen once) as a safety net.
	for _, player in Players:GetPlayers() do
		if DataBridge.view(player) then
			UnlockService.refresh(player)
		end
	end
	task.spawn(function()
		while true do
			task.wait(5)
			for _, player in Players:GetPlayers() do
				if DataBridge.view(player) then
					UnlockService.refresh(player)
				end
			end
		end
	end)
end

return UnlockService
