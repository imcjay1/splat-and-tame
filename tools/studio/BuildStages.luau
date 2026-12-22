--!strict
-- Studio command tool (Edit mode only): builds the world from the normalised layouts and the voxel kit.
--   Workspace.Islands.<IslandId>.Stages.<StageId>  per World.luau StageParts: Art (4 quadrant Models, Atomic),
--     Collision (invisible Parts, WorldGround or WorldProp), Functional (Model, Persistent: StageZone, SpawnZone,
--     Waypoint, Gate with Barrier and Sign, Chest, EggAltar, Stands, BouncePad, GliderPad, AlphaSpot, FlockNest,
--     Summit) with the World tags and attributes;
--   Workspace.Islands.<IslandId>.Shell    Underside and Rim (Persistent: the island's outside, seen from the hub; Rim
--     holds the role "bluff" pieces), one Atomic Model per massif cell, and the island's chunks (massif cells laid
--     out like stages: Art quadrants and Collision, no StageZone);
--   Workspace.Islands.<IslandId>.Landmark (Atomic) and LandmarkFar (Persistent) from the landmark assembly;
--   ReplicatedStorage.WorldLod.<IslandId> the island's coarse far mesh (build.py farlod <Island>), kept out of
--     Workspace so Edit mode never draws it over the island; the client clones it in from afar (FarLodSwap);
--   Workspace.Hub and Workspace.Plots.Plot1..8 from Kit.Layouts.Hub (buildHub; legacy plots are left alone).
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
--   B.buildHub() / B.clearHub()      -- plaza, portals, egg shop, leaderboard, fountain and the 8 plots
--   B.swapPlaceholders()             -- after uploads: real meshes for every KitPlaceholder box
--   B.migrateFarLod()                -- move any old Workspace.Islands.<I>.FarLod into ReplicatedStorage.WorldLod
--   B.buildSkyClouds()               -- ReplicatedStorage.SkyClouds: the voxel cloud templates for the sky under the islands
--   B.clearStage("Meadow_07") / B.clearIsland("Meadow")
--   B.setStreaming()                 -- Workspace streaming per World.Streaming and world_spec 3.4
--
-- Builds yield every few pieces (task.wait) so Studio stays responsive; mesh fetches yield too. Only instances this
-- tool made (attribute BuiltBy = "BuildStages") are ever removed. Never saves; never runs in a live game.

local CollectionService = game:GetService("CollectionService")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
-- QA4: the island portal beacon geometry (pure, shared with the client)
local IslandPortal = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Logic"):WaitForChild("IslandPortal")) :: any
local ServerStorage = game:GetService("ServerStorage")

local BuildStages = {}

local BUILT_BY = "BuildStages"
local CELL = 128
local YIELD_EVERY = 20
-- world_spec 3.4 per-stage budgets (reported, never enforced here: validate_layout.py is the gate)
local BUDGET = { tris = 40000, meshParts = 350, uniqueMeshes = 50, collision = 120, neon = 20, transparent = 30, functionalParts = 30 }
-- fallbacks while Config is not reachable (world_spec 3.2)
local ORIGINS: { [string]: Vector3 } = {
	Meadow = Vector3.new(-368, 0, -1040),
	Candy = Vector3.new(400, 0, -298),
	Crystal = Vector3.new(-320, 0, 400),
	Storm = Vector3.new(-1040, 0, -298),
}
local TURNS: { [string]: number } = { Meadow = 0, Candy = 1, Crystal = 2, Storm = 3 }
-- World.PlotParts (src/Shared/Contracts/World.luau)
local World_PlotParts = { SpawnLocation = "Spawn", Pen = "Pen", StartSpawnZone = "StartSpawnZone", Stands = "Stands" }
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
	hubData: any, -- assets/kit/Layouts/Hub.luau (buildHub)
	upgrades: { string }, -- Config.Upgrades ids by standOrder (1 = nearest the plot spawn)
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
	return {
		manifest = nil, kitLoader = nil, world = nil, islandData = {}, hubData = nil, assemblies = {}, islands = {}, stages = {},
		upgrades = { "FireRate", "BlasterRange", "PaintStrength", "PenSpace" },
	} :: any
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
		if m:IsA("ModuleScript") and m.Name == "Hub" then
			s.hubData = require(m)
		elseif m:IsA("ModuleScript") then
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
			s.islands[isl.id] = { origin = Vector3.new(isl.origin.x, isl.origin.y, isl.origin.z), cellSize = isl.cellSize, turn = isl.turn } :: any
		end
	end
	local okU, upgrades = pcall(requireIf, config and config:FindFirstChild("Upgrades"))
	if okU and type(upgrades) == "table" then
		local list = {}
		for i, u in upgrades :: any do
			if type(u) == "table" and type(u.id) == "string" then
				table.insert(list, { id = u.id, order = u.standOrder or i })
			end
		end
		table.sort(list, function(a, b)
			return a.order < b.order
		end)
		if #list > 0 then
			s.upgrades = {}
			for _, u in list do
				table.insert(s.upgrades, u.id)
			end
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
		or { Folders = { Islands = "Islands", Stages = "Stages", Plots = "Plots" }, Streaming = { minRadius = 128, targetRadius = 448 } }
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

