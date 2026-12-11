--!strict
-- Studio command tool (Edit mode only): builds the 80-stage world from the layout JSONs and the voxel kit.
--   Workspace.Islands.<IslandId>.Stages.<StageId>  per World.luau StageParts: Art (4 quadrant Models, Atomic),
--   Collision (invisible Parts, WorldGround or WorldProp), Functional (Model, Persistent: StageZone, SpawnZone,
--   Waypoint, Gate with Barrier and Sign, Chest, EggAltar, Stands, BouncePad, GliderPad) with the World tags and
--   attributes; and Workspace.Islands.<IslandId>.Landmark (Atomic) and LandmarkFar (Persistent) from the landmark
--   assemblies (assets/kit/assemblies/L_*.json).
--
-- Inputs (Rojo, default.project.json): ServerStorage.Kit.Manifest (assets/kit/Manifest.luau: sizes, sockets,
-- collision, materials, uploaded mesh and texture ids), ServerStorage.Kit.Assemblies (assets/kit/assemblies),
-- ServerStorage.WorldArt.layouts.<Island>.<StageId> (assets/world/layouts, world_spec 7.3 format), Config.Islands and
-- Config.Stages. A piece with no uploaded mesh yet is a box of its real size tagged KitPlaceholder; once upload.py
-- records its ids and Rojo syncs the manifest, swapPlaceholders() replaces the boxes in place.
--
--   local B = require(game.ServerStorage.Kit.BuildStages)
--   B.buildStage("Meadow_07")        -- (re)build one stage; nothing else is touched
--   B.buildIsland("Meadow")          -- every layout of the island, then its landmark
--   B.buildLandmark("Meadow")
--   B.buildShell("Candy")            -- Islands.Candy.Shell from layouts/Candy/_island.json
--   B.buildAll()
--   B.swapPlaceholders()             -- after uploads: real meshes for every KitPlaceholder box
--   B.clearStage("Meadow_07") / B.clearIsland("Meadow")
--   B.setStreaming()                 -- Workspace streaming per World.Streaming and world_spec 3.4
--
-- Layout format: world_spec 7.3 plus the builders' extensions (tools/voxel/README.md "Layout format"):
-- collisionSlabs (top level or functional.collisionSlabs; {c, s} or {tag, p, size}) become Collision Parts;
-- pieces of the island's landmark assembly (landmarkAssembly = true, role "landmarkAssembly", or a kit the assembly
-- lists) are skipped, since Landmark holds them; functional stands, eggAltar, bouncePads, alphaSpot (alpha),
-- flockNest and gliderPad (glider) become World.luau parts. <Island>/_island.json builds Islands.<Island>.Shell:
-- Underside (Persistent) and one Atomic chunk Model per 128-stud cell for the massif and the rest.
--
-- Builds yield every few pieces (task.wait) so Studio stays responsive; mesh fetches yield too. Only instances this
-- tool made (attribute BuiltBy = "BuildStages") are ever removed. Never saves; never runs in a live game.

local CollectionService = game:GetService("CollectionService")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local BuildStages = {}

local BUILT_BY = "BuildStages"
local CELL = 128
local YIELD_EVERY = 20
-- world_spec 3.4 per-stage budgets (reported, never enforced here: validate_layout.py is the gate)
local BUDGET = { tris = 40000, meshParts = 350, uniqueMeshes = 50, collision = 120, neon = 20, transparent = 30, functionalParts = 30 }
-- fallbacks while Config is not reachable (world_spec 3.2)
local ORIGINS: { [string]: Vector3 } = {
	Meadow = Vector3.new(-320, 0, -880),
	Candy = Vector3.new(480, 40, -1360),
	Crystal = Vector3.new(-1120, 80, -1360),
	Storm = Vector3.new(-320, 140, -1840),
}
local DEFAULT_KIT = {
	sign = "G_Sign_Stage_A",
	chest = "O_PaintChest_A",
	eggAltar = "O_EggAltar_A",
	bouncePad = "O_BouncePad_A",
	glider = "O_GliderPad_A",
	stand = "O_UpgradeStand_%d",
}
local CLASS_COLOURS: { [string]: Color3 } = {
	ground = Color3.fromRGB(110, 170, 90),
	border = Color3.fromRGB(150, 120, 90),
	path = Color3.fromRGB(225, 205, 160),
	XL = Color3.fromRGB(70, 130, 70),
	L = Color3.fromRGB(90, 150, 80),
	M = Color3.fromRGB(120, 170, 100),
	S = Color3.fromRGB(160, 200, 130),
	gate = Color3.fromRGB(200, 160, 110),
	func = Color3.fromRGB(240, 200, 80),
}

type Sources = {
	manifest: any,
	kitLoader: any,
	world: any,
	layouts: { [string]: { [string]: any } }, -- island -> stageId -> layout
	islandFiles: { [string]: any }, -- island -> _island.json
	assemblies: { [string]: any }, -- landmark name -> assembly
	islands: { [string]: { origin: Vector3, cellSize: number } },
	stages: { [string]: any }, -- stageId -> Config.Stages entry (order)
}

local src: Sources? = nil

-- ---------------------------------------------------------------- sources

local function requireIf(inst: Instance?): any
	if inst and inst:IsA("ModuleScript") then
		return require(inst :: ModuleScript)
	end
	return nil
end

local function kitFolder(): Instance?
	local p = script.Parent
	if p and p:FindFirstChild("Manifest") then
		return p
	end
	return ServerStorage:FindFirstChild("Kit")
end

