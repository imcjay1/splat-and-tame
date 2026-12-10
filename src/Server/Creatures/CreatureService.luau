--!strict
-- Wild creature runtime: spawning, wander and flee, shot validation, taming, reserved spawns,
-- the Golden Flock and the pen display. Thin Roblox wiring: every decision that can be pure lives
-- in Zones, ShotMath, Steering, FlockClock, TameLogic and SpawnLogic (all Lune-tested).
--
-- Public API (Services.CreatureService): spawnReservedNear, getFlockState. start() is called once
-- by Creatures.server.luau.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Contracts = Shared:WaitForChild("Contracts")
local Net = require(Contracts:WaitForChild("Net")) :: any
local Events = require(Contracts:WaitForChild("Events")) :: any
local World = require(Contracts:WaitForChild("World")) :: any
local Config = require(Shared:WaitForChild("Config")) :: any
local Rolls = require(Shared:WaitForChild("Logic"):WaitForChild("Rolls")) :: any
local DataService = require(
	ServerScriptService:WaitForChild("Server"):WaitForChild("Data"):WaitForChild("DataService")
) :: any

local Zones = require(script.Parent.Zones)
local ShotMath = require(script.Parent.ShotMath)
local Steering = require(script.Parent.Steering)
local FlockClock = require(script.Parent.FlockClock)
local TameLogic = require(script.Parent.TameLogic)
local SpawnLogic = require(script.Parent.SpawnLogic)
local CreatureModels = require(script.Parent.CreatureModels)
local BlasterRig = require(script.Parent.BlasterRig)
local PenDisplay = require(script.Parent.PenDisplay)
local VoxelKitAdapter = require(script.Parent.VoxelKitAdapter)
local MotionLogic = require(script.Parent.MotionLogic)
local PathLogic = require(script.Parent.PathLogic)
local AutoTagLogic = require(script.Parent.AutoTagLogic)
local Placement = require(script.Parent.Placement)

local A = World.CreatureAttributes
local ECON = Config.Economy
local FLOCK = ECON.flock

-------------------------------------------------------------------------------- tuning
local UPDATE_BUCKETS = 3 -- each creature moves every 3rd frame (about 20 Hz at 60 fps)
local GROUND_RAY_EVERY = 0.35 -- seconds between ground checks per creature
local MAX_ORIGIN_OFFSET = 12 -- studs from the character root (contract)
local AIM_CONE_DEG = 6 -- contract
local RANGE_SLACK = 2 -- studs of latency tolerance
local COOLDOWN_TOLERANCE = 0.12 -- seconds of burst allowance
local TARGET_SPEED_SLACK = 0.25 -- seconds of creature movement added to the aim cone
local RESERVED_SPEED_MUL = 0.5 -- first-tame Common is slow
local LURE_LIFETIME = 120
local PITY_LIFETIME = 180
local MAINTAIN_EVERY = 2
local FLY_VERTICAL_SPEED = 3
local LURE_WEIGHTS = FLOCK.rarityWeights
local MAX_OUTLINES = 24 -- Roblox Highlight budget is about 31 per client; the paint tint uses a few
local FLOCK_SPEED = 16 -- studs per second along the sweep
local FLOCK_ALTITUDE = 12 -- studs above the highest reference ground
local FLOCK_HEIGHT_VAR = 8
local OUTLINE_MIN_RANK = 5 -- Legendary and above

local CreatureService = {}

-------------------------------------------------------------------------------- types
type IslandState = {
	id: string,
	order: number,
	cfg: any,
	zones: { Zones.Zone },
	available: { string }, -- rarities this island has, lowest first
	availableSet: { [string]: boolean },
	alive: number,
	nextSpawnAt: number,
	warned: boolean,
}

type Live = {
	uid: string,
	model: Model,
	root: BasePart,
	def: any,
	speciesRarity: string,
	islandId: string,
	island: IslandState?, -- set only for ordinary wild spawns (they count towards maxAlive)
	isFlock: boolean,
	reservedFor: number,
	source: string, -- "Tag" | "Flock" | "Lure" | "Pity" | "FirstTame"
	st: Steering.State,
	params: Steering.Params,
	zones: { Zones.Zone },
	paint: number,
	painters: { [number]: number },
	hitsNeeded: number,
	footOffset: number,
	centreOffset: number,
	radius: number,
	y: number,
	groundY: number,
	nextGroundAt: number,
	phase: number,
	lastT: number,
	expireAt: number?,
	tamed: boolean,
	available: { string },
	hoverHeight: number, -- extra lift for non-pack Hover creatures (pack models use lift instead)
	lift: number, -- constant lift of the pivot above the ground (pack RestHover x scale)
	pivotToRoot: CFrame, -- Root.CFrame = pivotCF * pivotToRoot (see Placement)
	fleeing: boolean, -- mirrors the Fleeing attribute
	motion: string?, -- last motion sent to the animation kit
	motionSpeed: number,
	outlined: boolean,
	path: { PathLogic.Point }?, -- flock flight path
	walker: PathLogic.Walker?,
	pathSpeed: number,
}

type Flight = { model: Model, root: BasePart, pivotToRoot: CFrame, rot: CFrame, p0: Vector3, p1: Vector3, p2: Vector3, t0: number, dur: number }

-------------------------------------------------------------------------------- state
local rng = Random.new()
local function rand(): number
	return rng:NextNumber()
end

local liveList: { Live } = {}
local liveByUid: { [string]: Live } = {}
local islands: { [string]: IslandState } = {}
local islandList: { IslandState } = {}
local shooters: { [Player]: { tat: number } } = {}
local flights: { Flight } = {}
local playerPos: { [number]: Steering.Threat } = {}
local threats: { Steering.Threat } = {}
local flock: FlockClock.State
local flockTamed: { [number]: number } = {}
local counter = 0
local outlineCount = 0
local started = false
local frame = 0
local lastMaintain = 0
local DEBUG_STATS = RunService:IsStudio() -- CreatureStepMs only exists in Studio
local stepMs = 0
local lastStatAt = 0

local jobShort = string.sub(game.JobId, 1, 4)
if jobShort == "" then
	jobShort = "test"
end

local creaturesFolder: Folder
local bubblesFolder: Folder
local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
groundParams.RespectCanCollide = true
local losParams = RaycastParams.new()
losParams.FilterType = Enum.RaycastFilterType.Exclude
losParams.RespectCanCollide = true

-------------------------------------------------------------------------------- helpers
local function serverNow(): number
	return Workspace:GetServerTimeNow()
end

local function getOrMakeFolder(name: string): Folder
	local f = Workspace:FindFirstChild(name)
	if not f then
		f = Instance.new("Folder")
		f.Name = name
		f.Parent = Workspace
	end
	return f :: Folder
end

local function nextUid(): string
	counter += 1
	return string.format("c_%s_%d", jobShort, counter)
end

local function rootOf(player: Player): BasePart?
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") then
		return hrp
	end
	return nil
end

local function isAlive(player: Player): boolean
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	return hum ~= nil and hum.Health > 0
end