-- ring12: the frame an island's layout is laid down in. Layouts are drawn with stage 1 on the south side and their
-- north-west corner at zero; Config.Islands.turn turns the whole square clockwise about its middle.
local function frameOf(islandId: string): CFrame
	local i: any = S().islands[islandId]
	local turn = (if i then i.turn else nil) or TURNS[islandId] or 0
	local half = Vector3.new(CELL * 2.5, 0, CELL * 2.5)
	return CFrame.new(originOf(islandId) + half) * CFrame.Angles(0, -math.pi / 2 * turn, 0) * CFrame.new(-half)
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
	-- the layout's own collision (stage-local boxes, wedges and cylinders: README "Layout format"). Axis-aligned
	-- boxes join the kit boxes in one merge, so a floor of slabs and walkable kit boxes that share faces becomes
	-- one Part instead of a row of seams (13 Dec 2026: seams between many small boxes made the walk hitch); wedges,
	-- cylinders and turned boxes stay as they are.
	for _, c in collision or {} do
		local cf = areaCF * CFrame.new(v3(c.c)) * CFrame.Angles(0, math.rad(c.yaw or 0), 0)
		stats.layoutCollision += 1
		if (c.shape or "box") == "box" and axisAligned(cf) then
			local half = cf:VectorToWorldSpace(v3(c.s) / 2)
			half = Vector3.new(math.abs(half.X), math.abs(half.Y), math.abs(half.Z))
			table.insert(boxes, { lo = cf.Position - half, hi = cf.Position + half, walkable = (c.group or "WorldGround") == "WorldGround" })
		else
			collisionPart(col, stats, if c.shape == "wedge" then "Wedge" else "Slab", c.shape or "box", v3(c.s), cf, c.group or "WorldGround")
		end
	end
	for _, b in mergeAxis(mergeAxis(boxes, "X"), "Z") do
		collisionPart(col, stats, if b.walkable then "Ground" else "Prop", "box", b.hi - b.lo, CFrame.new((b.lo + b.hi) / 2), if b.walkable then "WorldGround" else "WorldProp")
	end
	for _, b in rotated do
		collisionPart(col, stats, if b.walkable then "Ground" else "Prop", "box", b.size, b.cframe, if b.walkable then "WorldGround" else "WorldProp")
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

