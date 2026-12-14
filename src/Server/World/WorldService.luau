--!strict
-- ServerScriptService.Server.World.WorldService (Services.WorldService). The API other roles call;
-- the work lives in the modules next to it. Builds nothing: geometry comes from BuildStages.

local StageZones = require(script.Parent.StageZones)
local StageTravel = require(script.Parent.StageTravel)
local Chests = require(script.Parent.Chests)
local BouncePads = require(script.Parent.BouncePads)
local Glider = require(script.Parent.Glider)
local WalkSpeed = require(script.Parent.WalkSpeed)
local Movement = require(script.Parent.Movement)
local Summit = require(script.Parent.Summit)
local WorldLookup = require(script.Parent.WorldLookup)
local BoardService = require(script.Parent.BoardService)
local PlotDecor = require(script.Parent.PlotDecor)

local WorldService = {}

-- StageId the player is in; nil at the hub.
function WorldService.getCurrentStage(player: Player): string?
	return StageZones.getCurrent(player)
end

-- SpawnZone parts of a stage for Creatures. Empty until the layout is built.
function WorldService.getStageSpawnZones(stageId: string): { BasePart }
	return WorldLookup.spawnZones(stageId)
end

-- "Home" or an unlocked stage. Returns false if the stage is unknown or locked for the player, or
-- the character cannot be moved. Skips the TravelToStage cooldown and visited rule. Yields.
function WorldService.teleportToStage(player: Player, stageId: string): boolean
	return StageTravel.teleportToStage(player, stageId)
end

-- Extra (not in Services.lua): block TravelToStage for `seconds` while a cinematic or tame runs.
function WorldService.setBusy(player: Player, seconds: number)
	StageTravel.setBusy(player, seconds)
end

local function safeStart(name: string, f: () -> ())
	local ok, err = pcall(f)
	if not ok then
		warn("World: " .. name .. " failed to start: " .. tostring(err))
	end
end

function WorldService.start()
	safeStart("StageZones", StageZones.start)
	safeStart("StageTravel", StageTravel.start)
	safeStart("Chests", Chests.start)
	safeStart("BouncePads", BouncePads.start)
	safeStart("Glider", Glider.start)
	safeStart("Movement", Movement.start) -- SetSprint and the speed check; WalkSpeed reads it
	safeStart("WalkSpeed", WalkSpeed.start)
	safeStart("Summit", Summit.start)
	safeStart("Boards", BoardService.start)
	safeStart("PlotDecor", PlotDecor.start) -- pass 9: pen sign attributes and plot decoration tiers
end

return WorldService
