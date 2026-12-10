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
}

type Flight = { model: Model, root: BasePart, p0: Vector3, p1: Vector3, p2: Vector3, t0: number, dur: number }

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
local started = false
local frame = 0
local lastMaintain = 0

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
	local model = CreatureModels.build(o.def, rarityDef, rarityDef.scale)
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
	local y = ground + prepared.footOffset
	if movement == "Hover" then
		y += 3
	elseif movement == "Fly" then
		y = zy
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

	local yaw = rand() * math.pi * 2
	model:PivotTo(CFrame.new(x, y, z) * CFrame.Angles(0, yaw, 0))
	model.Parent = creaturesFolder
	CreatureModels.rig(model, prepared.root)
	if o.ring then
		CreatureModels.addRing(prepared.root, prepared.footOffset, CreatureModels.colour3(rarityDef.colour), prepared.radius * 3 + 3)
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
	}
	CollectionService:AddTag(model, World.Tags.LiveCreature)
	addLive(live)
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
		spawnCreature({
			def = def, islandId = "Meadow", island = nil, zones = { zoneFromPart(part) }, available = isl.available,
			isFlock = false, reservedFor = player.UserId, source = "FirstTame", speedMul = RESERVED_SPEED_MUL,
			ring = true, lifetime = nil,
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
	local start = live.root.Position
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
	bubble.CFrame = live.root.CFrame * CFrame.new(0, live.centreOffset, 0)
	bubble.Anchored = true
	bubble.Parent = live.model
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = live.root
	weld.Part1 = bubble
	weld.Parent = bubble
	bubble.Anchored = false

	live.model:SetAttribute(A.ReservedFor, nil :: any)
	live.model.Parent = bubblesFolder
	table.insert(flights, { model = live.model, root = live.root, p0 = start, p1 = mid, p2 = target, t0 = os.clock(), dur = dur })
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
			f.root.CFrame = CFrame.new(pos) * f.root.CFrame.Rotation
			i += 1
		end
	end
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
	local plan = planOrErr :: TameLogic.Plan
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
	launchBubble(live, player)
end

-------------------------------------------------------------------------------- shots
local function aimPoint(live: Live): Vector3
	local p = live.root.Position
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
		Net.fireAllExcept("ShotFx", player, player.UserId, origin, to, colour)
	end

	if not live or live.tamed then
		-- no claimed target, or it has just been tamed by someone else: a plain miss
		if (origin - root.Position).Magnitude <= MAX_ORIGIN_OFFSET then
			miss()
		end
		return
	end

	local target = aimPoint(live)
	local speed = live.params.walkSpeed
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
	Net.fireAllExcept("ShotFx", player, player.UserId, origin, target, colour)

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
local function updateCreature(c: Live, now: number)
	local dt = math.min(now - c.lastT, 0.5)
	c.lastT = now
	local st = c.st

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

	local moved = Steering.step(st, dt, c.params, threats, n, c.zones, rand, Zones)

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
		local target = c.groundY + c.footOffset
		if movement == "Hover" then
			target += 3 + math.sin(now * 2 + c.phase) * 0.5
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
		c.root.CFrame = CFrame.new(st.x, y, st.z) * CFrame.Angles(0, st.yaw, 0)
	end
end

local function onHeartbeat(_dt: number)
	frame += 1
	local now = os.clock()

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
end

-------------------------------------------------------------------------------- golden flock
local function broadcastFlock(to: Player?)
	if to then
		Net.fire("FlockState", to, flock.phase, flock.phaseEndsAt, flock.nextFlockAt)
	else
		Net.fireAll("FlockState", flock.phase, flock.phaseEndsAt, flock.nextFlockAt)
	end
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
				local live = spawnCreature({
					def = def, islandId = chosen.id, island = nil, zones = chosen.zones, available = chosen.available,
					isFlock = true, reservedFor = 0, source = "Flock", speedMul = 1.2, ring = false,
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

function CreatureService.getFlockState(): { phase: string, phaseEndsAt: number, nextFlockAt: number }
	return { phase = flock.phase, phaseEndsAt = flock.phaseEndsAt, nextFlockAt = flock.nextFlockAt }
end

-------------------------------------------------------------------------------- players
-- Plot and paint colour are expected from the Economy/orchestrator side. If nothing has set them
-- shortly after the data loads, claim the lowest free plot so the game still runs.
local function ensurePlot(player: Player)
	local attr = World.PlayerAttributes
	local waited = 0
	while player.Parent and player:GetAttribute(attr.PlotIndex) == nil and waited < 3 do
		task.wait(0.25)
		waited += 0.25
	end
	if not player.Parent then
		return
	end
	if player:GetAttribute(attr.PlotIndex) == nil then
		local taken: { [number]: boolean } = {}
		for _, p in Players:GetPlayers() do
			local i = p:GetAttribute(attr.PlotIndex)
			if type(i) == "number" then
				taken[i] = true
			end
		end
		for i = 1, World.MaxPlayers do
			if not taken[i] then
				player:SetAttribute(attr.PlotIndex, i)
				break
			end
		end
	end
	if player:GetAttribute(attr.PaintColour) == nil then
		player:SetAttribute(attr.PaintColour, paintColourOf(player))
	end
	local spawn = getPlotPart(player, World.PlotParts.SpawnLocation)
	if spawn and spawn:IsA("SpawnLocation") and player.RespawnLocation == nil then
		player.RespawnLocation = spawn
		local root = rootOf(player)
		if root and (root.Position - spawn.Position).Magnitude > 150 then
			(player.Character :: Model):PivotTo(spawn.CFrame + Vector3.new(0, 4, 0))
		end
	end
end

local function onPlayerAdded(player: Player)
	task.spawn(function()
		broadcastFlock(player)
		local data = DataService.waitForData(player)
		if not data then
			return
		end
		ensurePlot(player)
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
		CreatureService.spawnReservedNear(payload.player, LURE_WEIGHTS, "Lure")
	end)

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
