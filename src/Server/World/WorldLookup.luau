--!strict
-- Finds the parts the gameplay systems act on, by tag and attribute, and copes when they are not
-- there. Geometry comes from BuildStages and lands after these systems, so every lookup can return
-- nil: callers fall back to Config-derived positions and a single warning is logged per missing thing.
-- Roblox runtime.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World"))
local Config = require(Shared:WaitForChild("Config")) :: any

local ZoneMap = require(script.Parent.ZoneMap)
local StageZoneLogic = require(script.Parent.StageZoneLogic)

local WorldLookup = {}

local warned: { [string]: boolean } = {}

function WorldLookup.warnOnce(key: string, message: string)
	if not warned[key] then
		warned[key] = true
		warn("World: " .. message)
	end
end

------------------------------------------------------------------------ tag index by StageId
type Index = { byStage: { [string]: { Instance } }, stageOf: { [Instance]: string } }
local indexes: { [string]: Index } = {}

local function getIndex(tag: string): Index
	local idx = indexes[tag]
	if idx then
		return idx
	end
	local index: Index = { byStage = {}, stageOf = {} }
	indexes[tag] = index

	local function add(inst: Instance)
		if index.stageOf[inst] then
			return
		end
		local id = inst:GetAttribute(World.StageAttributes.StageId)
		if type(id) ~= "string" then
			-- builders may set the attribute just after tagging
			inst:GetAttributeChangedSignal(World.StageAttributes.StageId):Once(function()
				if inst:HasTag(tag) then
					add(inst)
				end
			end)
			return
		end
		index.stageOf[inst] = id
		local list = index.byStage[id]
		if not list then
			list = {}
			index.byStage[id] = list
		end
		table.insert(list, inst)
	end

	for _, inst in CollectionService:GetTagged(tag) do
		add(inst)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(add)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(function(inst)
		local id = index.stageOf[inst]
		if id then
			index.stageOf[inst] = nil
			local list = index.byStage[id]
			if list then
				local i = table.find(list, inst)
				if i then
					table.remove(list, i)
				end
			end
		end
	end)
	return index
end

-- Everything with `tag` whose StageId attribute is `stageId`.
function WorldLookup.tagged(tag: string, stageId: string): { Instance }
	return getIndex(tag).byStage[stageId] or {}
end

local function stageModel(stageId: string): Instance?
	local stage = Config.StageById[stageId]
	if not stage then
		return nil
	end
	local islands = Workspace:FindFirstChild(World.Folders.Islands)
	local island = islands and islands:FindFirstChild(stage.island)
	local stages = island and island:FindFirstChild(World.Folders.Stages)
	return stages and stages:FindFirstChild(stageId)
end
WorldLookup.stageModel = stageModel

local function basePartOf(inst: Instance?): BasePart?
	if not inst then
		return nil
	end
	if inst:IsA("BasePart") then
		return inst
	end
	if inst:IsA("Model") then
		return inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart", true)
	end
	return nil
end

-- The stage's Waypoint pad (tagged, else found under the stage Model's Functional), or nil.
function WorldLookup.waypoint(stageId: string): BasePart?
	for _, inst in WorldLookup.tagged(World.Tags.Waypoint, stageId) do
		local p = basePartOf(inst)
		if p then
			return p
		end
	end
	local model = stageModel(stageId)
	local found = model and model:FindFirstChild(World.StageParts.Waypoint, true)
	return basePartOf(found)
end

-- World position of the stage's Gate (tagged StageGate), or nil.
function WorldLookup.gatePosition(stageId: string): Vector3?
	for _, inst in WorldLookup.tagged(World.Tags.StageGate, stageId) do
		if inst:IsA("Model") then
			return inst:GetPivot().Position
		end
		local p = basePartOf(inst)
		if p then
			return p.Position
		end
	end
	return nil
end

-- SpawnZone parts of a stage: parts tagged "SpawnZone" with the StageId attribute, plus parts
-- named SpawnZone under the stage Model (the layout puts them in Functional).
function WorldLookup.spawnZones(stageId: string): { BasePart }
	local out: { BasePart } = {}
	local seen: { [Instance]: boolean } = {}
	for _, inst in WorldLookup.tagged(World.StageParts.SpawnZone, stageId) do
		if inst:IsA("BasePart") and not seen[inst] then
			seen[inst] = true
			table.insert(out, inst)
		end
	end
	local model = stageModel(stageId)
	if model then
		for _, d in model:GetDescendants() do
			if d.Name == World.StageParts.SpawnZone and d:IsA("BasePart") and not seen[d] then
				seen[d] = true
				table.insert(out, d)
			end
		end
	end
	return out
end

------------------------------------------------------------------------ home
-- Standing point for "Home": the player's plot Spawn, else the hub centre.
function WorldLookup.homePoint(player: Player): (number, number, number)
	local idx = player:GetAttribute(World.PlayerAttributes.PlotIndex)
	local plots = Workspace:FindFirstChild(World.Folders.Plots)
	local plot = plots and plots:FindFirstChild("Plot" .. tostring(idx))
	local spawn = plot and plot:FindFirstChild(World.PlotParts.SpawnLocation)
	if spawn and spawn:IsA("BasePart") then
		return spawn.Position.X, spawn.Position.Y + spawn.Size.Y / 2, spawn.Position.Z
	end
	WorldLookup.warnOnce("plotspawn", "no plot Spawn found, sending Home to the hub centre")
	local h = StageZoneLogic.hubCentre(ZoneMap)
	return h.x, h.y, h.z
end

return WorldLookup
