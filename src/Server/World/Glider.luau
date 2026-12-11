--!strict
-- Summit glider. Stepping on an island's GliderPad starts a 4 s glide to the next island's stage 1
-- landing, if that stage is unlocked. The server owns the result: it holds the root still, sets
-- player attributes the client animates from (cosmetic), then moves the player to the landing at
-- the end. Without the client script the player still arrives, just without the swoop.
-- Roblox runtime.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Contracts = Shared:WaitForChild("Contracts")
local World = require(Contracts:WaitForChild("World"))
local Net = require(Contracts:WaitForChild("Net")) :: any
local Config = require(Shared:WaitForChild("Config")) :: any

local ZoneMap = require(script.Parent.ZoneMap)
local StageZoneLogic = require(script.Parent.StageZoneLogic)
local GliderLogic = require(script.Parent.GliderLogic)
local Cooldown = require(script.Parent.Cooldown)
local DataBridge = require(script.Parent.DataBridge)
local StageTravel = require(script.Parent.StageTravel)
local StageZones = require(script.Parent.StageZones)
local Teleport = require(script.Parent.Teleport)
local WorldLookup = require(script.Parent.WorldLookup)

local Glider = {}

-- Player attributes the client reads to animate the glide. Not in World.lua yet (contract request).
Glider.Attributes = { Start = "GlideStart", Duration = "GlideDuration", From = "GlideFrom", To = "GlideTo" }

local PAD_NAME = World.IslandParts.GliderPad
local PAD_TAG = "GliderPad" -- optional tag; the part name under Workspace.Islands works too
local gliding: { [Player]: boolean } = {}
local touchGate = Cooldown.new(1)
local hooked: { [Instance]: boolean } = {}
local padCount = 0
local started = false

local function islandOfPad(pad: Instance): string?
	local attr = pad:GetAttribute("IslandId")
	if type(attr) == "string" and Config.IslandById[attr] then
		return attr
	end
	local cur: Instance? = pad.Parent
	while cur and cur ~= Workspace do
		if Config.IslandById[cur.Name] and cur.Parent and cur.Parent.Name == World.Folders.Islands then
			return cur.Name
		end
		cur = cur.Parent
	end
	return nil
end

local function landingStand(stageId: string): Vector3?
	local wp = WorldLookup.waypoint(stageId)
	if wp then
		return Vector3.new(wp.Position.X, wp.Position.Y + wp.Size.Y / 2 + Teleport.STAND_HEIGHT, wp.Position.Z)
	end
	WorldLookup.warnOnce("nowp:" .. stageId, "no Waypoint for " .. stageId .. ", glider lands on the Config entry point")
	local e = StageZoneLogic.entryPoint(ZoneMap, stageId, nil)
	if not e then
		return nil
	end
	return Vector3.new(e.x, (Teleport.groundY(e.x, e.y, e.z) or e.y) + Teleport.STAND_HEIGHT, e.z)
end

local function clearAttributes(player: Player)
	for _, name in Glider.Attributes do
		player:SetAttribute(name, nil)
	end
end

local function finish(player: Player, rootAtStart: BasePart, land: Vector3)
	rootAtStart.Anchored = false
	clearAttributes(player)
	-- Teleport.toStand checks the character is alive; a death mid-glide just ends it.
	Teleport.toStand(player, land, nil)
	gliding[player] = nil
	StageTravel.clearBusy(player)
	StageZones.refresh(player)
end

local function startGlide(player: Player, pad: BasePart)
	if gliding[player] then
		return
	end
	local data = DataBridge.get(player)
	local _, root = Teleport.liveRoot(player)
	local islandId = islandOfPad(pad)
	local nextId = if islandId then GliderLogic.nextIsland(Config.Islands, islandId) else nil
	local landingId = if nextId then GliderLogic.landingStageId(nextId) else nil
	local code = GliderLogic.canStart({
		nextIsland = nextId,
		landingUnlocked = data ~= nil and landingId ~= nil and DataBridge.isUnlocked(data, landingId),
		gliding = false,
		alive = root ~= nil and data ~= nil,
		distance = if root then (root.Position - pad.Position).Magnitude else math.huge,
	})
	if code == "Locked" then
		Net.fire("Notify", player, "Locked", { stageId = landingId })
		return
	elseif code ~= "Ok" or not root or not landingId then
		return
	end
	local land = landingStand(landingId)
	if not land then
		return
	end

	gliding[player] = true
	local dur = GliderLogic.GLIDE_SECONDS
	StageTravel.setBusy(player, dur + 2)
	local from = root.Position
	root.Anchored = true -- hold still on the server; the client animates its own view
	player:SetAttribute(Glider.Attributes.From, from)
	player:SetAttribute(Glider.Attributes.To, land)
	player:SetAttribute(Glider.Attributes.Duration, dur)
	player:SetAttribute(Glider.Attributes.Start, Workspace:GetServerTimeNow())

	task.spawn(function()
		-- Ask for the landing area to stream in while the glide plays, so the arrival is not a void.
		if Workspace.StreamingEnabled then
			pcall(function()
				player:RequestStreamAroundAsync(land, dur)
			end)
		end
	end)
	task.delay(dur, function()
		local ok, err = pcall(finish, player, root, land)
		if not ok then
			-- never leave a player anchored or flagged
			warn("World: glide finish failed: " .. tostring(err))
			root.Anchored = false
			clearAttributes(player)
			gliding[player] = nil
		end
	end)
end

local function hookPad(pad: Instance)
	if hooked[pad] or not pad:IsA("BasePart") then
		return
	end
	hooked[pad] = true
	padCount += 1
	pad.Touched:Connect(function(hit)
		local char = hit:FindFirstAncestorOfClass("Model")
		local player = char and Players:GetPlayerFromCharacter(char)
		if player and Cooldown.try(touchGate, player.UserId, os.clock()) then
			startGlide(player, pad)
		end
	end)
end

local function consider(inst: Instance)
	if inst.Name == PAD_NAME and inst:IsA("BasePart") then
		hookPad(inst)
	end
end

function Glider.start()
	if started then
		return
	end
	started = true
	for _, pad in CollectionService:GetTagged(PAD_TAG) do
		hookPad(pad)
	end
	CollectionService:GetInstanceAddedSignal(PAD_TAG):Connect(hookPad)

	local function watch(islands: Instance)
		for _, d in islands:GetDescendants() do
			consider(d)
		end
		islands.DescendantAdded:Connect(consider)
	end
	local islands = Workspace:FindFirstChild(World.Folders.Islands)
	if islands then
		watch(islands)
	else
		local conn: RBXScriptConnection? = nil
		conn = Workspace.ChildAdded:Connect(function(c)
			if c.Name == World.Folders.Islands then
				if conn then
					conn:Disconnect()
				end
				watch(c)
			end
		end)
	end
	-- Geometry may land later; say once if there is still no pad after a while, then carry on.
	task.delay(30, function()
		if padCount == 0 then
			WorldLookup.warnOnce("nopads", "no GliderPad found yet (BuildStages has not run?); the glider is idle")
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		gliding[player] = nil
		Cooldown.forget(touchGate, player.UserId)
	end)
end

return Glider
