--!strict
-- Island travel, server-authoritative. Parts tagged "IslandGate" carry an IslandId attribute (the
-- destination). Touching one moves the character to that island's ArrivalPoint (legacy grey-box world) or,
-- in the 80-stage world, to its <IslandId>_01 stage Waypoint, if the island is unlocked; "Home" brings the player
-- out of the hub portal that leads to the island they left (their own plot Spawn if it is missing). Otherwise a toast key explains why:
--   IslandLocked      { islandId }  the island's stage 1 gate is still shut (UnlockStage opens it)

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Contracts = Shared:WaitForChild("Contracts")
local Net = require(Contracts:WaitForChild("Net"))
local World = require(Contracts:WaitForChild("World"))
local Config = require(Shared:WaitForChild("Config"))
local IslandPortal = require(Shared:WaitForChild("Logic"):WaitForChild("IslandPortal"))

local DataService = require(script.Parent.DataService)

local DEBOUNCE_SECONDS = 1
local LIFT = Vector3.new(0, 4, 0)

local Travel = {}

local lastTouch: { [Player]: number } = {}
local connected: { [Instance]: boolean } = {}

local function moveTo(player: Player, target: Instance?, toward: Vector3?)
	local char = player.Character
	if not char or not target then
		return
	end
	if target:IsA("Model") or target:IsA("BasePart") then
		local to = target:GetPivot() + LIFT
		if toward then
			local flat = Vector3.new(toward.X - to.X, 0, toward.Z - to.Z)
			if flat.Magnitude > 1 then
				to = CFrame.lookAt(to.Position, to.Position + flat)
			end
		end
		char:PivotTo(to)
	end
end

-- hub13: a player steps out of a portal looking the way they have to go, at the island's first gate.
local function firstGate(islandId: string): Vector3?
	for _, inst in CollectionService:GetTagged(World.Tags.StageGate) do
		if inst:GetAttribute(World.StageAttributes.StageId) == islandId .. "_02" and inst:IsDescendantOf(Workspace) then
			return if inst:IsA("Model") then inst:GetPivot().Position elseif inst:IsA("BasePart") then inst.Position else nil
		end
	end
	return nil
end

local function homeSpawn(player: Player): Instance?
	local idx = player:GetAttribute(World.PlayerAttributes.PlotIndex)
	local plots = Workspace:FindFirstChild(World.Folders.Plots)
	local plot = plots and plots:FindFirstChild("Plot" .. tostring(idx))
	return plot and plot:FindFirstChild(World.PlotParts.SpawnLocation)
end

-- Cameron, 22 Dec: "when using back to home portals, you should walk out the portal on the other end". The hub portal
-- to the island this home portal stands on.
local function hubPortal(gate: Instance): BasePart?
	local islands = Workspace:FindFirstChild(World.Folders.Islands)
	if not islands or not gate:IsDescendantOf(islands) then
		return nil
	end
	local hub = Workspace:FindFirstChild(World.Folders.Hub)
	for _, inst in CollectionService:GetTagged(World.Tags.IslandGate) do
		local id = inst:GetAttribute("IslandId")
		local island = if type(id) == "string" then islands:FindFirstChild(id) else nil
		if island and hub and inst:IsA("BasePart") and inst:IsDescendantOf(hub) and gate:IsDescendantOf(island) then
			return inst
		end
	end
	return nil
end

-- Put the player in the doorway's mouth, looking out, and have them walk the last steps (Client/World/ArriveView).
-- A doorway part looks into its portal, so out is behind it.
local function walkOut(player: Player, door: BasePart)
	local char = player.Character
	if not char then
		return
	end
	local out = -door.CFrame.LookVector
	out = Vector3.new(out.X, 0, out.Z).Unit
	local foot = door.Position - Vector3.new(0, door.Size.Y / 2, 0)
	local from = foot + out * IslandPortal.EXIT.from + LIFT
	char:PivotTo(CFrame.lookAt(from, from + out))
	-- the steps are the player's own machine's to take: a MoveTo from here is lost to the controls' next frame
	player:SetAttribute(World.PlayerAttributes.WalkOut, nil)
	player:SetAttribute(World.PlayerAttributes.WalkOut, foot + out * IslandPortal.EXIT.to)
end

local function arrivalPoint(islandId: string): Instance?
	local islands = Workspace:FindFirstChild(World.Folders.Islands)
	local island = islands and islands:FindFirstChild(islandId)
	local legacy = island and island:FindFirstChild(World.IslandParts.ArrivalPoint)
	if legacy then
		return legacy
	end
	-- 80-stage world (BuildStages): no ArrivalPoint, the island opens at its first stage's Waypoint pad
	local firstStage = islandId .. "_01"
	for _, inst in CollectionService:GetTagged(World.Tags.Waypoint) do
		if inst:GetAttribute(World.StageAttributes.StageId) == firstStage and inst:IsA("BasePart") then
			return inst
		end
	end
	return nil
end

local function onGateTouched(gate: Instance, hit: BasePart)
	local char = hit:FindFirstAncestorOfClass("Model")
	local player = char and Players:GetPlayerFromCharacter(char)
	if not player then
		return
	end
	local now = os.clock()
	if now - (lastTouch[player] or -math.huge) < DEBOUNCE_SECONDS then
		return
	end
	lastTouch[player] = now

	local islandId = gate:GetAttribute("IslandId")
	if type(islandId) ~= "string" or not Config.IslandById[islandId] then
		warn("Travel: gate " .. gate:GetFullName() .. " has no valid IslandId")
		return
	end
	if DataService.get(player) == nil then
		return -- profile not loaded yet
	end

	if islandId == "Home" then
		local door = hubPortal(gate)
		if door then
			walkOut(player, door)
		else
			moveTo(player, homeSpawn(player))
		end
	elseif DataService.isIslandUnlocked(player, islandId) then
		local target = arrivalPoint(islandId)
		if not target then
			warn("Travel: island " .. islandId .. " has no ArrivalPoint")
			return
		end
		moveTo(player, target, firstGate(islandId))
	else
		-- Islands open by walking to their stage 1 gate (UnlockStage), so there is no coin offer here any more.
		local st = DataService.getIslandStatus(player, islandId)
		if not st then
			return
		end
		Net.fire("Notify", player, "IslandLocked", { islandId = islandId })
	end
end

local function hook(gate: Instance)
	if connected[gate] or not gate:IsA("BasePart") then
		return
	end
	connected[gate] = true
	gate.Touched:Connect(function(hit)
		onGateTouched(gate, hit)
	end)
end

function Travel.start()
	for _, gate in CollectionService:GetTagged(World.Tags.IslandGate) do
		hook(gate)
	end
	CollectionService:GetInstanceAddedSignal(World.Tags.IslandGate):Connect(hook)
	Players.PlayerRemoving:Connect(function(player)
		lastTouch[player] = nil
	end)
end

return Travel