-- Pass 11 island11: the island portal arch (functional.islandPortal; Shared/Logic/IslandPortal). Two stone pillars and a
-- lintel with a glowing keystone in the destination island's colour, a neon rim round the doorway, the swirl disc, and
-- the Doorway Part tagged IslandPortal (StageId, To, Back) that the server measures UnlockStage reach from and the
-- client (UI/IslandPortals) watches. A gold Beam from the keystone 400 studs up is the beacon: built disabled, the
-- client turns it on per player (locked: a tall gold beacon; open: a thin thread). The client colours the swirl and
-- adds the particles, the board and the unlock sequence. `at` faces the way the player walks in (toward the waypoint).
local PORTAL_TINT: { [string]: Color3 } = {
	Meadow = Color3.fromRGB(123, 201, 111), Candy = Color3.fromRGB(255, 143, 199),
	Crystal = Color3.fromRGB(154, 216, 255), Storm = Color3.fromRGB(63, 224, 208),
}
local PORTAL_STONE = Color3.fromRGB(236, 226, 205)
local PORTAL_TRIM = Color3.fromRGB(255, 196, 60)
local function buildIslandPortal(func: Instance, at: CFrame, stageId: string, po: any): Model
	local to = tostring(po.to or "")
	local tint = PORTAL_TINT[(string.split(to, "_"))[1]] or PORTAL_TRIM
	local m = newModel("IslandPortal", func)
	local function block(name: string, size: Vector3, offset: Vector3, colour: Color3, material: Enum.Material, collide: boolean): Part
		local b = Instance.new("Part")
		b.Name = name
		b.Anchored = true
		b.Size = size
		b.CFrame = at * CFrame.new(offset)
		b.Color = colour
		b.Material = material
		b.CanCollide = collide
		b.CanQuery = collide
		b.CanTouch = false
		b.CastShadow = material ~= Enum.Material.Neon
		b.TopSurface = Enum.SurfaceType.Smooth
		b.BottomSurface = Enum.SurfaceType.Smooth
		b.Parent = m
		return b
	end
	for _, side in { -1, 1 } do
		local x = side * 7.25
		block("Plinth", Vector3.new(3.6, 1.4, 3.6), Vector3.new(x, 0.7, 0), PORTAL_STONE, Enum.Material.Slate, true)
		block("Pillar", Vector3.new(2.6, 17, 2.6), Vector3.new(x, 9.9, 0), PORTAL_STONE, Enum.Material.Slate, true)
		block("Band", Vector3.new(3, 0.8, 3), Vector3.new(x, 13.5, 0), PORTAL_TRIM, Enum.Material.SmoothPlastic, true)
		block("RimSide", Vector3.new(0.6, 16.6, 0.6), Vector3.new(side * 5.65, 9.3, 0), tint, Enum.Material.Neon, false)
	end
	block("Lintel", Vector3.new(18.5, 2.6, 3.2), Vector3.new(0, 19.7, 0), PORTAL_STONE, Enum.Material.Slate, true)
	block("LintelTrim", Vector3.new(18.9, 0.6, 3.4), Vector3.new(0, 18.4, 0), PORTAL_TRIM, Enum.Material.SmoothPlastic, true)
	block("RimTop", Vector3.new(11.9, 0.6, 0.6), Vector3.new(0, 17.6, 0), tint, Enum.Material.Neon, false)
	local key = block("Keystone", Vector3.new(4, 4, 3.6), Vector3.new(0, 21.6, 0), tint, Enum.Material.Neon, true)
	key.CFrame = key.CFrame * CFrame.Angles(0, 0, math.rad(45))
	local swirl = block("Swirl", Vector3.new(0.3, 11, 11), Vector3.new(0, 9.3, 0), tint, Enum.Material.Neon, false)
	swirl.Shape = Enum.PartType.Cylinder
	swirl.CFrame = at * CFrame.new(0, 9.3, 0) * CFrame.Angles(0, math.rad(90), 0)
	swirl.Transparency = 0.35
	local door = invisiblePart("Doorway", Vector3.new(10, 16, 4), at * CFrame.new(0, 8.6, 0), m)
	tag(door, "IslandPortal", { StageId = stageId, To = to, Back = po.back == true })
	-- QA4: world-vertical ends, set AFTER parenting (the keystone is turned 45 degrees; a WorldPosition set on an
	-- unparented attachment became a tilted local offset: the diagonal streak). Shared/Logic/IslandPortal.BEACON.
	local B = IslandPortal.BEACON
	local e0, e1 = IslandPortal.beaconEnds(key.Position.X, key.Position.Y, key.Position.Z)
	local a0 = Instance.new("Attachment")
	a0.Name = "BeaconFrom"
	a0.Parent = key
	a0.WorldPosition = Vector3.new(e0[1], e0[2], e0[3])
	local a1 = Instance.new("Attachment")
	a1.Name = "BeaconTo"
	a1.Parent = key
	a1.WorldPosition = Vector3.new(e1[1], e1[2], e1[3])
	local beam = Instance.new("Beam")
	beam.Name = "Beacon"
	beam.Attachment0, beam.Attachment1 = a0, a1
	beam.Width0, beam.Width1 = B.width.beacon[1], B.width.beacon[2]
	beam.FaceCamera = true
	beam.LightEmission = 1
	beam.Brightness = B.brightness
	beam.Color = ColorSequence.new(PORTAL_TRIM)
	local kps = {}
	for _, k in B.transparency do
		table.insert(kps, NumberSequenceKeypoint.new(k[1], k[2]))
	end
	beam.Transparency = NumberSequence.new(kps)
	beam.Segments = 1
	beam.Enabled = false
	beam.Parent = key
	m.PrimaryPart = door
	m.WorldPivot = at
	return m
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
	local origin = frameOf(islandId)
	local stageCF = if layout.origin
		then origin * CFrame.new(v3(layout.origin))
		else origin * CFrame.new(Vector3.new(cell[1] * CELL + CELL / 2, floorY, cell[2] * CELL + CELL / 2))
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
	local func = newModel("Functional", stage, Enum.ModelStreamingMode.PersistentPerPlayer) -- Server/World/StagePersist sends each player their own few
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
		-- EggId: the layout's, else Config.Stages eggId (12 Dec: Storm altars carried none)
		tag(altar :: Model, "EggAltar", { StageId = stageId, EggId = f.eggAltar.eggId or (cfg and cfg.eggId) })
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

	-- stands: functional entries adopt the role "stand" piece at the same spot, else spawn their kit (or slot's).
	-- UpgradeId: the entry's upgradeId, else the art's (O_UpgradeStand_<n> shows Config.Upgrades standOrder n),
	-- else the slot's (slot n = standOrder n). A role "stand" piece with no entry takes the next free slot.
	local function upgradeFor(slot: number, kitId: string?): string?
		local n = kitId and tonumber(string.match(kitId, "^O_UpgradeStand_(%d)"))
		return S().upgrades[n or slot]
	end
	local used: { [Instance]: boolean } = {}
	local nextSlot = 1
	for i, st in f.stands or {} do
		local r = rolePiece(placed, "stand", st.p)
		local slot = st.slot or i
		local kitId = if r then r.pc.kit else (st.kit or string.format(DEFAULT_KIT.stand, math.clamp(slot, 1, 4)))
		local m = if r then r.model else spawnPiece(kitId, pal, cfAt(st.p, st.yaw), stands, { 8, 12, 6 }, "func")
		tag(m, "UpgradeStand", { UpgradeId = st.upgradeId or upgradeFor(slot, kitId), Slot = slot, Kit = kitId })
		used[m] = true
		nextSlot = math.max(nextSlot, slot + 1)
	end
	for _, r in placed.stand or {} do
		if not used[r.model] then
			tag(r.model, "UpgradeStand", { UpgradeId = upgradeFor(nextSlot, r.pc.kit), Slot = nextSlot, Kit = r.pc.kit })
			nextSlot += 1
		end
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
		tag(part, "BouncePad", { StageId = stageId, LaunchVelocity = stageCF:VectorToWorldSpace(v3(bp.launch or { 0, 70, 0 })) })
	end
	local gp = rolePiece(placed, "gliderPad", nil)
	local glider = f.gliderPad or (gp and { p = gp.pc.p, yaw = gp.pc.yaw })
	-- pass 11 island11: an island portal replaces the summit glider (QA4: the leftover pad art is gone from those summits)
	if glider and not f.islandPortal then
		local part = invisiblePart("GliderPad", Vector3.new(8, 1, 8), padTop(glider.p, glider.yaw, "gliderPad", glider.kit or DEFAULT_KIT.glider), func)
		part.CanTouch = true
		tag(part, "GliderPad", { StageId = stageId, To = glider.to })
	end
	if f.islandPortal then
		buildIslandPortal(func, cfAt(f.islandPortal.p, f.islandPortal.yaw), stageId, f.islandPortal)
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
	if f.summit then
		local m = invisiblePart("Summit", Vector3.new(8, 1, 8), cfAt(f.summit.p) * CFrame.new(0, 0.5, 0), func)
		tag(m, "Summit", { StageId = stageId, Badge = f.summit.badge })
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
	local origin = frameOf(islandId)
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
	-- the rim (role "bluff": rim cliffs, lips, corners, hangs; no collision) is the island's outside, seen from the
	-- hub: Persistent in Shell.Rim, drawn with the far mesh (FarLodSwap hides the stages and massif cells instead)
	local rim: Model? = nil
	for i, pc in d.massif or {} do
		local cx, cz = math.floor(pc.p[1] / CELL), math.floor(pc.p[3] / CELL)
		local key = string.format("Massif_%d_%d", cx, cz)
		if pc.role == "bluff" then
			if not rim then
				rim = newModel("Rim", shell, Enum.ModelStreamingMode.Persistent)
				;(rim :: Model).WorldPivot = origin
			end
			key = ""
		end
		if key ~= "" and not cells[key] then
			cells[key] = newModel(key, shell, Enum.ModelStreamingMode.Atomic)
			cells[key].WorldPivot = origin * CFrame.new(cx * CELL + CELL / 2, 0, cz * CELL + CELL / 2)
		end
		local cf = origin * CFrame.new(v3(pc.p)) * CFrame.Angles(0, math.rad(pc.yaw or 0), 0)
		spawnPiece(pc.kit, paletteKey(pc.palette) or pal, cf, if key == "" then rim :: Model else cells[key], pc.est, "border")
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
	local anchor = frameOf(islandId) * CFrame.new(v3(pl.islandLocal)) * CFrame.Angles(0, math.rad(pl.yaw or 0), 0)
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

local function worldLodFolder(): Instance
	local name = W().Folders.WorldLod or "WorldLod"
	local f = ReplicatedStorage:FindFirstChild(name)
	if not f then
		f = newFolder(name, ReplicatedStorage)
	end
	return f :: Instance
end

-- Studio-safe migration (13 Dec 2026): far meshes built before the move sat in Workspace.Islands.<I>.FarLod, where
-- Edit mode drew them at full strength over the islands. Moves each one this tool built into
-- ReplicatedStorage.WorldLod.<I> (replacing an older copy there); anything not BuiltBy is left alone with a
-- warning. Idempotent; returns the islands moved.
function BuildStages.migrateFarLod(): { string }
	local moved = {}
	local root = workspace:FindFirstChild(W().Folders.Islands)
	for _, isl in if root then root:GetChildren() else {} do
		local old = isl:FindFirstChild("FarLod")
		if old and old:GetAttribute("BuiltBy") == BUILT_BY then
			local lod = worldLodFolder()
			local prev = lod:FindFirstChild(isl.Name)
			if prev and prev:GetAttribute("BuiltBy") == BUILT_BY then
				prev:Destroy()
				prev = nil
			end
			if prev then
				warn("BuildStages: WorldLod." .. isl.Name .. " exists and was not built by this tool; Workspace FarLod left in place")
			else
				old.Name = isl.Name
				old.Parent = lod
				table.insert(moved, isl.Name)
			end
		elseif old then
			warn("BuildStages: " .. isl.Name .. ".FarLod was not built by this tool; left alone")
		end
	end
	return moved
end

-- ReplicatedStorage.WorldLod.<Island>: the island's coarse top-surface mesh (build.py farlod <Island>, KitId
-- FarLod_<Island>, authored in island-local studs, anchored at the island origin). Not in Workspace: in Edit mode
-- and on the server it would sit over the real stages at full strength and z-fight with them. ReplicatedStorage
-- replicates whole, so every client has it; FarLodSwap clones it into a client-only folder beyond the hide
-- distance and hides the island's own detail meanwhile (README "Island far LOD").
function BuildStages.buildFarLod(islandId: string, force: boolean?): (Model?, any)
	local kitId = "FarLod_" .. islandId
	local stats = { farLod = kitId, parts = 0, placeholder = false, warnings = {} }
	BuildStages.migrateFarLod()
	if not asset(kitId) then
		table.insert(stats.warnings, kitId .. " not in the manifest (python3 tools/voxel/build.py farlod " .. islandId .. ")")
		return nil, stats
	end
	local lod = worldLodFolder()
	if not replaceable(lod, islandId, force) then
		return nil, stats
	end
	local anchor = frameOf(islandId)
	local m = Instance.new("Model")
	m.Name = islandId
	mark(m)
	stats.placeholder = adoptParts(kitId, nil, anchor, m)
	for _, c in m:GetChildren() do
		if c:IsA("BasePart") then
			c.CastShadow = false
			c.CanCollide, c.CanQuery, c.CanTouch = false, false, false
			stats.parts += 1
		end
	end
	m.WorldPivot = anchor
	tag(m, "IslandFarLod", { IslandId = islandId })
	m.Parent = lod
	return m, stats