local function refreshGroundFilter()
	local list = {}
	for _, name in { World.Folders.Islands, World.Folders.Plots } do
		local f = Workspace:FindFirstChild(name)
		if f then
			table.insert(list, f)
		end
	end
	groundParams.FilterDescendantsInstances = list
end

-- Ground height under (x, z), casting down from just above topY. Falls back to fallbackY.
local function groundAt(x: number, topY: number, z: number, fallbackY: number): number
	local r = Workspace:Raycast(Vector3.new(x, topY + 2, z), Vector3.new(0, -80, 0), groundParams)
	if r then
		return r.Position.Y
	end
	return fallbackY
end

local function zoneFromPart(part: BasePart): Zones.Zone
	local _, yaw = part.CFrame:ToEulerAnglesYXZ()
	return Zones.make(part.Position.X, part.Position.Y, part.Position.Z, part.Size.X, part.Size.Y, part.Size.Z, yaw)
end

local function getPlot(player: Player): Model?
	local idx = player:GetAttribute(World.PlayerAttributes.PlotIndex)
	local plots = Workspace:FindFirstChild(World.Folders.Plots)
	if type(idx) ~= "number" or not plots then
		return nil
	end
	local plot = plots:FindFirstChild("Plot" .. idx)
	if plot and plot:IsA("Model") then
		return plot
	end
	return nil
end

local function getPlotPart(player: Player, name: string): BasePart?
	local plot = getPlot(player)
	local part = plot and plot:FindFirstChild(name, true)
	if part and part:IsA("BasePart") then
		return part
	end
	return nil
end

