--!strict
-- TravelToStage and WorldService.teleportToStage. A player may travel to "Home" or to a stage they
-- have unlocked AND reached on foot (stageVisited, which attunes the waypoint). 3 s cooldown, and a
-- busy hold while a tame cinematic or a glide is running. Roblox runtime.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Contracts = Shared:WaitForChild("Contracts")
local Net = require(Contracts:WaitForChild("Net")) :: any
local Events = require(Contracts:WaitForChild("Events")) :: any
local Config = require(Shared:WaitForChild("Config")) :: any

local ZoneMap = require(script.Parent.ZoneMap)
local StageZoneLogic = require(script.Parent.StageZoneLogic)
local Cooldown = require(script.Parent.Cooldown)
local TravelLogic = require(script.Parent.TravelLogic)
local DataBridge = require(script.Parent.DataBridge)
local Teleport = require(script.Parent.Teleport)
local WorldLookup = require(script.Parent.WorldLookup)
local StageZones = require(script.Parent.StageZones)

local StageTravel = {}

local cooldown = Cooldown.new(Config.Economy.stage.travelCooldownSeconds)
local started = false

-- Block travel for `seconds` (a cinematic or glide is running). Never shortens an existing hold.
function StageTravel.setBusy(player: Player, seconds: number)
	Cooldown.hold(cooldown, player.UserId, os.clock() + seconds)
end

function StageTravel.clearBusy(player: Player)
	Cooldown.release(cooldown, player.UserId)
end

-- Moves the player to the stage's Waypoint (or Home). Server-internal: does not check the cooldown
-- or visited, but never puts anyone in a stage they have not unlocked (that would only be undone by
-- enforcement a moment later). Yields.
function StageTravel.teleportToStage(player: Player, stageId: string): boolean
	local data = DataBridge.get(player)
	if not data then
		return false
	end
	local ok = false
	if stageId == StageZoneLogic.HOME then
		local x, y, z = WorldLookup.homePoint(player)
		ok = Teleport.toPoint(player, x, y, z, nil)
	else
		local zone = ZoneMap.byId[stageId]
		if not zone or zone.kind ~= "Stage" or not DataBridge.isUnlocked(data, stageId) then
			return false
		end
		-- Face into the stage: toward the middle of its cell.
		local r = zone.rect
		local facing = Vector3.new((r.minX + r.maxX) / 2, zone.floorY, (r.minZ + r.maxZ) / 2)
		local wp = WorldLookup.waypoint(stageId)
		if wp then
			-- a little spread so several players arriving together do not stack
			local jx, jz = (math.random() - 0.5) * 4, (math.random() - 0.5) * 4
			local top = wp.Position.Y + wp.Size.Y / 2
			ok = Teleport.toStand(player, Vector3.new(wp.Position.X + jx, top + Teleport.STAND_HEIGHT, wp.Position.Z + jz), facing)
		else
			WorldLookup.warnOnce("nowp:" .. stageId, "no Waypoint for " .. stageId .. ", using the Config entry point")
			local e = StageZoneLogic.entryPoint(ZoneMap, stageId, nil)
			if not e then
				return false
			end
			ok = Teleport.toPoint(player, e.x, e.y, e.z, facing)
		end
	end
	if ok then
		StageZones.refresh(player)
	end
	return ok
end

local function handle(player: Player, stageId: string): any
	local data = DataBridge.get(player)
	if not data then
		return { ok = false, code = "Busy" }
	end
	local isHome = stageId == StageZoneLogic.HOME
	local _, root = Teleport.liveRoot(player)
	local code = TravelLogic.decide({
		known = isHome or Config.StageById[stageId] ~= nil,
		isHome = isHome,
		unlocked = DataBridge.isUnlocked(data, stageId),
		visited = type(data.stageVisited) == "table" and data.stageVisited[stageId] == true,
		alive = root ~= nil,
	})
	if code ~= "Ok" then
		return { ok = false, code = code }
	end
	local ready, left = Cooldown.try(cooldown, player.UserId, os.clock())
	if not ready then
		return { ok = false, code = "Busy", data = { retryIn = left } }
	end
	if not StageTravel.teleportToStage(player, stageId) then
		return { ok = false, code = "Busy" }
	end
	return { ok = true, code = "Ok", data = { stageId = stageId } }
end

function StageTravel.start()
	if started then
		return
	end
	started = true
	Net.onInvoke("TravelToStage", handle)
	Players.PlayerRemoving:Connect(function(player)
		Cooldown.forget(cooldown, player.UserId)
	end)
	-- A reveal cinematic (Epic and above) blocks travel for as long as it plays, so a player cannot
	-- be pulled away mid-reveal.
	Events.server:on(Events.Names.CreatureTamed, function(p: any)
		local r = Config.RarityById[p.result.rarity]
		if p.player and r and r.cinematicSeconds >= 2 then
			StageTravel.setBusy(p.player, r.cinematicSeconds + 0.5)
		end
	end)
end

return StageTravel