end

-- ReplicatedStorage.SkyClouds (render6, 14 Dec 2026): one template MeshPart per voxel cloud variant in
-- Config.Lighting.cloudBank (kit clouds K_Cloud_*), for the client's cloud bank under the islands (IslandLighting
-- clones them into Workspace.ClientSkyClouds). RenderFidelity Performance (it cannot be set at run time), no
-- collision, no shadow. Replaces only a folder this tool built.
function BuildStages.buildSkyClouds(force: boolean?): (Folder?, any)
	local stats = { clouds = {}, placeholder = {}, warnings = {} }
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	local config = shared and shared:FindFirstChild("Config")
	local ok, lighting = pcall(requireIf, config and config:FindFirstChild("Lighting"))
	local cb = ok and lighting and lighting.cloudBank
	if not cb or not cb.variants then
		table.insert(stats.warnings, "Config.Lighting.cloudBank.variants missing")
		return nil, stats
	end
	local name = cb.folder or "SkyClouds"
	if not replaceable(ReplicatedStorage, name, force) then
		return nil, stats
	end
	local folder = newFolder(name, ReplicatedStorage)
	for _, kitId in cb.variants do
		if not asset(kitId) then
			table.insert(stats.warnings, kitId .. " not in the manifest")
			continue
		end
		local m = Instance.new("Model")
		local placeholder = adoptParts(kitId, cb.palette, CFrame.new(), m)
		local part: BasePart? = nil
		for _, c in m:GetChildren() do
			if c:IsA("BasePart") and not part then
				part = c
			end
		end
		if part then
			part.Name = kitId
			part.Anchored = true
			part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = false, false, false, false
			if part:IsA("MeshPart") then
				pcall(function()
					(part :: MeshPart).RenderFidelity = Enum.RenderFidelity.Performance
				end)
			end
			part.CFrame = CFrame.new()
			part.Parent = folder
			table.insert(stats.clouds, kitId)
			if placeholder then
				table.insert(stats.placeholder, kitId)
			end
		end
		m:Destroy()
	end
	return folder, stats
