--!strict
-- Runtime: the one place the client asks "which island and stage am I in" for lighting, music and the
-- particle ambience. Reads the CurrentStage player attribute and the camera, resolves through IslandResolve
-- (pure) and tells listeners when the place changes. Shared by the Ambient and UI entry scripts (one module
-- instance, so one answer).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local IslandResolve = require(script.Parent.IslandResolve)

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ConfigFolder = Shared:WaitForChild("Config")
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World")) :: any
local Islands = require(ConfigFolder:WaitForChild("Islands")) :: any
local Stages = require(ConfigFolder:WaitForChild("Stages")) :: any

local AmbientZone = {}

local POLL = 0.25

local islands: { IslandResolve.IslandInfo } = {}
for _, isl in Islands do
	table.insert(islands, { id = isl.id, lightingPreset = isl.lightingPreset, bounds = isl.bounds })
end
local stagesById: { [string]: IslandResolve.StageInfo } = {}
for _, st in Stages do
	stagesById[st.id] = { id = st.id, island = st.island, index = st.index, lighting = st.lighting }
end

local current: IslandResolve.Place = IslandResolve.resolve(nil, 0, 0, 0, islands, stagesById)
local listeners: { (IslandResolve.Place, IslandResolve.Place?) -> () } = {}
local started = false
local acc = 0
local override: string? = nil -- dev only: force a CurrentStage value without moving

local function sample(): IslandResolve.Place
	local player = Players.LocalPlayer
	local attr = override or (if player then player:GetAttribute(World.PlayerAttributes.CurrentStage) else nil)
	local cam = Workspace.CurrentCamera
	local p = if cam then cam.CFrame.Position else Vector3.zero
	return IslandResolve.resolve(attr, p.X, p.Y, p.Z, islands, stagesById)
end

local function refresh()
	local nextPlace = sample()
	if nextPlace.key == current.key then
		current = nextPlace
		return
	end
	local prev = current
	current = nextPlace
	for _, fn in listeners do
		task.spawn(fn, nextPlace, prev)
	end
end

function AmbientZone.start()
	if started then
		return
	end
	started = true
	current = sample()
	local player = Players.LocalPlayer
	if player then
		player:GetAttributeChangedSignal(World.PlayerAttributes.CurrentStage):Connect(refresh)
	end
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc >= POLL then
			acc = 0
			refresh()
		end
	end)
end

-- The place now (starts the poller on first use).
function AmbientZone.get(): IslandResolve.Place
	AmbientZone.start()
	return current
end

-- fn(place, previous) whenever the look-relevant place changes. Returns a disconnect function.
function AmbientZone.onChanged(fn: (IslandResolve.Place, IslandResolve.Place?) -> ()): () -> ()
	AmbientZone.start()
	table.insert(listeners, fn)
	return function()
		local i = table.find(listeners, fn)
		if i then
			table.remove(listeners, i)
		end
	end
end

-- Studio checks only: pretend CurrentStage is `stageId` (nil restores the real attribute).
function AmbientZone.devOverride(stageId: string?)
	if not RunService:IsStudio() then
		return
	end
	override = stageId
	refresh()
end

AmbientZone.islands = islands
AmbientZone.stagesById = stagesById

return AmbientZone