local function paintColourOf(player: Player): number
	local c = player:GetAttribute(World.PlayerAttributes.PaintColour)
	if type(c) == "number" then
		return c
	end
	local idx = player:GetAttribute(World.PlayerAttributes.PlotIndex)
	local colours = ECON.paintColours
	return colours[((if type(idx) == "number" then idx else 1) - 1) % #colours + 1]
end

-------------------------------------------------------------------------------- islands
local function setupIslands()
	local byIsland: { [string]: { [string]: boolean } } = {}
	for _, c in Config.Creatures do
		if c.island then
			local set = byIsland[c.island] or {}
			set[c.rarity] = true
			byIsland[c.island] = set
		end
	end
	for _, cfg in Config.Islands do
		if cfg.maxAlive > 0 then
			local set = byIsland[cfg.id] or {}
			local available: { string } = {}
			for _, r in Config.Rarities do
				if set[r.id] then
					table.insert(available, r.id)
				end
			end
			local st: IslandState = {
				id = cfg.id,
				order = cfg.order,
				cfg = cfg,
				zones = {},
				available = available,
				availableSet = set,
				alive = 0,
				nextSpawnAt = 0,
				warned = false,
			}
			islands[cfg.id] = st
			table.insert(islandList, st)
		end
	end
	table.sort(islandList, function(a, b)
		return a.order < b.order
	end)
end

-- SpawnZone parts may stream in late, so zones are collected lazily and cached once found.
local function ensureZones(isl: IslandState): boolean
	if #isl.zones > 0 then
		return true
	end
	local root = Workspace:FindFirstChild(World.Folders.Islands)
	local model = root and root:FindFirstChild(isl.id)
	if not model then
		return false
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.Name == World.IslandParts.SpawnZone then
			table.insert(isl.zones, zoneFromPart(d))
		end
	end
	if #isl.zones == 0 and not isl.warned then
		isl.warned = true
		warn("CreatureService: island " .. isl.id .. " has no SpawnZone part")
	end
	return #isl.zones > 0
end

-------------------------------------------------------------------------------- spawning
type SpawnOpts = {
	def: any,
	islandId: string,
	island: IslandState?,
	zones: { Zones.Zone },
	available: { string },
	isFlock: boolean,
	reservedFor: number,
	source: string,
	speedMul: number,
	ring: boolean,
	lifetime: number?,
	startX: number?,
	startZ: number?,
	path: { PathLogic.Point }?,
	pathSpeed: number?,
}

local function addLive(live: Live)
	table.insert(liveList, live)
	liveByUid[live.uid] = live
end

local function removeLive(live: Live, destroyModel: boolean)
	if liveByUid[live.uid] ~= live then
		return
	end
	liveByUid[live.uid] = nil
	local i = table.find(liveList, live)
	if i then
		local last = #liveList
		liveList[i] = liveList[last]
		liveList[last] = nil
	end
	CollectionService:RemoveTag(live.model, World.Tags.LiveCreature)
	if live.outlined then
		live.outlined = false
		outlineCount -= 1
		if not destroyModel then
			VoxelKitAdapter.setOutline(live.model, false)
		end
	end
	if live.island then
		local isl = live.island
		isl.alive = math.max(0, isl.alive - 1)
		isl.nextSpawnAt = math.max(isl.nextSpawnAt, os.clock() + isl.cfg.respawnSeconds)
	end
	if destroyModel then
		live.model:Destroy()
	end
end

local function spawnCreature(o: SpawnOpts): Live?
	if #o.zones == 0 then
		return nil
	end
	local rarityDef = Config.RarityById[o.def.rarity]
	local modelScale = rarityDef.scale * VoxelKitAdapter.defaultScale(o.def.id)
	local model = CreatureModels.build(o.def, rarityDef, modelScale)
	if not model.PrimaryPart then
		model:Destroy()
		return nil
	end
	local prepared = CreatureModels.measure(model)
	local margin = prepared.radius + 0.5

	local x, zy, z = Zones.sample(o.zones, rand, margin)
	if o.startX and o.startZ then
		x, z = o.startX, o.startZ
	end
	local ground = Zones.floorY(o.zones[1])
	for _, zn in o.zones do
		if Zones.contains(zn, x, z, 0) then
			ground = groundAt(x, Zones.topY(zn), z, Zones.floorY(zn))
			break
		end
	end
	local movement = o.def.movement
	local packModel = VoxelKitAdapter.isPackModel(model)
	-- pack templates have their pivot on the ground and hover by RestHover x scale (stored at scale 1);
	-- other Hover creatures are lifted a fixed 3 studs with a bob
	local restHover = model:GetAttribute("RestHover")
	local lift = if packModel and type(restHover) == "number" then Placement.hoverLift(restHover, model:GetScale()) else 0
	local hoverHeight = if packModel then 0 else 3
	local y = Placement.pivotY(ground, prepared.footOffset, lift)
	if movement == "Hover" then
		y += hoverHeight
	elseif movement == "Fly" then
		y = zy
	end
	local walker: PathLogic.Walker? = nil
	if o.path then
		walker = PathLogic.newWalker(o.path, rand)
		x, y, z = PathLogic.advance(walker :: PathLogic.Walker, o.path, rand() * 40)
	end

	local uid = nextUid()
	model:SetAttribute(A.Uid, uid)
	model:SetAttribute(A.CreatureId, o.def.id)
	model:SetAttribute(A.Rarity, o.def.rarity)
	model:SetAttribute(A.Paint, 0)
	model:SetAttribute(A.PaintedBy, 0)
	model:SetAttribute(A.IslandId, o.islandId)
	model:SetAttribute(A.IsFlock, o.isFlock)
	model:SetAttribute(A.ReservedFor, o.reservedFor)
	model:SetAttribute(A.Fleeing, false)
	model:SetAttribute("AimHeight", prepared.centreOffset) -- aim point height above the pivot; the client uses the same number

	local yaw = rand() * math.pi * 2
	model:PivotTo(CFrame.new(x, y, z) * CFrame.Angles(0, yaw, 0))
	model.Parent = creaturesFolder
	CreatureModels.rig(model, prepared.root)
	if o.ring then
		-- island accent colour; the client pulses it (ReservedRing attribute)
		local island = Config.IslandById[o.islandId]
		local accent = if island and island.palette[2] then island.palette[2] else rarityDef.colour
		CreatureModels.addRing(model, prepared.root, prepared.footOffset, CreatureModels.colour3(accent), prepared.radius * 1.6 + 2.2)
	end

	local now = os.clock()
	local st = Steering.newState(x, y, z, yaw)
	st.wait = rand() * 2
	local live: Live = {
		uid = uid,
		model = model,
		root = prepared.root,
		def = o.def,
		speciesRarity = o.def.rarity,
		islandId = o.islandId,
		island = o.island,
		isFlock = o.isFlock,
		reservedFor = o.reservedFor,
		source = o.source,
		st = st,
		params = {
			walkSpeed = o.def.walkSpeed * o.speedMul,
			fleeSpeed = if o.reservedFor ~= 0 and o.source == "FirstTame" then 0 else o.def.fleeSpeed,
			fleeRadius = o.def.fleeRadius,
			margin = margin,
			turnRate = 5,
		},
		zones = o.zones,
		paint = 0,
		painters = {},
		hitsNeeded = rarityDef.hitsToTame * (if o.isFlock then FLOCK.hitsMultiplier else 1),
		footOffset = prepared.footOffset,
		centreOffset = prepared.centreOffset,
		radius = prepared.radius,
		y = y,
		groundY = ground,
		nextGroundAt = now + rand() * GROUND_RAY_EVERY,
		phase = rand() * 6.28,
		lastT = now,
		expireAt = if o.lifetime then now + o.lifetime else nil,
		tamed = false,
		available = o.available,
		hoverHeight = hoverHeight,
		lift = lift,
		pivotToRoot = prepared.pivotToRoot,
		fleeing = false,
		motion = nil,
		motionSpeed = 0,
		outlined = false,
		path = o.path,
		walker = walker,
		pathSpeed = o.pathSpeed or FLOCK_SPEED,
	}
	CollectionService:AddTag(model, World.Tags.LiveCreature)
	addLive(live)
	-- one-off spawn clip, and an outline for the creatures worth spotting (flock, Legendary and up)
	VoxelKitAdapter.play(model, "Spawn", false)
	if (o.isFlock or rarityDef.rank >= OUTLINE_MIN_RANK) and outlineCount < MAX_OUTLINES then
		live.outlined = true
		outlineCount += 1
		VoxelKitAdapter.setOutline(model, true)
	end
	if o.island then
		o.island.alive += 1
	end
	return live
end

local function spawnWild(isl: IslandState)
	local rarity = Rolls.pickSpawnRarity(Config.Rarities, isl.available, 1, rand)
	local id = Rolls.pickSpecies(Config.Creatures, isl.id, rarity, rand)
	local def = Config.CreatureById[id]
	if not def then
		return
	end
	spawnCreature({
		def = def, islandId = isl.id, island = isl, zones = isl.zones, available = isl.available,
		isFlock = false, reservedFor = 0, source = "Tag", speedMul = 1, ring = false,
	})
end

local function maintainIslands(now: number)
	for _, isl in islandList do
		if ensureZones(isl) then
			-- first pass fills the island at once; after that one spawn per respawn interval
			local guard = 0
			while isl.alive < isl.cfg.maxAlive and now >= isl.nextSpawnAt and guard < 64 do
				guard += 1
				local filling = isl.nextSpawnAt == 0
				spawnWild(isl)
				if not filling then
					isl.nextSpawnAt = now + isl.cfg.respawnSeconds
					break
				end
			end
			if isl.nextSpawnAt == 0 then
				isl.nextSpawnAt = now + isl.cfg.respawnSeconds
			end
		end
	end
end

-------------------------------------------------------------------------------- reserved spawns
local function hasReserved(userId: number, source: string): boolean
	for _, l in liveList do
		if l.reservedFor == userId and l.source == source and not l.tamed then
			return true
		end
	end
	return false
end

-- Island whose rarity set includes `rarity`, preferring ones the player has unlocked.
local function islandForRarity(player: Player, rarity: string): IslandState?
	local fallback: IslandState? = nil
	for _, isl in islandList do
		if isl.availableSet[rarity] then
			if DataService.isIslandUnlocked(player, isl.id) then
				return isl
			end
			fallback = fallback or isl
		end
	end
	return fallback
end

local function nearestUnlockedIsland(player: Player, x: number, z: number): string
	local best, bestD = "Meadow", math.huge
	for _, isl in islandList do
		if #isl.zones > 0 and DataService.isIslandUnlocked(player, isl.id) then
			local _, d = Zones.nearest(isl.zones, x, z)
			if d < bestD then
				best, bestD = isl.id, d
			end
		end
	end
	return best
end

function CreatureService.spawnReservedNear(player: Player, rarityWeights: { [string]: number }, source: string)
	if not started or not player.Parent then
		return
	end
	local root = rootOf(player)
	if not root then
		return
	end

	if source == "FirstTame" then
		local part = getPlotPart(player, World.PlotParts.StartSpawnZone)
		local isl = islands.Meadow
		local def = if isl then Config.CreatureById[Rolls.pickSpecies(Config.Creatures, "Meadow", "Common", rand)] else nil
		if not part or not def or not isl then
			return
		end
		-- near edge of the zone, 10 to 12 studs out and off the spawn line (side flips per player)
		local zone = zoneFromPart(part)
		local spawnPos = root.Position
		local side = (if player.UserId % 2 == 0 then 1 else -1) * (2 + rand())
		local sx, sz = Zones.firstTamePoint(zone, spawnPos.X, spawnPos.Z, 10, side)
		spawnCreature({
			def = def, islandId = "Meadow", island = nil, zones = { zone }, available = isl.available,
			isFlock = false, reservedFor = player.UserId, source = "FirstTame", speedMul = RESERVED_SPEED_MUL,
			ring = true, lifetime = nil, startX = sx, startZ = sz,
		})
		return
	end

	-- drop rarities no island has, then pick
	local allowed: { [string]: boolean } = {}
	for _, isl in islandList do
		for r in isl.availableSet do
			allowed[r] = true
		end
	end
	local rarity = SpawnLogic.weightedPick(SpawnLogic.filterWeights(rarityWeights, allowed), rand)
	if not rarity then
		return
	end
	local speciesIsland = islandForRarity(player, rarity)
	if not speciesIsland then
		return
	end
	local def = Config.CreatureById[Rolls.pickSpecies(Config.Creatures, speciesIsland.id, rarity, rand)]
	if not def then
		return
	end

	-- 18 to 28 studs from the player, on the ground, with its own small wander box there
	local angle = rand() * math.pi * 2
	local dist = 18 + rand() * 10
	local x, z = root.Position.X + math.cos(angle) * dist, root.Position.Z + math.sin(angle) * dist
	local ground = groundAt(x, root.Position.Y + 10, z, root.Position.Y - 3)
	local zone = Zones.make(x, ground + 4, z, 40, 8, 40, 0)
	local lifetime = if source == "Pity" then PITY_LIFETIME else LURE_LIFETIME
	spawnCreature({
		def = def, islandId = nearestUnlockedIsland(player, root.Position.X, root.Position.Z), island = nil,
		zones = { zone }, available = speciesIsland.available, isFlock = false, reservedFor = player.UserId,
		source = source, speedMul = 1, ring = true, lifetime = lifetime, startX = x, startZ = z,
	})
end

-------------------------------------------------------------------------------- taming
local SECRET_PALETTES: { [string]: { number } } = {
	StormLeviathan = { 0x3C4A5C, 0x3FE0D0, 0xFFE14D },
	AuroraRay = { 0x3FE0A0, 0x9B6BFF, 0x1B1B2F },
}

local function launchBubble(live: Live, player: Player)
	local rarityDef = Config.RarityById[live.speciesRarity]
	local penPart = getPlotPart(player, World.PlotParts.Pen)
	local pivotCF = live.root.CFrame * live.pivotToRoot:Inverse()
	local start = pivotCF.Position
	local target = if penPart then penPart.Position + Vector3.new(0, penPart.Size.Y * 0.5 + 4, 0) else start + Vector3.new(0, 60, 0)
	local mid = (start + target) * 0.5 + Vector3.new(0, 25, 0)
	local dur = 1.1 + (target - start).Magnitude / 220

	local bubble = Instance.new("Part")
	bubble.Name = "TameBubble"
	bubble.Shape = Enum.PartType.Ball
	bubble.Size = Vector3.one * (live.radius * 2 + 2.5)
	bubble.Material = Enum.Material.Glass
	bubble.Color = CreatureModels.colour3(rarityDef.colour)
	bubble.Transparency = 0.55
	bubble.CanCollide = false
	bubble.CanTouch = false
	bubble.CanQuery = false
	bubble.Massless = true
	bubble:SetAttribute("Colour", rarityDef.colour)
	bubble:SetAttribute("Rarity", live.speciesRarity)
	bubble.CFrame = pivotCF * CFrame.new(0, live.centreOffset, 0)
	bubble.Anchored = true
	bubble.Parent = live.model
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = live.root
	weld.Part1 = bubble
	weld.Parent = bubble
	bubble.Anchored = false

	live.model:SetAttribute(A.ReservedFor, nil :: any)
	live.model.Parent = bubblesFolder
	table.insert(flights, { model = live.model, root = live.root, pivotToRoot = live.pivotToRoot, rot = pivotCF.Rotation, p0 = start, p1 = mid, p2 = target, t0 = os.clock(), dur = dur })
	task.delay(dur + 0.15, function()
		if player.Parent then
			local data = DataService.get(player)
			if data then
				PenDisplay.sync(player, data.pen, getPlotPart(player, World.PlotParts.Pen))
			end
		end
	end)
end

local function stepFlights(now: number)
	local i = 1
	while i <= #flights do
		local f = flights[i]
		local a = (now - f.t0) / f.dur
		if a >= 1 or not f.model.Parent then
			f.model:Destroy()
			flights[i] = flights[#flights]
			flights[#flights] = nil
		else
			local e = a * a * (3 - 2 * a) -- smoothstep
			local pos = f.p0:Lerp(f.p1, e):Lerp(f.p1:Lerp(f.p2, e), e)
			-- flight positions are pivot positions; convert to the Root pose like every other placement
			f.root.CFrame = (CFrame.new(pos) * f.rot) * f.pivotToRoot
			i += 1
		end
	end
end

local forcedRare: { [number]: string } = {}

-- Studio only: the player's next tame becomes this Mythic or Secret creature (full reveal path).
function CreatureService.setForcedRare(userId: number, creatureId: string?)
	if not RunService:IsStudio() then
		return
	end
	forcedRare[userId] = creatureId
end

local warnedMissingTemplate: { [string]: boolean } = {}

-- Replaces the shot model with the rolled Mythic or Secret species at the same pivot, with a 0.3 s
-- scale-up from 0.6 and a Neon burst in the aura colour. Returns false (leaving the shot model) when
-- the template is missing or anything fails.
local function swapToRolled(live: Live, plan: TameLogic.Plan, rarityDef: any): boolean
	local def = Config.CreatureById[plan.creatureId]
	if not def then
		return false
	end
	local folder = ReplicatedStorage:FindFirstChild("CreatureModels")
	local template = folder and folder:FindFirstChild(def.modelKey)
	local choice = TameLogic.chooseRevealModel(plan.upgraded, plan.creatureId, live.def.id, template ~= nil and template:IsA("Model"))
	if choice ~= "Rolled" then
		if plan.upgraded and not warnedMissingTemplate[plan.creatureId] then
			warnedMissingTemplate[plan.creatureId] = true
			warn("CreatureService: no template for " .. plan.creatureId .. ", revealing the shot model instead")
		end
		return false
	end
	local ok, err = pcall(function()
		local old = live.model
		local pivotCF = live.root.CFrame * live.pivotToRoot:Inverse()
		local finalScale = rarityDef.scale * VoxelKitAdapter.defaultScale(def.id)
		local model = CreatureModels.build(def, rarityDef, finalScale)
		if not model.PrimaryPart then
			model:Destroy()
			error("template has no PrimaryPart")
		end
		local prepared = CreatureModels.measure(model)
		local restHover = model:GetAttribute("RestHover")
		local newLift = if VoxelKitAdapter.isPackModel(model) and type(restHover) == "number" then Placement.hoverLift(restHover, model:GetScale()) else 0
		local at = CFrame.new(pivotCF.Position + Vector3.new(0, newLift - live.lift, 0)) * pivotCF.Rotation
		model:SetAttribute(A.Uid, live.uid)
		model:SetAttribute(A.CreatureId, def.id)
		model:SetAttribute(A.Rarity, plan.rarity)
		model:SetAttribute(A.Paint, 0) -- no paint tint on a revealed rare; Revealed keeps it unaimable
		model:SetAttribute("Revealed", true)
		model:SetAttribute(A.PaintedBy, 0)
		model:SetAttribute(A.IslandId, live.islandId)
		model:SetAttribute(A.IsFlock, live.isFlock)
		model:SetAttribute(A.ReservedFor, 0)
		model:SetAttribute("AimHeight", prepared.centreOffset)
		model:PivotTo(at)
		-- start small, grow to full size over 0.3 s (ScaleTo keeps the pivot, so the feet stay put)
		local full = model:GetScale()
		pcall(function()
			model:ScaleTo(full * 0.6)
		end)
		model.Parent = creaturesFolder
		CreatureModels.rig(model, prepared.root)
		old:Destroy()
		live.model, live.root, live.pivotToRoot = model, prepared.root, prepared.pivotToRoot
		live.radius, live.centreOffset, live.def = prepared.radius, prepared.centreOffset, def
		live.speciesRarity, live.lift = plan.rarity, newLift
		task.spawn(function()
			local t0 = os.clock()
			while model.Parent do
				local a = math.min(1, (os.clock() - t0) / 0.3)
				pcall(function()
					model:ScaleTo(full * (0.6 + 0.4 * a))
				end)
				if a >= 1 then
					break
				end
				RunService.Heartbeat:Wait()
			end
		end)
		-- Neon burst in the aura colour
		local aura = model:GetAttribute("AuraColour")
		local burst = Instance.new("Part")
		burst.Name = "RevealBurst"
		burst.Shape = Enum.PartType.Ball
		burst.Material = Enum.Material.Neon
		burst.Color = if typeof(aura) == "Color3" then aura else CreatureModels.colour3(rarityDef.colour)
		burst.Size = Vector3.one * prepared.radius
		burst.Transparency = 0.2
		burst.Anchored = true
		burst.CanCollide = false
		burst.CanTouch = false
		burst.CanQuery = false
		burst.CFrame = at * CFrame.new(0, prepared.centreOffset, 0)
		burst.Parent = bubblesFolder
		TweenService:Create(burst, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.one * prepared.radius * 4, Transparency = 1,
		}):Play()
		task.delay(0.4, function()
			burst:Destroy()
		end)
		VoxelKitAdapter.setMotion(model, "idle", 0)
	end)
	if not ok then
		warn("CreatureService: reveal swap failed: " .. tostring(err))
		return false
	end
	return true
end

local function tame(player: Player, live: Live)
	live.tamed = true
	local data = DataService.get(player)
	if not data then
		live.tamed = false
		return
	end
	local luck = DataService.getLuck(player)
	local deps: TameLogic.Deps = {
		rarities = Config.Rarities,
		creatures = Config.Creatures,
		finishes = Config.Finishes,
		rollTameUpgrade = Rolls.rollTameUpgrade,
		pickRareSpecies = Rolls.pickRareSpecies,
		rollFinish = Rolls.rollFinish,
		oddsOneIn = Rolls.oddsOneIn,
	}
	local ok, planOrErr = pcall(TameLogic.resolve, deps, {
		speciesId = live.def.id,
		speciesRarity = live.speciesRarity,
		available = live.available,
		luck = luck,
		finishLuckMultiplier = if live.isFlock then FLOCK.finishLuckMultiplier else 1,
		rng = rand,
	})
	if not ok then
		warn("CreatureService: tame roll failed: " .. tostring(planOrErr))
		live.tamed = false
		live.paint = 0.9
		return
	end
	local plan = TameLogic.applyForced(planOrErr :: TameLogic.Plan, forcedRare[player.UserId], Config.Creatures, function(rarity: string): number
		return Rolls.oddsOneIn(Config.Rarities, rarity, live.available, luck)
	end)
	forcedRare[player.UserId] = nil
	local source = if live.isFlock then "Flock" elseif live.source == "FirstTame" then "Tag" else live.source
	local ok2, result = pcall(DataService.grantTame, player, {
		creatureId = plan.creatureId,
		rarity = plan.rarity,
		finish = plan.finish,
		islandId = live.islandId,
		source = source,
		oddsOneIn = plan.oddsOneIn,
		luck = luck,
	})
	if not ok2 or type(result) ~= "table" then
		warn("CreatureService: grantTame failed: " .. tostring(result))
		live.tamed = false
		live.paint = 0.9
		return
	end

	Net.fire("TameResult", player, result)
	local rarityDef = Config.RarityById[plan.rarity]
	if rarityDef.announce == "Server" then
		Net.fireAll("Announcement", Events.Announcements.RareTame, {
			userId = player.UserId,
			displayName = player.DisplayName,
			creatureId = plan.creatureId,
			rarity = plan.rarity,
			finish = plan.finish,
			oddsOneIn = plan.oddsOneIn,
		})
	end
	if plan.rarity == "Secret" then
		local islandsCfg = Config.IslandById.Storm
		Net.fireAll("Announcement", Events.Announcements.SkyTakeover, {
			userId = player.UserId,
			displayName = player.DisplayName,
			creatureId = plan.creatureId,
			palette = SECRET_PALETTES[plan.creatureId] or islandsCfg.palette,
			duration = rarityDef.cinematicSeconds + 1,
		})
	end
	if live.isFlock then
		flockTamed[player.UserId] = (flockTamed[player.UserId] or 0) + 1
		local bonus = math.floor((result.incomePerSecond or 0) * FLOCK.tameRewardIncomeSeconds)
		if bonus > 0 then
			DataService.addCoins(player, bonus, Events.CoinReason.Flock)
		end
	end

	removeLive(live, false)
	-- a short Celebrate clip, then the bubble; without the kit the bubble goes straight away
	if rarityDef.rank >= 6 then
		-- Mythic and Secret: the pack Spawn clip plays as the Reveal while the client cinematic runs
		-- (5 to 10 s); the client reads RevealAt to flash the eyes on the tier beat. The server-wide
		-- banner is the Announcement above and is not repeated here.
		local window = MotionLogic.revealWindow(rarityDef.cinematicSeconds)
		swapToRolled(live, plan, rarityDef)
		live.model:SetAttribute("RevealSeconds", window)
		live.model:SetAttribute("Revealed", true)
		live.model:SetAttribute(A.Paint, 0)
		live.model:SetAttribute("RevealAt", serverNow())
		-- tagged so every client's FX (aura, trails, accents) tracks the new model; Paint 1 keeps it unaimable
		CollectionService:AddTag(live.model, World.Tags.LiveCreature)
		VoxelKitAdapter.play(live.model, "Spawn", false)
		task.delay(window, launchBubble, live, player)
		return
	end
	local celebrate = VoxelKitAdapter.play(live.model, "Celebrate", false)
	if celebrate > 0 then
		task.delay(math.min(celebrate, 1.0), launchBubble, live, player)
	else
		launchBubble(live, player)
	end
end

-------------------------------------------------------------------------------- shots
local function aimPoint(live: Live): Vector3
	local p = (live.root.CFrame * live.pivotToRoot:Inverse()).Position
	return Vector3.new(p.X, p.Y + live.centreOffset, p.Z)
end

local function buildLosFilter()
	local ex: { Instance } = { creaturesFolder, bubblesFolder }
	local pens = Workspace:FindFirstChild(World.Folders.PenCreatures)
	if pens then
		table.insert(ex, pens)
	end
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(ex, p.Character)
		end
	end
	losParams.FilterDescendantsInstances = ex
end

-- True if scenery sits between the muzzle and the target (characters and creatures never block).
local function blocked(origin: Vector3, target: Vector3): boolean
	local d = target - origin
	local m = d.Magnitude
	if m < 1 then
		return false
	end
	return Workspace:Raycast(origin, d.Unit * (m - 0.5), losParams) ~= nil
end

local function missPoint(origin: Vector3, dir: Vector3, range: number): Vector3
	local r = Workspace:Raycast(origin, dir * range, losParams)
	return if r then r.Position else origin + dir * range
end

local function onFireShot(player: Player, origin: Vector3, direction: Vector3, targetUid: string?, _clientTime: number)
	if not isAlive(player) then
		return
	end
	local root = rootOf(player)
	local data = DataService.get(player)
	if not root or not data then
		return
	end
	if direction.Magnitude < 1e-3 then
		return
	end
	local dir = direction.Unit

	local state = shooters[player]
	if not state then
		state = { tat = 0 }
		shooters[player] = state
	end
	local interval = ShotMath.intervalFor(DataService.getUpgradeValue(player, "FireRate"))
	local okCd, tat = ShotMath.cooldownStep(state.tat, os.clock(), interval, COOLDOWN_TOLERANCE)
	if not okCd then
		return
	end
	state.tat = tat

	buildLosFilter()
	local range = DataService.getUpgradeValue(player, "BlasterRange")
	local colour = paintColourOf(player)
	local live: Live? = if targetUid then liveByUid[targetUid] else nil

	local function miss()
		DataService.recordShot(player, false)
		Events.server:emit(Events.Names.ShotFired, { player = player, hit = false, targetUid = targetUid })
		local to = missPoint(origin, dir, range)
		Net.fireAllExcept("ShotFx", player, player.UserId, origin, to, colour, false)
	end

	if not live or live.tamed then
		-- no claimed target, or it has just been tamed by someone else: a plain miss
		if (origin - root.Position).Magnitude <= MAX_ORIGIN_OFFSET then
			miss()
		end
		return
	end

	local target = aimPoint(live)
	local speed = if live.path then live.pathSpeed else live.params.walkSpeed
	local reason = ShotMath.validate({
		ox = origin.X, oy = origin.Y, oz = origin.Z,
		rx = root.Position.X, ry = root.Position.Y, rz = root.Position.Z,
		dx = dir.X, dy = dir.Y, dz = dir.Z,
		tx = target.X, ty = target.Y, tz = target.Z,
		radius = live.radius + speed * TARGET_SPEED_SLACK,
		range = range,
		coneDeg = AIM_CONE_DEG,
		maxOriginOffset = MAX_ORIGIN_OFFSET,
		rangeSlack = RANGE_SLACK,
	})
	if reason == "OriginTooFar" or reason == "BadDirection" then
		return -- cannot be an honest shot, record nothing
	end
	if reason ~= nil then
		miss()
		return
	end
	if live.reservedFor ~= 0 and live.reservedFor ~= player.UserId then
		miss()
		return
	end
	if not DataService.isIslandUnlocked(player, live.islandId) then
		miss()
		return
	end
	if blocked(origin, target) then
		miss()
		return
	end

	-- a valid hit
	DataService.recordShot(player, true)
	Events.server:emit(Events.Names.ShotFired, { player = player, hit = true, targetUid = live.uid })
	Net.fireAllExcept("ShotFx", player, player.UserId, origin, target, colour, true)

	local perHit = ShotMath.paintPerHit(DataService.getUpgradeValue(player, "PaintStrength"), live.hitsNeeded, 1)
	local first = next(live.painters) == nil
	live.painters[player.UserId] = (live.painters[player.UserId] or 0) + perHit
	local paint, done = ShotMath.applyPaint(live.paint, perHit)
	live.paint = paint
	live.model:SetAttribute(A.Paint, paint)
	live.model:SetAttribute(A.PaintedBy, ShotMath.topPainter(live.painters))
	if first then
		Events.server:emit(Events.Names.CreaturePainted, { player = player, uid = live.uid, paint = paint })
	end
	if done then
		tame(player, live) -- the player who lands the finishing hit gets the tame
	end
end

-------------------------------------------------------------------------------- movement loop
-- Models are placed by their pivot (feet on pack templates), never by writing the Root at the ground
-- point; this writes the Root pose that puts the pivot at pivotCF (same result as Model:PivotTo).
local function place(c: Live, pivotCF: CFrame)
	c.root.CFrame = pivotCF * c.pivotToRoot
end

local function updateMotion(c: Live, speed: number)
	local motion = MotionLogic.motionFor(speed, c.params.walkSpeed)
	if MotionLogic.needsUpdate(c.motion, c.motionSpeed, motion, speed) then
		c.motion, c.motionSpeed = motion, speed
		VoxelKitAdapter.setMotion(c.model, motion, speed)
	end
end

-- Golden Flock members follow their sweep instead of wandering.
local function updatePath(c: Live, dt: number)
	local path, walker = c.path :: { PathLogic.Point }, c.walker :: PathLogic.Walker
	local st = c.st
	local x, y, z, dx, dz = PathLogic.advance(walker, path, c.pathSpeed * dt)
	st.x, st.z = x, z
	c.y = y + math.sin(os.clock() * 2 + c.phase) * 0.4
	if dx ~= 0 or dz ~= 0 then
		st.yaw = Steering.angleLerp(st.yaw, math.atan2(-dx, -dz), 4 * dt)
	end
	place(c, CFrame.new(x, c.y, z) * CFrame.Angles(0, st.yaw, 0))
	updateMotion(c, c.pathSpeed)
end

local function updateCreature(c: Live, now: number)
	local dt = math.min(now - c.lastT, 0.5)
	c.lastT = now
	local st = c.st

	if c.path then
		updatePath(c, dt)
		return
	end

	-- painters near enough to matter become threats
	local n = 0
	if c.params.fleeRadius > 0 and c.params.fleeSpeed > 0 then
		for userId in c.painters do
			local p = playerPos[userId]
			if p then
				n += 1
				local t = threats[n]
				if not t then
					t = { x = 0, z = 0 }
					threats[n] = t
				end
				t.x, t.z = p.x, p.z
			end
		end
	end

	local px, pz = st.x, st.z
	local moved = Steering.step(st, dt, c.params, threats, n, c.zones, rand, Zones)
	if dt > 0 then
		local mx, mz = st.x - px, st.z - pz
		updateMotion(c, math.sqrt(mx * mx + mz * mz) / dt)
	end
	local fleeingNow = st.mode == "Flee"
	if fleeingNow ~= c.fleeing then
		c.fleeing = fleeingNow
		c.model:SetAttribute(A.Fleeing, fleeingNow) -- written only on change
	end

	local movement = c.def.movement
	local y = c.y
	if movement == "Fly" then
		local diff = st.ty - y
		local stepY = FLY_VERTICAL_SPEED * dt
		y += math.clamp(diff, -stepY, stepY)
		c.y = y
		y += math.sin(now * 1.3 + c.phase) * 0.5
		moved = true
	else
		if now >= c.nextGroundAt then
			c.nextGroundAt = now + GROUND_RAY_EVERY
			local zn = c.zones[1]
			c.groundY = groundAt(st.x, Zones.topY(zn), st.z, Zones.floorY(zn))
		end
		local target = Placement.pivotY(c.groundY, c.footOffset, c.lift)
		if movement == "Hover" and c.hoverHeight > 0 then
			target += c.hoverHeight + math.sin(now * 2 + c.phase) * 0.5
			moved = true
		end
		local newY = y + (target - y) * math.min(1, dt * 8)
		if math.abs(newY - y) > 0.005 then
			moved = true
		end
		y = newY
		c.y = y
	end

	if moved then
		place(c, CFrame.new(st.x, y, st.z) * CFrame.Angles(0, st.yaw, 0))
	end
end

local function onHeartbeat(_dt: number)
	frame += 1
	local now = os.clock()
	local stepStart = now

	for _, p in Players:GetPlayers() do
		local r = rootOf(p)
		if r then
			local entry = playerPos[p.UserId]
			if not entry then
				entry = { x = 0, z = 0 }
				playerPos[p.UserId] = entry
			end
			entry.x, entry.z = r.Position.X, r.Position.Z
		else
			playerPos[p.UserId] = nil
		end
	end

	local i = (frame % UPDATE_BUCKETS) + 1
	while i <= #liveList do
		local c = liveList[i]
		i += UPDATE_BUCKETS
		if not c.tamed then
			updateCreature(c, now)
		end
	end

	stepFlights(now)
	PenDisplay.step(frame)

	if DEBUG_STATS then
		-- rolling average of the whole per-frame creature cost, in ms, readable from Studio
		stepMs += ((os.clock() - stepStart) * 1000 - stepMs) * 0.02
		if now - lastStatAt >= 1 then
			lastStatAt = now
			Workspace:SetAttribute("CreatureStepMs", math.floor(stepMs * 1000 + 0.5) / 1000)
			Workspace:SetAttribute("CreatureLiveCount", #liveList)
		end
	end
end

-------------------------------------------------------------------------------- golden flock
local function broadcastFlock(to: Player?)
	if to then
		Net.fire("FlockState", to, flock.phase, flock.phaseEndsAt, flock.nextFlockAt)
	else
		Net.fireAll("FlockState", flock.phase, flock.phaseEndsAt, flock.nextFlockAt)
	end
end

-- Area the flock sweeps: the Meadow spawn zones plus every plot, so players near their pens and on
-- the hub all get a flyover. Returns minX, maxX, minZ, maxZ, referenceGroundY (nil without Meadow).
local function hubBounds(): (number?, number?, number?, number?, number?)
	local minX, maxX, minZ, maxZ, refY = math.huge, -math.huge, math.huge, -math.huge, -math.huge
	local function include(pos: Vector3, halfX: number, halfZ: number)
		minX, maxX = math.min(minX, pos.X - halfX), math.max(maxX, pos.X + halfX)
		minZ, maxZ = math.min(minZ, pos.Z - halfZ), math.max(maxZ, pos.Z + halfZ)
		refY = math.max(refY, pos.Y)
	end
	local meadow = islands.Meadow
	if not meadow or #meadow.zones == 0 then
		return nil, nil, nil, nil, nil
	end
	for _, z in meadow.zones do
		include(Vector3.new(z.cx, Zones.floorY(z), z.cz), z.hx, z.hz)
	end
	local plots = Workspace:FindFirstChild(World.Folders.Plots)
	if plots then
		for _, plot in plots:GetChildren() do
			if plot:IsA("Model") then
				include(plot:GetPivot().Position, 10, 10)
			end
		end
	end
	return minX - 10, maxX + 10, minZ - 10, maxZ + 10, refY
end

local function spawnFlock(): number
	-- islands at least one player can reach; a flock creature on a locked island stays untouchable for others
	local reachable: { IslandState } = {}
	for _, isl in islandList do
		if ensureZones(isl) then
			for _, p in Players:GetPlayers() do
				if DataService.isIslandUnlocked(p, isl.id) then
					table.insert(reachable, isl)
					break
				end
			end
		end
	end
	local count = SpawnLogic.flockCount(#Players:GetPlayers(), FLOCK.perPlayer, FLOCK.minCount, FLOCK.maxCount)
	local spawned = 0
	local hMinX, hMaxX, hMinZ, hMaxZ, hRefY = hubBounds()
	for _ = 1, count do
		local weights = table.clone(FLOCK.rarityWeights)
		local chosen: IslandState? = nil
		local rarity: string? = nil
		for _ = 1, 4 do
			rarity = SpawnLogic.weightedPick(weights, rand)
			if not rarity then
				break
			end
			local options: { IslandState } = {}
			for _, isl in reachable do
				if isl.availableSet[rarity] then
					table.insert(options, isl)
				end
			end
			if #options > 0 then
				chosen = options[rng:NextInteger(1, #options)]
				break
			end
			weights[rarity] = nil -- no reachable island has that rarity, so repick without it
		end
		if chosen and rarity then
			local def = Config.CreatureById[Rolls.pickSpecies(Config.Creatures, chosen.id, rarity, rand)]
			if def then
				-- they cross the Meadow hub and the plots, so every player can reach them: the lock check
				-- uses Meadow even when the species belongs to a higher island
				local path: { PathLogic.Point }? = nil
				if hMinX and hMaxX and hMinZ and hMaxZ and hRefY then
					path = PathLogic.sweep(hMinX, hMaxX, hMinZ, hMaxZ, hRefY + FLOCK_ALTITUDE, FLOCK_HEIGHT_VAR, 8, rand() * 6.28, rand() < 0.5)
				end
				local live = spawnCreature({
					def = def, islandId = if path then "Meadow" else chosen.id, island = nil, zones = chosen.zones,
					available = chosen.available, isFlock = true, reservedFor = 0, source = "Flock", speedMul = 1.2,
					ring = false, path = path, pathSpeed = FLOCK_SPEED * (0.85 + rand() * 0.3),
				})
				if live then
					spawned += 1
				end
			end
		end
	end
	return spawned
end

local function endFlock()
	local list = table.clone(liveList)
	for _, l in list do
		if l.isFlock and not l.tamed then
			removeLive(l, true)
		end
	end
end

local function tickFlock()
	local events = FlockClock.advance(flock, serverNow(), FLOCK)
	for _, ev in events do
		if ev == "Warning" then
			Events.server:emit(Events.Names.FlockWarning, { startsAt = flock.nextFlockAt })
			Net.fireAll("Announcement", Events.Announcements.FlockWarning, { startsAt = flock.nextFlockAt })
		elseif ev == "Started" then
			table.clear(flockTamed)
			local count = spawnFlock()
			Events.server:emit(Events.Names.FlockStarted, { endsAt = flock.phaseEndsAt, count = count })
			Net.fireAll("Announcement", Events.Announcements.FlockStarted, { endsAt = flock.phaseEndsAt })
		elseif ev == "Ended" then
			endFlock()
			Events.server:emit(Events.Names.FlockEnded, { tamedBy = table.clone(flockTamed) })
		end
	end
	if #events > 0 then
		broadcastFlock(nil)
	end
end

-- Studio only: warn now, flock arrives in `seconds`.
function CreatureService.devFlockIn(seconds: number)
	if not RunService:IsStudio() or not started then
		return
	end
	if flock.phase == "Active" then
		endFlock()
	end
	FlockClock.forceIn(flock, serverNow(), seconds)
	tickFlock()
	broadcastFlock(nil)
end

function CreatureService.getFlockState(): { phase: string, phaseEndsAt: number, nextFlockAt: number }
	return { phase = flock.phase, phaseEndsAt = flock.phaseEndsAt, nextFlockAt = flock.nextFlockAt }
end

-------------------------------------------------------------------------------- lure queue and AutoTag
local pendingLure: { [number]: boolean } = {}
local stillStates: { [Player]: AutoTagLogic.Still } = {}

-- Spawns a queued lure once the player has a character; the flag is cleared first so it can never
-- spawn twice.
local function flushLure(player: Player)
	if not pendingLure[player.UserId] then
		return
	end
	local char = player.Character
	if char and not rootOf(player) then
		char:WaitForChild("HumanoidRootPart", 5)
	end
	if not player.Parent or AutoTagLogic.lureAction(rootOf(player) ~= nil, true, false) ~= "spawn" then
		return
	end
	pendingLure[player.UserId] = nil
	CreatureService.spawnReservedNear(player, LURE_WEIGHTS, "Lure")
end

-- AutoTag pass: a player who has stood still for 1.5 s with the blaster equipped fires at the nearest
-- visible aimable creature through the normal shot path (same cooldown, range, line of sight).
local function autoTagLoop()
	while true do
		task.wait(0.1)
		local ok, err = pcall(function()
			local now = os.clock()
			for _, p in Players:GetPlayers() do
				local root = rootOf(p)
				local char = p.Character
				local hum = char and char:FindFirstChildOfClass("Humanoid")
				local has = false
				if root and hum and hum.Health > 0 and char and char:FindFirstChild("Blaster") then
					has = DataService.hasPass(p, "AutoTag")
				end
				if not has or not root or not hum then
					stillStates[p] = nil
				else
					local pos = root.Position
					local s = stillStates[p]
					if not s then
						s = AutoTagLogic.newStill(now, pos.X, pos.Y, pos.Z)
						stillStates[p] = s
					end
					local still = AutoTagLogic.step(s, now, pos.X, pos.Y, pos.Z, hum.MoveDirection.Magnitude > 0.01)
					local st = shooters[p]
					local ready = st == nil or now >= st.tat - COOLDOWN_TOLERANCE
					if still and ready then
						buildLosFilter()
						local origin = pos + Vector3.new(0, 1.5, 0)
						local range = DataService.getUpgradeValue(p, "BlasterRange")
						local cands: { AutoTagLogic.Candidate } = {}
						for _, l in liveList do
							local reserved = l.reservedFor
							if not l.tamed and l.model:GetAttribute("Revealed") ~= true and (reserved == 0 or reserved == p.UserId)
								and DataService.isIslandUnlocked(p, l.islandId) then
								table.insert(cands, { uid = l.uid, dist = (aimPoint(l) - origin).Magnitude })
							end
						end
						local uid = AutoTagLogic.pickTarget(cands, range, function(u: string): boolean
							local l = liveByUid[u]
							return l ~= nil and not blocked(origin, aimPoint(l))
						end, 6)
						local target = if uid then liveByUid[uid] else nil
						if target then
							onFireShot(p, origin, (aimPoint(target) - origin).Unit, target.uid, serverNow())
						end
					end
				end
			end
		end)
		if not ok then
			warn("CreatureService: AutoTag error: " .. tostring(err))
		end
	end
end

-------------------------------------------------------------------------------- players
-- Economy owns PlotIndex, PaintColour and RespawnLocation (set on load, before DataReady). This
-- module only reads them.
local function onPlayerAdded(player: Player)
	player.CharacterAdded:Connect(function()
		if pendingLure[player.UserId] then
			task.spawn(flushLure, player)
		end
	end)
	task.spawn(function()
		broadcastFlock(player)
		local data = DataService.waitForData(player)
		if not data then
			return
		end
		-- the first send can beat the client's listeners, so repeat it once things are loaded
		broadcastFlock(player)
		task.delay(6, function()
			if player.Parent then
				broadcastFlock(player)
			end
		end)
	end)
end

local function onPlayerRemoving(player: Player)
	pendingLure[player.UserId] = nil
	stillStates[player] = nil
	shooters[player] = nil
	playerPos[player.UserId] = nil
	PenDisplay.clear(player)
	local list = table.clone(liveList)
	for _, l in list do
		if l.reservedFor == player.UserId and not l.tamed then
			removeLive(l, true)
		end
	end
end

local function maintainPlayers(now: number)
	for _, p in Players:GetPlayers() do
		if pendingLure[p.UserId] then
			flushLure(p)
		end
	end
	local every = ECON.pity.legendaryEvery
	for _, p in Players:GetPlayers() do
		local data = DataService.get(p)
		if data and p:GetAttribute(World.PlayerAttributes.PlotIndex) ~= nil and rootOf(p) then
			if data.stats.tames == 0 and not hasReserved(p.UserId, "FirstTame") then
				CreatureService.spawnReservedNear(p, { Common = 1 }, "FirstTame")
			end
			if data.pity.sinceLegendary >= every and not hasReserved(p.UserId, "Pity") then
				CreatureService.spawnReservedNear(p, { Legendary = 1 }, "Pity")
			end
			PenDisplay.sync(p, data.pen, getPlotPart(p, World.PlotParts.Pen))
		end
	end
	-- expire reserved lures and pity spawns that were ignored
	local list = table.clone(liveList)
	for _, l in list do
		if l.expireAt and now >= l.expireAt and not l.tamed then
			removeLive(l, true)
		end
	end
end

-------------------------------------------------------------------------------- start
function CreatureService.start()
	if started then
		return
	end
	started = true
	creaturesFolder = getOrMakeFolder(World.Folders.Creatures)
	bubblesFolder = getOrMakeFolder("CreatureBubbles")
	getOrMakeFolder(World.Folders.PenCreatures)
	refreshGroundFilter()
	setupIslands()
	flock = FlockClock.new(serverNow(), FLOCK)

	BlasterRig.start()
	Net.onEvent("FireShot", onFireShot)
	Events.server:on(Events.Names.LureRequested, function(payload)
		local p = payload.player
		if AutoTagLogic.lureAction(rootOf(p) ~= nil, false, true) == "spawn" then
			CreatureService.spawnReservedNear(p, LURE_WEIGHTS, "Lure")
		else
			pendingLure[p.UserId] = true -- spawned once when their character is ready
		end
	end)
	task.spawn(autoTagLoop)

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, p in Players:GetPlayers() do
		onPlayerAdded(p)
	end

	RunService.Heartbeat:Connect(onHeartbeat)

	-- slow loops: islands and flock at 4 Hz, player upkeep every MAINTAIN_EVERY seconds.
	-- pcall each pass so one bad frame never kills the loop.
	task.spawn(function()
		while true do
			task.wait(0.25)
			local now = os.clock()
			local ok, err = pcall(function()
				maintainIslands(now)
				tickFlock()
				if now - lastMaintain >= MAINTAIN_EVERY then
					lastMaintain = now
					refreshGroundFilter()
					maintainPlayers(now)
				end
			end)
			if not ok then
				warn("CreatureService: maintenance error: " .. tostring(err))
			end
		end
	end)
end

return CreatureService