end

-- ---------------------------------------------------------------- hub and plots

local function PP(): any
	return W().PlotParts or World_PlotParts
end

local function hubFolderName(): string
	local f = W().Folders
	return f.Hub or "Hub"
end

-- move a placed role piece (matched by position) into a functional container
local function adopt(placed: { [string]: { any } }, role: string, p: { number }?, into: Instance): any
	local r = rolePiece(placed, role, p)
	if r then
		r.model.Parent = into
	end
	return r
end

local function promptOn(model: Model, at: CFrame, size: Vector3)
	local part = invisiblePart("Prompt", size, at * CFrame.new(0, size.Y / 2, 0), model)
	model.PrimaryPart = part
	model.WorldPivot = at
	return part
end

-- tags (list) and attributes (map) a layout entry carries onto a built instance (hub4: functional.markers and
-- functional.interactables; values are strings, numbers or booleans)
local function tagAll(inst: Instance, entry: any)
	for _, t in entry.tags or {} do
		CollectionService:AddTag(inst, t)
	end
	for k, v in entry.attributes or {} do
		inst:SetAttribute(k, v)
	end
end

-- functional.markers: invisible, non-colliding, non-querying Parts (onboarding targets and the like) named, sized and
-- tagged as the layout says, under `parent`
local function buildMarkers(list: { any }?, parent: Instance)
	if not list or #list == 0 then
		return
	end
	local folder = newFolder("Markers", parent)
	for _, mk in list do
		local part = invisiblePart(mk.name or "Marker", v3(mk.size or { 4, 4, 4 }), CFrame.new(v3(mk.p)), folder)
		tagAll(part, mk)
	end
end

