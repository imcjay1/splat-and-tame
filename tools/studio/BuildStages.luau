--!strict
-- Studio command tool (Edit mode only): builds the world from the normalised layouts and the voxel kit.
--   Workspace.Islands.<IslandId>.Stages.<StageId>  per World.luau StageParts: Art (4 quadrant Models, Atomic),
--     Collision (invisible Parts, WorldGround or WorldProp), Functional (Model, Persistent: StageZone, SpawnZone,
--     Waypoint, Gate with Barrier and Sign, Chest, EggAltar, Stands, BouncePad, GliderPad, AlphaSpot, FlockNest,
--     Summit) with the World tags and attributes;
--   Workspace.Islands.<IslandId>.Shell    Underside (Persistent), one Atomic Model per massif cell, and the island's
--     chunks (massif cells laid out like stages: Art quadrants and Collision, no StageZone);
--   Workspace.Islands.<IslandId>.Landmark (Atomic) and LandmarkFar (Persistent) from the landmark assembly;
--   Workspace.Islands.<IslandId>.FarLod   (Persistent) the island's coarse far mesh (build.py farlod <Island>).
--
-- Inputs (Rojo, default.project.json): ServerStorage.Kit.Manifest (assets/kit/Manifest.luau), ServerStorage.Kit.
-- Layouts.<Island> (assets/kit/Layouts/<Island>.luau: every layout of the island already normalised by
-- tools/voxel/voxkit/layoutfmt.py, the one schema in tools/voxel/README.md "Layout format"),
-- ServerStorage.Kit.Assemblies, Config.Islands and Config.Stages. A piece with no uploaded mesh yet is a box of its
-- real size tagged KitPlaceholder; swapPlaceholders() replaces the boxes once upload.py records the ids.
--
--   local B = require(game.ServerStorage.Kit.BuildStages)
--   B.buildStage("Meadow_07")        -- (re)build one stage; nothing else is touched
--   B.buildIsland("Meadow")          -- every stage, then Shell, Landmark and FarLod
--   B.buildShell("Meadow") / B.buildLandmark("Meadow") / B.buildFarLod("Meadow") / B.buildAll()
--   B.swapPlaceholders()             -- after uploads: real meshes for every KitPlaceholder box
--   B.clearStage("Meadow_07") / B.clearIsland("Meadow")
--   B.setStreaming()                 -- Workspace streaming per World.Streaming and world_spec 3.4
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
	detail = Color3.fromRGB(180, 160, 140),
	shell = Color3.fromRGB(120, 110, 100),
}

