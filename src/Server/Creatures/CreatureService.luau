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
local Spawning = require(Shared:WaitForChild("Logic"):WaitForChild("Spawning")) :: any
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
local BlasterTierService = require(script.Parent.BlasterTierService)
local PenDisplay = require(script.Parent.PenDisplay)
local VoxelKitAdapter = require(script.Parent.VoxelKitAdapter)
local MotionLogic = require(script.Parent.MotionLogic)
local UpdateLod = require(script.Parent.UpdateLod)
local PathLogic = require(script.Parent.PathLogic)
-- big1: one local for both (this file is at Luau's 200-register limit)
local Big1 = { HeightRule = require(script.Parent.HeightRule), HitVolume = require(Shared:WaitForChild("Logic"):WaitForChild("HitVolume")) :: any,
	-- pass 11 QA2 (the main chunk is at the 200-local limit, so new requires ride on this table)
	HomeStart = require(Shared:WaitForChild("Logic"):WaitForChild("HomeStart")) :: any, homeStarters = (nil :: any) }
local AutoTagLogic = require(script.Parent.AutoTagLogic)
local Placement = require(script.Parent.Placement)
local StageRolls = require(script.Parent.StageRolls)
local ArtReady = require(script.Parent.ArtReady)
local AlphaLogic = require(script.Parent.AlphaLogic)
local StageHooks = require(script.Parent.StageHooks)
local StageActivity = require(script.Parent.StageActivity)
local CombatMath = require(script.Parent.CombatMath)
local EvasionLogic = require(script.Parent.EvasionLogic)
local CombatService = require(script.Parent.CombatService)
local CombatNet = require(script.Parent.CombatNet)
local AssistLogic = require(script.Parent.AssistLogic)
local Combat = require(Shared:WaitForChild("Config"):WaitForChild("Combat")) :: any

local A = World.CreatureAttributes
local ECON = Config.Economy
local FLOCK = ECON.flock
local ALPHA = ECON.alpha
local STAGE_CHECK_EVERY = 0.5 -- seconds between presence checks (stage activity is not frame-critical)
local LEGACY_ZONE_WARN_GRACE = 60 -- seconds before a legacy island with no SpawnZone is reported
local STAGE_ZONE_RETRY = 5 -- seconds between looks for a stage's SpawnZone parts until they exist
local WORLD_SERVICE_RETRY = 5 -- seconds between looks for WorldService until it exists

-------------------------------------------------------------------------------- tuning
local UPDATE_BUCKETS = 3 -- each creature moves every 3rd frame (about 20 Hz at 60 fps)
-- pass 9 perf: creatures no player is near move less often (Config.Perf.creatureLod, UpdateLod); nil = old behaviour
local CREATURE_LOD = Config.Perf and Config.Perf.creatureLod or nil
local GROUND_RAY_EVERY = 0.35 -- seconds between ground checks per creature
local MAX_ORIGIN_OFFSET = Combat.validation.maxOriginOffset -- studs from the character root (contract, 12)
local VALID = Combat.validation
local AIM_CONE_DEG = VALID.coneDeg -- contract (6)
local RANGE_SLACK = VALID.rangeSlack -- studs of latency tolerance
local COOLDOWN_TOLERANCE = VALID.cooldownTolerance -- seconds of burst allowance
local TARGET_SPEED_SLACK = VALID.speedSlackSeconds -- seconds of creature movement added to the aim cone
local HISTORY_CAP = math.max(2, math.ceil(VALID.maxRewindSeconds * VALID.historyHz) + 2)
local HISTORY_EVERY = 1 / VALID.historyHz
local EV = Combat.evasion
local HP = Combat.hp
local ASSIST: AssistLogic.Cfg = Combat.assist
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

-- One stage of the 80-stage world while per-stage spawning is on. Zones come from
-- WorldService.getStageSpawnZones and are cached once found.
type StageState = {
	id: string,
	order: number,
	cfg: any,
	zones: { Zones.Zone },
	zoneRetryAt: number,
	alive: number,
	nextSpawnAt: number,
	warnedEmpty: boolean,
	rolls: StageRolls.RollTable?, -- cached for the current art set; cleared when a model is added
	rollsKey: string,
}

type Live = {
	uid: string,
	model: Model,
	root: BasePart,
	def: any,
	speciesRarity: string,
	islandId: string,
	island: IslandState?, -- set only for ordinary legacy wild spawns (they count towards maxAlive)
	stage: StageState?, -- set only for ordinary per-stage wild spawns (they count towards the stage's maxAlive)
	stageId: string?, -- the StageId attribute: income scale and toughness come from this stage
	stageOrder: number?, -- Stage.order passed to grantTame
	homeStage: string?, -- stage whose presence keeps this creature alive (ambient, Alpha, stage flock)
	gateStageId: string?, -- stage the tagging player must have unlocked; nil = check the island instead
	alpha: boolean,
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
	hitOff: Vector3, -- big1: hit-volume centre in pivot space
	hitHalf: Vector3, -- big1: hit-volume half extents (bounds / 2 + margin)
	big: number, -- big1: 0 small .. 1 huge (knockback and dodges fade out with size)
	outStrikes: number, -- big1: consecutive checks above Big1.HeightRule.CAP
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
	-- combat (pass 4)
	maxHp: number, -- hits at damage 1 (same number as hitsNeeded; hitsNeeded kept for older readers)
	ev: EvasionLogic.State,
	evCfg: any, -- Combat.evasion.tiers[ev.tier]
	hist: { CombatMath.Sample }, -- aim-point history for lag compensation (os.clock times)
	nextHistAt: number,
	lastHitAt: number,
	evMode: string, -- mirrors the Evade attribute
	slowUntil: number, -- Flee Slow (stat tree): movement x slowFactor until then
	slowFactor: number,
	paintHold: number, -- Paint Hold of the last player to hit it (slower fade)
	contrib: AssistLogic.Ledger, -- Team Tame (pass 9): each player's fading paint, for assist credit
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
local stageStates: { [string]: StageState } = {}
local stageList: { StageState } = {}
local stageActivity = StageActivity.new()
local stageModeIslands: { [string]: boolean } = {} -- islands whose stages have SpawnZone parts (sticky)
local worldService: any = nil
local worldServiceRetryAt = 0
local lastStageCheck = -math.huge
local alphaStates: { [number]: { [string]: AlphaLogic.State } } = {} -- userId -> stageId -> state
local rarityRank: { [string]: number } = {}
local readyCreatures: { any } = Config.Creatures -- Config.Creatures minus species with no model yet
local readyIds: { [string]: boolean } = {}
local artKey = "" -- missing-art signature; roll tables rebuild when it changes
local loggedMissing: { [string]: boolean } = {}
local warnedNoArt = false
local artScanned = false
local alphaLost: (live: any) -> () = function() end -- set in the Alphas section (removeLive needs it first)
local counter = 0
local outlineCount = 0
local started = false
local startClock = os.clock()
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
	-- big1: the Hub too (the home flock and home-stage creatures stand over it; misses fell back to zone floors)
	for _, name in { World.Folders.Islands, World.Folders.Plots, World.Folders.Hub } do
		local f = Workspace:FindFirstChild(name)
		if f then
			table.insert(list, f)
		end
	end
	groundParams.FilterDescendantsInstances = list
end

-- Ground height under (x, z), casting down from just above topY. Falls back to fallbackY.
-- big1: floor only. Prop collision (tree tops, rocks, roofs: CollisionGroup WorldProp) is skipped by casting on
-- from just under it, so creatures no longer stand on canopies, and the cast is long enough for tall zones.
local function groundAt(x: number, topY: number, z: number, fallbackY: number): number
	local fromY = topY + 2
	local bottom = math.min(fallbackY, topY) - 120
	for _ = 1, 4 do
		local r = Workspace:Raycast(Vector3.new(x, fromY, z), Vector3.new(0, bottom - fromY, 0), groundParams)
		if not r then
			break
		end
		local inst = r.Instance
		if not (inst:IsA("BasePart") and inst.CollisionGroup == World.CollisionGroups.WorldProp) then
			return r.Position.Y
		end
		fromY = r.Position.Y - 0.05
		if fromY <= bottom then
			break
		end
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

-------------------------------------------------------------------------------- art readiness
-- A species with no model must never show as a grey box, so it does not spawn until its model exists
-- under ReplicatedStorage.CreatureModels. This is data driven: add the model and the next scan (at most
-- MAINTAIN_EVERY seconds) turns the species on, with no code or config change.

-- Rebuilds each legacy island's rarity list from the ready species.
local function refreshIslandAvailability()
	local byIsland: { [string]: { [string]: boolean } } = {}
	for _, c in readyCreatures do
		if c.island then
			local set = byIsland[c.island] or {}
			set[c.rarity] = true
			byIsland[c.island] = set
		end
	end
	for _, isl in islandList do
		local set = byIsland[isl.id] or {}
		local available: { string } = {}
		for _, r in Config.Rarities do
			if set[r.id] and r.spawnWeight ~= nil then
				table.insert(available, r.id)
			end
		end
		isl.availableSet = set
		isl.available = available
	end
end

local function scanArt()
	local folder = ReplicatedStorage:FindFirstChild("CreatureModels")
	local present: { [string]: boolean } = {}
	if folder then
		for _, child in folder:GetChildren() do
			if child:IsA("Model") then
				present[child.Name] = true
			end
		end
	end
	local ready, missing, unchecked = ArtReady.evaluate(Config.Creatures, present)
	if unchecked and not warnedNoArt then
		warnedNoArt = true
		warn("CreatureService: ReplicatedStorage.CreatureModels is missing or empty, so the pending-art filter is off (grey boxes allowed)")
	end
	for _, id in ArtReady.takeUnlogged(missing, loggedMissing) do
		local def = Config.CreatureById[id]
		warn(string.format("CreatureService: no model '%s' for %s, excluded from spawning until it exists", def.modelKey, id))
	end
	local key = ArtReady.signature(missing)
	if not artScanned or key ~= artKey then
		artScanned = true
		artKey = key
		readyIds = ready
		readyCreatures = ArtReady.filter(Config.Creatures, ready)
		for _, st in stageList do
			st.rolls = nil -- rebuilt on next use for the new art set
		end
		refreshIslandAvailability()
	end
end

-------------------------------------------------------------------------------- islands
local function setupIslands()
	for _, r in Config.Rarities do
		rarityRank[r.id] = r.rank
	end
	for _, cfg in Config.Islands do
		if cfg.maxAlive > 0 then
			local st: IslandState = {
				id = cfg.id,
				order = cfg.order,
				cfg = cfg,
				zones = {},
				available = {},
				availableSet = {},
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
	for _, stage in Config.Stages do
		local st: StageState = {
			id = stage.id, order = stage.order, cfg = stage, zones = {}, zoneRetryAt = 0,
			alive = 0, nextSpawnAt = 0, warnedEmpty = false, rolls = nil, rollsKey = "",
		}
		stageStates[stage.id] = st
		table.insert(stageList, st)
	end
	scanArt()
	refreshIslandAvailability()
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
	if model:FindFirstChild(World.Folders.Stages) then
		return false -- built by BuildStages: per-stage spawning owns this island, no legacy scan or warning
	end
	for _, d in model:GetDescendants() do
		-- stage SpawnZones live inside this island model too (Stages.<StageId>); they belong to per-stage
		-- spawning, so the legacy whole-island zone list must not swallow them
		if d:IsA("BasePart") and d.Name == World.IslandParts.SpawnZone
			and d:GetAttribute(World.StageAttributes.StageId) == nil and d:FindFirstAncestor(World.Folders.Stages) == nil then
			table.insert(isl.zones, zoneFromPart(d))
		end
	end
	-- An island with a Stages folder returned above (stage spawning owns it). The rest warn once, after a
	-- grace for late streaming.
	if not isl.warned and StageHooks.legacyZoneWarning(false, #isl.zones > 0, os.clock() - startClock, LEGACY_ZONE_WARN_GRACE) then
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
	stage: StageState?, -- ordinary per-stage spawn: counts towards that stage's maxAlive
	stageId: string?,
	stageOrder: number?,
	toughness: number?, -- stage toughness (1.05 ^ (order - 1)); nil = 1 (legacy)
	homeStage: string?,
	gateStageId: string?,
	alpha: boolean?,
	scaleMul: number?,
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
	if live.stage then
		local st = live.stage
		st.alive = math.max(0, st.alive - 1)
		st.nextSpawnAt = math.max(st.nextSpawnAt, os.clock() + st.cfg.respawnSeconds)
	end
	if live.alpha and not live.tamed then
		alphaLost(live) -- back to waiting with the respawn delay
	end
	if destroyModel then
		live.model:Destroy()
	end
end

local function spawnCreature(o: SpawnOpts): Live?
	if #o.zones == 0 then
		return nil
	end
	-- last line of defence for the pending-art rule: pickers already filter, this catches any path that
	-- does not. The first-tame starter is exempt so a bad scan can never block the very first tame.
	if o.source ~= "FirstTame" and not readyIds[o.def.id] then
		return nil
	end
	local rarityDef = Config.RarityById[o.def.rarity]
	local modelScale = rarityDef.scale * VoxelKitAdapter.defaultScale(o.def.id) * (o.scaleMul or 1)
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
		y = Big1.HeightRule.flyY(ground, zy) -- big1: a low, reachable band over the floor, not anywhere in the zone's height
	end
	local walker: PathLogic.Walker? = nil
	if o.path then
		walker = PathLogic.newWalker(o.path, rand)
		x, y, z = PathLogic.advance(walker :: PathLogic.Walker, o.path, rand() * 40)
	end

	-- combat health (Combat.hp): base hits x rarity and species multipliers x stage toughness, x3 for an
	-- Alpha, x0.5 for a flock member; the reserved first tame is a fixed, quick number
	local firstTame = o.reservedFor ~= 0 and o.source == "FirstTame"
	local hp = if firstTame
		then HP.firstTameHits
		else StageRolls.hitsNeeded(
			CombatMath.maxHp(rarityDef.hitsToTame, o.def.rarity, o.def.id, 1, 1, 1, HP),
			o.toughness or 1, o.alpha == true, o.isFlock,
			AlphaLogic.hitsMultiplier(ALPHA), FLOCK.hitsMultiplier
		)
	local tier = EvasionLogic.resolveTier(EV, o.def.rarity, o.islandId, o.def.id, o.alpha == true, o.isFlock, firstTame)
	local tierCfg = EV.tiers[tier] or EV.tiers[0]

	local uid = nextUid()
	model:SetAttribute(A.Uid, uid)
	model:SetAttribute("MaxHp", hp)
	model:SetAttribute("EvasionTier", tier)
	model:SetAttribute("Evade", "None")
	model:SetAttribute(A.CreatureId, o.def.id)
	model:SetAttribute(A.Rarity, o.def.rarity)
	model:SetAttribute(A.Paint, 0)
	model:SetAttribute(A.PaintedBy, 0)
	model:SetAttribute(A.IslandId, o.islandId)
	model:SetAttribute(A.IsFlock, o.isFlock)
	model:SetAttribute(A.ReservedFor, o.reservedFor)
	model:SetAttribute(A.Fleeing, false)
	model:SetAttribute("AimHeight", prepared.centreOffset) -- aim point height above the pivot; the client uses the same number
	local hhx, hhy, hhz = Big1.HitVolume.halfExtents(prepared.hitSize.X, prepared.hitSize.Y, prepared.hitSize.Z)
	model:SetAttribute(A.HitCentre, prepared.hitCentre) -- big1: client aim and the server shot check share this box
	model:SetAttribute(A.HitSize, Vector3.new(hhx * 2, hhy * 2, hhz * 2))
	if o.stageId then
		model:SetAttribute(A.StageId, o.stageId)
	end
	if o.alpha then
		model:SetAttribute(A.Alpha, true)
	end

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
		stage = o.stage,
		stageId = o.stageId,
		stageOrder = o.stageOrder,
		homeStage = o.homeStage,
		gateStageId = o.gateStageId,
		alpha = o.alpha == true,
		isFlock = o.isFlock,
		reservedFor = o.reservedFor,
		source = o.source,
		st = st,
		params = {
			walkSpeed = o.def.walkSpeed * o.speedMul,
			fleeSpeed = if firstTame then 0 else EvasionLogic.fleeSpeed(o.def.fleeSpeed, tierCfg),
			fleeRadius = o.def.fleeRadius,
			margin = margin,
			turnRate = 5,
		},
		zones = o.zones,
		paint = 0,
		painters = {},
		hitsNeeded = hp,
		footOffset = prepared.footOffset,
		centreOffset = prepared.centreOffset,
		radius = prepared.radius,
		hitOff = prepared.hitCentre,
		hitHalf = Vector3.new(hhx, hhy, hhz),
		big = CombatMath.bigness(Big1.HitVolume.radius(hhx, hhz)),
		outStrikes = 0,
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
		maxHp = hp,
		ev = EvasionLogic.newState(tier),
		evCfg = tierCfg,
		hist = {},
		nextHistAt = 0,
		lastHitAt = -math.huge,
		evMode = "None",
		slowUntil = -math.huge,
		slowFactor = 1,
		paintHold = 0,
		contrib = AssistLogic.new(),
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
	if o.stage then
		o.stage.alive += 1
	end
	return live
end

local function spawnWild(isl: IslandState)
	-- legacy island mode (no stage zones yet): capped at the island's first band, the safe side of the ceiling
	local first = Config.IslandFirstStage[isl.id]
	local capped: { string } = {}
	for _, r in isl.available do
		if first and Rolls.allowedAt(Config.Rarities, Config.RarityTables, first.island, first.index, r) then
			table.insert(capped, r)
		end
	end
	if #capped == 0 then
		return
	end
	local rarity = Rolls.pickSpawnRarity(Config.Rarities, capped, 1, rand)
	local id = Rolls.pickSpecies(readyCreatures, isl.id, rarity, rand)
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
		-- an island with per-stage geometry is spawned by maintainStages instead; one with no ready
		-- species yet (all art pending) has nothing to roll
		if not stageModeIslands[isl.id] and #isl.available > 0 and ensureZones(isl) then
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

-------------------------------------------------------------------------------- per-stage spawning
-- The 80-stage world spawns per stage instead of per island (world spec 3.4 and 4.1). Everything here is a
-- no-op until WorldService exists and reports SpawnZone parts for some stage, so today's place keeps
-- running the legacy island path (maintainIslands) unchanged.
local STAGE_FILL_PER_TICK = 4 -- a freshly active stage fills over a few ticks, not in one frame

local function lookupWorldService(now: number): any
	if worldService then
		return worldService
	end
	if now < worldServiceRetryAt then
		return nil
	end
	worldServiceRetryAt = now + WORLD_SERVICE_RETRY
	local server = ServerScriptService:FindFirstChild("Server")
	local folder = server and server:FindFirstChild("World")
	local mod = folder and folder:FindFirstChild("WorldService")
	if mod and mod:IsA("ModuleScript") then
		local ok, result = pcall(require, mod)
		if ok and type(result) == "table" then
			worldService = result
		end -- a failed require (a cycle while World loads, say) is retried on the next look
	end
	return worldService
end

-- The stage the player stands in, from the server attribute World keeps (nil at the hub).
local function currentStageOf(player: Player): string?
	local attr = player:GetAttribute(World.PlayerAttributes.CurrentStage)
	if type(attr) == "string" then
		if attr == "Home" or attr == "" then
			return nil
		end
		return attr
	end
	local ws = worldService
	if ws and type(ws.getCurrentStage) == "function" then
		local ok, id = pcall(ws.getCurrentStage, player)
		if ok and type(id) == "string" then
			return id
		end
	end
	return nil
end

-- Rarity ceilings (pass 4, Config.RarityTables): the band a player is in decides the best rarity any path may
-- give them. A player's band is their current stage, else their highest.
local function highestStageOf(p: Player): number
	local attr = p:GetAttribute(World.PlayerAttributes.HighestStage)
	if type(attr) == "number" then
		return attr
	end
	local data = DataService.get(p)
	return if data and type((data :: any).highestStage) == "number" then (data :: any).highestStage else 1
end

local function ceilingStageOf(p: Player): any
	local id = currentStageOf(p)
	local st = if id then Config.StageById[id] else nil
	return st or Config.Stages[math.clamp(highestStageOf(p), 1, #Config.Stages)]
end

local function allowedAtStage(stage: any): (string) -> boolean
	return function(rarity: string): boolean
		return stage ~= nil and Rolls.allowedAt(Config.Rarities, Config.RarityTables, stage.island, stage.index, rarity)
	end
end

local function loadStageZones(st: StageState, now: number)
	if #st.zones > 0 or now < st.zoneRetryAt then
		return
	end
	st.zoneRetryAt = now + STAGE_ZONE_RETRY
	local ws = worldService
	if not ws or type(ws.getStageSpawnZones) ~= "function" then
		return
	end
	local ok, parts = pcall(ws.getStageSpawnZones, st.id)
	if not ok or type(parts) ~= "table" then
		return
	end
	for _, part in parts do
		if typeof(part) == "Instance" and part:IsA("BasePart") then
			table.insert(st.zones, zoneFromPart(part))
		end
	end
end

local function rollsFor(st: StageState): StageRolls.RollTable
	local tbl = st.rolls
	if not tbl then
		tbl = StageRolls.build(st.cfg, Config.CreatureById, readyIds, rarityRank)
		st.rolls = tbl
	end
	return tbl :: StageRolls.RollTable
end

local function spawnStageWild(st: StageState): boolean
	local tbl = rollsFor(st)
	local id = StageRolls.pick(tbl, rand)
	local def = if id then Config.CreatureById[id] else nil
	if not def then
		if not st.warnedEmpty then
			st.warnedEmpty = true
			warn("CreatureService: stage " .. st.id .. " has no spawnable species yet (art pending?)")
		end
		return false
	end
	spawnCreature({
		def = def, islandId = st.cfg.island, island = nil, stage = st, stageId = st.id, stageOrder = st.order,
		toughness = st.cfg.toughness, homeStage = st.id, zones = st.zones, available = StageRolls.rarities(tbl),
		isFlock = false, reservedFor = 0, source = "Tag", speedMul = 1, ring = false,
	})
	return true
end

-- Keeps one active stage topped up: a fresh stage fills a few creatures per tick, then one spawn per
-- respawnSeconds while under maxAlive and under the server cap (minus the flock and Alpha reserve).
local function maintainStage(st: StageState, now: number, playersHere: number)
	-- Caps are tuned for one player; Spawning.forStage scales them with the players in or near the stage.
	local max, respawn = Spawning.forStage(st.cfg, playersHere, Config.Economy.spawn)
	local filling = st.nextSpawnAt == 0
	local limit = if filling then STAGE_FILL_PER_TICK else 1
	local spawned = 0
	while spawned < limit do
		local gate = if filling then 0 else st.nextSpawnAt
		if not StageActivity.canSpawnAmbient(st.alive, max, #liveList, World.MaxLiveCreatures, now, gate) then
			break
		end
		spawned += 1
		if not spawnStageWild(st) then
			st.nextSpawnAt = now + respawn -- nothing to roll: look again after the interval
			return
		end
	end
	if filling then
		if st.alive >= max or spawned == 0 then
			st.nextSpawnAt = now + respawn -- full, or capped out: leave the fill phase
		end
	elseif spawned > 0 then
		st.nextSpawnAt = now + respawn
	end
end

-- Removes everything that lives because a player is near the stage (ambient, Alpha, stage flock).
local function despawnStage(id: string)
	for _, l in table.clone(liveList) do
		if l.homeStage == id and not l.tamed then
			removeLive(l, true)
		end
	end
	local st = stageStates[id]
	if st then
		st.nextSpawnAt = 0 -- a fresh fill when a player comes back
	end
end

-- An island switches between the legacy whole-island spawner and per-stage spawning when its stages gain
-- (or lose) SpawnZone parts. The side being turned off is cleared once so nothing is double counted.
local function setIslandStageMode(islandId: string, on: boolean)
	stageModeIslands[islandId] = if on then true else nil
	if on then
		for _, l in table.clone(liveList) do
			if l.island and l.island.id == islandId then
				removeLive(l, true)
			end
		end
	else
		for _, st in stageList do
			if st.cfg.island == islandId then
				stageActivity.active[st.id] = nil
				despawnStage(st.id)
			end
		end
	end
end

-- Stages with a player in them or within NEAR_STUDS of one of their SpawnZones, plus how many players that is
-- per stage (a player counts once per stage): Spawning.forStage scales the stage's caps by it.
local function computePresent(): ({ [string]: boolean }, { [string]: number })
	local present: { [string]: boolean } = {}
	local perPlayer: { { string } } = {}
	for _, p in Players:GetPlayers() do
		local root = rootOf(p)
		if root then
			local mine: { string } = {}
			local here = currentStageOf(p)
			if here and stageStates[here] and stageModeIslands[stageStates[here].cfg.island] then
				present[here] = true
				table.insert(mine, here)
			end
			local pos = root.Position
			for _, st in stageList do
				if st.id ~= here and #st.zones > 0 and stageModeIslands[st.cfg.island] then
					local _, d = Zones.nearest(st.zones, pos.X, pos.Z)
					if d <= StageActivity.NEAR_STUDS then
						present[st.id] = true
						table.insert(mine, st.id)
					end
				end
			end
			table.insert(perPlayer, mine)
		end
	end
	return present, StageActivity.playersByStage(perPlayer)
end

-------------------------------------------------------------------------------- alphas
-- A bigger, tougher named creature reserved for one player (world spec 4.1): species from the stage's
-- firstEntry "Alpha" reward, scale and hit multiplier from Economy.alpha, 3x the hits, a ground ring, a
-- guaranteed tame (no Mythic or Secret upgrade) with source "Alpha". The nameplate and the Reveal
-- cinematic are client work: they key off the Alpha attribute and TameResult.source.
local function alphaRarities(st: StageState, def: any): { string }
	local list = StageRolls.rarities(rollsFor(st))
	if not table.find(list, def.rarity) then
		table.insert(list, def.rarity) -- odds banner needs the Alpha's own rarity in the list
	end
	return list
end

-- The stage's AlphaSpot (tag AlphaSpot, attribute StageId, Radius) as a roaming zone: the square inscribed in
-- the radius circle, so the Alpha spawns and wanders within Radius of the spot. nil without a spot.
local function alphaZonesFor(stageId: string): { Zones.Zone }?
	for _, inst in CollectionService:GetTagged(World.Tags.AlphaSpot) do
		if inst:IsA("BasePart") and inst:GetAttribute(World.StageAttributes.StageId) == stageId then
			local side = StageHooks.alphaBoxSide(StageHooks.alphaRadius(inst:GetAttribute("Radius")))
			local p = inst.Position
			return { Zones.make(p.X, p.Y, p.Z, side, 8, side, 0) }
		end
	end
	return nil
end

local warnedNoSpot: { [string]: boolean } = {}

local function spawnAlpha(player: Player, st: StageState, def: any, state: AlphaLogic.State)
	local zones = alphaZonesFor(st.id)
	if not zones then
		if not warnedNoSpot[st.id] then
			warnedNoSpot[st.id] = true
			warn("CreatureService: stage " .. st.id .. " has no AlphaSpot, its Alpha uses the stage SpawnZone")
		end
		zones = st.zones
	end
	local live = spawnCreature({
		def = def, islandId = st.cfg.island, island = nil, stage = nil, stageId = st.id, stageOrder = st.order,
		toughness = st.cfg.toughness, homeStage = st.id, gateStageId = st.id, alpha = true,
		scaleMul = AlphaLogic.scale(ALPHA), zones = zones :: { Zones.Zone }, available = alphaRarities(st, def),
		isFlock = false, reservedFor = player.UserId, source = "Alpha", speedMul = 0.7, ring = true,
	})
	if not live then
		return
	end
	AlphaLogic.onSpawned(state)
	Events.server:emit(Events.Names.AlphaSpawned, { player = player, stageId = st.id, uid = live.uid })
	Net.fire("Notify", player, "AlphaAppeared", { stageId = st.id, creatureId = def.id })
end

-- World emits StageEntered; the first entry to an Alpha stage queues the Alpha.
local function offerAlpha(player: Player, stageId: string, first: boolean)
	local st = stageStates[stageId]
	if not st or not AlphaLogic.speciesFor(st.cfg) then
		return
	end
	if not StageHooks.alphaOffered(first, DataService.isAlphaTamed(player, stageId)) then
		return
	end
	local byStage = alphaStates[player.UserId]
	if not byStage then
		byStage = {}
		alphaStates[player.UserId] = byStage
	end
	local state = byStage[stageId]
	if not state then
		state = AlphaLogic.new()
		byStage[stageId] = state
	end
	AlphaLogic.offer(state)
end

alphaLost = function(live: Live)
	local sid = live.stageId
	local byStage = alphaStates[live.reservedFor]
	local state = if sid and byStage then byStage[sid] else nil
	local st = if sid then stageStates[sid] else nil
	if state and st then
		AlphaLogic.onLost(state, os.clock(), AlphaLogic.respawnSeconds(ALPHA, st.cfg.respawnSeconds))
	end
end

local function alphaTamed(player: Player, live: Live)
	local sid = live.stageId
	local byStage = alphaStates[player.UserId]
	local state = if sid and byStage then byStage[sid] else nil
	if state then
		AlphaLogic.onTamed(state)
	end
	if sid then
		DataService.markAlphaTamed(player, sid) -- persisted, so a tamed Alpha is never offered again
	end
end

local function maintainAlphas(now: number)
	for _, p in Players:GetPlayers() do
		local byStage = alphaStates[p.UserId]
		if byStage and rootOf(p) then
			local here = currentStageOf(p)
			for stageId, state in byStage do
				local st = stageStates[stageId]
				if st and state.phase == "Waiting" and #st.zones > 0 then
					local speciesId = AlphaLogic.speciesFor(st.cfg)
					local def = if speciesId then Config.CreatureById[speciesId] else nil
					if def and AlphaLogic.shouldSpawn(state, now, here == stageId and stageActivity.active[stageId] == true, readyIds[def.id] == true) then
						spawnAlpha(p, st, def, state)
					end
				end
			end
		end
	end
end

-------------------------------------------------------------------------------- stage maintenance
local function maintainStages(now: number)
	if now - lastStageCheck < STAGE_CHECK_EVERY then
		return
	end
	lastStageCheck = now
	if not lookupWorldService(now) then
		return
	end
	local override = Workspace:GetAttribute("CreatureStageSpawning")
	local hasZones: { [string]: boolean } = {}
	for _, st in stageList do
		loadStageZones(st, now)
		if #st.zones > 0 then
			hasZones[st.cfg.island] = true
		end
	end
	for _, isl in islandList do
		local want = SpawnLogic.useStageSpawning(hasZones[isl.id] == true, override)
		if want ~= (stageModeIslands[isl.id] == true) then
			setIslandStageMode(isl.id, want)
		end
	end
	if next(stageModeIslands) == nil then
		return
	end
	local present, playerCounts = computePresent()
	local activated = StageActivity.update(stageActivity, present, now, StageActivity.GRACE_SECONDS)
	-- Deactivated stages only stop spawning here; their creatures go after DESPAWN_SECONDS (sweep below).
	local homes: { string } = {}
	local seenHome: { [string]: boolean } = {}
	for _, l in liveList do
		local h = l.homeStage
		if h and not seenHome[h] then
			seenHome[h] = true
			table.insert(homes, h)
		end
	end
	StageActivity.trackEmpty(stageActivity, present, homes, now)
	for _, l in table.clone(liveList) do
		if StageActivity.shouldDespawn(stageActivity, l.homeStage, l.reservedFor, l.alpha, l.tamed, now, StageActivity.DESPAWN_SECONDS) then
			removeLive(l, true)
		end
	end
	for _, id in activated do
		local st = stageStates[id]
		if st then
			st.nextSpawnAt = 0
		end
	end
	for id in stageActivity.active do
		local st = stageStates[id]
		if st and #st.zones > 0 then
			maintainStage(st, now, playerCounts[id] or 1)
		end
	end
	maintainAlphas(now)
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
		-- always the Meadow starter (PuffBun, the order-1 stage's first species), never a random Common:
		-- the 80-stage species list made the old per-island pick random
		local def = Config.CreatureById[StageRolls.starterSpecies(Config.Stages)]
		if not part or not def or not isl then
			return
		end
		local firstStage = Config.Stages[1]
		-- near edge of the zone, 10 to 12 studs out and off the spawn line (side flips per player)
		local zone = zoneFromPart(part)
		local spawnPos = root.Position
		local side = (if player.UserId % 2 == 0 then 1 else -1) * (5 + rand()) -- onb2: at 2 to 3 the player's own body hid it on a phone
		-- first10: the zone lies to one side of the way the player looks; start on that side of the straight line too
		local pad = getPlotPart(player, World.PlotParts.SpawnLocation)
		if pad then
			side = math.abs(side) * Zones.outward(zone, spawnPos.X, spawnPos.Z, pad.CFrame.LookVector.X, pad.CFrame.LookVector.Z) * 0.4
		end
		local sx, sz = Zones.firstTamePoint(zone, spawnPos.X, spawnPos.Z, 12, side, true)
		spawnCreature({
			def = def, islandId = "Meadow", island = nil, zones = { zone }, available = isl.available,
			isFlock = false, reservedFor = player.UserId, source = "FirstTame", speedMul = RESERVED_SPEED_MUL,
			ring = true, lifetime = nil, startX = sx, startZ = sz,
			stageId = firstStage.id, stageOrder = firstStage.order, toughness = firstStage.toughness,
		})
		return
	end

	-- pass 11 QA2 (Config.FirstSession.home): starters in the plot's start zone until the tutorial gate opens, so the
	-- TameFive step happens beside the spawn pad instead of across the bridge. A Meadow_01 Common each (variety),
	-- minStuds..maxStuds from the pad, on either side; they expire if left (the player has moved on).
	if source == "Starter" then
		local home = (Config.FirstSession :: any).home
		local part = getPlotPart(player, World.PlotParts.StartSpawnZone)
		local pad = getPlotPart(player, World.PlotParts.SpawnLocation)
		local isl = islands.Meadow
		local firstStage = Config.Stages[1]
		if not part or not pad or not isl or not home then
			return
		end
		local st = stageStates[firstStage.id]
		local tbl = if st then rollsFor(st) else nil
		local id = if tbl and not StageRolls.isEmpty(tbl) then StageRolls.pickOfRarity(tbl, "Common", rand) else nil
		local def = Config.CreatureById[id or StageRolls.starterSpecies(Config.Stages)]
		if not def then
			return
		end
		local zone = zoneFromPart(part)
		local k = 1
		for _, l in liveList do
			if l.reservedFor == player.UserId and l.source == "Starter" and not l.tamed then
				k += 1
			end
		end
		local dist = Big1.HomeStart.ringStuds(home, k, rand())
		local look = pad.CFrame.LookVector
		local side = (1 + rand() * 2) * Zones.outward(zone, pad.Position.X, pad.Position.Z, look.X, look.Z)
		local sx, sz = Zones.firstTamePoint(zone, pad.Position.X, pad.Position.Z, dist, side)
		spawnCreature({
			def = def, islandId = "Meadow", island = nil, zones = { zone }, available = isl.available,
			isFlock = false, reservedFor = player.UserId, source = "Starter", speedMul = RESERVED_SPEED_MUL,
			ring = true, lifetime = 240, startX = sx, startZ = sz,
			stageId = firstStage.id, stageOrder = firstStage.order, toughness = firstStage.toughness,
		})
		return
	end

	-- on a stage, a lure or pity spawn prefers that stage's own species (and its income scale and
	-- toughness); when the stage has none of the rolled rarity it falls back to the island pick below
	local stageId = currentStageOf(player)
	local stage = if stageId then stageStates[stageId] else nil
	if stage and not stageModeIslands[stage.cfg.island] then
		stage = nil
	end
	local stageTbl = if stage then rollsFor(stage) else nil
	-- the player's band ceiling: a lure or pity spawn never brings a rarity their band cannot give
	rarityWeights = SpawnLogic.capWeights(rarityWeights, allowedAtStage(ceilingStageOf(player)))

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
	local def: any = nil
	local available: { string } = {}
	if stage and stageTbl and not StageRolls.isEmpty(stageTbl) then
		local stageAllowed: { [string]: boolean } = {}
		for _, r in StageRolls.rarities(stageTbl) do
			stageAllowed[r] = true
		end
		local stageRarity = SpawnLogic.weightedPick(SpawnLogic.filterWeights(rarityWeights, stageAllowed), rand)
		local id = if stageRarity then StageRolls.pickOfRarity(stageTbl, stageRarity, rand) else nil
		if id then
			def, available = Config.CreatureById[id], StageRolls.rarities(stageTbl)
		end
	end
	if not def then
		local speciesIsland = islandForRarity(player, rarity)
		if not speciesIsland then
			return
		end
		def = Config.CreatureById[Rolls.pickSpecies(readyCreatures, speciesIsland.id, rarity, rand)]
		available = speciesIsland.available
	end
	if not def then
		return
	end

	-- 18 to 28 studs from the player, on the ground, with its own small wander box there
	local angle = rand() * math.pi * 2
	local dist = 18 + rand() * 10
	local fromX, fromY, fromZ = root.Position.X, root.Position.Y, root.Position.Z
	if not stageId then
		-- 22 Dec: nothing wild turns up among the plots. A lure or pity animal for a player at home waits on the first
		-- stage, at the end nearest them (just over the bridge).
		local first = stageStates[Config.Stages[1].id]
		if first and #first.zones > 0 then
			local zn = first.zones[(Zones.nearest(first.zones, fromX, fromZ))]
			fromX, fromZ = math.clamp(fromX, zn.cx - zn.hx, zn.cx + zn.hx), math.clamp(fromZ, zn.cz - zn.hz, zn.cz + zn.hz)
			fromY, dist = Zones.floorY(zn) + 3, 4 + rand() * 6
		end
	end
	local x, z = fromX + math.cos(angle) * dist, fromZ + math.sin(angle) * dist
	local ground = groundAt(x, fromY + 10, z, fromY - 3)
	local zone = Zones.make(x, ground + 4, z, 40, 8, 40, 0)
	local lifetime = if source == "Pity" then PITY_LIFETIME else LURE_LIFETIME
	spawnCreature({
		def = def, islandId = if stage then stage.cfg.island else nearestUnlockedIsland(player, root.Position.X, root.Position.Z), island = nil,
		zones = { zone }, available = available, isFlock = false, reservedFor = player.UserId,
		source = source, speedMul = 1, ring = true, lifetime = lifetime, startX = x, startZ = z,
		stageId = if stage then stage.id else nil, stageOrder = if stage then stage.order else nil,
		toughness = if stage then stage.cfg.toughness else nil, gateStageId = if stage then stage.id else nil,
	})
end

-------------------------------------------------------------------------------- taming
local SECRET_PALETTES: { [string]: { number } } = {
	StormLeviathan = { 0x3C4A5C, 0x3FE0D0, 0xFFE14D },
	AuroraRay = { 0x3FE0A0, 0x9B6BFF, 0x1B1B2F },
	DawnPhoenix = { 0xE8344E, 0xFF8A2E, 0xFFE469 },
	Huedra = { 0xFF3F8E, 0xFFC21F, 0x1FB4F5 },
	EclipseDrake = { 0x14161F, 0xFF5A3C, 0xFFC14A },
	Skyroot = { 0x5FBF5A, 0xFFE469, 0x8A5A34 },
	Glasswyrm = { 0x2BB8F0, 0xFF4F9A, 0xFFC42E },
	Zenithorn = { 0x1B2150, 0x7DF6FF, 0xFFE469 },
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
				PenDisplay.sync(player, data.pen, getPlotPart(player, World.PlotParts.Pen), DataService.getResting(player))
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
		live.hitOff = prepared.hitCentre -- big1: the revealed model's own volume (it is unaimable, but aimPoint uses it)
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

local function tameDeps(): TameLogic.Deps
	return {
		rarities = Config.Rarities,
		creatures = readyCreatures,
		finishes = Config.Finishes,
		rollTameUpgrade = Rolls.rollTameUpgrade,
		pickRareSpecies = Rolls.pickRareSpecies,
		rollFinish = Rolls.rollFinish,
		oddsOneIn = Rolls.oddsOneIn,
	}
end

local function tameSource(live: Live): string
	-- a home starter (pass 11 QA2) is an ordinary wild tame
	return if live.isFlock then "Flock" elseif live.source == "FirstTame" or live.source == "Starter" then "Tag" else live.source
end

-- Team Tame (pass 9, R7): every other player who did a real share of the paint (AssistLogic.qualify) gets the
-- species that was shot: their own finish roll at their own luck, and no Mythic or Secret upgrade roll (the
-- finisher keeps that). Alphas and reserved creatures never give assists. Each assist is a real tame (pen, Index,
-- quests, XP), with the source of the creature itself, so flock quests count it. Returns the granted helpers.
type Assist = { player: Player, result: { [string]: any }, share: number }
local assistReach: (Player, Live) -> boolean -- set in the shots section, once aimPoint and canTag exist
local function grantAssists(finisher: Player, live: Live): { Assist }
	local out: { Assist } = {}
	if not ASSIST.enabled or live.alpha or live.reservedFor ~= 0 or next(live.contrib) == nil then
		return out
	end
	local now = os.clock()
	local rank = (Config.RarityById[live.speciesRarity] or { rank = 1 }).rank
	local yes, no = AssistLogic.qualify(live.contrib, finisher.UserId, now, ASSIST, AssistLogic.cap(ASSIST, rank, live.isFlock), function(userId: number): boolean
		local p = Players:GetPlayerByUserId(userId)
		return p ~= nil and isAlive(p) and assistReach(p, live)
	end)
	local source = tameSource(live)
	for _, v in yes do
		local p = Players:GetPlayerByUserId(v.userId)
		if p and DataService.get(p) then
			local luck = DataService.getLuck(p)
			local okPlan, plan = pcall(TameLogic.resolve, tameDeps(), {
				speciesId = live.def.id,
				speciesRarity = live.speciesRarity,
				available = live.available,
				luck = luck,
				finishLuckMultiplier = if live.isFlock then FLOCK.finishLuckMultiplier else 1,
				rng = rand,
				noUpgrade = true,
			})
			if okPlan then
				local okGrant, result = pcall(DataService.grantTame, p, {
					creatureId = plan.creatureId,
					rarity = plan.rarity,
					finish = plan.finish,
					islandId = live.islandId,
					stageOrder = SpawnLogic.tameStageOrder(live.stageOrder, highestStageOf(p)),
					source = source,
					oddsOneIn = plan.oddsOneIn,
					luck = luck,
					assist = true, -- Economy skips the Mythic and Secret upgrade roll
				})
				if okGrant and type(result) == "table" then
					result.assist = true
					result.wildUid = live.uid
					table.insert(out, { player = p, result = result, share = v.share })
					if live.isFlock then
						flockTamed[p.UserId] = (flockTamed[p.UserId] or 0) + 1
						local bonus = math.floor((result.incomePerSecond or 0) * FLOCK.tameRewardIncomeSeconds * ASSIST.flockCoinScale)
						if bonus > 0 then
							DataService.addCoins(p, bonus, Events.CoinReason.Flock)
						end
					end
				else
					warn("CreatureService: assist grantTame failed: " .. tostring(result))
				end
			end
		end
	end
	local denied: { any } = {}
	for _, v in no do
		table.insert(denied, { userId = v.userId, share = v.share, reason = v.reason })
	end
	if #out > 0 or #denied > 0 then
		local helpers: { any } = {}
		for _, a in out do
			table.insert(helpers, { player = a.player, share = a.share, creatureId = a.result.creatureId, rarity = a.result.rarity })
		end
		Events.server:emit(Events.Names.TeamTame, {
			finisher = finisher, uid = live.uid, creatureId = live.def.id, rarity = live.speciesRarity,
			source = source, isFlock = live.isFlock, helpers = helpers, denied = denied,
		})
	end
	return out
end

-- Tell everyone on a team tame who they tamed it with: TameResult.teamUserIds (the others' UserIds) for the
-- reveal, and one Notify "TeamTame" toast with the others' display names (the UI joins them with its own words).
local function sendTeam(finisher: Player, finisherResult: { [string]: any }, assists: { Assist })
	local members: { { player: Player, result: { [string]: any } } } = { { player = finisher, result = finisherResult } }
	for _, a in assists do
		table.insert(members, { player = a.player, result = a.result })
	end
	for _, m in members do
		local ids: { number } = {}
		local names: { string } = {}
		for _, o in members do
			if o.player ~= m.player then
				table.insert(ids, o.player.UserId)
				table.insert(names, o.player.DisplayName)
			end
		end
		m.result.teamUserIds = ids
		if m.player ~= finisher then
			Net.fire("TameResult", m.player, m.result)
		end
		Net.fire("Notify", m.player, "TeamTame", {
			creatureId = m.result.creatureId, rarity = m.result.rarity, names = names, assist = m.player ~= finisher,
		})
	end
end

local function teamNames(assists: { Assist }): { { userId: number, displayName: string } }
	local out = {}
	for _, a in assists do
		table.insert(out, { userId = a.player.UserId, displayName = a.player.DisplayName })
	end
	return out
end

local function tame(player: Player, live: Live)
	live.tamed = true
	local data = DataService.get(player)
	if not data then
		live.tamed = false
		return
	end
	local luck = DataService.getLuck(player)
	local deps = tameDeps()
	local ok, planOrErr = pcall(TameLogic.resolve, deps, {
		speciesId = live.def.id,
		speciesRarity = live.speciesRarity,
		available = live.available,
		luck = luck,
		finishLuckMultiplier = if live.isFlock then FLOCK.finishLuckMultiplier else 1,
		rng = rand,
		-- pass 4: Economy (DataService.grantTame) makes the Mythic/Secret and Shiny/Gold rolls with the island
		-- band's odds and ceiling, so Creatures no longer rolls an upgrade of its own (that would double the odds)
		noUpgrade = true,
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
	local source = tameSource(live)
	local ok2, result = pcall(DataService.grantTame, player, {
		creatureId = plan.creatureId,
		rarity = plan.rarity,
		finish = plan.finish,
		islandId = live.islandId,
		-- Economy scales income and applies the band ceiling by this stage: never above the tamer's own
		-- highest stage (a hub flock member drawn for a veteran stays within a newcomer's band)
		stageOrder = SpawnLogic.tameStageOrder(live.stageOrder, highestStageOf(player)),
		-- where the creature stood, for the summit-only species; a flock is never "on" a stage
		tameStageId = if live.isFlock then nil else live.stageId,
		source = source,
		oddsOneIn = plan.oddsOneIn,
		luck = luck,
		firstEver = live.source == "FirstTame", -- pass 10: Economy may make the very first tame sparkle (Config.FirstSession)
	})
	if not ok2 or type(result) ~= "table" then
		warn("CreatureService: grantTame failed: " .. tostring(result))
		live.tamed = false
		live.paint = 0.9
		return
	end

	result.wildUid = live.uid -- live11: the pet has its own new uid; the client finds the creature it saw by this one
	local assists = grantAssists(player, live)
	if #assists > 0 then
		sendTeam(player, result, assists) -- before the finisher's TameResult, which then carries teamUserIds
	end
	Net.fire("TameResult", player, result)
	-- Everything below follows Economy's result (it may have rolled a Mythic or Secret, a Shiny or Gold, or
	-- clamped the creature to the band ceiling), never the spawn plan.
	local rolled: TameLogic.Plan = {
		creatureId = result.creatureId,
		rarity = result.rarity,
		finish = result.finish,
		oddsOneIn = if type(result.oddsOneIn) == "number" then result.oddsOneIn else plan.oddsOneIn,
		upgraded = result.creatureId ~= live.def.id,
	}
	local rarityDef = Config.RarityById[rolled.rarity] or Config.RarityById[live.speciesRarity]
	-- Economy sends the banner itself when its own roll upgraded the tame (result.bandUpgraded); Creatures sends
	-- it only for a creature that was already that rare when shot, so there is never a second banner
	if rarityDef.announce == "Server" and result.bandUpgraded ~= true then
		Net.fireAll("Announcement", Events.Announcements.RareTame, {
			userId = player.UserId,
			displayName = player.DisplayName,
			creatureId = rolled.creatureId,
			rarity = rolled.rarity,
			finish = rolled.finish,
			oddsOneIn = rolled.oddsOneIn,
			helpers = if #assists > 0 then teamNames(assists) else nil,
		})
		if rolled.rarity == "Secret" then
			Net.fireAll("Announcement", Events.Announcements.SkyTakeover, {
				userId = player.UserId,
				displayName = player.DisplayName,
				creatureId = rolled.creatureId,
				palette = SECRET_PALETTES[rolled.creatureId] or Config.IslandById.Storm.palette,
				duration = rarityDef.cinematicSeconds + 1,
			})
		end
	end
	if live.alpha then
		alphaTamed(player, live)
	end
	if live.isFlock then
		flockTamed[player.UserId] = (flockTamed[player.UserId] or 0) + 1
		local bonus = math.floor((result.incomePerSecond or 0) * FLOCK.tameRewardIncomeSeconds)
		if bonus > 0 then
			DataService.addCoins(player, bonus, Events.CoinReason.Flock)
		end
	end

	removeLive(live, false)
	-- dress the world model as what was actually granted: another species when Economy swapped it (falls back
	-- to the shot model if there is no template), and the Shiny/Gold finish for the client aura
	if rolled.upgraded and rarityDef.rank < 6 then
		swapToRolled(live, rolled, rarityDef)
	end
	live.speciesRarity = rolled.rarity
	live.model:SetAttribute("Finish", rolled.finish)
	live.model:SetAttribute(A.Rarity, rolled.rarity)
	-- a short Celebrate clip, then the bubble; without the kit the bubble goes straight away
	if rarityDef.rank >= 6 then
		-- Mythic and Secret: the pack Spawn clip plays as the Reveal while the client cinematic runs
		-- (5 to 10 s); the client reads RevealAt to flash the eyes on the tier beat. The server-wide
		-- banner is the Announcement above and is not repeated here.
		local window = MotionLogic.revealWindow(rarityDef.cinematicSeconds)
		swapToRolled(live, rolled, rarityDef)
		live.model:SetAttribute("Finish", rolled.finish)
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
-- big1: the hit-volume centre (pivot plus the bounds centre turned by yaw); clients aim at the same point.
local function aimPoint(live: Live): Vector3
	local pv = live.root.CFrame * live.pivotToRoot:Inverse()
	return pv:PointToWorldSpace(live.hitOff)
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

-- Blaster range (upgrade, Reach pet buff and any stat provider), computed on the server: the client's
-- own range figure is never trusted.
local function rangeFor(player: Player): number
	return CombatService.getStats(player).range
end

-- May this player tag this creature? A stage creature needs its stage unlocked (Economy's
-- getStageStatus, once it exists); everything else, and any failure of that call, uses the island check.
local function canTag(player: Player, live: Live, cache: { [string]: boolean }?): boolean
	local stageId = live.gateStageId
	local f = (DataService :: any).getStageStatus
	if stageId and type(f) == "function" then
		if cache and cache[stageId] ~= nil then
			return cache[stageId]
		end
		local ok, status = pcall(f, player, stageId)
		if ok and type(status) == "table" then
			local unlocked = status.unlocked == true
			if cache then
				cache[stageId] = unlocked -- AutoTag scans every creature: ask once per stage per scan
			end
			return unlocked
		end
	end
	return DataService.isIslandUnlocked(player, live.islandId)
end

-- Team Tame: a helper must still be near the creature and allowed to tag it when it is tamed.
assistReach = function(player: Player, live: Live): boolean
	local root = rootOf(player)
	return root ~= nil and (root.Position - aimPoint(live)).Magnitude <= ASSIST.rangeStuds and canTag(player, live)
end

-------------------------------------------------------------------------------- damage pipeline
local petNextAt: { [Player]: number } = {}
-- Team Tame activity (os.clock): the last hand-fired shot (FireShot remote, never Auto Tag) and the last time an
-- Auto Tag owner's character moved. An Auto Tag shot counts as active only within Combat.assist.activeSeconds of
-- moving, so a player idling with Auto Tag on never qualifies for assists.
local manualShotAt: { [number]: number } = {}
local movedAt: { [number]: number } = {}

-- Warn stage-mates on higher islands (Combat.evasion.flockAlertRadius): they turn wary and scatter.
local function flockAlert(live: Live, tx: number, tz: number)
	local radius = EV.flockAlertRadius[live.islandId] or 0
	if radius <= 0 or live.isFlock then
		return
	end
	local others: { { x: number, z: number } } = {}
	local refs: { Live } = {}
	for _, l in liveList do
		if l ~= live and not l.tamed and not l.path and l.stageId == live.stageId and l.ev.tier > 0 and not EvasionLogic.isWary(l.ev, os.clock()) then
			table.insert(others, { x = l.st.x, z = l.st.z })
			table.insert(refs, l)
		end
	end
	local d = EV.flockAlertDelay
	for _, i in EvasionLogic.flockPick(live.st.x, live.st.z, others, radius, EV.flockAlertMax) do
		local l = refs[i]
		task.delay(d[1] + (d[2] - d[1]) * rand(), function()
			if liveByUid[l.uid] == l and not l.tamed then
				EvasionLogic.alert(l.ev, l.evCfg, os.clock(), tx, tz, rand)
			end
		end)
	end
end

-- The one place paint lands on a wild creature (blaster, Auto Tag, pets). fromPos: where the attack came
-- from. Returns the paint drops shown, the new paint and whether this hit tamed it.
local function damageCreature(player: Player, live: Live, damage: number, crit: boolean, kind: string, fromPos: Vector3?, ts: CombatMath.TargetStats?): (number, number, boolean)
	local now = os.clock()
	if kind == "blaster" then
		-- pass 10: the first three tames take half the shots (Combat.hp.earlyTames)
		local pd = DataService.get(player)
		if pd then
			damage = CombatMath.earlyDamage(damage, pd.stats.tames, HP.earlyTames)
		end
	end
	if kind ~= "splash" then
		-- Tame Power (Rare and above) and Alpha Damage from the stat tree
		local rank = (Config.RarityById[live.speciesRarity] or { rank = 1 }).rank
		damage = CombatMath.targetDamage(damage, ts, rank, live.alpha, Combat.blaster.tamePowerMinRank)
	end
	if ts then
		live.paintHold = ts.paintHold
		if ts.fleeSlow > 0 then
			live.slowUntil = now + Combat.blaster.slowSeconds
			live.slowFactor = CombatMath.slowFactor(ts.fleeSlow)
		end
	end
	local paint, added, done = CombatMath.applyDamage(live.paint, damage, live.maxHp)
	local first = next(live.painters) == nil
	live.painters[player.UserId] = (live.painters[player.UserId] or 0) + added
	-- Team Tame: pets and splash add paint, but only a blaster hit by an active player is a hit (AssistLogic)
	local active = kind == "blaster" and AssistLogic.isActive(now, manualShotAt[player.UserId], movedAt[player.UserId], Combat.blaster.maxTravelSeconds, ASSIST)
	AssistLogic.add(live.contrib, player.UserId, added, now, active, ASSIST)
	live.paint = paint
	live.lastHitAt = now
	live.model:SetAttribute(A.Paint, paint)
	live.model:SetAttribute(A.PaintedBy, ShotMath.topPainter(live.painters))
	if first then
		Events.server:emit(Events.Names.CreaturePainted, { player = player, uid = live.uid, paint = paint })
	end
	if not done and not live.path then
		local fx, fz = live.st.x, live.st.z
		if fromPos then
			fx, fz = fromPos.X, fromPos.Z
		end
		local ax, az = live.st.x - fx, live.st.z - fz
		-- big1: a hit never shoves a big model about (a server CFrame change on every hit read as glitching)
		local knock = CombatMath.knockbackFor(if crit then EV.critKnockbackStuds else EV.knockbackStuds, live.big)
		if knock > 0 then
			EvasionLogic.knock(live.ev, now, ax, az, knock, EV.knockbackSeconds)
		end
		if kind ~= "pet" or Combat.pets.alertsCreature then
			local wasWary = EvasionLogic.isWary(live.ev, now)
			EvasionLogic.alert(live.ev, live.evCfg, now, fx, fz, rand)
			if not wasWary then
				flockAlert(live, fx, fz)
			end
		end
		EvasionLogic.onDamaged(live.ev, live.evCfg, now, paint, ax, az, math.max(live.params.walkSpeed, live.params.fleeSpeed))
	end
	local drops = CombatMath.drops(damage, HP.dropsPerHp)
	CombatService._emitDamaged({
		player = player, uid = live.uid, creatureId = live.def.id, rarity = live.speciesRarity,
		kind = kind, damage = damage, crit = crit, paint = paint, tamed = done,
	})
	if done then
		tame(player, live) -- the finishing hit tames; helpers with a real share get it too (grantAssists)
	end
	return drops, paint, done
end

-- Line of sight with tolerance: clear when any probe (aim point raised or lowered by a share of the
-- body radius) is clear, so a creature half behind a fence or a bump in the ground can still be hit.
local function losClear(origin: Vector3, target: Vector3, radius: number): boolean
	local probes: { boolean } = {}
	for _, k in VALID.losProbes do
		table.insert(probes, blocked(origin, target + Vector3.new(0, radius * k, 0)))
		if not probes[#probes] then
			return true
		end
	end
	return CombatMath.losClear(probes)
end

-- Splash (stat tree): a share of a blaster hit also paints up to splashMax other creatures near the hit.
local function splashFrom(player: Player, source: Live, at: Vector3, amount: number, ts: CombatMath.TargetStats)
	if amount <= 0 then
		return
	end
	local pts: { { x: number, y: number, z: number } } = {}
	local refs: { Live } = {}
	local r = Combat.blaster.splashRadius
	for _, l in liveList do
		if l ~= source and not l.tamed and l.model:GetAttribute("Revealed") ~= true
			and (l.reservedFor == 0 or l.reservedFor == player.UserId) then
			local p = aimPoint(l)
			if math.abs(p.X - at.X) <= r and math.abs(p.Z - at.Z) <= r then
				table.insert(pts, { x = p.X, y = p.Y, z = p.Z })
				table.insert(refs, l)
			end
		end
	end
	local gate: { [string]: boolean } = {}
	for _, i in CombatMath.splashTargets(at.X, at.Y, at.Z, pts, r, Combat.blaster.splashMax) do
		local l = refs[i]
		if liveByUid[l.uid] == l and not l.tamed and canTag(player, l, gate) then
			damageCreature(player, l, amount, false, "splash", at, ts)
		end
	end
end

local function onFireShot(player: Player, origin: Vector3, direction: Vector3, targetUid: string?, clientTime: number)
	if not isAlive(player) then
		return
	end
	local root = rootOf(player)
	local data = DataService.get(player)
	if not root or not data then
		return
	end
	if direction.Magnitude < 1e-3 or direction.Magnitude ~= direction.Magnitude then
		return
	end
	local dir = direction.Unit

	local state = shooters[player]
	if not state then
		state = { tat = 0 }
		shooters[player] = state
	end
	local stats = CombatService.getStats(player)
	local interval = ShotMath.intervalFor(stats.fireRate)
	local okCd, tat = ShotMath.cooldownStep(state.tat, os.clock(), interval, COOLDOWN_TOLERANCE)
	if not okCd then
		return
	end
	state.tat = tat

	buildLosFilter()
	local range = stats.range
	local colour = paintColourOf(player)
	local live: Live? = if targetUid then liveByUid[targetUid] else nil

	local function miss(result: string?)
		DataService.recordShot(player, false)
		Events.server:emit(Events.Names.ShotFired, { player = player, hit = false, targetUid = targetUid })
		local to = missPoint(origin, dir, range)
		Net.fireAllExcept("ShotFx", player, player.UserId, origin, to, colour, false)
		if result and targetUid then
			CombatNet.shotResult(player, targetUid, result, 0, if live then live.paint else 0, false)
		end
	end

	if not live or live.tamed then
		-- no claimed target, or it has just been tamed by someone else: a plain miss
		if (origin - root.Position).Magnitude <= MAX_ORIGIN_OFFSET then
			miss(if targetUid then "Miss" else nil)
		end
		return
	end
	local target = aimPoint(live)

	-- lag compensation: the creature now plus its recent positions back to the client's fire time
	local nowClock = os.clock()
	local claimed = nowClock - math.clamp(serverNow() - (if type(clientTime) == "number" then clientTime else serverNow()), 0, VALID.maxRewindSeconds)
	local cands = CombatMath.rewindCandidates(live.hist, nowClock, claimed, VALID.maxRewindSeconds, { t = nowClock, x = target.X, y = target.Y, z = target.Z })
	local speed = if live.path then live.pathSpeed else math.max(live.params.walkSpeed, live.params.fleeSpeed)
	local reason, idx = CombatMath.validateRewound({
		ox = origin.X, oy = origin.Y, oz = origin.Z,
		rx = root.Position.X, ry = root.Position.Y, rz = root.Position.Z,
		dx = dir.X, dy = dir.Y, dz = dir.Z,
		radius = live.radius + speed * TARGET_SPEED_SLACK,
		range = range,
		coneDeg = AIM_CONE_DEG,
		maxOriginOffset = MAX_ORIGIN_OFFSET,
		rangeSlack = RANGE_SLACK,
	}, cands)
	if reason == "OriginTooFar" or reason == "BadDirection" then
		return -- cannot be an honest shot, record nothing
	end
	if reason ~= nil then
		-- big1: the cone round one centre point was too tight for big bodies; a shot whose ray enters the hit
		-- volume (plus the same movement slack) at any rewound position, within range, is a hit
		idx = CombatMath.boxMatch(origin.X, origin.Y, origin.Z, dir.X, dir.Y, dir.Z, cands, live.st.yaw,
			live.hitHalf.X, live.hitHalf.Y, live.hitHalf.Z, speed * TARGET_SPEED_SLACK, range + RANGE_SLACK, Big1.HitVolume.rayEntry)
		if idx then
			reason = nil
		end
	end
	if reason ~= nil then
		miss("Miss")
		return
	end
	if live.reservedFor ~= 0 and live.reservedFor ~= player.UserId then
		miss("Miss")
		return
	end
	if not canTag(player, live) then
		miss("Miss")
		return
	end
	local matched = cands[idx or 1]
	local matchedPos = Vector3.new(matched.x, matched.y, matched.z)
	if not losClear(origin, target, live.radius) and not losClear(origin, matchedPos, live.radius) then
		miss("Miss")
		return
	end

	-- the glob flies: the hit lands after the same travel time the client draws, and a nimble creature
	-- may dash out of the way before then
	local dist = (target - origin).Magnitude
	local travel = CombatMath.travelTime(dist, Combat.blaster.projectileSpeed, Combat.blaster.maxTravelSeconds)
	local dodged = false
	if not live.path then
		local ts = stats.target
		dodged = EvasionLogic.onShotIncoming(live.ev, live.evCfg, nowClock, nowClock + travel, live.st.x, live.st.z, dir.X, dir.Z, rand,
			(if ts then CombatMath.dodgeFactor(ts.dodgeDown) else 1) * CombatMath.dodgeScaleFor(live.big))
		local wasWary = EvasionLogic.isWary(live.ev, nowClock)
		EvasionLogic.alert(live.ev, live.evCfg, nowClock, root.Position.X, root.Position.Z, rand)
		if not wasWary then
			flockAlert(live, root.Position.X, root.Position.Z)
		end
	end
	if dodged then
		live.model:SetAttribute("DodgeAt", serverNow())
		miss("Dodged")
		return
	end

	DataService.recordShot(player, true)
	Events.server:emit(Events.Names.ShotFired, { player = player, hit = true, targetUid = live.uid })
	Net.fireAllExcept("ShotFx", player, player.UserId, origin, target, colour, true)
	local damage, crit = CombatMath.rollDamage(stats, rand())
	local hitLive = live
	task.delay(travel, function()
		if liveByUid[hitLive.uid] ~= hitLive or hitLive.tamed or not player.Parent then
			CombatNet.shotResult(player, hitLive.uid, "Miss", 0, hitLive.paint, false)
			return
		end
		local hitAt = aimPoint(hitLive)
		local drops, paint, done = damageCreature(player, hitLive, damage, crit, "blaster", root.Position, stats.target)
		local ts = stats.target
		if ts and ts.splash > 0 then
			splashFrom(player, hitLive, hitAt, damage * ts.splash, ts)
		end
		CombatNet.shotResult(player, hitLive.uid, if done then "Tamed" elseif crit then "Crit" else "Hit", drops, paint, crit)
	end)
end

-- CombatService.applyDamage's implementation (see CombatService for the contract).
local function applyDamageImpl(player: Player, creature: any, amount: number, kind: string, opts: any): any
	local live: Live? = nil
	if typeof(creature) == "Instance" and creature:IsA("Model") then
		local uid = creature:GetAttribute(A.Uid)
		live = if type(uid) == "string" then liveByUid[uid] else nil
	elseif type(creature) == "string" then
		live = liveByUid[creature]
	end
	if not live or live.tamed or live.model:GetAttribute("Revealed") == true then
		return { ok = false, code = "NoCreature" }
	end
	if (live.reservedFor ~= 0 and live.reservedFor ~= player.UserId) or not canTag(player, live) then
		return { ok = false, code = "NotAllowed" }
	end
	local root = rootOf(player)
	local now = os.clock()
	local dmg = amount
	if kind == "pet" then
		if not root or (aimPoint(live) - root.Position).Magnitude > Combat.pets.range then
			return { ok = false, code = "TooFar" }
		end
		local okGate, nextAt = CombatMath.gate(petNextAt[player], now, Combat.pets.minIntervalPerOwner)
		if not okGate then
			return { ok = false, code = "RateLimited" }
		end
		petNextAt[player] = nextAt
		dmg = CombatMath.petDamage(amount, live.maxHp, Combat.pets.maxDamageFraction)
		if dmg <= 0 then
			return { ok = false, code = "Invalid" }
		end
	end
	local fromPos: Vector3? = if typeof(opts.fromPos) == "Vector3" then opts.fromPos elseif root then root.Position else nil
	if opts.canDodge == true and not live.path and fromPos then
		local d = aimPoint(live) - fromPos
		local dts = CombatService.getStats(player).target
		if d.Magnitude > 1e-3 and EvasionLogic.onShotIncoming(live.ev, live.evCfg, now, now + 0.15, live.st.x, live.st.z, d.Unit.X, d.Unit.Z, rand,
			if dts then CombatMath.dodgeFactor(dts.dodgeDown) else 1) then
			live.model:SetAttribute("DodgeAt", serverNow())
			return { ok = true, code = "Dodged", drops = 0, paint = live.paint, tamed = false }
		end
	end
	local uid = live.uid
	local ts = CombatService.getStats(player).target
	local drops, paint, done = damageCreature(player, live, dmg, opts.crit == true, kind, fromPos, ts)
	if kind == "pet" and fromPos then
		CombatNet.petShot(player.UserId, fromPos, uid, drops)
	end
	return { ok = true, code = if done then "Tamed" else "Ok", drops = drops, paint = paint, tamed = done }
end

-- Paint fades on creatures nobody has hit for a while (Combat.hp.decayDelay / decayPerSecond).
local function decayPaint(now: number, dt: number)
	for _, l in liveList do
		if not l.tamed and l.paint > 0 and l.paint < 1 then
			local p = CombatMath.decay(l.paint, now - l.lastHitAt, dt, HP.decayDelay, CombatMath.holdRate(HP.decayPerSecond, l.paintHold))
			if p < l.paint then
				local k = if l.paint > 0 then p / l.paint else 0
				for userId, amount in l.painters do
					l.painters[userId] = amount * k
				end
				AssistLogic.scale(l.contrib, k)
				l.paint = p
				if p <= 0.001 then
					l.paint = 0
					table.clear(l.painters)
					table.clear(l.contrib)
					l.model:SetAttribute(A.PaintedBy, 0)
				end
				l.model:SetAttribute(A.Paint, l.paint)
			end
		end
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
	-- big1: the sweep is a flat path set from the highest ground around; keep it in the low fly band over the
	-- floor actually below, so a flock member never hangs 20 to 40 studs up over a dip
	local now = os.clock()
	if now >= c.nextGroundAt then
		c.nextGroundAt = now + GROUND_RAY_EVERY
		local zn = c.zones[1]
		c.groundY = groundAt(x, math.max(y, Zones.topY(zn)) + 4, z, c.groundY)
	end
	y = Big1.HeightRule.flyY(c.groundY, y)
	c.y = c.y + (y - c.y) * math.min(1, dt * 4) + math.sin(now * 2 + c.phase) * 0.02
	if dx ~= 0 or dz ~= 0 then
		st.yaw = Steering.angleLerp(st.yaw, math.atan2(-dx, -dz), 4 * dt)
	end
	place(c, CFrame.new(x, c.y, z) * CFrame.Angles(0, st.yaw, 0))
	updateMotion(c, c.pathSpeed)
end

-- Aim-point history for lag-compensated shot checks (Combat.validation.historyHz).
local function pushHistory(c: Live, now: number)
	if now < c.nextHistAt then
		return
	end
	c.nextHistAt = now + HISTORY_EVERY
	local p = aimPoint(c)
	CombatMath.pushSample(c.hist, HISTORY_CAP, now, p.X, p.Y, p.Z)
end

-- Moves a creature by an evasion velocity (dash, burst, strafe or knockback), kept inside its zones.
local function evadeMove(c: Live, vx: number, vz: number, dt: number): boolean
	local st = c.st
	local nx, nz = st.x + vx * dt, st.z + vz * dt
	if not Zones.insideAny(c.zones, nx, nz, c.params.margin) then
		nx, nz = Zones.clampToAny(c.zones, nx, nz, c.params.margin)
		c.ev.strafeDir = -c.ev.strafeDir -- bounce off the edge instead of grinding along it
	end
	local mdx, mdz = nx - st.x, nz - st.z
	if mdx * mdx + mdz * mdz < 1e-8 then
		return false
	end
	st.yaw = Steering.angleLerp(st.yaw, math.atan2(-mdx, -mdz), c.params.turnRate * 2 * dt)
	st.x, st.z = nx, nz
	return true
end

local function updateCreature(c: Live, now: number)
	local dt = math.min(now - c.lastT, 0.5)
	c.lastT = now
	local st = c.st

	if c.path then
		updatePath(c, dt)
		pushHistory(c, now)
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
	-- Flee Slow (stat tree): a slowed creature moves in slow motion, flee, strafe and dash alike
	if now < c.slowUntil then
		dt *= c.slowFactor
	end
	-- evasion first: a dash or burst always wins, strafing wins unless a painter is close enough to flee
	local evx, evz, evMode = EvasionLogic.step(c.ev, c.evCfg, now, st.x, st.z, c.params.walkSpeed, rand)
	if evMode == "Strafe" and n > 0 then
		local fx, fz = Steering.fleeVector(st.x, st.z, threats, n, c.params.fleeRadius, rand)
		if fx ~= 0 or fz ~= 0 then
			evMode = "None"
		end
	end
	local moved: boolean
	if evMode ~= "None" then
		moved = evadeMove(c, evx, evz, dt)
		st.mode = "Wander"
		st.tx, st.tz = st.x, st.z -- resume wandering from here afterwards
	else
		moved = Steering.step(st, dt, c.params, threats, n, c.zones, rand, Zones)
		if evx ~= 0 or evz ~= 0 then
			-- knockback on top of ordinary steering
			local yaw = st.yaw
			moved = evadeMove(c, evx, evz, dt) or moved
			st.yaw = yaw
		end
	end
	if evMode ~= c.evMode then
		c.evMode = evMode
		c.model:SetAttribute("Evade", evMode) -- client FX: dash puffs, burst trail (written only on change)
	end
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
	local checked = now >= c.nextGroundAt -- both branches below re-cast the floor on this tick
	if movement == "Fly" then
		-- big1: fliers stay in the low, reachable band over the floor below them (re-checked on the ground timer)
		if now >= c.nextGroundAt then
			c.nextGroundAt = now + GROUND_RAY_EVERY
			local zn = c.zones[1]
			c.groundY = groundAt(st.x, math.max(y, Zones.topY(zn)) + 4, st.z, c.groundY)
		end
		st.ty = Big1.HeightRule.flyY(c.groundY, st.ty)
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

	-- big1: anything stuck above the cap (bad zone, a missed floor) is removed and the stage spawns a fresh one
	local bad = false
	if checked then
		c.outStrikes, bad = Big1.HeightRule.strike(c.outStrikes, Big1.HeightRule.outOfBounds(y, c.groundY,
			c.footOffset + c.lift + c.hoverHeight + (if movement == "Fly" then Big1.HeightRule.FLY_MAX else 0)))
	end
	if bad and next(c.painters) == nil and not c.alpha then
		removeLive(c, true)
		return
	end
	if moved then
		place(c, CFrame.new(st.x, y, st.z) * CFrame.Angles(0, st.yaw, 0))
	end
	pushHistory(c, now)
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
	local round = frame // UPDATE_BUCKETS
	while i <= #liveList do
		local c = liveList[i]
		i += UPDATE_BUCKETS
		if not c.tamed then
			local due = true
			if CREATURE_LOD then
				-- flock sweeps and painted creatures stay at full rate; the rest slow down away from every player
				local pinned = c.path ~= nil or next(c.painters) ~= nil
				local d = UpdateLod.nearestSq(c.st.x, c.st.z, playerPos)
				local cc = c :: any
				if cc.lodSlot == nil then
					cc.lodSlot = rng:NextInteger(0, 63)
				end
				due = UpdateLod.due(round, UpdateLod.divisor(d, CREATURE_LOD, pinned), cc.lodSlot)
			end
			if due then
				updateCreature(c, now)
			end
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
local function hubBounds(plotsOnly: boolean?): (number?, number?, number?, number?, number?)
	local minX, maxX, minZ, maxZ, refY = math.huge, -math.huge, math.huge, -math.huge, -math.huge
	local function include(pos: Vector3, halfX: number, halfZ: number)
		minX, maxX = math.min(minX, pos.X - halfX), math.max(maxX, pos.X + halfX)
		minZ, maxZ = math.min(minZ, pos.Z - halfZ), math.max(maxZ, pos.Z + halfZ)
		refY = math.max(refY, pos.Y)
	end
	local meadow = islands.Meadow
	if not plotsOnly and (not meadow or #meadow.zones == 0) then
		return nil, nil, nil, nil, nil
	end
	if not plotsOnly and meadow then
		for _, z in meadow.zones do
			include(Vector3.new(z.cx, Zones.floorY(z), z.cz), z.hx, z.hz)
		end
	end
	local plots = Workspace:FindFirstChild(World.Folders.Plots)
	if plots then
		for _, plot in plots:GetChildren() do
			if plot:IsA("Model") then
				include(plot:GetPivot().Position, 10, 10)
			end
		end
	end
	if minX == math.huge then
		return nil, nil, nil, nil, nil -- plots-only mode and no plots
	end
	return minX - 10, maxX + 10, minZ - 10, maxZ + 10, refY
end

local function shuffle<T>(list: { T })
	for i = #list, 2, -1 do
		local j = rng:NextInteger(1, i)
		list[i], list[j] = list[j], list[i]
	end
end

local function playerHighestStage(p: Player): number
	local attr = p:GetAttribute(World.PlayerAttributes.HighestStage)
	if type(attr) == "number" then
		return attr
	end
	local data = DataService.get(p)
	return if data and type((data :: any).highestStage) == "number" then (data :: any).highestStage else 1
end

-- Golden Flock per stage (world spec 3.4): perPlayer creatures in each player's current stage, in the
-- first stage for players at home (22 Dec), capped at FLOCK.maxCount in total. Members use their stage's species,
-- toughness and incomeScale (via stageOrder).
-- Where the flock gathers: the stage's FlockNest (tag FlockNest, attribute StageId), or at home the hub
-- fountain's FlockRing (tag FlockRing, else the part named FlockRing under Workspace.Hub; attribute
-- Radius). Returns minX, maxX, minZ, maxZ and the part's Y, or nil to keep the usual sweep.
local function gatherArea(stageId: string?, referenceX: number?, referenceZ: number?): (number?, number?, number?, number?, number?)
	local part: BasePart? = nil
	local radius = StageHooks.NEST_DEFAULT_RADIUS
	if stageId then
		local found: { BasePart } = {}
		for _, inst in CollectionService:GetTagged(World.Tags.FlockNest) do
			if inst:IsA("BasePart") and inst:GetAttribute(World.StageAttributes.StageId) == stageId then
				table.insert(found, inst)
			end
		end
		local pts = {}
		for _, f in found do
			table.insert(pts, { x = f.Position.X, z = f.Position.Z })
		end
		local i = StageHooks.pickNearest(pts, referenceX or 0, referenceZ or 0)
		part = if i then found[i] else nil
		if part then
			radius = StageHooks.radius(part:GetAttribute("Radius"), radius, 4, 60)
		end
	else
		radius = StageHooks.RING_DEFAULT_RADIUS
		for _, inst in CollectionService:GetTagged(World.Tags.FlockRing) do
			if inst:IsA("BasePart") then
				part = inst
				break
			end
		end
		if not part then
			local hub = Workspace:FindFirstChild(World.Folders.Hub)
			local named = if hub then hub:FindFirstChild(World.Tags.FlockRing, true) else nil
			if named and named:IsA("BasePart") then
				part = named
			end
		end
		if part then
			radius = StageHooks.radius(part:GetAttribute("Radius"), radius, 6, 80)
		end
	end
	if not part then
		return nil, nil, nil, nil, nil
	end
	local a, b, c, d = StageHooks.gatherBounds(part.Position.X, part.Position.Z, radius)
	return a, b, c, d, part.Position.Y
end

local function spawnStageFlock(): number
	local keys: { string } = {}
	local homeOrder = 0
	for _, p in Players:GetPlayers() do
		if rootOf(p) then
			local id = currentStageOf(p)
			local st = if id then stageStates[id] else nil
			if st and #st.zones > 0 and stageModeIslands[st.cfg.island] then
				table.insert(keys, st.id)
			else
				table.insert(keys, "Home")
				-- a hub flock draws from the stage hub eggs use: highest stage minus the offset
				homeOrder = math.max(homeOrder, math.max(1, playerHighestStage(p) - ECON.stage.hubEggStageOffset))
			end
		end
	end
	shuffle(keys) -- the cap trims players evenly, not always the same ones
	local plan = StageActivity.flockPlan(keys, FLOCK.perPlayer, FLOCK.minCount, FLOCK.maxCount)
	local spawned = 0
	for key, n in plan do
		local isHome = key == "Home"
		local st = if isHome then Config.Stages[math.clamp(homeOrder, 1, #Config.Stages)] else nil
		local state: StageState? = if isHome then (if st then stageStates[st.id] else nil) else stageStates[key]
		if state then
			local tbl = StageRolls.build(state.cfg, Config.CreatureById, readyIds, rarityRank,
				SpawnLogic.capWeights(FLOCK.rarityWeights, allowedAtStage(state.cfg)))
			if StageRolls.isEmpty(tbl) then
				tbl = rollsFor(state) -- no Rare+ species on this stage: the flock draws any
			end
			local bMinX: number?, bMaxX: number?, bMinZ: number?, bMaxZ: number?, refY: number? = nil, nil, nil, nil, nil
			local zones: { Zones.Zone } = state.zones
			if isHome then
				-- 22 Dec: never over the plots. Players at home get their flock on the first stage, just over the bridge.
				local first = stageStates[Config.Stages[1].id]
				local z1 = if first then first.zones[1] else nil
				bMinX, bMaxX, bMinZ, bMaxZ, refY = gatherArea(Config.Stages[1].id, if z1 then z1.cx else nil, if z1 then z1.cz else nil)
				if not bMinX and z1 then
					bMinX, bMaxX, bMinZ, bMaxZ, refY = z1.cx - z1.hx, z1.cx + z1.hx, z1.cz - z1.hz, z1.cz + z1.hz, Zones.floorY(z1)
				end
				if bMinX and bMaxX and bMinZ and bMaxZ and refY then
					zones = { Zones.make((bMinX + bMaxX) * 0.5, refY, (bMinZ + bMaxZ) * 0.5, bMaxX - bMinX, 4, bMaxZ - bMinZ, 0) }
				end
			else
				bMinX, bMaxX, bMinZ, bMaxZ, refY = math.huge, -math.huge, math.huge, -math.huge, -math.huge
				for _, z in state.zones do
					bMinX, bMaxX = math.min(bMinX :: number, z.cx - z.hx), math.max(bMaxX :: number, z.cx + z.hx)
					bMinZ, bMaxZ = math.min(bMinZ :: number, z.cz - z.hz), math.max(bMaxZ :: number, z.cz + z.hz)
					refY = math.max(refY :: number, Zones.floorY(z))
				end
				local z1 = state.zones[1]
				local nMinX, nMaxX, nMinZ, nMaxZ, nY = gatherArea(state.id, if z1 then z1.cx else nil, if z1 then z1.cz else nil)
				if nMinX and nMaxX and nMinZ and nMaxZ and nY then
					bMinX, bMaxX, bMinZ, bMaxZ, refY = nMinX, nMaxX, nMinZ, nMaxZ, nY -- gather at the nest
					zones = { Zones.make((nMinX + nMaxX) * 0.5, nY, (nMinZ + nMaxZ) * 0.5, nMaxX - nMinX, 4, nMaxZ - nMinZ, 0) }
				end
			end
			if bMinX and bMaxX and bMinZ and bMaxZ and refY and #zones > 0 then
				for _ = 1, n do
					local id = StageRolls.pick(tbl, rand)
					local def = if id then Config.CreatureById[id] else nil
					if def then
						local path = PathLogic.sweep(bMinX, bMaxX, bMinZ, bMaxZ, refY + FLOCK_ALTITUDE, FLOCK_HEIGHT_VAR, 8, rand() * 6.28, rand() < 0.5)
						local live = spawnCreature({
							def = def, islandId = if isHome then "Meadow" else state.cfg.island, island = nil,
							stageId = state.id, stageOrder = state.order, toughness = state.cfg.toughness,
							homeStage = if isHome then nil else state.id, gateStageId = if isHome then nil else state.id,
							zones = zones, available = StageRolls.rarities(tbl), isFlock = true, reservedFor = 0,
							source = "Flock", speedMul = 1.2, ring = false, path = path,
							pathSpeed = FLOCK_SPEED * (0.85 + rand() * 0.3),
						})
						if live then
							spawned += 1
						end
					end
				end
			end
		end
	end
	return spawned
end

local function spawnFlock(): number
	if next(stageModeIslands) ~= nil then
		return spawnStageFlock()
	end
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
	-- the flock crosses the hub where everyone can reach it: cap it by the lowest band among the players here
	local lowest: any = nil
	for _, p in Players:GetPlayers() do
		local st = ceilingStageOf(p)
		if st and (lowest == nil or st.order < lowest.order) then
			lowest = st
		end
	end
	local flockWeights = SpawnLogic.capWeights(FLOCK.rarityWeights, allowedAtStage(lowest or Config.Stages[1]))
	for _ = 1, count do
		local weights = table.clone(flockWeights)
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
			local def = Config.CreatureById[Rolls.pickSpecies(readyCreatures, chosen.id, rarity, rand)]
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
-- QA4 (Studio only; DevCommands "tame" / "tamen"): Studio MCP mouse holds never fire the blaster, so testers tame
-- through this. It finishes the nearest tameable wild creature with one blaster hit for its whole health through
-- damageCreature, the same function a real finishing shot calls: TameResult, the luck roll, the pet popup, the
-- cinematic, the pen and quests all run as in play. filter: nil = any; a CreatureId; or a rarity id ("Rare").
-- Returns ok, the tamed creature's uid and species (or an error).
function CreatureService.devTame(player: Player, filter: string?): (boolean, string, string?)
	if not RunService:IsStudio() then
		return false, "Studio only"
	end
	local root = rootOf(player)
	if not root then
		return false, "no character"
	end
	local want = if filter and filter ~= "" then filter else nil
	local best: Live? = nil
	local bestD = math.huge
	local seen: { [string]: boolean } = {}
	for _, l in liveByUid do
		if not l.tamed and l.model.Parent and l.model:GetAttribute("Revealed") ~= true
			and (l.reservedFor == 0 or l.reservedFor == player.UserId) and canTag(player, l) then
			seen[l.def.id] = true
			if want == nil or l.def.id == want or l.speciesRarity == want then
				local d = (aimPoint(l) - root.Position).Magnitude
				if d < bestD then
					best, bestD = l, d
				end
			end
		end
	end
	local live = best
	if not live then
		local ids = {}
		for id in seen do
			table.insert(ids, id)
		end
		table.sort(ids)
		return false, "no tameable " .. tostring(want or "creature") .. " alive; alive now: " .. table.concat(ids, ", ")
	end
	local uid, species = live.uid, live.def.id
	local hp = math.max(1, (live.maxHp or 1) * 4)
	local _, paint, done = damageCreature(player, live, hp, false, "blaster", root.Position, nil)
	CombatNet.shotResult(player, uid, if done then "Tamed" else "Hit", 0, paint, false)
	if not done then
		return false, "the hit did not tame " .. species .. " (paint " .. string.format("%.2f", paint) .. ")"
	end
	return true, uid, species
end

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
local lastAutoShot: { [Player]: number } = {}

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

-- AutoTag pass: a player with the blaster in hand, walking or standing, fires at the nearest visible aimable
-- creature through the normal shot path (same range and line of sight, at most half the blaster's own fire rate).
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
				if has and root and hum then
					local pos = root.Position
					if hum.MoveDirection.Magnitude > 0.01 then
						movedAt[p.UserId] = now
					end
					local st = shooters[p]
					local ready = st == nil or now >= st.tat - COOLDOWN_TOLERANCE
					if ready and AutoTagLogic.intervalReady(lastAutoShot[p], now, ShotMath.intervalFor(CombatService.getStats(p).fireRate)) then
						buildLosFilter()
						local origin = pos + Vector3.new(0, 1.5, 0)
						local range = rangeFor(p)
						local cands: { AutoTagLogic.Candidate } = {}
						local gateCache: { [string]: boolean } = {}
						for _, l in liveList do
							local reserved = l.reservedFor
							if not l.tamed and AutoTagLogic.eligible(l.alpha, l.isFlock) and l.model:GetAttribute("Revealed") ~= true and (reserved == 0 or reserved == p.UserId)
								and canTag(p, l, gateCache) then
								table.insert(cands, { uid = l.uid, dist = (aimPoint(l) - origin).Magnitude })
							end
						end
						local uid = AutoTagLogic.pickTarget(cands, range, function(u: string): boolean
							local l = liveByUid[u]
							return l ~= nil and not blocked(origin, aimPoint(l))
						end, 6)
						local target = if uid then liveByUid[uid] else nil
						if target then
							lastAutoShot[p] = now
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
	lastAutoShot[player] = nil
	pendingLure[player.UserId] = nil
	shooters[player] = nil
	petNextAt[player] = nil
	playerPos[player.UserId] = nil
	manualShotAt[player.UserId] = nil
	movedAt[player.UserId] = nil
	PenDisplay.clear(player)
	local list = table.clone(liveList)
	for _, l in list do
		if l.reservedFor == player.UserId and not l.tamed then
			removeLive(l, true)
		end
	end
	alphaStates[player.UserId] = nil -- after the removals above, which touch it
end

-- The one starter after the first tame, beside the pad (Config.FirstSession.home, Logic/HomeStart). One
-- per pass (maintainPlayers runs about every second), so they trickle in instead of popping together.
Big1.homeStarters = function(p: Player, data: any)
	local home = (Config.FirstSession :: any).home
	if not Big1.HomeStart.active(home, data.highestStage, data.stats.tames) then
		return
	end
	local root, pad = rootOf(p), getPlotPart(p, World.PlotParts.SpawnLocation)
	if not root or not pad then
		return
	end
	local dx, dz = root.Position.X - pad.Position.X, root.Position.Z - pad.Position.Z
	local live = 0
	for _, l in liveList do
		if l.reservedFor == p.UserId and l.source == "Starter" and not l.tamed then
			live += 1
		end
	end
	if Big1.HomeStart.toSpawn(home, data.highestStage, data.stats.tames, live, math.sqrt(dx * dx + dz * dz)) > 0 then
		CreatureService.spawnReservedNear(p, { Common = 1 }, "Starter")
	end
end

local function maintainPlayers(now: number)
	for _, p in Players:GetPlayers() do
		if pendingLure[p.UserId] then
			flushLure(p)
		end
	end
	for _, p in Players:GetPlayers() do
		local data = DataService.get(p)
		if data and p:GetAttribute(World.PlayerAttributes.PlotIndex) ~= nil and rootOf(p) then
			if data.stats.tames == 0 and not hasReserved(p.UserId, "FirstTame") then
				CreatureService.spawnReservedNear(p, { Common = 1 }, "FirstTame")
			end
			Big1.homeStarters(p, data) -- pass 11 QA2: keep the tutorial at home (HomeStart)
			-- Economy decides when pity is due and in which bands (never in early Puffmeadow)
			local due = DataService.pityDue(p)
			if type(due) == "string" and not hasReserved(p.UserId, "Pity") then
				CreatureService.spawnReservedNear(p, { [due] = 1 }, "Pity")
			end
			PenDisplay.sync(p, data.pen, getPlotPart(p, World.PlotParts.Pen), DataService.getResting(p))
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
	BlasterTierService.start() -- pass 9: blaster tiers (buy, equip, the Blasters stat provider)
	CombatNet.start()
	CombatService._bind(applyDamageImpl)
	Net.onEvent("FireShot", function(player: Player, origin: Vector3, direction: Vector3, targetUid: string?, clientTime: number)
		manualShotAt[player.UserId] = os.clock() -- a shot from the client is the player's own (Team Tame activity)
		onFireShot(player, origin, direction, targetUid, clientTime)
	end)
	Events.server:on(Events.Names.LureRequested, function(payload)
		local p = payload.player
		if AutoTagLogic.lureAction(rootOf(p) ~= nil, false, true) == "spawn" then
			CreatureService.spawnReservedNear(p, LURE_WEIGHTS, "Lure")
		else
			pendingLure[p.UserId] = true -- spawned once when their character is ready
		end
	end)
	task.spawn(autoTagLoop)
	-- the world's first entry to a stage queues its Alpha (the event stays unheard until World exists)
	Events.server:on(Events.Names.StageEntered, function(payload)
		local p, stageId = payload.player, payload.stageId
		if p and p.Parent and type(stageId) == "string" then
			offerAlpha(p, stageId, payload.first == true)
		end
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
				maintainStages(now)
				decayPaint(now, 0.25)
				tickFlock()
				if now - lastMaintain >= MAINTAIN_EVERY then
					lastMaintain = now
					scanArt()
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
