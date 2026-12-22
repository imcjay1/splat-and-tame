--!strict
-- Which stage each player is in. Every 0.5 s the server locates each character's root in the Config
-- cell grid (StageZoneLogic), sets the CurrentStage player attribute, tells DataService, emits
-- StageEntered, and on the first entry calls markStageVisited. The same pass enforces locked stages
-- and falls (GateEnforcer). No touch events and no geometry needed. Roblox runtime.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Contracts = Shared:WaitForChild("Contracts")
local World = require(Contracts:WaitForChild("World"))
local Events = require(Contracts:WaitForChild("Events")) :: any
local Skyways = require(Shared:WaitForChild("Logic"):WaitForChild("Skyways"))

local ZoneMap = require(script.Parent.ZoneMap)
local StageZoneLogic = require(script.Parent.StageZoneLogic)
local GateLogic = require(script.Parent.GateLogic)
local DataBridge = require(script.Parent.DataBridge)
local GateEnforcer = require(script.Parent.GateEnforcer)
local Teleport = require(script.Parent.Teleport)

local StageZones = {}

local TICK = 0.5
local HOME = StageZoneLogic.HOME

local current: { [Player]: string } = {} -- StageId or "Home"
local lastZone: { [Player]: StageZoneLogic.Zone } = {}
local started = false

local function setCurrent(player: Player, zone: StageZoneLogic.Zone, data: any)
	if current[player] == zone.id then
		return
	end
	current[player] = zone.id
	player:SetAttribute(World.PlayerAttributes.CurrentStage, zone.id)
	if zone.kind == "Home" then
		DataBridge.setCurrentStage(player, nil)
		return
	end
	DataBridge.setCurrentStage(player, zone.id)
	local first = false
	if type(data.stageVisited) ~= "table" or data.stageVisited[zone.id] ~= true then
		local res = DataBridge.markStageVisited(player, zone.id)
		first = res ~= nil and res.firstVisit == true
	end
	Events.server:emit(Events.Names.StageEntered, { player = player, stageId = zone.id, first = first })
	-- StageFirstEntry { stageId } is sent by Engine.markStageVisited; firing it here too doubled it.
end

local function step(player: Player)
	local data = DataBridge.get(player)
	if not data then
		return -- profile still loading: nothing to enforce against
	end
	-- HighestStage mirrors PlayerData.highestStage for quick reads by other scripts.
	if player:GetAttribute(World.PlayerAttributes.HighestStage) ~= data.highestStage then
		player:SetAttribute(World.PlayerAttributes.HighestStage, data.highestStage)
	end
	local _, root = Teleport.liveRoot(player)
	if not root or GateEnforcer.isBusy(player) then
		return
	end
	local pos = root.Position
	local zone = StageZoneLogic.locate(ZoneMap, pos.X, pos.Z)
	-- Riding a skyway: the road from Thunderhead comes down 140 studs, which is a ride and not a fall.
	if not zone and Skyways.onRoad(pos.X, pos.Y, pos.Z) then
		return
	end

	-- Fell below the floor: of this stage, or of the last one we saw if we are now over the void.
	local ref = zone or lastZone[player]
	if ref and StageZoneLogic.hasFallen(ref.floorY, pos.Y, World.FallBelowFloor) then
		GateEnforcer.rescue(player, ref.id, data)
		return
	end
	if not zone then
		return -- on the bridge or between islands: keep the last CurrentStage
	end

	if zone.kind == "Stage" then
		local unlocked = DataBridge.isUnlocked(data, zone.id)
		if GateLogic.violates(unlocked, StageZoneLogic.depth(zone, pos.X, pos.Z)) then
			GateEnforcer.pushBack(player, zone.id, data)
			return
		end
		if not unlocked then
			return -- touching the edge of a locked cell: not in it yet
		end
	end
	lastZone[player] = zone
	setCurrent(player, zone, data)
end

-- Run one pass for a player now (after a teleport, so CurrentStage is right straight away).
function StageZones.refresh(player: Player)
	local ok, err = pcall(step, player)
	if not ok then
		warn("World: zone refresh failed: " .. tostring(err))
	end
end

-- StageId the player is in, nil at the hub or before their first location.
function StageZones.getCurrent(player: Player): string?
	local c = current[player]
	if c == nil or c == HOME then
		return nil
	end
	return c
end

local function onPlayerAdded(player: Player)
	current[player] = HOME
	player:SetAttribute(World.PlayerAttributes.CurrentStage, HOME)
	player.CharacterAdded:Connect(function()
		lastZone[player] = nil -- a respawn is a fresh start, not a fall
	end)
	task.spawn(function()
		if DataBridge.waitForData(player) then
			DataBridge.setCurrentStage(player, nil)
		end
	end)
end

function StageZones.start()
	if started then
		return
	end
	started = true
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, p in Players:GetPlayers() do
		onPlayerAdded(p)
	end
	Players.PlayerRemoving:Connect(function(player)
		current[player] = nil
		lastZone[player] = nil
		GateEnforcer.forget(player)
	end)
	task.spawn(function()
		local warnedOnce = false
		while true do
			task.wait(TICK)
			for _, player in Players:GetPlayers() do
				local ok, err = pcall(step, player)
				if not ok and not warnedOnce then
					warnedOnce = true
					warn("World: stage zone step failed (shown once): " .. tostring(err))
				end
			end
		end
	end)
end

return StageZones