local function defaultSources(): Sources
	local kit = kitFolder()
	assert(kit, "ServerStorage.Kit not found: sync default.project.json with Rojo")
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	local contracts = shared and shared:FindFirstChild("Contracts")
	local config = shared and shared:FindFirstChild("Config")
	local s: Sources = {
		manifest = requireIf(kit:FindFirstChild("Manifest")),
		kitLoader = requireIf(kit:FindFirstChild("KitLoader")),
		world = requireIf(contracts and contracts:FindFirstChild("World")),
		layouts = {},
		islandFiles = {},
		assemblies = {},
		islands = {},
		stages = {},
	}
	assert(s.manifest, "ServerStorage.Kit.Manifest missing (assets/kit/Manifest.luau)")
	assert(s.kitLoader, "ServerStorage.Kit.KitLoader missing")
	local worldArt = ServerStorage:FindFirstChild("WorldArt")
	local layouts = worldArt and worldArt:FindFirstChild("layouts")
	if layouts then
		for _, island in layouts:GetChildren() do
			local t = {}
			for _, m in island:GetChildren() do
				if m:IsA("ModuleScript") and string.sub(m.Name, 1, 1) ~= "_" then
					t[m.Name] = require(m)
				elseif m:IsA("ModuleScript") and m.Name == "_island" then
					s.islandFiles[island.Name] = require(m)
				end
			end
			s.layouts[island.Name] = t
		end
	end
	local asm = kit:FindFirstChild("Assemblies")
	if asm then
		for _, m in asm:GetChildren() do
			if m:IsA("ModuleScript") then
				s.assemblies[m.Name] = require(m)
			end
		end
	end
	local okI, islands = pcall(requireIf, config and config:FindFirstChild("Islands"))
	if okI and islands then
		for _, isl in islands do
			s.islands[isl.id] = { origin = Vector3.new(isl.origin.x, isl.origin.y, isl.origin.z), cellSize = isl.cellSize }
		end
	end
	local okS, stages = pcall(requireIf, config and config:FindFirstChild("Stages"))
	if okS and stages then
		for _, st in stages do
			s.stages[st.id] = st
		end
	end
	return s
end

local function defaultSourcesSafe(): Sources
	local ok, s = pcall(defaultSources)
	if ok then
		return s
	end
	return { manifest = nil, kitLoader = nil, world = nil, layouts = {}, islandFiles = {}, assemblies = {}, islands = {}, stages = {} } :: any
end

-- Override any input (tests, or layouts that are not synced yet). Missing fields come from the place.
function BuildStages.configure(overrides: { [string]: any }?)
	local s = defaultSourcesSafe()
	for k, v in overrides or {} do
		(s :: any)[k] = v
	end
	src = s
end

local function S(): Sources
	if not src then
		src = defaultSources()
	end
	return src :: Sources
end

local function W(): any
	return S().world
		or {
			Folders = { Islands = "Islands", Stages = "Stages" },
			Streaming = { minRadius = 128, targetRadius = 448 },
		}
end

-- ---------------------------------------------------------------- helpers

local function v3(t: { number }?): Vector3
	if not t then
		return Vector3.zero
	end
	return Vector3.new(t[1] or 0, t[2] or 0, t[3] or 0)
end

local function islandOf(stageId: string): string
	return (string.split(stageId, "_"))[1]
end

local function paletteKey(p: string?): string?
	return if p then string.lower(p) else nil
end

local function mark(inst: Instance)
	inst:SetAttribute("BuiltBy", BUILT_BY)
end

local function newModel(name: string, parent: Instance, streaming: Enum.ModelStreamingMode?): Model
	local m = Instance.new("Model")
	m.Name = name
	if streaming then
		m.ModelStreamingMode = streaming
	end
	mark(m)
	m.Parent = parent
	return m
end

