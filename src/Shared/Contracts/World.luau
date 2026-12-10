--!strict
-- Names of things in the 3D world that more than one role touches: folders, tags and
-- attributes. Orchestrator builds the grey-box map in Studio to these names. Pure module.

local World = {}

-- Workspace layout
World.Folders = {
	Islands = "Islands", -- Workspace.Islands.<IslandId> (Model) for Meadow, Candy, Crystal, Storm
	Plots = "Plots", -- Workspace.Plots.Plot1..Plot8 (Model): each player's home island
	Creatures = "Creatures", -- Workspace.Creatures: live wild creatures (server-spawned)
	PenCreatures = "PenCreatures", -- Workspace.PenCreatures.<userId>: owned creatures shown in pens
}

-- Parts inside each island model
World.IslandParts = {
	SpawnZone = "SpawnZone", -- one or more invisible, non-colliding Parts; creatures spawn and wander inside
	Gate = "Gate", -- part that blocks travel until the island is unlocked for that player
	ArrivalPoint = "ArrivalPoint", -- where the Sky Ladder or launch pad drops the player
}

-- Parts inside each plot model
World.PlotParts = {
	SpawnLocation = "Spawn", -- SpawnLocation, player spawns here with the blaster equipped
	Pen = "Pen", -- Part: pen floor; pen creatures wander on top of it
	StartSpawnZone = "StartSpawnZone", -- Part: where the first-tame Common appears (15 studs from spawn)
	Stands = "Stands", -- Folder: one Model per upgrade stand
	LadderToNext = "SkyLadder", -- Model: opens to the next island
}

-- CollectionService tags
World.Tags = {
	UpgradeStand = "UpgradeStand", -- Model with attribute UpgradeId
	EggStand = "EggStand", -- Model with attribute Slot (integer)
	DailyGiftChest = "DailyGiftChest",
	RebirthStand = "RebirthStand",
	IndexBoard = "IndexBoard",
	IslandGate = "IslandGate", -- Part with attribute IslandId
	LiveCreature = "LiveCreature", -- every wild creature Model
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
}

-- Player attributes (server sets on the Player instance, for quick reads by any script)
World.PlayerAttributes = {
	PlotIndex = "PlotIndex", -- integer 1..8
	PaintColour = "PaintColour", -- integer 0xRRGGBB, picked on join from Config.Economy.paintColours
	DataReady = "DataReady", -- boolean
}

World.MaxPlayers = 8

return World