-- Workspace.Plots.PlotN (World.PlotParts): Art (one Atomic Model), Spawn (SpawnLocation on the pad top), Pen,
-- StartSpawnZone, Stands (UpgradeStand Models carrying their kit piece), DailyGift, Rebirth, Index.
local function buildPlot(plotsFolder: Instance, pl: any, pal: string?, stats: any): Model?
	local pid = pl.plotId
	local old = plotsFolder:FindFirstChild(pid)
	if old and old:GetAttribute("BuiltBy") ~= BUILT_BY then
		table.insert(stats.warnings, pid .. " exists and was not built by this tool (legacy plot); left alone")
		stats.plotsSkipped += 1
		return nil
	elseif old then
		old:Destroy()
	end
	local c = v3(pl.centre)
	local plotCF = CFrame.new(c) * CFrame.Angles(0, math.rad(pl.yaw or 0), 0)
	local plot = Instance.new("Model")
	plot.Name = pid
	mark(plot)
	plot:SetAttribute("PlotIndex", tonumber(string.match(pid, "%d+")))
	plot.WorldPivot = plotCF
	local function at(p: { number }, yaw: number?): CFrame
		return CFrame.new(v3(p)) * CFrame.Angles(0, math.rad(yaw or 0), 0)
	end

	-- art: plot-local pieces in one Atomic Model (Art.Plot), role pieces adopted below
	local art = newFolder("Art", plot)
	local artModel = newModel("Plot", art, Enum.ModelStreamingMode.Atomic)
	artModel.WorldPivot = plotCF
	local placed: { [string]: { any } } = {}
	for i, pc in pl.pieces or {} do
		local m = spawnPiece(pc.kit, paletteKey(pc.palette) or pal, at(pc.p, pc.yaw), artModel, pc.est, pc.class)
		if pc.role then
			m:SetAttribute("Role", pc.role)
			placed[pc.role] = placed[pc.role] or {}
			table.insert(placed[pc.role], { pc = pc, model = m })
		end
		stats.pieces += 1
		if i % YIELD_EVERY == 0 then
			task.wait()
		end
	end

	buildMarkers(pl.markers, plot)

	-- Spawn: SpawnLocation whose top is the spawn pad top
	if pl.spawn then
		local r = rolePiece(placed, "spawn", pl.spawn.p)
		local a = asset(if r then r.pc.kit else "P_SpawnPad_A")
		local h = if a then (a.groundY or a.sizeStuds[2]) else 1
		local sp = Instance.new("SpawnLocation")
		sp.Name = PP().SpawnLocation
		sp.Anchored = true
		sp.Size = Vector3.new(6, 1, 6)
		sp.CFrame = at(pl.spawn.p, pl.spawn.yaw) * CFrame.new(0, h - 0.5, 0)
		sp.Transparency = 1
		sp.CanCollide = false
		sp.CanQuery = false
		sp.CastShadow = false
		sp.Neutral = true
		sp.Duration = 0
		for _, d in sp:GetChildren() do
			if d:IsA("Decal") then
				d:Destroy()
			end
		end
		sp.Parent = plot
	end
	-- Pen: the fenced lawn, top at the pen p (creatures stand on it)
	if pl.pen then
		local size = v3(pl.pen.size or { 22, 1, 22 })
		local pen = invisiblePart(PP().Pen, size, at(pl.pen.p, pl.pen.yaw) * CFrame.new(0, -size.Y / 2, 0), plot)
		pen.CanQuery = false
	end
	-- StartSpawnZone: p is the zone centre (hub.json), axis-aligned
	if pl.startSpawnZone then
		invisiblePart(PP().StartSpawnZone, v3(pl.startSpawnZone.size), CFrame.new(v3(pl.startSpawnZone.p)), plot)
	end
	-- Stands: upgradeId from the layout, else by distance to the spawn (Config.Upgrades standOrder 1 = nearest)
	local standsF = newFolder(PP().Stands, plot)
	local order = table.clone(pl.stands or {})
	local sp = if pl.spawn then v3(pl.spawn.p) else c
	table.sort(order, function(a, b)
		local da = math.floor((v3(a.p) - sp).Magnitude * 2 + 0.5)
		local db = math.floor((v3(b.p) - sp).Magnitude * 2 + 0.5)
		if da ~= db then
			return da < db
		end
		return (a.slot or 0) < (b.slot or 0)
	end)
	local free = table.clone(S().upgrades)
	for _, st in order do
		if st.upgradeId then
			local k = table.find(free, st.upgradeId)
			if k then
				table.remove(free, k)
			end
		end
	end
	for _, st in order do
		local id = st.upgradeId or table.remove(free, 1)
		local m = newModel((id or ("Slot" .. tostring(st.slot))) .. "Stand", standsF)
		local r = adopt(placed, "stand" .. tostring(st.slot), st.p, m)
		if not r then
			spawnPiece(st.kit or string.format(DEFAULT_KIT.stand, math.clamp(st.slot or 1, 1, 4)), pal, at(st.p, st.yaw), m, { 4, 8, 2 }, "func")
		end
		m.WorldPivot = at(st.p, st.yaw)
		tag(m, "UpgradeStand", { UpgradeId = id, Slot = st.slot, Kit = st.kit })
	end
	-- DailyGift, Rebirth, Index: Model with the World tag, its role piece as art, a Prompt part as anchor
	for _, spec in {
		{ "DailyGift", pl.dailyGift, "dailyGift", "DailyGiftChest", "P_GiftChest_A" },
		{ "Rebirth", pl.rebirth, "rebirth", "RebirthStand", "P_RebirthShrine_A" },
		{ "Index", pl.index, "index", "IndexBoard", "P_IndexBoard_A" },
	} do
		local name, pose, role, tagName, kit = spec[1], spec[2], spec[3], spec[4], spec[5]
		if pose then
			local m = newModel(name, plot)
			if not adopt(placed, role, pose.p, m) then
				spawnPiece(kit, pal, at(pose.p, pose.yaw), m, { 6, 6, 6 }, "func")
			end
			promptOn(m, at(pose.p, pose.yaw), Vector3.new(6, 3, 6))
			tag(m, tagName)
		end
	end
	-- pass 11 QA2: the walk-up Luck stand (W3's LuckService adds the prompt to any BasePart tagged LuckStand; it opens
	-- the odds panel). One tagged prompt part with the trophy art parented UNDER it, so StandGate (which hides the
	-- tagged instance and its descendants) keeps the whole stand absent until FeatureGate "luck_odds" opens. A luck
	-- clover picture floats over it (hidden with it).
	if pl.luckStand then
		local cf = at(pl.luckStand.p, pl.luckStand.yaw)
		local part = invisiblePart("LuckStand", Vector3.new(6, 8, 6), cf * CFrame.new(0, 4, 0), plot)
		local m = newModel("LuckStandArt", part)
		if not adopt(placed, "luckStand", pl.luckStand.p, m) then
			spawnPiece("P_PlotTrophy_A", pal, cf, m, { 5, 8, 5 }, "func")
		end
		m.WorldPivot = cf
		tag(part, "LuckStand", { PlotIndex = plot:GetAttribute("PlotIndex") })
		local okI, Icons7 = pcall(function(): any
			local shared = ReplicatedStorage:FindFirstChild("Shared")
			local ui = shared and shared:FindFirstChild("Ui")
			local mod = ui and ui:FindFirstChild("Icons7")
			return if mod then require(mod :: ModuleScript) else nil
		end)
		local img = if okI and Icons7 then Icons7.get("stat_luck") else ""
		if img ~= "" then
			local bb = Instance.new("BillboardGui")
			bb.Name = "LuckIcon"
			bb.Size = UDim2.fromScale(4, 4)
			bb.StudsOffset = Vector3.new(0, 6.5, 0)
			bb.MaxDistance = 90
			bb.LightInfluence = 0
			local il = Instance.new("ImageLabel")
			il.BackgroundTransparency = 1
			il.Size = UDim2.fromScale(1, 1)
			il.Image = img
			il.ScaleType = Enum.ScaleType.Fit
			il.Parent = bb
			bb.Parent = part
		end
	end
	plot.Parent = plotsFolder
	return plot
end