type Sources = {
	manifest: any,
	kitLoader: any,
	world: any,
	islandData: { [string]: any }, -- island -> assets/kit/Layouts/<Island>.luau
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

local function emptySources(): Sources
	return { manifest = nil, kitLoader = nil, world = nil, islandData = {}, assemblies = {}, islands = {}, stages = {} } :: any
end

local function defaultSources(): Sources
	local s = emptySources()
	local kit = kitFolder()
	assert(kit, "ServerStorage.Kit not found: sync default.project.json with Rojo")
	s.manifest = requireIf(kit:FindFirstChild("Manifest"))
	s.kitLoader = requireIf(kit:FindFirstChild("KitLoader"))
	assert(s.manifest, "ServerStorage.Kit.Manifest missing (assets/kit/Manifest.luau)")
	assert(s.kitLoader, "ServerStorage.Kit.KitLoader missing")
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	local contracts = shared and shared:FindFirstChild("Contracts")
	local config = shared and shared:FindFirstChild("Config")
	s.world = requireIf(contracts and contracts:FindFirstChild("World"))
	local lay = kit:FindFirstChild("Layouts")
	for _, m in if lay then lay:GetChildren() else {} do
		if m:IsA("ModuleScript") then
			s.islandData[m.Name] = require(m)
		end
	end
	local asm = kit:FindFirstChild("Assemblies")
	for _, m in if asm then asm:GetChildren() else {} do
		if m:IsA("ModuleScript") then
			s.assemblies[m.Name] = require(m)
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

-- Override any input (tests, or data that is not synced yet). Missing fields come from the place when available.
function BuildStages.configure(overrides: { [string]: any }?)
	local ok, s = pcall(defaultSources)
	local out: Sources = if ok then s else emptySources()
	for k, v in overrides or {} do
		(out :: any)[k] = v
	end
	src = out
end

local function S(): Sources
	if not src then
		src = defaultSources()
	end
	return src :: Sources
end

local function W(): any
	return S().world
		or { Folders = { Islands = "Islands", Stages = "Stages" }, Streaming = { minRadius = 128, targetRadius = 448 } }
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

local function newFolder(name: string, parent: Instance): Folder
	local f = Instance.new("Folder")
	f.Name = name
	mark(f)
	f.Parent = parent
	return f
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

local function asset(kitId: string): any
	local s = S()
	return s.manifest and s.kitLoader.asset(s.manifest, kitId)
end

-- spawn a kit piece (or a box for one the manifest lacks); returns the Model
local function spawnPiece(kitId: string, pal: string?, cf: CFrame, parent: Instance, est: { number }?, class: string?): Model
	local s = S()
	if asset(kitId) then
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
	local a = asset(kitId)
	return if a then v3(a.sizeStuds) else nil
end

-- ---------------------------------------------------------------- collision

type Box = { lo: Vector3, hi: Vector3, walkable: boolean }

local function r2(x: number): string
	return string.format("%.2f", x)
end

-- Greedy merge of axis-aligned boxes that share a face exactly (ground tiles: 64 boxes become a handful).
local function mergeAxis(boxes: { Box }, axis: string): { Box }
	local others = if axis == "X" then { "Y", "Z" } else { "X", "Y" }
	local groups: { [string]: { Box } } = {}
	for _, b in boxes do
		local lo: any, hi: any = b.lo, b.hi
		local k = table.concat({ tostring(b.walkable), r2(lo[others[1]]), r2(hi[others[1]]), r2(lo[others[2]]), r2(hi[others[2]]) }, "|")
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

local function collisionPart(folder: Instance, stats: any, name: string, shape: string, size: Vector3, cf: CFrame, group: string, canQuery: boolean?)
	local c: BasePart
	if shape == "wedge" then
		c = Instance.new("WedgePart") -- default orientation: high side toward +Z (README "Layout format")
	else
		local p = Instance.new("Part")
		p.Shape = if shape == "cylinder" then Enum.PartType.Cylinder else Enum.PartType.Block
		c = p
	end
	c.Name = name
	c.Anchored = true
	c.Size = size
	c.CFrame = cf
	c.Transparency = 1
	c.CanCollide = true
	c.CanQuery = if canQuery == nil then group == "WorldGround" else canQuery -- raycasts land on ground, never props
	c.CanTouch = false
	c.CastShadow = false
	c.CollisionGroup = group
	c.Parent = folder
	stats.collision += 1
end

-- ---------------------------------------------------------------- areas (stages and massif chunks)

local function quadrantOf(p: Vector3): string
	-- by sign, so pieces outside the cell (bluffs, rim falls, clouds) land in the nearest quadrant
	return (if p.Z < 0 then "N" else "S") .. (if p.X < 0 then "W" else "E")
end

-- Art quadrants and Collision for a list of area-local pieces plus the layout's own collision list.
-- roleParent: functional containers that adopt role pieces. Returns placed role pieces (role -> list).
local function buildArea(model: Model, areaCF: CFrame, pieces: { any }, collision: { any }?, pal: string?, stats: any, roleParent: { [string]: Instance }?): { [string]: { any } }
	local art = newFolder("Art", model)
	local quads: { [string]: Model } = {}
	for _, q in { "NW", "NE", "SW", "SE" } do
		local m = newModel(q, art, Enum.ModelStreamingMode.Atomic)
		local dx = if string.sub(q, 2, 2) == "W" then -32 else 32
		local dz = if string.sub(q, 1, 1) == "N" then -32 else 32
		m.WorldPivot = areaCF * CFrame.new(dx, 0, dz)
		quads[q] = m
	end
	local col = newFolder("Collision", model)
	local boxes: { Box } = {}
	local rotated = {}
	local placed: { [string]: { any } } = {}
	for i, pc in pieces do
		local cf = areaCF * CFrame.new(v3(pc.p)) * CFrame.Angles(0, math.rad(pc.yaw or 0), 0)
		local parent: Instance = (roleParent and pc.role and roleParent[pc.role]) or quads[quadrantOf(v3(pc.p))]
		local m = spawnPiece(pc.kit, paletteKey(pc.palette) or pal, cf, parent, pc.est, pc.class)
		if pc.role then
			m:SetAttribute("Role", pc.role)
			placed[pc.role] = placed[pc.role] or {}
			table.insert(placed[pc.role], { pc = pc, model = m })
		end
		stats.pieces += 1
		if pc.boxes then
			for _, b in S().kitLoader.collisionBoxes(S().manifest, pc.kit, cf) do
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
	for _, b in mergeAxis(mergeAxis(boxes, "X"), "Z") do
		collisionPart(col, stats, if b.walkable then "Ground" else "Prop", "box", b.hi - b.lo, CFrame.new((b.lo + b.hi) / 2), if b.walkable then "WorldGround" else "WorldProp")
	end
	for _, b in rotated do
		collisionPart(col, stats, if b.walkable then "Ground" else "Prop", "box", b.size, b.cframe, if b.walkable then "WorldGround" else "WorldProp")
	end
	-- the layout's own collision (stage-local boxes, wedges and cylinders: README "Layout format")
	for _, c in collision or {} do
		local cf = areaCF * CFrame.new(v3(c.c)) * CFrame.Angles(0, math.rad(c.yaw or 0), 0)
		collisionPart(col, stats, if c.shape == "wedge" then "Wedge" else "Slab", c.shape or "box", v3(c.s), cf, c.group or "WorldGround")
		stats.layoutCollision += 1
	end
	return placed
end

local function countParts(root: Instance, stats: any)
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
			local a = asset(d:GetAttribute("KitId"))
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

local function newStats(id: string): any
	return {
		id = id, pieces = 0, tris = 0, meshParts = 0, meshIds = {}, uniqueMeshes = 0, collision = 0,
		collisionBoxesBeforeMerge = 0, layoutCollision = 0, neon = 0, transparent = 0, functionalParts = 0,
		placeholders = 0, landmarkSkipped = 0, missing = {}, warnings = {},
	}
end

local function finishStats(root: Instance, stats: any, budgets: boolean)
	countParts(root, stats)
	for _ in stats.meshIds do
		stats.uniqueMeshes += 1
	end
	stats.meshIds = nil
	local miss = {}
	for k in stats.missing do
		table.insert(miss, k)
	end
	table.sort(miss)
	stats.missing = miss
	if budgets then
		for k, limit in BUDGET do
			local v = stats[k]
			if type(v) == "number" and v > limit then
				table.insert(stats.warnings, string.format("%s %d over the stage budget %d", k, v, limit))
			end
		end
	end
end

-- ---------------------------------------------------------------- stages

local function findLayout(stageId: string): any
	local d = S().islandData[islandOf(stageId)]
	return d and d.stages and d.stages[stageId]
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

local function rolePiece(placed: { [string]: { any } }, role: string, p: { number }?): any
	for _, r in placed[role] or {} do
		if not p or (Vector3.new(r.pc.p[1], 0, r.pc.p[3]) - Vector3.new(p[1], 0, p[3])).Magnitude < 1.5 then
			return r
		end
	end
	return nil
end

function BuildStages.buildStage(stageId: string, layoutOverride: any?): (Model, any)
	assert(RunService:IsEdit() or not RunService:IsRunning(), "BuildStages runs in Edit mode only")
	local s = S()
	local layout = layoutOverride or findLayout(stageId)
	assert(layout, "no layout for " .. stageId .. " (assets/kit/Layouts/" .. islandOf(stageId) .. ".luau; run build.py --manifest-only)")
	local islandId = islandOf(stageId)
	local cfg = s.stages[stageId]
	local pal = paletteKey(layout.palette or (cfg and cfg.palette))
	local cell = layout.cell or (cfg and { cfg.cell.col, cfg.cell.row }) or { 0, 0 }
	local floorY = layout.floorY or (cfg and cfg.floorY) or 0
	local origin = originOf(islandId)
	local stageCF = if layout.origin
		then CFrame.new(origin + v3(layout.origin))
		else CFrame.new(origin + Vector3.new(cell[1] * CELL + CELL / 2, floorY, cell[2] * CELL + CELL / 2))
	local stats = newStats(stageId)
	stats.landmarkSkipped = layout.landmarkSkipped or 0
	ensureCollisionGroups(stats)

	BuildStages.clearStage(stageId)
	local isl = islandModel(islandId)
	local stagesFolder = isl:FindFirstChild(W().Folders.Stages) or newFolder(W().Folders.Stages, isl)
	local stage = Instance.new("Model")
	stage.Name = stageId
	mark(stage)
	stage:SetAttribute("StageId", stageId)
	stage:SetAttribute("Order", (cfg and cfg.order) or 0)
	stage:SetAttribute("IslandId", islandId)
	stage:SetAttribute("Palette", layout.palette or (cfg and cfg.palette) or "")
	stage:SetAttribute("Layout", layout.generator or "hand")
	stage.WorldPivot = stageCF

	local f = layout.functional or {}
	local function cfAt(p: { number }, yaw: number?): CFrame
		return stageCF * CFrame.new(v3(p)) * CFrame.Angles(0, math.rad(yaw or 0), 0)
	end
	local func = newModel("Functional", stage, Enum.ModelStreamingMode.Persistent)
	func.WorldPivot = stageCF

	-- functional containers first, so role pieces are adopted into them
	local roleParent: { [string]: Instance } = {}
	local gate: Model? = nil
	if f.gateIn then
		gate = newModel("Gate", func)
		tag(gate :: Model, "StageGate", { StageId = stageId })
		;(gate :: Model).WorldPivot = cfAt(f.gateIn.p, f.gateIn.yaw)
		roleParent.gateIn = gate :: Model
		roleParent.gateSign = gate :: Model
	end
	local chest: Model? = nil
	if f.chest then
		chest = newModel("Chest", func)
		tag(chest :: Model, "StageChest", { StageId = stageId })
		roleParent.chest = chest :: Model
	end
	local altar: Model? = nil
	if f.eggAltar then
		altar = newModel("EggAltar", func)
		tag(altar :: Model, "EggAltar", { StageId = stageId, EggId = f.eggAltar.eggId })
		roleParent.eggAltar = altar :: Model
	end
	local stands = newFolder("Stands", func)
	roleParent.stand = stands

	local placed = buildArea(stage, stageCF, layout.pieces or {}, layout.collision, pal, stats, roleParent)
	-- fall barriers on the outer rim (spec 3.1): collide, never queried
	for _, b in f.fallBarriers or {} do
		collisionPart(stage:FindFirstChild("Collision") :: Instance, stats, "FallBarrier", "box", v3(b.s), cfAt(b.c), "WorldGround", false)
	end
	task.wait()

	-- StageZone: 112 x 60 x 112 above floorY - 10 (World.luau)
	local zone = f.stageZone
	local zoneSize = if zone and zone.size then v3(zone.size) else Vector3.new(112, 60, 112)
	local zoneCF = if zone and zone.p then cfAt(zone.p) * CFrame.new(0, zoneSize.Y / 2, 0) else stageCF * CFrame.new(0, 20, 0)
	tag(invisiblePart("StageZone", zoneSize, zoneCF, func), "StageZone", { StageId = stageId })
	for _, z in f.spawnZones or {} do -- p is the bottom centre, like every placement
		local size = v3(z.size)
		tag(invisiblePart("SpawnZone", size, cfAt(z.p, z.yaw) * CFrame.new(0, size.Y / 2, 0), func), "SpawnZone", { StageId = stageId })
	end

	-- waypoint: an 8 x 8 Part whose top is the pad top
	if f.waypoint then
		local wp = rolePiece(placed, "waypoint", nil)
		local base = if wp then v3(wp.pc.p) else v3(f.waypoint)
		local h = if wp then (sizeOf(wp.pc.kit) or Vector3.new(8, 1, 8)).Y else 0
		local top = Vector3.new(f.waypoint[1], base.Y + h, f.waypoint[3])
		tag(invisiblePart("Waypoint", Vector3.new(8, 1, 8), stageCF * CFrame.new(top - Vector3.new(0, 0.5, 0)), func), "Waypoint", { StageId = stageId })
	end

	-- gate: arch (adopted), Barrier in the passage, Sign: the layout's gateSign piece or pose, else beside the arch
	if gate and f.gateIn then
		local gcf = cfAt(f.gateIn.p, f.gateIn.yaw)
		if not rolePiece(placed, "gateIn", nil) then
			table.insert(stats.warnings, "gateIn has no arch piece in the layout (role gateIn)")
		end
		invisiblePart("Barrier", Vector3.new(16, 20, 1), gcf * CFrame.new(0, 10, 0), gate :: Model)
		local signPiece = rolePiece(placed, "gateSign", nil)
		local signKit, signCF
		if signPiece then
			signKit, signCF = signPiece.pc.kit, cfAt(signPiece.pc.p, signPiece.pc.yaw)
		elseif f.gateSign then
			signKit, signCF = f.gateSign.kit or DEFAULT_KIT.sign, cfAt(f.gateSign.p, f.gateSign.yaw)
			spawnPiece(signKit, pal, signCF, gate :: Model, { 10, 10, 2.5 }, "gate")
		else
			local gp = v3(f.gateIn.p)
			local out = Vector3.new(gp.X, 0, gp.Z)
			out = if out.Magnitude > 1 then out.Unit else gcf.LookVector
			local side = out:Cross(Vector3.yAxis).Unit
			local pos = (stageCF * CFrame.new(gp + out * 3 + side * 21)).Position
			signKit, signCF = DEFAULT_KIT.sign, CFrame.lookAt(pos, pos + stageCF:VectorToWorldSpace(out)) -- front faces the approach
			spawnPiece(signKit, pal, signCF, gate :: Model, { 10, 10, 2.5 }, "gate")
		end
		local a = asset(signKit)
		local plate = a and a.sockets and a.sockets.plateFront
		local pw, ph, pc = 7, 4.5, Vector3.new(0, 6.75, -1.25)
		if plate then
			pw, ph, pc = plate.sizeStuds[1], plate.sizeStuds[2], v3(plate.centreStuds)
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

	-- chest and altar: the role piece is the art (else the default kit), plus a prompt Part World systems wires up
	local function promptPart(model: Model, at: CFrame, size: Vector3)
		local p = invisiblePart("Prompt", size, at * CFrame.new(0, size.Y / 2, 0), model)
		local pr = Instance.new("ProximityPrompt")
		pr.RequiresLineOfSight = false
		pr.MaxActivationDistance = 10
		pr.Parent = p
		model.PrimaryPart = p
		model.WorldPivot = at
	end
	for _, spec in { { chest, f.chest, "chest", DEFAULT_KIT.chest, Vector3.new(4, 4, 4) }, { altar, f.eggAltar, "eggAltar", DEFAULT_KIT.eggAltar, Vector3.new(6, 6, 6) } } do
		local model, pose, role, kit, size = spec[1], spec[2], spec[3], spec[4], spec[5]
		if model and pose then
			local r = rolePiece(placed, role, nil)
			local at = if r then cfAt(r.pc.p, r.pc.yaw) else cfAt(pose.p, pose.yaw)
			if not r then
				spawnPiece(pose.kit or kit, pal, at, model, nil, "func")
			end
			promptPart(model, at, size)
		end
	end

	-- stands: functional entries adopt the role "stand" piece at the same spot, else spawn their kit (or slot's)
	for i, st in f.stands or {} do
		local r = rolePiece(placed, "stand", st.p)
		local m = if r then r.model else spawnPiece(st.kit or string.format(DEFAULT_KIT.stand, math.clamp(st.slot or i, 1, 4)), pal, cfAt(st.p, st.yaw), stands, { 8, 12, 6 }, "func")
		tag(m, "UpgradeStand", { UpgradeId = st.upgradeId, Slot = st.slot or i })
	end
	for _, r in placed.stand or {} do
		CollectionService:AddTag(r.model, "UpgradeStand")
	end

	-- pads: functional Part on the pad top; art is the role piece at that spot, else the default kit piece
	local function padTop(p: { number }, yaw: number?, role: string, kitId: string): CFrame
		local r = rolePiece(placed, role, p)
		local cf = if r then cfAt(r.pc.p, r.pc.yaw) else cfAt(p, yaw)
		kitId = if r then r.pc.kit else kitId
		if not r then
			local q = v3(p)
			local art = stage:FindFirstChild("Art") :: Instance
			local quad = art:FindFirstChild((if q.Z < 0 then "N" else "S") .. (if q.X < 0 then "W" else "E"))
			spawnPiece(kitId, pal, cf, quad or art, nil, "func")
		end
		local a = asset(kitId)
		local h = if a then (a.groundY or a.sizeStuds[2]) else 1
		return cf * CFrame.new(0, h - 0.5, 0)
	end
	local pads = table.clone(f.bouncePads or {})
	for _, r in placed.bouncePad or {} do -- role pieces with no functional entry launch straight up
		local has = false
		for _, bp in pads do
			if (Vector3.new(r.pc.p[1], 0, r.pc.p[3]) - Vector3.new(bp.p[1], 0, bp.p[3])).Magnitude < 1.5 then
				has = true
			end
		end
		if not has then
			table.insert(pads, { p = r.pc.p, yaw = r.pc.yaw, kit = r.pc.kit })
		end
	end
	for _, bp in pads do
		local part = invisiblePart("BouncePad", Vector3.new(6, 1, 6), padTop(bp.p, bp.yaw, "bouncePad", bp.kit or DEFAULT_KIT.bouncePad), func)
		part.CanTouch = true
		tag(part, "BouncePad", { StageId = stageId, LaunchVelocity = v3(bp.launch or { 0, 70, 0 }) })
	end
	local gp = rolePiece(placed, "gliderPad", nil)
	local glider = f.gliderPad or (gp and { p = gp.pc.p, yaw = gp.pc.yaw })
	if glider then
		local part = invisiblePart("GliderPad", Vector3.new(8, 1, 8), padTop(glider.p, glider.yaw, "gliderPad", glider.kit or DEFAULT_KIT.glider), func)
		part.CanTouch = true
		tag(part, "GliderPad", { StageId = stageId, To = glider.to })
	end
	if f.alphaSpot then
		local a = invisiblePart("AlphaSpot", Vector3.new(4, 1, 4), cfAt(f.alphaSpot.p) * CFrame.new(0, 0.5, 0), func)
		tag(a, "AlphaSpot", { StageId = stageId, Radius = f.alphaSpot.radius })
	end
	local nestPiece = rolePiece(placed, "flockNest", nil)
	local nest = f.flockNest or (nestPiece and { p = nestPiece.pc.p })
	if nest then
		local n = invisiblePart("FlockNest", Vector3.new(4, 1, 4), cfAt(nest.p) * CFrame.new(0, 0.5, 0), func)
		tag(n, "FlockNest", { StageId = stageId })
	end
	if f.summit then -- no World tag yet: a named marker (contract request in the tools4 report)
		local m = invisiblePart("Summit", Vector3.new(8, 1, 8), cfAt(f.summit.p) * CFrame.new(0, 0.5, 0), func)
		m:SetAttribute("StageId", stageId)
		m:SetAttribute("Badge", f.summit.badge)
	end

	stage.Parent = stagesFolder
	for _, d in func:GetDescendants() do
		if d:IsA("BasePart") then
			stats.functionalParts += 1
		end
	end
	finishStats(stage, stats, true)
	return stage, stats
end

-- ---------------------------------------------------------------- island: shell, chunks, landmark, far LOD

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

-- Islands.<Island>.Shell: shell pieces Persistent (undersides, keel, sky clouds; each may carry its own palette),
-- massif pieces in one Atomic Model per 128-stud cell, and the island's chunks built like stages (no StageZone).
function BuildStages.buildShell(islandId: string, force: boolean?): (Model?, any)
	local d = S().islandData[islandId]
	local stats = newStats(islandId .. ".Shell")
	if not d then
		table.insert(stats.warnings, "no layout module for " .. islandId)
		return nil, stats
	end
	if #(d.shell or {}) + #(d.massif or {}) + #(d.chunks or {}) == 0 then
		table.insert(stats.warnings, "_island.json has no shell, massif or chunk pieces")
		return nil, stats
	end
	ensureCollisionGroups(stats)
	local isl = islandModel(islandId)
	if not replaceable(isl, "Shell", force) then
		return nil, stats
	end
	local pal = paletteKey(d.palette)
	local origin = CFrame.new(originOf(islandId))
	local shell = newModel("Shell", isl)
	shell.WorldPivot = origin
	local under = newModel("Underside", shell, Enum.ModelStreamingMode.Persistent)
	under.WorldPivot = origin
	for i, pc in d.shell or {} do -- nobody walks under an island: no collision
		spawnPiece(pc.kit, paletteKey(pc.palette) or pal, origin * CFrame.new(v3(pc.p)) * CFrame.Angles(0, math.rad(pc.yaw or 0), 0), under, pc.est, "shell")
		stats.pieces += 1
		if i % YIELD_EVERY == 0 then
			task.wait()
		end
	end
	local cells: { [string]: Model } = {}
	local boxes: { Box } = {}
	local col = newFolder("Collision", shell)
	for i, pc in d.massif or {} do
		local cx, cz = math.floor(pc.p[1] / CELL), math.floor(pc.p[3] / CELL)
		local key = string.format("Massif_%d_%d", cx, cz)
		if not cells[key] then
			cells[key] = newModel(key, shell, Enum.ModelStreamingMode.Atomic)
			cells[key].WorldPivot = origin * CFrame.new(cx * CELL + CELL / 2, 0, cz * CELL + CELL / 2)
		end
		local cf = origin * CFrame.new(v3(pc.p)) * CFrame.Angles(0, math.rad(pc.yaw or 0), 0)
		spawnPiece(pc.kit, paletteKey(pc.palette) or pal, cf, cells[key], pc.est, "border")
		stats.pieces += 1
		if pc.boxes then
			for _, b in S().kitLoader.collisionBoxes(S().manifest, pc.kit, cf) do
				if axisAligned(b.cframe) then
					local half = b.cframe:VectorToWorldSpace(b.size / 2)
					half = Vector3.new(math.abs(half.X), math.abs(half.Y), math.abs(half.Z))
					table.insert(boxes, { lo = b.cframe.Position - half, hi = b.cframe.Position + half, walkable = true })
				end
			end
		end
		if i % YIELD_EVERY == 0 then
			task.wait()
		end
	end
	for _, b in mergeAxis(mergeAxis(boxes, "X"), "Z") do
		collisionPart(col, stats, "Massif", "box", b.hi - b.lo, CFrame.new((b.lo + b.hi) / 2), "WorldGround")
	end
	for _, ch in d.chunks or {} do
		local m = newModel(ch.id, shell)
		local cf = origin * CFrame.new(v3(ch.origin))
		m.WorldPivot = cf
		buildArea(m, cf, ch.pieces or {}, ch.collision, paletteKey(ch.palette) or pal, stats, nil)
		task.wait()
	end
	finishStats(shell, stats, false)
	return shell, stats
end

local function landmarkFor(islandId: string): any
	local d = S().islandData[islandId]
	local name = d and d.landmark and d.landmark.assembly
	if name and name ~= "" and S().assemblies[name] then
		return S().assemblies[name]
	end
	for _, a in S().assemblies do
		if a.island == islandId or (a.placement and a.placement.island == islandId) then
			return a
		end
	end
	return nil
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
		local o = c.orientation or { 0, 0, 0 }
		local cf = anchor * CFrame.new(v3(c.position)) * CFrame.fromOrientation(math.rad(o[1]), math.rad(o[2]), math.rad(o[3]))
		collisionPart(lod, stats, "Col_" .. c.name, string.lower(c.shape or "block"), v3(c.size), cf, if c.walkable then "WorldGround" else "WorldProp", false)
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

-- Islands.<Island>.FarLod: the island's coarse top-surface mesh (build.py farlod <Island>, KitId FarLod_<Island>,
-- authored in island-local studs), Persistent so the whole island shows from the hub. The client shows it only
-- while the island's stages are streamed out (README "Island far LOD": World systems, like the landmark swap).
function BuildStages.buildFarLod(islandId: string, force: boolean?): (Model?, any)
	local kitId = "FarLod_" .. islandId
	local stats = { farLod = kitId, parts = 0, placeholder = false, warnings = {} }
	if not asset(kitId) then
		table.insert(stats.warnings, kitId .. " not in the manifest (python3 tools/voxel/build.py farlod " .. islandId .. ")")
		return nil, stats
	end
	local isl = islandModel(islandId)
	if not replaceable(isl, "FarLod", force) then
		return nil, stats
	end
	local anchor = CFrame.new(originOf(islandId))
	local m = newModel("FarLod", isl, Enum.ModelStreamingMode.Persistent)
	stats.placeholder = adoptParts(kitId, nil, anchor, m)
	for _, c in m:GetChildren() do
		if c:IsA("BasePart") then
			c.CastShadow = false
			stats.parts += 1
		end
	end
	m.WorldPivot = anchor
	tag(m, "IslandFarLod", { IslandId = islandId })
	return m, stats
end

function BuildStages.buildIsland(islandId: string): { any }
	local all = {}
	local d = S().islandData[islandId]
	local ids = {}
	for id in if d then d.stages else {} do
		table.insert(ids, id)
	end
	table.sort(ids)
	for _, id in ids do
		local _, st = BuildStages.buildStage(id)
		table.insert(all, st)
		task.wait()
	end
	local _, sh = BuildStages.buildShell(islandId)
	table.insert(all, sh)
	local _, lm = BuildStages.buildLandmark(islandId)
	if lm then
		table.insert(all, lm)
	end
	local _, fl = BuildStages.buildFarLod(islandId)
	table.insert(all, fl)
	return all
end

function BuildStages.buildAll(): { any }
	local all = {}
	for islandId in S().islandData do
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
	for _, name in { W().Folders.Stages, "Shell", "Landmark", "LandmarkFar", "FarLod" } do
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
-- sync). Stage and shell pieces are swapped in place; landmarks and far LODs are rebuilt whole.
function BuildStages.swapPlaceholders(): number
	local s = S()
	local n = 0
	local rebuild: { [string]: { [string]: boolean } } = {}
	for i, m in CollectionService:GetTagged("KitPlaceholder") do
		if m:IsA("Model") and m:IsDescendantOf(workspace) then
			local kitId = m:GetAttribute("KitId")
			local a = asset(kitId)
			if a and a.parts[1] and a.parts[1].meshId then
				local new = s.kitLoader.spawn(s.manifest, kitId, m:GetAttribute("Palette"), m.WorldPivot, m.Parent, { placeholder = true, collision = false })
				new:SetAttribute("Role", m:GetAttribute("Role"))
				m:Destroy()
				n += 1
			end
		elseif m:IsA("BasePart") and m.Parent and m.Parent.Parent then
			local owner = m.Parent :: Instance
			rebuild[owner.Name] = rebuild[owner.Name] or {}
			rebuild[owner.Name][(owner.Parent :: Instance).Name] = true
		end
		if i % YIELD_EVERY == 0 then
			task.wait()
		end
	end
	for islandId in (rebuild.Landmark or {}) do
		BuildStages.buildLandmark(islandId)
		n += 1
	end
	for islandId in (rebuild.FarLod or {}) do
		BuildStages.buildFarLod(islandId)
		n += 1
	end
	return n
end

-- world_spec 3.4 Workspace streaming. Returns the previous values so a test can restore them.
function BuildStages.setStreaming(): { [string]: any }
	local st = W().Streaming
	local prev: { [string]: any } = {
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
