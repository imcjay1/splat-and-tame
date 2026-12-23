--!strict
-- Names of things in the 3D world that more than one role touches: folders, tags and
-- attributes. Orchestrator builds the grey-box map in Studio to these names. Pure module.
-- The 80-stage world (world spec 8.8) adds Stages, StageParts, StageAttributes and the stage tags;
-- the legacy island parts stay until BuildStages replaces BuildWorld.

local World = {}

-- Workspace layout
World.Folders = {
	Islands = "Islands", -- Workspace.Islands.<IslandId> (Model) for Meadow, Candy, Crystal, Storm
	Plots = "Plots", -- Workspace.Plots.Plot1..Plot8 (Model): each player's home island
	Creatures = "Creatures", -- Workspace.Creatures: live wild creatures (server-spawned)
	PenCreatures = "PenCreatures", -- Workspace.PenCreatures.<userId>: owned creatures shown in pens
	Stages = "Stages", -- Workspace.Islands.<IslandId>.Stages.<StageId> (Model)
	Hub = "Hub", -- Workspace.Hub: plaza art, collision, Underside and Functional (portals, egg shop, leaderboard, fountain)
	WorldLod = "WorldLod", -- ReplicatedStorage.WorldLod.<IslandId> (Model, tag IslandFarLod): island far meshes, kept out of Workspace so Edit mode and the server never draw them (13 Dec 2026)
	ClientWorldLod = "ClientWorldLod", -- Workspace.ClientWorldLod (Folder, made by the client, never replicated): the far-mesh clones FarLodSwap shows from afar
}