-- Workspace.Hub (plaza: Art quadrants Atomic, Collision, Underside Persistent, Functional Persistent with Portals
-- (IslandGate Pads), EggShop (EggStand slots), Leaderboard, Fountain and FlockRing, PuffBridge) and
-- Workspace.Plots.Plot1..8 from Kit.Layouts.Hub. Legacy plots (not BuiltBy) are never touched: their PlotN is
-- skipped with a warning (stats.plotsSkipped).
function BuildStages.buildHub(force: boolean?): (Model?, any)
	assert(RunService:IsEdit() or not RunService:IsRunning(), "BuildStages runs in Edit mode only")
	local d = S().hubData
	local stats = newStats("Hub")
	stats.plots, stats.plotsSkipped = 0, 0
	if not d then
		table.insert(stats.warnings, "no hub layout module (assets/kit/Layouts/Hub.luau; run build.py --manifest-only)")
		return nil, stats
	end
	ensureCollisionGroups(stats)
	local pal = paletteKey(d.palette)
	local name = hubFolderName()
	local old = workspace:FindFirstChild(name)
	if old and old:GetAttribute("BuiltBy") ~= BUILT_BY and not force then
		warn("BuildStages: Workspace." .. name .. " exists and was not built by this tool; pass force to replace it")
		return nil, stats
	elseif old then
		old:Destroy()
	end
	local hubCF = CFrame.new() -- hub-local = world (hub.json frame)
	local hub = Instance.new("Model")
	hub.Name = name
	mark(hub)
	hub:SetAttribute("IslandId", "Hub")
	hub:SetAttribute("Palette", d.palette or "")
	hub.WorldPivot = hubCF
	local f = d.functional or {}
	local func = newModel("Functional", hub, Enum.ModelStreamingMode.Persistent)
	local placed = buildArea(hub, hubCF, d.pieces or {}, d.collision, pal, stats, nil)
	for _, b in f.fallBarriers or {} do
		collisionPart(hub:FindFirstChild("Collision") :: Instance, stats, "FallBarrier", "box", v3(b.s), CFrame.new(v3(b.c)), "WorldGround", false)
	end
	task.wait()
	if #(d.shell or {}) > 0 then
		local under = newModel("Underside", hub, Enum.ModelStreamingMode.Persistent)
		for _, pc in d.shell do
			spawnPiece(pc.kit, paletteKey(pc.palette) or pal, CFrame.new(v3(pc.p)) * CFrame.Angles(0, math.rad(pc.yaw or 0), 0), under, pc.est, "shell")
			stats.pieces += 1
		end
	end
	local function at(p: { number }, yaw: number?): CFrame
		return CFrame.new(v3(p)) * CFrame.Angles(0, math.rad(yaw or 0), 0)
	end
	-- isle5: plain coloured ground (paths, kerbs, plot borders): thin, non-colliding plates over the lawn, and the big
	-- name boards (tag BigSign; Client/World/BigSigns writes the words and the picture on both faces)
	local function hexColour(h: string): Color3
		return Color3.fromHex(h)
	end
	if #(f.parts or {}) > 0 then
		local pave = newModel("Paving", hub, Enum.ModelStreamingMode.Persistent)
		for _, q in f.parts do
			local p = Instance.new("Part")
			p.Name = q.name
			p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
			p.Material = (Enum.Material :: any)[q.material or "SmoothPlastic"]
			p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
			p.Color = hexColour(q.colour)
			p.Size = v3(q.s)
			p.CFrame = CFrame.new(v3(q.c))
			p.Parent = pave
		end
	end
	if #(f.signs or {}) > 0 then
		local folder = newModel("BigSigns", hub, Enum.ModelStreamingMode.Persistent)
		for _, q in f.signs do
			local p = Instance.new("Part")
			p.Name = "Sign_" .. q.icon
			p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
			p.Material = Enum.Material.SmoothPlastic
			p.Color = hexColour(q.colour)
			p.Size = Vector3.new(q.size[1], q.size[2], 1)
			p.CFrame = at(q.p, q.yaw)
			p.Parent = folder
			tag(p, "BigSign", { Text = q.text, Icon = q.icon, Colour = q.colour })
		end
	end
	-- portals: the arch piece plus a Pad Part in the passage tagged IslandGate (Travel.luau)
	local portals = newFolder("Portals", func)
	for _, po in f.portals or {} do
		local m = newModel("Portal_" .. tostring(po.islandId), portals)
		adopt(placed, "portal", po.p, m)
		local pad = invisiblePart("Pad", Vector3.new(10, 17, 2), at(po.p, po.yaw) * CFrame.new(0, 8.5, 0), m)
		pad.CanTouch = true
		tag(pad, "IslandGate", { IslandId = po.islandId })
		m.WorldPivot = at(po.p, po.yaw)
	end
	-- egg shop: the shop piece and one EggSlotN Model per egg stand (EggStand, attribute Slot)
	if f.eggShop then
		local shop = newModel("EggShop", func)
		adopt(placed, "eggShop", f.eggShop.p, shop)
		shop.WorldPivot = at(f.eggShop.p, f.eggShop.yaw)
		for _, es in f.eggShop.eggStands or {} do
			local m = newModel("EggSlot" .. tostring(es.slot), shop)
			if not adopt(placed, "eggStand", es.p, m) then
				spawnPiece(DEFAULT_KIT.eggAltar, pal, at(es.p, es.yaw), m, { 6, 6, 6 }, "func")
			end
			promptOn(m, at(es.p, es.yaw), Vector3.new(5, 4, 5))
			tag(m, "EggStand", { Slot = es.slot })
		end
	end
	-- leaderboard (tag Leaderboard, attribute Board), fountain and the Golden Flock ring (tag FlockRing)
	if f.leaderboard then
		local m = newModel("Leaderboard", func)
		local r = adopt(placed, "leaderboard", f.leaderboard.p, m)
		local pivot = at(f.leaderboard.p, f.leaderboard.yaw)
		m.WorldPivot = pivot
		-- Screen: the board's face for the leaderboard SurfaceGui (Face = Front), on the art's plateFront socket
		-- (H_Leaderboard_A: 11 x 6.5 studs, centred 4.75 up on the front face), a hair proud of the mesh
		local a = asset(if r then r.pc.kit else "H_Leaderboard_A")
		local plate = a and a.sockets and a.sockets.plateFront
		local pw, ph, pc = 11, 6.5, Vector3.new(0, 4.75, -1.5)
		if plate then
			pw, ph, pc = plate.sizeStuds[1], plate.sizeStuds[2], v3(plate.centreStuds)
		end
		local screen = Instance.new("Part")
		screen.Name = "Screen"
		screen.Anchored = true
		screen.CanCollide = false
		screen.CanQuery = false
		screen.CanTouch = false
		screen.CastShadow = false
		screen.Material = Enum.Material.SmoothPlastic
		screen.Color = Color3.fromRGB(28, 32, 44)
		screen.Size = Vector3.new(pw, ph, 0.2)
		screen.CFrame = pivot * CFrame.new(pc + Vector3.new(0, 0, -0.1))
		screen:SetAttribute("Face", "Front")
		screen.Parent = m
		tag(m, "Leaderboard", { Board = f.leaderboard.board or "HighestStage" })
	end
	local fountain = rolePiece(placed, "fountain", nil)
	if fountain or f.flockRing then
		local m = newModel("Fountain", func)
		if fountain then
			fountain.model.Parent = m
			m.WorldPivot = at(fountain.pc.p, fountain.pc.yaw)
		end
		if f.flockRing then
			local ring = invisiblePart("FlockRing", Vector3.new(4, 1, 4), at(f.flockRing.p) * CFrame.new(0, 0.5, 0), m)
			tag(ring, "FlockRing", { Radius = f.flockRing.radius })
		end
	end
	-- interactables (hub4): the role piece in its own Model under Functional, an invisible Prompt part as PrimaryPart,
	-- the Model tagged (SkillShrine, FusionForge) for the systems that add their ProximityPrompts
	for _, it in f.interactables or {} do
		local m = newModel(it.name, func)
		adopt(placed, it.role, it.p, m)
		promptOn(m, at(it.p, it.yaw), v3(it.promptSize or { 8, 8, 8 }))
		tagAll(m, it)
	end
	buildMarkers(f.markers, func)
	if f.puffBridge then
		local e = invisiblePart("PuffBridge", Vector3.new(4, 1, 4), at(f.puffBridge.to) * CFrame.new(0, 0.5, 0), func)
		e:SetAttribute("ToStage", f.puffBridge.toStage)
		e:SetAttribute("From", v3(f.puffBridge.from))
	end
	hub.Parent = workspace

	-- plots
	local plotsName = W().Folders.Plots or "Plots"
	local plotsFolder = workspace:FindFirstChild(plotsName)
	if not plotsFolder then
		plotsFolder = newFolder(plotsName, workspace)
	end
	local ids = {}
	for pid in d.plots or {} do
		table.insert(ids, pid)
	end
	table.sort(ids)
	for _, pid in ids do
		if buildPlot(plotsFolder :: Instance, d.plots[pid], pal, stats) then
			stats.plots += 1
		end
		task.wait()
	end
	for _, x in func:GetDescendants() do
		if x:IsA("BasePart") then
			stats.functionalParts += 1
		end
	end
	finishStats(hub, stats, false)
	return hub, stats