local function invisiblePart(name: string, size: Vector3, cf: CFrame, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Transparency = 1
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Parent = parent
	return p
end

local function tag(inst: Instance, name: string, attrs: { [string]: any }?)
	CollectionService:AddTag(inst, name)
	for k, v in attrs or {} do
		inst:SetAttribute(k, v)
	end
end

local function islandModel(islandId: string): Model
	local world = W()
	local root = workspace:FindFirstChild(world.Folders.Islands)
	if not root then
		root = Instance.new("Folder")
		root.Name = world.Folders.Islands
		root.Parent = workspace
	end
	local isl = root:FindFirstChild(islandId)
	if not isl then
		isl = newModel(islandId, root)
	end
	return isl :: Model
end

local function originOf(islandId: string): Vector3
	local i = S().islands[islandId]
	return if i then i.origin else (ORIGINS[islandId] or Vector3.zero)
end

local function ensureCollisionGroups(stats: any)
	for _, g in { "WorldGround", "WorldProp" } do
		if not PhysicsService:IsCollisionGroupRegistered(g) then
			PhysicsService:RegisterCollisionGroup(g)
			stats.registeredGroups = stats.registeredGroups or {}
			table.insert(stats.registeredGroups, g)
		end
	end
end

local function findLayout(stageId: string): any
	local isl = S().layouts[islandOf(stageId)]
	return isl and isl[stageId]
end

-- spawn a kit piece (or a box for one the manifest lacks); returns the Model
local function spawnPiece(kitId: string, pal: string?, cf: CFrame, parent: Instance, est: { number }?, class: string?): Model
	local s = S()
	if s.manifest and s.kitLoader.asset(s.manifest, kitId) then
		return s.kitLoader.spawn(s.manifest, kitId, pal, cf, parent, {
			placeholder = true,
			collision = false,
			placeholderColour = class and CLASS_COLOURS[class] or nil,
		})
	end
	local size = if est then v3(est) else Vector3.new(4, 4, 4)
	local m = s.kitLoader.missing(kitId, size, cf, parent, class and CLASS_COLOURS[class] or nil)
	if pal then
		m:SetAttribute("Palette", pal)
	end
	return m
end

local function sizeOf(kitId: string): Vector3?
	local s = S()
	local a = s.manifest and s.kitLoader.asset(s.manifest, kitId)
	return if a then v3(a.sizeStuds) else nil
end

-- ---------------------------------------------------------------- collision merging

type Box = { lo: Vector3, hi: Vector3, walkable: boolean }

local function r2(x: number): string
	return string.format("%.2f", x)
end

-- Greedy merge of axis-aligned boxes that share a face exactly (ground tiles: 64 boxes become a handful), so a
-- stage stays inside its 120 collision Parts.
local function mergeAxis(boxes: { Box }, axis: string): { Box }
	local others = if axis == "X" then { "Y", "Z" } else { "X", "Y" }
	local groups: { [string]: { Box } } = {}
	for _, b in boxes do
		local lo: any, hi: any = b.lo, b.hi
		local k = table.concat({
			tostring(b.walkable),
			r2(lo[others[1]]),
			r2(hi[others[1]]),
			r2(lo[others[2]]),
			r2(hi[others[2]]),
		}, "|")
		groups[k] = groups[k] or {}
		table.insert(groups[k], b)
	end
	local out = {}
	for _, g in groups do
		table.sort(g, function(a: any, b: any)
			return a.lo[axis] < b.lo[axis]
		end)
		local cur: any = nil
		for _, b: any in g do
			if cur and math.abs(cur.hi[axis] - b.lo[axis]) < 0.01 then
				local hi = cur.hi
				cur.hi = if axis == "X" then Vector3.new(b.hi.X, hi.Y, hi.Z) else Vector3.new(hi.X, hi.Y, b.hi.Z)
			else
				if cur then
					table.insert(out, cur)
				end
				cur = { lo = b.lo, hi = b.hi, walkable = b.walkable }
			end
		end
		if cur then
			table.insert(out, cur)
		end
	end
	return out
end

local function axisAligned(cf: CFrame): boolean
	local x, y, z = cf:ToOrientation()
	local function q(a: number): boolean
		local d = math.deg(a) % 90
		return d < 0.01 or d > 89.99
	end
	return q(x) and q(y) and q(z)
end

-- ---------------------------------------------------------------- layout format

local function landmarkFor(islandId: string): any
	for _, a in S().assemblies do
		if a.island == islandId or (a.placement and a.placement.island == islandId) then
			return a
		end
	end
	return nil
end

local function landmarkKits(islandId: string): { [string]: boolean }
	local out = {}
	local a = landmarkFor(islandId)
	if a then
		for _, p in a.pieces or {} do
			out[p.kit] = true
		end
		if a.far and a.far.kit then
			out[a.far.kit] = true
		end
	end
	return out
end

-- Same rules as tools/voxel/voxkit/layoutfmt.py: slabs to {tag, c, s} (c = centre), alpha -> alphaSpot,
-- glider -> gliderPad, landmark-assembly pieces left out.
local function normalise(layout: any, islandId: string): any
	local f = table.clone(layout.functional or {})
	local slabs = {}
	for _, list in { layout.collisionSlabs or {}, f.collisionSlabs or {} } do
		for _, sl in list do
			if sl.c then
				table.insert(slabs, { tag = sl.tag, c = sl.c, s = sl.s })
			else
				table.insert(slabs, { tag = sl.tag, c = { sl.p[1], sl.p[2] + sl.size[2] / 2, sl.p[3] }, s = sl.size })
			end
		end
	end
	f.collisionSlabs = nil
	f.alphaSpot = f.alphaSpot or f.alpha
	f.gliderPad = f.gliderPad or f.glider
	local lm = landmarkKits(islandId)
	local pieces, skipped = {}, {}
	for _, pc in layout.pieces or {} do
		if pc.landmarkAssembly == true or pc.role == "landmarkAssembly" or lm[pc.kit] then
			table.insert(skipped, pc.kit)
		else
			table.insert(pieces, pc)
		end
	end
	local out = table.clone(layout)
	out.functional, out.collisionSlabs, out.pieces, out.landmarkSkipped = f, slabs, pieces, skipped
	return out
end

-- ---------------------------------------------------------------- stages

local function quadrantOf(p: Vector3): string
	return (if p.Z < 0 then "N" else "S") .. (if p.X < 0 then "W" else "E")
end

local function roleKit(layout: any, role: string): any
	for _, pc in layout.pieces or {} do
		if pc.role == role then
			return pc
		end
	end
	return nil
end

local function countParts(root: Instance, stats: any)
	local s = S()
	for _, d in root:GetDescendants() do
		if d:IsA("MeshPart") then
			stats.meshParts += 1
			if d.MeshId ~= "" then
				stats.meshIds[d.MeshId] = true
			end
			if d.Material == Enum.Material.Neon then
				stats.neon += 1
			end
			if d.Transparency > 0 then
				stats.transparent += 1
			end
		elseif d:IsA("Model") and d:GetAttribute("KitId") then
			local a = s.manifest and s.kitLoader.asset(s.manifest, d:GetAttribute("KitId"))
			stats.tris += if a then (a.tris or 0) else 0
			if d:GetAttribute("Placeholder") then
				stats.placeholders += 1
				if d:GetAttribute("Missing") then
					stats.missing[d.Name] = true
				end
			end
		end
	end
end

function BuildStages.clearStage(stageId: string)
	local isl = workspace:FindFirstChild(W().Folders.Islands)
	isl = isl and isl:FindFirstChild(islandOf(stageId))
	local stages = isl and isl:FindFirstChild(W().Folders.Stages)
	local old = stages and stages:FindFirstChild(stageId)
	if old and old:GetAttribute("BuiltBy") == BUILT_BY then
		old:Destroy()
	elseif old then
		warn("BuildStages: " .. stageId .. " exists but was not built by this tool; left alone")
	end
end

function BuildStages.buildStage(stageId: string, layoutOverride: any?): (Model, any)
	assert(RunService:IsEdit() or not RunService:IsRunning(), "BuildStages runs in Edit mode only")
	local s = S()
	local raw = layoutOverride or findLayout(stageId)
	assert(raw, "no layout for " .. stageId .. " (assets/world/layouts/" .. islandOf(stageId) .. "/" .. stageId .. ".json)")
	local world = W()
	local islandId = islandOf(stageId)
	local layout = normalise(raw, islandId)
	local cfgStage = s.stages[stageId]
	local pal = paletteKey(layout.palette or (cfgStage and cfgStage.palette))
	local cell = layout.cell or (cfgStage and { cfgStage.cell.col, cfgStage.cell.row }) or { 0, 0 }
	local floorY = layout.floorY or (cfgStage and cfgStage.floorY) or 0
	local origin = originOf(islandId)
	local isf = s.islandFiles[islandId]
	local so = isf and isf.stageOrigins and isf.stageOrigins[stageId] -- island-local, authoritative when present
	local stageCF = if so
		then CFrame.new(origin + v3(so))
		else CFrame.new(origin + Vector3.new(cell[1] * CELL + CELL / 2, floorY, cell[2] * CELL + CELL / 2))
	local stats = {
		stageId = stageId,
		pieces = 0,
		tris = 0,
		meshParts = 0,
		meshIds = {},
		uniqueMeshes = 0,
		collision = 0,
		collisionBoxesBeforeMerge = 0,
		neon = 0,
		transparent = 0,
		functionalParts = 0,
		placeholders = 0,
		slabs = 0,
		landmarkSkipped = #layout.landmarkSkipped,
		missing = {},
		warnings = {},
	}
	ensureCollisionGroups(stats)

	BuildStages.clearStage(stageId)
	local isl = islandModel(islandId)
	local stagesFolder = isl:FindFirstChild(world.Folders.Stages)
	if not stagesFolder then
		stagesFolder = Instance.new("Folder")
		stagesFolder.Name = world.Folders.Stages
		mark(stagesFolder)
		stagesFolder.Parent = isl
	end
	local stage = Instance.new("Model")
	stage.Name = stageId
	mark(stage)
	stage:SetAttribute("StageId", stageId)
	stage:SetAttribute("Order", (cfgStage and cfgStage.order) or layout.order or 0)
	stage:SetAttribute("IslandId", islandId)
	stage:SetAttribute("Palette", layout.palette or (cfgStage and cfgStage.palette) or "")
	stage:SetAttribute("Layout", layout.generator or "hand")
	stage.WorldPivot = stageCF

	local art = Instance.new("Folder")
	art.Name = "Art"
	art.Parent = stage
	local quads: { [string]: Model } = {}
	for _, q in { "NW", "NE", "SW", "SE" } do
		local m = newModel(q, art, Enum.ModelStreamingMode.Atomic)
		local dx = if string.sub(q, 2, 2) == "W" then -32 else 32
		local dz = if string.sub(q, 1, 1) == "N" then -32 else 32
		m.WorldPivot = stageCF * CFrame.new(dx, 0, dz)
		quads[q] = m
	end
	local collision = Instance.new("Folder")
	collision.Name = "Collision"
	collision.Parent = stage
	local func = newModel("Functional", stage, Enum.ModelStreamingMode.Persistent)
	func.WorldPivot = stageCF

	local f = layout.functional or {}
	local function cfAt(p: { number }, yaw: number?): CFrame
		return stageCF * CFrame.new(v3(p)) * CFrame.Angles(0, math.rad(yaw or 0), 0)
	end

	-- functional containers that adopt their role pieces (the rest of the art goes to the quadrants)
	local gate: Model? = nil
	if f.gateIn then
		gate = newModel("Gate", func)
		tag(gate :: Model, "StageGate", { StageId = stageId })
		;(gate :: Model).WorldPivot = cfAt(f.gateIn.p, f.gateIn.yaw)
	end
	local chest: Model? = nil
	local chestPose = f.chest or roleKit(layout, "chest")
	if chestPose then
		chest = newModel("Chest", func)
		tag(chest :: Model, "StageChest", { StageId = stageId })
	end
	local altar: Model? = nil
	local altarPose = f.eggAltar or roleKit(layout, "eggAltar")
	if altarPose then
		altar = newModel("EggAltar", func)
		tag(altar :: Model, "EggAltar", { StageId = stageId })
	end
	local stands: Folder? = nil
	if (f.stands and #f.stands > 0) or roleKit(layout, "stand") then
		stands = Instance.new("Folder")
		;(stands :: Folder).Name = "Stands"
		;(stands :: Folder).Parent = func
	end
	local roleParent: { [string]: Instance? } = { gateIn = gate, chest = chest, eggAltar = altar, stand = stands }
	local standPieces: { { pc: any, model: Model } } = {}

	-- art and collision boxes
	local boxes: { Box } = {}
	local rotated: { { cframe: CFrame, size: Vector3, walkable: boolean } } = {}
	local placed: { [string]: any } = {}
	for i, pc in layout.pieces or {} do
		local cf = cfAt(pc.p, pc.yaw)
		local parent: Instance = roleParent[pc.role or ""] or quads[quadrantOf(v3(pc.p))]
		local m = spawnPiece(pc.kit, pal, cf, parent, pc.est, pc.class)
		if pc.role then
			m:SetAttribute("Role", pc.role)
			placed[pc.role] = pc
			if pc.role == "stand" then
				table.insert(standPieces, { pc = pc, model = m })
			end
		end
		stats.pieces += 1
		if pc.solid ~= false then
			for _, b in s.kitLoader.collisionBoxes(s.manifest, pc.kit, cf) do
				stats.collisionBoxesBeforeMerge += 1
				if axisAligned(b.cframe) then
					local half = b.cframe:VectorToWorldSpace(b.size / 2)
					half = Vector3.new(math.abs(half.X), math.abs(half.Y), math.abs(half.Z))
					table.insert(boxes, { lo = b.cframe.Position - half, hi = b.cframe.Position + half, walkable = b.walkable })
				else
					table.insert(rotated, b)
				end
			end
		end
		if i % YIELD_EVERY == 0 then
			task.wait()
		end
	end

	-- collision Parts: merged boxes plus any rotated ones
	local merged = mergeAxis(mergeAxis(boxes, "X"), "Z")
	local function collisionPart(name: string, size: Vector3, cf: CFrame, walkable: boolean)
		local c = Instance.new("Part")
		c.Name = name
		c.Anchored = true
		c.Size = size
		c.CFrame = cf
		c.Transparency = 1
		c.CanCollide = true
		c.CanQuery = walkable -- spawn and blaster raycasts land on ground, never on props
		c.CanTouch = false
		c.CastShadow = false
		c.CollisionGroup = if walkable then "WorldGround" else "WorldProp"
		c.Parent = collision
		stats.collision += 1
	end
	for _, b in merged do
		collisionPart(if b.walkable then "Ground" else "Prop", b.hi - b.lo, CFrame.new((b.lo + b.hi) / 2), b.walkable)
	end
	for _, b in rotated do
		collisionPart(if b.walkable then "Ground" else "Prop", b.size, b.cframe, b.walkable)
	end
	-- the builders' slabs: ground, terraces, cliff walls and parapets (their pieces are solid = false)
	for _, sl in layout.collisionSlabs do
		local prop = sl.tag ~= nil and string.find(string.lower(sl.tag), "prop") ~= nil
		collisionPart(if prop then "Prop" else "Slab", v3(sl.s), cfAt(sl.c), not prop)
		stats.slabs += 1
	end
	task.wait()

	-- StageZone: 112 x 60 x 112 above floorY - 10 (World.luau)
	local zone = f.stageZone
	local zoneSize = if zone and zone.size then v3(zone.size) else Vector3.new(112, 60, 112)
	local zoneCF = if zone and zone.p then cfAt(zone.p) * CFrame.new(0, zoneSize.Y / 2, 0) else stageCF * CFrame.new(0, -10 + 30, 0)
	tag(invisiblePart("StageZone", zoneSize, zoneCF, func), "StageZone", { StageId = stageId })

	-- spawn zones: p is the bottom centre, like every placement
	for _, z in f.spawnZones or {} do
		local size = v3(z.size)
		tag(invisiblePart("SpawnZone", size, cfAt(z.p, z.yaw) * CFrame.new(0, size.Y / 2, 0), func), "SpawnZone", { StageId = stageId })
	end

	-- waypoint: an 8 x 8 Part whose top is the pad top
	if f.waypoint then
		local wp = placed.waypoint
		local base = if wp then v3(wp.p) else v3(f.waypoint)
		local h = if wp then (sizeOf(wp.kit) or Vector3.new(8, 1, 8)).Y else 0
		local top = Vector3.new(f.waypoint[1], base.Y + h, f.waypoint[3])
		tag(invisiblePart("Waypoint", Vector3.new(8, 1, 8), stageCF * CFrame.new(top - Vector3.new(0, 0.5, 0)), func), "Waypoint", { StageId = stageId })
	end

	-- gate: arch (adopted above), Barrier anchor in the passage, Sign facing the approach
	if gate and f.gateIn then
		local gcf = cfAt(f.gateIn.p, f.gateIn.yaw)
		if not placed.gateIn then
			table.insert(stats.warnings, "gateIn has no arch piece in the layout (role gateIn)")
		end
		invisiblePart("Barrier", Vector3.new(16, 20, 1), gcf * CFrame.new(0, 10, 0), gate :: Model)
		local gp = v3(f.gateIn.p)
		local out = Vector3.new(gp.X, 0, gp.Z)
		out = if out.Magnitude > 1 then out.Unit else gcf.LookVector
		local side = out:Cross(Vector3.yAxis).Unit
		local signPos = (stageCF * CFrame.new(gp + out * 3 + side * 21)).Position
		local signCF = CFrame.lookAt(signPos, signPos + stageCF:VectorToWorldSpace(out)) -- front (-Z) faces the approach
		local signKit = f.sign and f.sign.kit or DEFAULT_KIT.sign
		spawnPiece(signKit, pal, signCF, gate :: Model, { 10, 10, 2.5 }, "gate")
		local a = s.manifest and s.kitLoader.asset(s.manifest, signKit)
		local plate = a and a.sockets and a.sockets.plateFront
		local pw, ph = 7, 4.5
		local pc = Vector3.new(0, 6.75, -1.25)
		if plate then
			pw, ph = plate.sizeStuds[1], plate.sizeStuds[2]
			pc = v3(plate.centreStuds)
		end
		local sign = invisiblePart("Sign", Vector3.new(pw, ph, 0.2), signCF * CFrame.new(pc + Vector3.new(0, 0, 0.05)), gate :: Model)
		local gui = Instance.new("SurfaceGui")
		gui.Name = "SignGui"
		gui.Face = Enum.NormalId.Front
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 50
		gui.LightInfluence = 0
		gui.Parent = sign -- Interface fills it (gate sign UI)
	end

	-- prompt Part for chest and altar models (World systems sets the prompt text from UI copy)
	local function promptPart(model: Model, at: CFrame, size: Vector3)
		local p = invisiblePart("Prompt", size, at * CFrame.new(0, size.Y / 2, 0), model)
		local pr = Instance.new("ProximityPrompt")
		pr.RequiresLineOfSight = false
		pr.MaxActivationDistance = 10
		pr.Parent = p
		model.PrimaryPart = p
		model.WorldPivot = at
	end
	if chest then
		local pc = placed.chest
		local at = if pc then cfAt(pc.p, pc.yaw) else cfAt(chestPose.p, chestPose.yaw)
		if not pc then
			spawnPiece(DEFAULT_KIT.chest, pal, at, chest, { 4.5, 3.5, 3.5 }, "func")
		end
		promptPart(chest, at, Vector3.new(4, 4, 4))
	end
	if altar then
		local pc = placed.eggAltar
		local at = if pc then cfAt(pc.p, pc.yaw) else cfAt(altarPose.p, altarPose.yaw)
		if not pc then
			spawnPiece(altarPose.kit or DEFAULT_KIT.eggAltar, pal, at, altar, { 6, 7.5, 6 }, "func")
		end
		promptPart(altar, at, Vector3.new(6, 6, 6))
	end
	if stands then
		-- functional.stands entries adopt the layout's role "stand" piece at the same spot, else spawn their kit
		for i, st in f.stands or {} do
			local m: Model? = nil
			for _, sp in standPieces do
				if (v3(sp.pc.p) - v3(st.p)).Magnitude < 1.5 then
					m = sp.model
				end
			end
			if not m then
				local kitId = st.kit or string.format(DEFAULT_KIT.stand, math.clamp(i, 1, 4))
				m = spawnPiece(kitId, pal, cfAt(st.p, st.yaw), stands, { 6, 8, 6 }, "func")
			end
			tag(m :: Model, "UpgradeStand", if st.upgradeId then { UpgradeId = st.upgradeId } else nil)
		end
		for _, sp in standPieces do
			CollectionService:AddTag(sp.model, "UpgradeStand")
		end
	end

	-- bounce pads and glider pad: functional Part on the pad top; art is the layout's role piece at that spot, else
	-- the default kit piece. Role pieces with no functional entry get one (bounce pads launch straight up at 70).
	local function rolePieceAt(role: string, p: { number }): any
		for _, pc in layout.pieces or {} do
			if pc.role == role and (Vector3.new(pc.p[1], 0, pc.p[3]) - Vector3.new(p[1], 0, p[3])).Magnitude < 1.5 then
				return pc
			end
		end
		return nil
	end
	local function padTop(p: { number }, yaw: number?, role: string, kitId: string): CFrame
		local pc = rolePieceAt(role, p)
		local cf = if pc then cfAt(pc.p, pc.yaw) else cfAt(p, yaw)
		kitId = if pc then pc.kit else kitId
		if not pc then
			spawnPiece(kitId, pal, cf, quads[quadrantOf(v3(p))], nil, "func")
		end
		local a = s.manifest and s.kitLoader.asset(s.manifest, kitId)
		local h = if a then (a.groundY or a.sizeStuds[2]) else 1
		return cf * CFrame.new(0, h - 0.5, 0)
	end
	local pads = table.clone(f.bouncePads or {})
	for _, pc in layout.pieces or {} do
		if pc.role == "bouncePad" then
			local has = false
			for _, bp in pads do
				if (Vector3.new(pc.p[1], 0, pc.p[3]) - Vector3.new(bp.p[1], 0, bp.p[3])).Magnitude < 1.5 then
					has = true
				end
			end
			if not has then
				table.insert(pads, { p = pc.p, yaw = pc.yaw, kit = pc.kit })
			end
		end
	end
	for _, bp in pads do
		local part = invisiblePart("BouncePad", Vector3.new(6, 1, 6), padTop(bp.p, bp.yaw, "bouncePad", bp.kit or DEFAULT_KIT.bouncePad), func)
		part.CanTouch = true
		tag(part, "BouncePad", { StageId = stageId, LaunchVelocity = v3(bp.launch or { 0, 70, 0 }) })
	end
	local glider = f.gliderPad or (placed.gliderPad and { p = placed.gliderPad.p, yaw = placed.gliderPad.yaw })
	if glider then
		local part = invisiblePart("GliderPad", Vector3.new(8, 1, 8), padTop(glider.p, glider.yaw, "gliderPad", glider.kit or DEFAULT_KIT.glider), func)
		part.CanTouch = true
		tag(part, "GliderPad", { StageId = stageId })
	end
	-- markers for Creatures (Alpha spawn ring) and the Golden Flock nest; tags requested from the orchestrator
	if f.alphaSpot then
		local a = invisiblePart("AlphaSpot", Vector3.new(4, 1, 4), cfAt(f.alphaSpot.p) * CFrame.new(0, 0.5, 0), func)
		tag(a, "AlphaSpot", { StageId = stageId, Ring = f.alphaSpot.ring })
	end
	local nest = f.flockNest or (placed.flockNest and { p = placed.flockNest.p })
	if nest then
		local n = invisiblePart("FlockNest", Vector3.new(4, 1, 4), cfAt(nest.p) * CFrame.new(0, 0.5, 0), func)
		tag(n, "FlockNest", { StageId = stageId })
	end

	stage.Parent = stagesFolder

	countParts(stage, stats)
	for _ in stats.meshIds do
		stats.uniqueMeshes += 1
	end
	stats.meshIds = nil :: any
	for _, d in func:GetDescendants() do
		if d:IsA("BasePart") then
			stats.functionalParts += 1
		end
	end
	for k, limit in BUDGET do
		local v = (stats :: any)[k]
		if type(v) == "number" and v > limit then
			table.insert(stats.warnings, string.format("%s %d over the stage budget %d", k, v, limit))
		end
	end
	local miss = {}
	for k in stats.missing do
		table.insert(miss, k)
	end
	stats.missing = miss :: any
	return stage, stats
end

-- ---------------------------------------------------------------- landmarks

local function replaceable(isl: Instance, name: string, force: boolean?): boolean
	local old = isl:FindFirstChild(name)
	if not old then
		return true
	end
	if old:GetAttribute("BuiltBy") == BUILT_BY or force then
		old:Destroy()
		return true
	end
	warn("BuildStages: " .. isl.Name .. "." .. name .. " exists and was not built by this tool; pass force to replace it")
	return false
end

-- spawn kit pieces at one anchor and keep only their parts (Landmark children are MeshParts and Col_ parts)
local function adoptParts(kitId: string, pal: string?, anchor: CFrame, into: Model): boolean
	local tmp = Instance.new("Model")
	local m = spawnPiece(kitId, pal, anchor, tmp, nil, "XL")
	local placeholder = m:GetAttribute("Placeholder") == true
	for _, c in m:GetChildren() do
		if c:IsA("BasePart") then
			c:SetAttribute("KitId", kitId)
			if placeholder then
				c:SetAttribute("Placeholder", true)
				CollectionService:AddTag(c, "KitPlaceholder")
			end
			c.Parent = into
		end
	end
	tmp:Destroy()
	return placeholder
end

function BuildStages.buildLandmark(islandId: string, force: boolean?): (Model?, any)
	local a = landmarkFor(islandId)
	if not a then
		warn("BuildStages: no landmark assembly for " .. islandId)
		return nil, nil
	end
	local stats = { landmark = a.landmark, parts = 0, placeholders = 0, collision = 0, warnings = {} }
	ensureCollisionGroups(stats)
	local isl = islandModel(islandId)
	if not (replaceable(isl, "Landmark", force) and replaceable(isl, "LandmarkFar", force)) then
		return nil, stats
	end
	local pl = a.placement or {}
	local anchor = CFrame.new(originOf(islandId) + v3(pl.islandLocal)) * CFrame.Angles(0, math.rad(pl.yaw or 0), 0)
	local pal = paletteKey(a.palette)

	local lod = newModel("Landmark", isl, Enum.ModelStreamingMode.Atomic)
	for _, pc in a.pieces or {} do
		if adoptParts(pc.kit, pal, anchor, lod) then
			stats.placeholders += 1
		end
		task.wait()
	end
	for _, c in a.collision or {} do
		local p: BasePart
		if c.shape == "Wedge" then
			p = Instance.new("WedgePart")
		else
			local part = Instance.new("Part")
			part.Shape = if c.shape == "Cylinder" then Enum.PartType.Cylinder else Enum.PartType.Block
			p = part
		end
		local o = c.orientation or { 0, 0, 0 }
		p.Name = "Col_" .. c.name
		p.Size = v3(c.size)
		p.CFrame = anchor * CFrame.new(v3(c.position)) * CFrame.fromOrientation(math.rad(o[1]), math.rad(o[2]), math.rad(o[3]))
		p.Anchored = true
		p.Transparency = 1
		p.CanCollide = true
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.CollisionGroup = if c.walkable then "WorldGround" else "WorldProp"
		p.Parent = lod
		stats.collision += 1
	end
	lod.WorldPivot = anchor
	stats.parts = #lod:GetChildren()
	tag(lod, "Landmark", { IslandId = islandId, LandmarkId = a.landmark, PartCount = stats.parts })

	local far = newModel("LandmarkFar", isl, Enum.ModelStreamingMode.Persistent)
	if a.far and a.far.kit then
		if adoptParts(a.far.kit, pal, anchor, far) then
			stats.placeholders += 1
		end
		for _, c in far:GetChildren() do
			if c:IsA("BasePart") then
				c.CastShadow = false
			end
		end
	end
	far.WorldPivot = anchor
	tag(far, "LandmarkFar", { IslandId = islandId, LandmarkId = a.landmark })
	return lod, stats
end

-- ---------------------------------------------------------------- island shell

-- Islands.<Island>.Shell from layouts/<Island>/_island.json pieces (island-local, origin = NW corner at the
-- island origin y): role "underside" pieces go to Shell.Underside (Persistent: islands always show as silhouettes);
-- everything else (massif, rim) to one Atomic Model per 128-stud cell. Massif collision is merged into
-- Shell.Collision (WorldGround); the underside never collides.
function BuildStages.buildShell(islandId: string, force: boolean?): (Model?, any)
	local s = S()
	local isf = s.islandFiles[islandId]
	local stats = { island = islandId, pieces = 0, chunks = 0, underside = 0, collision = 0, placeholders = 0, warnings = {} }
	if not (isf and isf.pieces and #isf.pieces > 0) then
		table.insert(stats.warnings, "no _island.json pieces for " .. islandId .. " (nothing to build)")
		return nil, stats
	end
	ensureCollisionGroups(stats)
	local isl = islandModel(islandId)
	if not replaceable(isl, "Shell", force) then
		return nil, stats
	end
	local pal = paletteKey(isf.palette)
	if not pal then
		local first = (s.layouts[islandId] or {})[islandId .. "_01"]
		pal = paletteKey(first and first.palette)
	end
	local origin = CFrame.new(originOf(islandId))
	local shell = newModel("Shell", isl)
	shell.WorldPivot = origin
	local under = newModel("Underside", shell, Enum.ModelStreamingMode.Persistent)
	under.WorldPivot = origin
	local col = Instance.new("Folder")
	col.Name = "Collision"
	col.Parent = shell
	local chunks: { [string]: Model } = {}
	local boxes: { Box } = {}
	for i, pc in isf.pieces do
		local cf = origin * CFrame.new(v3(pc.p)) * CFrame.Angles(0, math.rad(pc.yaw or 0), 0)
		local parent: Model
		if pc.role == "underside" then
			parent = under
			stats.underside += 1
		else
			local cx, cz = math.floor(pc.p[1] / CELL), math.floor(pc.p[3] / CELL)
			local key = string.format("Chunk_%d_%d", cx, cz)
			if not chunks[key] then
				chunks[key] = newModel(key, shell, Enum.ModelStreamingMode.Atomic)
				chunks[key].WorldPivot = origin * CFrame.new(cx * CELL + CELL / 2, 0, cz * CELL + CELL / 2)
				stats.chunks += 1
			end
			parent = chunks[key]
			if pc.solid ~= false then
				for _, b in s.kitLoader.collisionBoxes(s.manifest, pc.kit, cf) do
					if axisAligned(b.cframe) then
						local half = b.cframe:VectorToWorldSpace(b.size / 2)
						half = Vector3.new(math.abs(half.X), math.abs(half.Y), math.abs(half.Z))
						table.insert(boxes, { lo = b.cframe.Position - half, hi = b.cframe.Position + half, walkable = true })
					end
				end
			end
		end
		local m = spawnPiece(pc.kit, pal, cf, parent, pc.est, "border")
		if pc.role then
			m:SetAttribute("Role", pc.role)
		end
		if m:GetAttribute("Placeholder") then
			stats.placeholders += 1
		end
		stats.pieces += 1
		if i % YIELD_EVERY == 0 then
			task.wait()
		end
	end
	for _, b in mergeAxis(mergeAxis(boxes, "X"), "Z") do
		local c = Instance.new("Part")
		c.Name = "Massif"
		c.Anchored = true
		c.Size = b.hi - b.lo
		c.CFrame = CFrame.new((b.lo + b.hi) / 2)
		c.Transparency = 1
		c.CanCollide = true
		c.CanQuery = true
		c.CanTouch = false
		c.CastShadow = false
		c.CollisionGroup = "WorldGround"
		c.Parent = col
		stats.collision += 1
	end
	return shell, stats
end

-- ---------------------------------------------------------------- islands, swaps, streaming

function BuildStages.buildIsland(islandId: string): { any }
	local all = {}
	local ids = {}
	for id in S().layouts[islandId] or {} do
		table.insert(ids, id)
	end
	table.sort(ids)
	for _, id in ids do
		local _, st = BuildStages.buildStage(id)
		table.insert(all, st)
		task.wait()
	end
	local _, shst = BuildStages.buildShell(islandId)
	table.insert(all, shst)
	local _, lst = BuildStages.buildLandmark(islandId)
	if lst then
		table.insert(all, lst)
	end
	return all
end

function BuildStages.buildAll(): { any }
	local all = {}
	for islandId in S().layouts do
		for _, st in BuildStages.buildIsland(islandId) do
			table.insert(all, st)
		end
	end
	return all
end

function BuildStages.clearIsland(islandId: string)
	local root = workspace:FindFirstChild(W().Folders.Islands)
	local isl = root and root:FindFirstChild(islandId)
	if not isl then
		return
	end
	for _, name in { W().Folders.Stages, "Shell", "Landmark", "LandmarkFar" } do
		local c = isl:FindFirstChild(name)
		if c and c:GetAttribute("BuiltBy") == BUILT_BY then
			c:Destroy()
		end
	end
	if isl:GetAttribute("BuiltBy") == BUILT_BY and #isl:GetChildren() == 0 then
		isl:Destroy()
	end
end

-- Replace every KitPlaceholder box whose piece now has meshes in the manifest (after an upload batch and a Rojo
-- sync). Stage pieces are swapped in place; landmarks are rebuilt whole. Returns the number swapped.
function BuildStages.swapPlaceholders(): number
	local s = S()
	local n = 0
	local landmarks: { [string]: boolean } = {}
	for i, m in CollectionService:GetTagged("KitPlaceholder") do
		if m:IsA("Model") and m:IsDescendantOf(workspace) then
			local kitId = m:GetAttribute("KitId")
			local a = s.manifest and s.kitLoader.asset(s.manifest, kitId)
			if a and a.parts[1] and a.parts[1].meshId then
				local new = s.kitLoader.spawn(s.manifest, kitId, m:GetAttribute("Palette"), m.WorldPivot, m.Parent, { placeholder = true, collision = false })
				new:SetAttribute("Role", m:GetAttribute("Role"))
				m:Destroy()
				n += 1
			end
		elseif m:IsA("BasePart") then -- landmark part
			local lm = m.Parent
			local isl = lm and lm.Parent
			if isl and (lm.Name == "Landmark" or lm.Name == "LandmarkFar") then
				landmarks[isl.Name] = true
			end
		end
		if i % YIELD_EVERY == 0 then
			task.wait()
		end
	end
	for islandId in landmarks do
		BuildStages.buildLandmark(islandId)
		n += 1
	end
	return n
end

-- world_spec 3.4 Workspace streaming. Returns the previous values so a test can restore them.
function BuildStages.setStreaming(): { [string]: any }
	local st = W().Streaming
	local prev = {
		StreamingEnabled = workspace.StreamingEnabled,
		StreamingMinRadius = workspace.StreamingMinRadius,
		StreamingTargetRadius = workspace.StreamingTargetRadius,
		StreamOutBehavior = workspace.StreamOutBehavior,
	}
	workspace.StreamingEnabled = true
	workspace.StreamingMinRadius = st.minRadius
	workspace.StreamingTargetRadius = st.targetRadius
	workspace.StreamOutBehavior = Enum.StreamOutBehavior.Opportunistic
	pcall(function()
		prev.ModelStreamingBehavior = (workspace :: any).ModelStreamingBehavior
		;(workspace :: any).ModelStreamingBehavior = Enum.ModelStreamingBehavior.Improved
	end)
	return prev
end

function BuildStages.restoreStreaming(prev: { [string]: any })
	for k, v in prev do
		pcall(function()
			(workspace :: any)[k] = v
		end)
	end
end

return BuildStages
