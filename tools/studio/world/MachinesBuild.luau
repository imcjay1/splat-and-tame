--!strict
-- Orchestrator Studio tool (Edit mode only), premium12: puts the machines (docs/machines12.md) in the place. Needs the
-- M_ meshes uploaded and Kit.Manifest synced. Idempotent: run it again after any BuildStages rebuild or upload.
--   local M = loadstring(game.ServerStorage.WorldTools.MachinesBuild.Source)()
--   print(M.check())             -- what is missing, before or after
--   print(M.run())               -- everything; M.run("Hub"), M.run("Plots") or M.run("Meadow") for one part
--   print(M.undo())              -- the old art back exactly where it was, the machines gone
-- What it replaces: only the VISIBLE parts of the old kit pieces listed in SWAP. Each goes to
-- ServerStorage.RetiredArt12.Machines with a pointer home. The old piece's Model stays with its tags, attributes and
-- pivot, and so do every prompt, pad and collision part: nothing gameplay uses is touched.
-- What it makes: inside each old piece's Model, one Model tagged Machine12 (attributes Machine, Base) holding the
-- machine's MeshParts at their rest pose, each with Node (its place in MachineSpec.parts), Rel and Size0 for the client.

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local CollectionService = game:GetService("CollectionService")
local PhysicsService = game:GetService("PhysicsService")
local ServerStorage = game:GetService("ServerStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local M = {}
local TAG = "Machine12"
local MINE = "Machines12" -- the folder models for pieces that replace nothing

-- old KitId pattern -> machine. "stand": the upgrade the stand sells names the machine.
local SWAP: { { string } } = {
	{ "^O_UpgradeStand", "stand" }, { "^St_UpgradeStandStorm", "stand" },
	{ "^P_GiftChest", "Gift" }, { "^P_RebirthShrine", "Rebirth" }, { "^P_PlotTrophy", "Luck" }, { "^P_IndexBoard", "Index" },
	{ "^P_NestPedestal", "Nest" }, { "^P_SpawnPad", "SpawnPad" }, { "^H_FusionForge", "Forge" }, { "^H_SkillShrine", "Skill" },
	{ "^H_Portal_Meadow", "PortalMeadow" }, { "^H_Portal_Candy", "PortalCandy" }, { "^H_Portal_Crystal", "PortalCrystal" }, { "^H_Portal_Storm", "PortalStorm" },
	{ "^O_PaintChest", "Chest" }, { "^O_WaypointPad", "Waypoint" }, { "^O_BouncePad", "Bounce" },
}

-- Pieces with no old art under them. Hub floor is y 0.
M.PODIUM = CFrame.new(62, 0, -121) * CFrame.Angles(0, math.pi, 0) -- before the TOP PLAYERS boards at z -137 (ring12), facing the street
local FOUNTAIN = Vector3.new(0, 0, 22)
M.STORE = CFrame.lookAt(Vector3.new(20, 0, 46), Vector3.new(FOUNTAIN.X, 0, FOUNTAIN.Z)) -- the corner of the square, clear of the lantern at (30, 0, 40)
M.STORE_SIDE = 13.5 -- studs from the hero to each small podium beside it
-- What each store podium sells (Config.Products ids): the hero, then the two beside it. UI/Store/Podiums stands the item
-- on it, and takes the whole podium away from a player who may not see it.
M.STORE_ITEMS = { "Rollodillo", "Sledgehog", "MasterpiecePod" }
M.PORTAL_TOP = 29 -- the 3D island names stand on the portals from 29.5

type Ctx = { kit: any, manifest: any, spec: any, logic: any }

local function context(): Ctx
	local kit = ServerStorage:FindFirstChild("Kit") :: any
	assert(kit and kit:FindFirstChild("Manifest") and kit:FindFirstChild("KitLoader"), "ServerStorage.Kit.Manifest and KitLoader: sync Rojo first")
	local scripts = StarterPlayer:FindFirstChild("StarterPlayerScripts") :: any
	local client = scripts and scripts:FindFirstChild("Client")
	local folder = client and client:FindFirstChild("World") and client.World:FindFirstChild("Machines")
	assert(folder, "StarterPlayerScripts.Client.World.Machines: sync Rojo first")
	-- clones, so a fresh sync is never answered from the require cache
	local function fresh(m: ModuleScript): any
		local c = m:Clone()
		local ok, res = pcall(require, c)
		assert(ok, m.Name .. ": " .. tostring(res))
		return res
	end
	return { kit = fresh(kit.KitLoader), manifest = fresh(kit.Manifest), spec = fresh(folder.MachineSpec), logic = fresh(folder.MachineLogic) }
end

local function editOnly()
	local run = game:GetService("RunService")
	assert(run:IsEdit() or not run:IsRunning(), "MachinesBuild runs in Edit mode only")
end

local function store(): Folder
	local root = ServerStorage:FindFirstChild("RetiredArt12")
	if not root then
		root = Instance.new("Folder")
		root.Name = "RetiredArt12"
		root.Parent = ServerStorage
	end
	local mine = (root :: Instance):FindFirstChild("Machines")
	if not mine then
		mine = Instance.new("Folder")
		mine.Name = "Machines"
		mine.Parent = root
	end
	return mine :: Folder
end

local function kindOf(piece: Model): string?
	local id = piece:GetAttribute("KitId")
	if type(id) ~= "string" then
		return nil
	end
	for _, s in SWAP do
		if string.find(id, s[1]) then
			if s[2] ~= "stand" then
				return s[2]
			end
			local node: Instance? = piece
			while node and node ~= Workspace do
				local u = node:GetAttribute("UpgradeId")
				if type(u) == "string" then
					return u
				end
				node = node.Parent
			end
			return nil -- a stand nobody can use: leave it
		end
	end
	return nil
end

-- The old pieces to dress, under the part of the world asked for.
local function pieces(ctx: Ctx, where: string?): { { piece: Model, kind: string, hub: boolean } }
	local out = {}
	local islands = Workspace:FindFirstChild("Islands")
	local roots: { { root: Instance?, hub: boolean, name: string } } = {
		{ root = Workspace:FindFirstChild("Hub"), hub = true, name = "Hub" }, { root = Workspace:FindFirstChild("Plots"), hub = true, name = "Plots" },
	}
	for _, isl in if islands then islands:GetChildren() else {} do
		table.insert(roots, { root = isl, hub = false, name = isl.Name })
	end
	for _, r in roots do
		if r.root and (where == nil or where == r.name) then
			for _, d in r.root:GetDescendants() do
				if d:IsA("Model") then
					local kind = kindOf(d)
					if kind and ctx.spec[kind] then
						table.insert(out, { piece = d, kind = kind, hub = r.hub })
					end
				end
			end
		end
	end
	return out
end

local function retire(piece: Model): number
	local n, to = 0, store()
	for _, d in piece:GetDescendants() do
		local inMachine = false
		local up: Instance? = d.Parent
		while up and up ~= piece do
			if CollectionService:HasTag(up, TAG) then
				inMachine = true
				break
			end
			up = up.Parent
		end
		if d:IsA("BasePart") and d.Transparency < 1 and not inMachine then
			local home = Instance.new("ObjectValue")
			home.Name = "RetiredHome"
			home.Value = d.Parent
			home.Parent = d
			d.Parent = to
			n += 1
		end
	end
	return n
end

local function wipe(parent: Instance)
	for _, c in parent:GetChildren() do
		if c:IsA("Model") and CollectionService:HasTag(c, TAG) then
			c:Destroy()
		end
	end
end

local function v3(a: { number }): Vector3
	return Vector3.new(a[1], a[2], a[3])
end

-- One machine, at rest, built from its kit parts.
local function place(ctx: Ctx, kind: string, base: CFrame, palette: string, parent: Instance, name: string?): Model
	local spec, logic = ctx.spec[kind], ctx.logic
	local model = Instance.new("Model")
	model.Name = name or ("Machine_" .. kind)
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- never half a machine
	model:SetAttribute("Machine", kind)
	model:SetAttribute("Base", base)
	model.WorldPivot = base
	local frames: { CFrame }, first: { [string]: number } = {}, {}
	for i, p in spec.parts do
		local at = p.at or { 0, 0, 0, 0 }
		local anchor = base * CFrame.new(at[1], at[2], at[3]) * CFrame.Angles(0, math.rad(at[4]), 0)
		local built = ctx.kit.spawn(ctx.manifest, p.kit, palette, anchor, model, { collision = false })
		local x, y, z, rx, ry, rz, k = logic.pose(kind, p.name, p.index, 0, 0, 99, 1, 0, 0)
		local joint = v3(p.joint)
		local before = if p.parent then frames[first[p.parent]] else base
		local turned = before * CFrame.new(joint + Vector3.new(x, y, z)) * CFrame.fromEulerAnglesYXZ(rx, ry, rz)
		frames[i] = turned * CFrame.new(-joint)
		first[p.name] = first[p.name] or i
		local size = k or 1
		for _, part in built:GetChildren() do
			if part:IsA("BasePart") then
				local rel = base:ToObjectSpace(part.CFrame)
				part:SetAttribute("Node", i)
				part:SetAttribute("Rel", rel)
				part:SetAttribute("Size0", part.Size)
				part.Size *= size
				part.CFrame = turned * CFrame.new((rel.Position - joint) * size) * rel.Rotation
				if p.name ~= "Body" then
					part.CastShadow = false -- a moving shadow costs a redraw every frame
				elseif kind == "Index" and part.Material ~= Enum.Material.Neon then
					part.Name = "P_IndexBoard_A" -- World/HubSigns writes the word INDEX on the part of this name
				end
				part.Parent = model
			end
		end
		built:Destroy()
	end
	model.Parent = parent
	CollectionService:AddTag(model, TAG)
	return model
end

local function collider(parent: Instance, size: Vector3, cf: CFrame)
	local c = Instance.new("Part")
	c.Name = "Collision"
	c.Anchored, c.Transparency, c.CanCollide, c.CanQuery, c.CanTouch, c.CastShadow = true, 1, true, false, false, false
	c.Size, c.CFrame = size, cf
	if PhysicsService:IsCollisionGroupRegistered("WorldProp") then
		c.CollisionGroup = "WorldProp"
	end
	c.Parent = parent
end

local function holder(parent: Instance): Model
	local old = parent:FindFirstChild(MINE)
	if old then
		old:Destroy()
	end
	local m = Instance.new("Model")
	m.Name = MINE
	m.Parent = parent
	return m
end

-- Kit pieces the machines need that have no mesh in the manifest yet.
local function missing(ctx: Ctx): { string }
	local out, seen = {}, {}
	for _, m in ctx.spec do
		for _, p in m.parts do
			if not seen[p.kit] then
				seen[p.kit] = true
				local a = ctx.kit.asset(ctx.manifest, p.kit)
				local ok = a ~= nil
				for _, q in if a then a.parts else {} do
					ok = ok and q.meshId ~= nil
				end
				if not ok then
					table.insert(out, p.kit)
				end
			end
		end
	end
	table.sort(out)
	return out
end

local function hubPieces(ctx: Ctx): string
	local hub = Workspace:FindFirstChild("Hub")
	if not hub then
		return "no Workspace.Hub"
	end
	local h = holder(hub)
	h.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	place(ctx, "Podium123", M.PODIUM, "hub", h, "Podium123")
	for _, c in { { 28, 1, 8, 0, 0.5 }, { 7, 7, 6.5, 0, 3.5 }, { 6, 5.5, 6.5, 6.5, 2.75 }, { 6, 4.5, 6.5, -6.5, 2.25 } } do
		collider(h, Vector3.new(c[1], c[2], c[3]), M.PODIUM * CFrame.new(c[4], c[5], 0))
	end
	-- the store's three: the hero faces the fountain, a small one either side. Their colliders are INSIDE the podium's own
	-- Model, unlike the other pieces': the client hides a podium by taking its Model away, and the walls must go with it.
	for i, x in { 0, -M.STORE_SIDE, M.STORE_SIDE } do
		local hero = i == 1
		local cf = M.STORE * CFrame.new(x, 0, 0)
		local m = place(ctx, if hero then "StoreA" else "StoreB", cf, "hub", h, if hero then "M_Podium_Store_A" else "M_Podium_Store_B" .. (i - 1))
		m:SetAttribute("StoreItem", M.STORE_ITEMS[i])
		m:SetAttribute("Hero", hero)
		m:SetAttribute("StoreSlot", i)
		CollectionService:AddTag(m, "StorePodium")
		if hero then
			collider(m, Vector3.new(14, 3, 10), cf * CFrame.new(0, 1.5, 0))
			collider(m, Vector3.new(10, 3, 14), cf * CFrame.new(0, 1.5, 0))
		else
			collider(m, Vector3.new(6.6, 2.5, 6.6), cf * CFrame.new(0, 1.25, 0))
		end
	end
	return "podium and 3 store podiums"
end

local function showcases(ctx: Ctx): string
	local n = 0
	for _, spot in CollectionService:GetTagged("PlotShowcaseSpot") do
		local plot: Instance? = spot
		while plot and not (plot.Parent and plot.Parent.Name == "Plots") do
			plot = plot.Parent
		end
		if spot:IsA("BasePart") and plot then
			local h = holder(plot)
			local yaw = spot:GetAttribute("FaceYaw")
			-- a stud back from the marker, off the kerb
			local cf = CFrame.new(spot.Position - Vector3.new(0, spot.Size.Y / 2, 0)) * CFrame.Angles(0, math.rad(if type(yaw) == "number" then yaw else 0), 0) * CFrame.new(0, 0, 1)
			place(ctx, "Showcase", cf, "hub", h, "Showcase")
			collider(h, Vector3.new(6, 1.4, 6), cf * CFrame.new(0, 0.7, 0))
			n += 1
		end
	end
	return n .. " showcases"
end

function M.run(where: string?): string
	editOnly()
	local ctx = context()
	local need = missing(ctx)
	if #need > 0 then
		return "STOPPED, nothing changed. No mesh for " .. #need .. " pieces (upload them, sync the manifest): " .. table.concat(need, ", ")
	end
	pcall(function()
		ChangeHistoryService:SetWaypoint("Before MachinesBuild")
	end)
	local count: { [string]: number }, retired = {}, 0
	for i, p in pieces(ctx, where) do
		local base = p.piece:GetPivot()
		-- old art out only once the new piece stands: an error half way leaves the old one in view
		wipe(p.piece)
		local pal = p.piece:GetAttribute("Palette")
		local own = ctx.spec[p.kind].palette
		place(ctx, p.kind, base, own or (if p.hub or type(pal) ~= "string" then "hub" else pal), p.piece)
		retired += retire(p.piece)
		if p.kind == "Luck" then -- the floating clover picture: the machine is the clover now
			local part = p.piece:FindFirstAncestor("LuckStand")
			local icon = part and part:FindFirstChild("LuckIcon")
			if icon then
				local home = Instance.new("ObjectValue")
				home.Name, home.Value, home.Parent = "RetiredHome", icon.Parent, icon
				icon.Parent = store()
			end
		end
		count[p.kind] = (count[p.kind] or 0) + 1
		if i % 15 == 0 then
			task.wait()
		end
	end
	local out = {}
	for kind, n in count do
		table.insert(out, kind .. " " .. n)
	end
	table.sort(out)
	if where == nil or where == "Hub" then
		table.insert(out, hubPieces(ctx))
	end
	if where == nil or where == "Plots" then
		table.insert(out, showcases(ctx))
	end
	pcall(function()
		ChangeHistoryService:SetWaypoint("MachinesBuild")
	end)
	return string.format("machines: %s. %d old parts in RetiredArt12.Machines", table.concat(out, ", "), retired)
end

function M.check(): string
	local ctx = context()
	local lines = {}
	local function say(s: string)
		table.insert(lines, s)
	end
	local need = missing(ctx)
	say(#need == 0 and "every mesh is uploaded" or ("no mesh for: " .. table.concat(need, ", ")))
	local bare, both = 0, 0
	for _, p in pieces(ctx, nil) do
		local dressed, old = false, false
		for _, c in p.piece:GetChildren() do
			if CollectionService:HasTag(c, TAG) then
				dressed = true
			elseif c:IsA("BasePart") and c.Transparency < 1 then
				old = true
			end
		end
		bare += if dressed then 0 else 1
		both += if dressed and old then 1 else 0
	end
	say(string.format("old pieces still undressed: %d; with old art showing through: %d", bare, both))
	local n = 0
	for _, m in CollectionService:GetTagged(TAG) do
		if m:IsA("Model") and m:IsDescendantOf(Workspace) then
			n += 1
			local kind = m:GetAttribute("Machine")
			local parts, grey = 0, 0
			for _, d in m:GetDescendants() do
				if d:IsA("BasePart") and d.Name ~= "Collision" then -- a store podium carries its own colliders
					parts += 1
					if d:GetAttribute("Rel") == nil or d:GetAttribute("Node") == nil then
						say("part without Rel or Node: " .. d:GetFullName())
					end
					if d:IsA("MeshPart") and d.TextureID == "" and d.Material == Enum.Material.SmoothPlastic and d.Transparency < 0.05 then
						grey += 1
					end
				end
			end
			if parts < #(ctx.spec[kind :: string] or { parts = {} }).parts then
				say("too few parts: " .. m:GetFullName())
			end
			if grey > 0 then
				say(grey .. " parts with no texture: " .. m:GetFullName())
			end
			if string.sub(tostring(kind), 1, 6) == "Portal" then
				local cf, size = m:GetBoundingBox()
				local top = cf.Position.Y + size.Y / 2 - (m:GetAttribute("Base") :: CFrame).Position.Y
				if top > M.PORTAL_TOP + 0.05 then
					say(string.format("%s is %.1f studs tall, over %d", tostring(kind), top, M.PORTAL_TOP))
				end
			end
		end
	end
	say(n .. " machines in the place")
	for _, m in CollectionService:GetTagged("StorePodium") do
		if m:IsDescendantOf(Workspace) and (not table.find(M.STORE_ITEMS, m:GetAttribute("StoreItem")) or m:FindFirstChild("Collision") == nil) then
			say("store podium without its item or colliders: " .. m:GetFullName())
		end
	end
	-- what else stands where the free pieces go (paving, plates and our own parts aside)
	for _, spot in { { "podium", M.PODIUM, Vector3.new(28, 12, 8) }, { "store", M.STORE, Vector3.new(38, 12, 16) } } do
		-- by hand: kit art has CanQuery off, so the engine's own overlap query would call everything clear
		local box, half = (spot[2] :: any) * CFrame.new(0, 7.5, 0), (spot[3] :: any) / 2
		local found = {}
		for _, root in { Workspace:FindFirstChild("Hub"), Workspace:FindFirstChild("Plots") } do
			for _, d in root:GetDescendants() do
				if d:IsA("BasePart") and not d:FindFirstAncestor(MINE) and not d:FindFirstAncestor("Paving") and math.max(d.Size.X, d.Size.Z) < 60 then
					local at = box:PointToObjectSpace(d.Position)
					local r = math.min(d.Size.X, d.Size.Z) / 2
					if math.abs(at.X) < half.X + r and math.abs(at.Z) < half.Z + r and math.abs(at.Y) < half.Y + d.Size.Y / 2 then
						table.insert(found, d:GetFullName())
					end
				end
			end
		end
		say(tostring(spot[1]) .. " spot: " .. (if #found == 0 then "clear" else table.concat(found, ", ")))
	end
	return table.concat(lines, "\n")
end

function M.undo(): string
	editOnly()
	local gone, back, lost = 0, 0, 0
	for _, m in CollectionService:GetTagged(TAG) do
		if m:IsDescendantOf(Workspace) then
			m:Destroy()
			gone += 1
		end
	end
	local hub, plots = Workspace:FindFirstChild("Hub"), Workspace:FindFirstChild("Plots")
	local holders = if plots then plots:GetChildren() else {}
	table.insert(holders, hub :: any)
	for _, p in holders do
		local h = p:FindFirstChild(MINE)
		if h then
			h:Destroy()
		end
	end
	for _, d in store():GetChildren() do
		local home = d:FindFirstChild("RetiredHome")
		local to = if home and home:IsA("ObjectValue") then home.Value else nil
		if home and to and to:IsDescendantOf(game) then
			home:Destroy()
			d.Parent = to
			back += 1
		else
			lost += 1 -- its piece has been rebuilt since: BuildStages already made new art there
		end
	end
	return string.format("%d machines removed, %d old parts back, %d left in RetiredArt12.Machines (their pieces were rebuilt since)", gone, back, lost)
end

return M