end

-- Stand UpgradeIds come from the hub layout (compose writes upgradeId by Config.Upgrades standOrder); the distance
-- rule in buildPlot is only the fallback for a layout without them.
-- Removes the built hub and the plots this tool built (legacy plots stay).
function BuildStages.clearHub()
	local hub = workspace:FindFirstChild(hubFolderName())
	if hub and hub:GetAttribute("BuiltBy") == BUILT_BY then
		hub:Destroy()
	end
	local plots = workspace:FindFirstChild(W().Folders.Plots or "Plots")
	if plots then
		for _, p in plots:GetChildren() do
			if p:GetAttribute("BuiltBy") == BUILT_BY then
				p:Destroy()
			end
		end
		if plots:GetAttribute("BuiltBy") == BUILT_BY and #plots:GetChildren() == 0 then
			plots:Destroy()
		end
	end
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
	warn("BuildStages: " .. islandId .. " rebuilt with its old kit landmark. Now run WorldTools.Finish.run() (centrepieces, plants, shadows)")
	return all
end

function BuildStages.buildAll(): { any }
	local all = {}
	for islandId in S().islandData do
		for _, st in BuildStages.buildIsland(islandId) do
			table.insert(all, st)
		end
	end
	local _, sky = BuildStages.buildSkyClouds()
	table.insert(all, sky)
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
	local lod = ReplicatedStorage:FindFirstChild(W().Folders.WorldLod or "WorldLod")
	local far = lod and lod:FindFirstChild(islandId)
	if far and far:GetAttribute("BuiltBy") == BUILT_BY then
		far:Destroy()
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
			-- far meshes: ReplicatedStorage.WorldLod.<Island>; landmarks: Islands.<Island>.Landmark
			local kind, islandId = owner.Name, (owner.Parent :: Instance).Name
			if (owner.Parent :: Instance).Name == (W().Folders.WorldLod or "WorldLod") then
				kind, islandId = "FarLod", owner.Name
			end
			rebuild[kind] = rebuild[kind] or {}
			rebuild[kind][islandId] = true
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