-- Parts inside each island model
World.IslandParts = {
	SpawnZone = "SpawnZone", -- one or more invisible, non-colliding Parts; creatures spawn and wander inside
	Gate = "Gate", -- part that blocks travel until the island is unlocked for that player
	ArrivalPoint = "ArrivalPoint", -- legacy grey-box world only: where the retired Sky Ladder or launch pad dropped the player
	Shell = "Shell", -- Model: Underside and Rim (Persistent: the island's outside), massif cells (Atomic), chunks
	Landmark = "Landmark", -- Model (Atomic): LOD0 MeshParts + Col_* collision parts; attributes IslandId, LandmarkId, PartCount
	LandmarkFar = "LandmarkFar", -- Model (Persistent): one far MeshPart L_<Landmark>_Far; client hides it while Landmark is fully streamed in (assets/kit/assemblies/L_*.json loading block)
	GliderPad = "GliderPad", -- Part on the summit; launches to the next island's stage 1 Waypoint
}

-- Inside each Workspace.Islands.<IslandId>.Stages.<StageId> Model (world spec 3.4 and 3.6)
World.StageParts = {
	Art = "Art", -- Folder of 4 quadrant Models (ModelStreamingMode Atomic)
	Collision = "Collision", -- Folder of invisible Parts (CollisionGroup WorldGround or WorldProp)
	Functional = "Functional", -- Model (Persistent): everything below
	StageZone = "StageZone", -- Part, invisible, CanCollide false, covers the playable volume (112 x 60 x 112 above floorY - 10)
	SpawnZone = "SpawnZone", -- one or more Parts, as on the legacy islands
	Waypoint = "Waypoint", -- Part: arrival and travel point (8 x 8 pad top)
	Gate = "Gate", -- Model: arch anchor + Barrier anchor Part + Sign; attribute StageId = this stage
	Chest = "Chest", -- Model with ProximityPrompt
	EggAltar = "EggAltar", -- Model (Outpost/Summit only)
	Stands = "Stands", -- Folder of UpgradeStand Models (Outpost only)
	BouncePad = "BouncePad", -- Parts, attribute LaunchVelocity (Vector3, server clamps magnitude to 150)
	GliderPad = "GliderPad", -- Part (last stage of an island): glides to the next island's _01 Waypoint
	GateBarrier = "Barrier", -- Part inside the Gate model: anchor for the client barrier
	GateSign = "Sign", -- Part inside the Gate model with a SurfaceGui face (-Z)
}

-- Attributes on each stage Model
World.StageAttributes = {
	StageId = "StageId", -- string
	Order = "Order", -- integer Stage.order
	IslandId = "IslandId", -- string
	Palette = "Palette", -- string PaletteId
}

-- Parts inside each plot model
World.PlotParts = {
	SpawnLocation = "Spawn", -- SpawnLocation, player spawns here with the blaster equipped
	Pen = "Pen", -- Part: pen floor; pen creatures wander on top of it
	StartSpawnZone = "StartSpawnZone", -- Part: where the first-tame Common appears (15 studs from spawn)
	Stands = "Stands", -- Folder: one Model per upgrade stand
	LadderToNext = "SkyLadder", -- legacy: the Sky Ladder is retired (world spec 3.3); islands open through their stage 1 gate
}

-- CollectionService tags
World.Tags = {
	UpgradeStand = "UpgradeStand", -- Model with attributes UpgradeId, Slot (integer), Kit (KitId of its art)
	EggStand = "EggStand", -- Model with attribute Slot (integer)
	DailyGiftChest = "DailyGiftChest",
	RebirthStand = "RebirthStand",
	IndexBoard = "IndexBoard",
	IslandGate = "IslandGate", -- Part with attribute IslandId
	LiveCreature = "LiveCreature", -- every wild creature Model
	StageZone = "StageZone", -- attribute StageId
	StageGate = "StageGate", -- attribute StageId (the stage it opens)
	Waypoint = "Waypoint", -- attribute StageId
	StageChest = "StageChest", -- attribute StageId
	BonusChest = "BonusChest", -- attributes StageId, ChestKey: every other chest standing on a stage (Server/World/Chests)
	EggAltar = "EggAltar", -- attribute StageId
	BouncePad = "BouncePad",
	KitPiece = "KitPiece", -- attributes KitId, Palette
	Landmark = "Landmark", -- attribute IslandId
	LandmarkFar = "LandmarkFar", -- attribute IslandId
	SpawnZone = "SpawnZone", -- stage spawn Parts, attribute StageId (WorldService.getStageSpawnZones)
	GliderPad = "GliderPad", -- attributes StageId, To (StageId it glides to)
	IslandPortal = "IslandPortal", -- pass 11 island11: Part in an island portal doorway, attributes StageId (where it stands), To (StageId it opens and carries to), Back (true on the way-back portal on an island's stage 1); Shared/Logic/IslandPortal
	Summit = "Summit", -- Part on each island summit, attribute Badge (badge key)
	IslandFarLod = "IslandFarLod", -- Model ReplicatedStorage.WorldLod.<IslandId> (was Islands.<IslandId>.FarLod until 13 Dec 2026), attribute IslandId; the client shows a clone only beyond the hide distance and hides the island's Stages, Landmark and Shell massif cells and chunks locally meanwhile; Shell.Rim and Shell.Underside (Persistent, the island's outside) stay drawn (13 Dec 2026)
	Board = "Board", -- Part: a world sign plate painted by Shared/Boards/BoardPainter (attributes BoardKind "portal"|"stage"|"plot", Key)
	Leaderboard = "Leaderboard", -- Hub model, attribute Board: "HighestStage" (LeaderboardService) or a Config.Achievements.boards id, "TopIncome" | "TotalTames" | "Rebirths" (pass 9, Social/HubBoards)
	FlockRing = "FlockRing", -- Hub Part, attribute Radius: Golden Flock gathering ring at home
	AlphaSpot = "AlphaSpot", -- Part, attribute StageId: where a stage Alpha appears
	FlockNest = "FlockNest", -- Part, attribute StageId: Golden Flock gathering point
	-- robux12
	StorePodium = "StorePodium", -- Hub Model or Part, attribute StoreItem (Config.Products id): the client (UI/Store/Podiums) stands that item's animal on it, gives it a prompt that opens the item's page, and hides it until the pen has been full once and the item is on sale
	-- pass 4
	FusionForge = "FusionForge", -- Hub Model: opens the Pets panel on the Fuse tab (locked until feature Fusion)
	SkillShrine = "SkillShrine", -- Hub Model: opens the stat tree (locked until feature StatTree)
	FeatureLock = "FeatureLock", -- any Model or Part with attribute FeatureId: the client draws the padlock and "Reach X to unlock" while that Config.Unlocks feature is locked
	OnboardingTarget = "OnboardingTarget", -- Part with attribute GuideKey ("Bridge", "Stand:FireRate", "Gate:Meadow_02"...): where the guide beam ends
	-- pass 9 R9: the Paint Nest pedestal on each plot (a Part, or a Model with a PrimaryPart), within about 20 studs
	-- of the plot spawn and inside the Plots.PlotN model it belongs to. The client draws the countdown billboard and
	-- the "Open nest" prompt on the local player's own one.
	PaintNest = "PaintNest",
	FollowerPet = "FollowerPet", -- client-side pet follower Models (never replicated): VFX and attack lunges find them by this tag
	-- pass 9 hub (world/hub9): reserved spots, invisible Parts built from hub.json markers
	LeaderboardMount = "LeaderboardMount", -- Hub Part (12 x 10 x 0.4, the board's face plane) in an H_BoardMount frame; attributes MountId ("South1".."South3"), FaceYaw (0 = the board faces -Z); the three also carry tag Leaderboard and Board = TopIncome, TotalTames, Rebirths (Social/HubBoards draws them)
	PlotNestSpot = "PlotNestSpot", -- Plot Part on top of the P_NestPedestal_A beside the spawn pad (10 studs); also tagged PaintNest (above); attributes PlotIndex, FaceYaw
	GroupBoard = "GroupBoard", -- Hub Model (H_GroupBoard_A + an invisible Prompt part): the Kaizen Games group board; the client (World/GroupBoard) adds its ProximityPrompt (PromptKind "GroupBoard")
	PlotShowcaseSpot = "PlotShowcaseSpot", -- Plot Part on the ground beside the pen's near gate: the R10 showcase plinth; attributes PlotIndex, FaceYaw
}

-- Attributes on each Workspace.Plots.PlotN Model (pass 9; the server's World.PlotDecor sets them, clients read them)
World.PlotAttributes = {
	OwnerUserId = "PlotOwnerUserId", -- integer, 0 when the plot is free
	OwnerName = "PlotOwnerName", -- string DisplayName, "" when free
	Income = "PlotIncome", -- number coins per second of the owner's pen (refreshed every Config.PlotDecor.incomeRefreshSeconds)
	StageRows = "PlotStageRows", -- integer: steps of the pet stage (Logic/PetStage.rowsFor)
	DecorTier = "PlotDecorTier", -- integer 0..#Config.PlotDecor.penLevel: decoration pieces with Role decor<n> show when n <= tier
}

-- Attributes on live creature Models (server sets, client reads; never trusted from the client)
World.CreatureAttributes = {
	Uid = "Uid", -- string
	CreatureId = "CreatureId", -- string
	Rarity = "Rarity", -- RarityId
	Paint = "Paint", -- number 0..1, fraction painted
	PaintedBy = "PaintedBy", -- integer userId of the player who has painted most; 0 = none
	IslandId = "IslandId", -- string
	IsFlock = "IsFlock", -- boolean, part of a Golden Flock
	ReservedFor = "ReservedFor", -- integer userId; 0 = anyone may tag (first-tame and Lucky Lure spawns are reserved)
	Fleeing = "Fleeing", -- boolean, server sets while the creature is in its flee state (client flee cry, FX)
	StageId = "StageId", -- string, the stage it spawned on (income scale and toughness come from it)
	Alpha = "Alpha", -- boolean, a stage Alpha (reserved, x1.6 scale, hp x Config.Combat.alpha.hpMultiplier)
	-- pass 4
	MaxHp = "MaxHp", -- number: full bar in hp units (hits at damage 1; Config.Combat.hp); Paint stays the 0..1 fraction
	EvasionTier = "EvasionTier", -- integer 0..Config.Combat.evasion.maxTier
	Evade = "Evade", -- string "None" | the current evasion move (dash, burst): client FX, written only on change
	DodgeAt = "DodgeAt", -- number: workspace:GetServerTimeNow() of the last dodge (client plays the puff once per change)
	-- creatures/big1 (pass 9 contract addition): the invisible hit volume, a box turned with the model's pivot.
	-- Client aim and the server's shot check both use it (Shared/Logic/HitVolume).
	HitCentre = "HitCentre", -- Vector3: box centre in pivot space
	HitSize = "HitSize", -- Vector3: full box size (visible bounds plus HitVolume.margin)
	-- pass 11 QA1 (contract addition): the luck tier on a pen display copy ("Gold" | "Rainbow" | "Cosmic"; absent for
	-- Normal), set by Server/Creatures/PenDisplay so the aura and tests can see it on the model
	LuckTier = "LuckTier",
}

-- Player attributes (server sets on the Player instance, for quick reads by any script)
World.PlayerAttributes = {
	PlotIndex = "PlotIndex", -- integer 1..8
	UpgradeLevelPrefix = "Upg_", -- Upg_<UpgradeId> integer: the player's upgrade level (16 Dec: other clients draw this player's stand boards from it)
	PaintColour = "PaintColour", -- integer 0xRRGGBB, picked on join from Config.Economy.paintColours; gold while VIP runs (Commerce/VipLook)
	VIP = "VIP", -- true while the VIP pass (or its trial) runs: the gold name and tag in chat
	DataReady = "DataReady", -- boolean
	CurrentStage = "CurrentStage", -- string StageId whose StageZone holds the root, or "Home"; server updates every 0.5 s
	HighestStage = "HighestStage", -- integer, PlayerData.highestStage
	WalkOut = "WalkOut", -- Vector3: just put in a hub portal's doorway, walk to here (Data/Travel sets it, ArriveView walks it)
	GlideStart = "GlideStart", -- number, workspace:GetServerTimeNow() when a glide began
	GlideDuration = "GlideDuration", -- number seconds
	GlideFrom = "GlideFrom", -- Vector3
	GlideTo = "GlideTo", -- Vector3
	EquippedPets = "EquippedPets", -- string "creatureId:rarity:finish:level;..." (max 7 entries), for follow rendering. Pass 4: an optional 5th and 6th field, ":star:uid" (old readers ignore them)
	-- pass 4
	Level = "Level", -- integer, PlayerData.level (overhead tag, leaderboards)
	TeamPower = "TeamPower", -- integer, summed power of the equipped pets
	-- pass 9 retention boosts (Social sets them; the HUD boost chip reads them)
	FriendsHere = "FriendsHere", -- integer, Roblox friends in this server counted for the Friends Together bonus (capped)
	GroupMember = "GroupMember", -- boolean, in the Kaizen Games group (Config.Boosts.group.groupId; never set while it is 0)
	-- pass 9
	Title = "Title", -- string, Config.Achievements.titles id the player wears ("" = none); Social sets it, the nameplate and profile card read it
	BlasterTier = "BlasterTier", -- string, Config.Blasters tier id in the player's hand; Creatures (BlasterTierService) sets it, BlasterRig builds the held model from it
}
-- Feature locks (ui/motion4 Locks): the server sets one player attribute per Config.Unlocks feature, named
-- UnlockAttributePrefix .. featureId, to true (open) or the requirement text Logic/Design4.unlockAttribute builds
-- ("Stage:Meadow_08", "Level:3", "Tames:1"). Set them all before DataReady so no lock flickers on join.
World.UnlockAttributePrefix = "Unlock_"

-- Attributes on kit pieces placed by BuildStages (tag KitPiece)
World.KitAttributes = {
	KitId = "KitId", -- string
	Palette = "Palette", -- string PaletteId
}

World.CollisionGroups = {
	WorldGround = "WorldGround", -- terrain collision: players and creatures collide; blaster and spawn raycasts hit
	WorldProp = "WorldProp", -- prop collision: players collide; creatures collide; blaster passes through
	Creatures = "Creatures",
	Players = "Players",
}

World.Streaming = { minRadius = 128, targetRadius = 384 } -- the orchestrator sets Workspace properties to these
World.FallBelowFloor = 30 -- studs under the current stage floorY: send to its Waypoint
World.MaxLiveCreatures = 120 -- server-wide cap on live wild creatures (all stages, flock and Alphas)
-- Buy radii in studs. Stands are 12 apart, so 14 let a player buy from the next stand. The server measures
-- to the stand's own nearest part; the client prompt (measured from its anchor) uses the same number.
World.StandBuyRadius = 9 -- UpgradeStand
World.EggStandBuyRadius = 12 -- EggStand (hub egg slots)
-- Pass 11 QA3 (approach11 WalkUp): a walk-up panel stays open out to its open radius + WalkUp.CLOSE_EXTRA (6) studs, so
-- the server accepts a buy from the stand, the altar or the pod shop out to its radius + this many studs
-- (CLOSE_EXTRA + 2; tests/qa11c_range pins them together).
World.WalkUpServerSlack = 8

-- Creature FX, set by the orchestrator on parts and models inside ReplicatedStorage.CreatureModels
-- templates; animated on each CLIENT by Creatures' client FX module (cosmetic, lowEffects respected).
-- Part attributes (on add-on parts such as antler motes, ear tufts, ice shards, sparks):
World.PartFxAttributes = {
	FxKind = "FxKind", -- "Drift" | "Pulse" | "Stretch" | "Spark"
	FxPeriod = "FxPeriod", -- seconds per cycle
	FxOffset = "FxOffset", -- seconds, phase offset (stagger between parts)
	FxAmount = "FxAmount", -- Drift: studs risen; Pulse: size multiplier peak (e.g. 1.25); Stretch: Y scale peak (e.g. 1.7); Spark: jitter studs
}
-- FxKind meanings:
--   Drift   rise FxAmount studs over FxPeriod while shrinking to 0 and fading out, then reset (antler motes)
--   Pulse   size and brightness swell to FxAmount and back over FxPeriod (ice shards)
--   Stretch scale Y to FxAmount with the base fixed over 0.6 s, hold 0.2 s, snap back with Bounce (ear tufts); repeats every FxPeriod
--   Spark   flicker visibility and jitter position by FxAmount studs, random within FxPeriod (paw sparks)
-- Model attributes (Legendary and above):
World.ModelFxAttributes = {
	AuraColour = "AuraColour", -- Color3: soft particle haze around the body + PointLight
	TrailColour = "TrailColour", -- Color3: trail while moving
	FxTier = "FxTier", -- "Legendary" | "Mythic" | "Secret" (budget: Legendary 60, Mythic 200, Secret 200 live particles)
	InPen = "InPen", -- boolean: model is a pen display copy (footprint capped to 7 studs)
	AuraStrength = "AuraStrength", -- number 0..1: scale aura rate, light and trail (pen copies 0.25)
}

-- Client-only model attributes (never set by the server; a client may set them on its local view)
World.ClientModelAttributes = {
	CineTimeScale = "CineTimeScale", -- number 0..1, slow-motion factor a reveal cinematic applies to a creature's animation and FX
}

World.MaxPlayers = 8

return World
