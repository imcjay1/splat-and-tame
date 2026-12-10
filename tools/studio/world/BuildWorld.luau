--!strict
-- Orchestrator Studio tool (Edit mode only): builds the art lead's voxel world JSON (ServerStorage.WorldArt, synced
-- by Rojo from assets/world) onto the grey-box. Every functional part keeps its name, tag and position; grey-box
-- dressing parts it covers are made invisible, never removed. Art goes in an "Art" folder under each island/plot,
-- so a rebuild is: clear(), then run(). Never runs in a live game.
--   require(game.ServerStorage.WorldTools.BuildWorld).run()      -- build everything
--   require(game.ServerStorage.WorldTools.BuildWorld).clear()    -- remove all Art folders, restore grey-box looks

local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Build = {}

local ISLAND_TOP = { Meadow = "6CCB4A", Candy = "FFB3D1", Crystal = "E6F3FF", Storm = "5B6478" }
local DRESSING_SOLID = false -- dressing rings: walk through small props so players never snag

local function art(name: string): any
	local m = (ServerStorage:FindFirstChild("WorldArt") or game:GetService("ServerScriptService").Server:FindFirstChild("_WorldArt"))
	local mod = m and m:FindFirstChild(name)
	if not mod then
		if not string.find(name, "Floor$") then
			warn("[BuildWorld] missing WorldArt." .. name)
		end
		return nil
	end
	return require(mod :: any)
end

local counts = { parts = 0 }

-- Place one JSON prop at an anchor CFrame (front -Z of the prop faces the anchor's -Z).
local function place(name: string, anchor: CFrame, parent: Instance, solid: boolean | (any) -> boolean): Model?
	local data = art(name)
	if not data then
		return nil
	end
	local model = Instance.new("Model")
	model.Name = name
	for i, b in data.boxes do
		local p = Instance.new("Part")
		p.Name = name .. "_" .. i
		p.Anchored = true
		p.Size = Vector3.new(b.size[1], b.size[2], b.size[3])
		p.CFrame = anchor * CFrame.new(b.offset[1], b.offset[2], b.offset[3])
		p.Color = Color3.fromHex(string.sub(b.colour, 2))
		p.Material = if b.material == "Neon" then Enum.Material.Neon else Enum.Material.SmoothPlastic
		-- big Neon tops on the upgrade stands bloom out the screen up close (Test 1): keep Neon for small accents only
		if b.material == "Neon" and string.find(name, "^UpgradeStand") and b.size[1] * b.size[3] >= 4 then
			p.Material = Enum.Material.SmoothPlastic
		end
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.CanCollide = if type(solid) == "function" then solid(b) else solid
		p.CanTouch = false
		p.CanQuery = false -- shots, spawn raycasts and aim never hit art
		p.CastShadow = b.size[1] * b.size[2] * b.size[3] > 1
		p.Parent = model
		counts.parts += 1
	end
	model.Parent = parent
	return model
end

local function artFolder(parent: Instance): Folder
	local f = parent:FindFirstChild("Art")
	if f then
		f:Destroy()
	end
	local nf = Instance.new("Folder")
	nf.Name = "Art"
	nf.Parent = parent
	return nf
end

local function top(part: BasePart): CFrame
	return part.CFrame * CFrame.new(0, part.Size.Y / 2, 0)
end

-- Yaw-only CFrame at pos whose -Z looks toward target (flat).
local function facing(pos: Vector3, target: Vector3): CFrame
	local flat = Vector3.new(target.X, pos.Y, target.Z)
	if (flat - pos).Magnitude < 0.01 then
		return CFrame.new(pos)
	end
	return CFrame.lookAt(pos, flat)
end

local function hide(part: Instance?)
	if part and part:IsA("BasePart") then
		part.Transparency = 1
		part:SetAttribute("GreyBoxHidden", true)
	end
end

local function buildIsland(isl: Model)
	local ground = isl:FindFirstChild("Ground") :: BasePart?
	if not ground then
		return
	end
	local f = artFolder(isl)
	local hex = ISLAND_TOP[isl.Name]
	if hex then
		ground.Color = Color3.fromHex(hex)
		ground.Material = Enum.Material.SmoothPlastic
	end
	local a = top(ground)
	place(isl.Name .. "IslandBody", a, f, true)
	place(isl.Name .. "Dressing", a, f, DRESSING_SOLID)
	if art(isl.Name .. "Floor") then
		place(isl.Name .. "Floor", a, f, false) -- low ground scatter, walk-through
	end
	-- gates: arch passage runs along the prop's Z; gates sit on the X axis, so face the arch toward the island centre
	for _, gname in { "Gate", "ReturnGate" } do
		local g = isl:FindFirstChild(gname) :: BasePart?
		if g then
			local base = top(g)
			local cf = facing(base.Position, ground.Position) * CFrame.Angles(0, math.rad(90), 0)
			place("GateArch_" .. isl.Name, cf, f, true)
		end
	end
	-- egg shop: shop prop behind the stands' centroid, one pedestal per EggStand
	local shop = isl:FindFirstChild("EggShop")
	if shop then
		local stands = {}
		for _, slot in shop:GetChildren() do
			local b = slot:FindFirstChild("Base")
			if b and b:IsA("BasePart") then
				table.insert(stands, b)
			end
		end
		table.sort(stands, function(x, y)
			return x:GetFullName() < y:GetFullName()
		end)
		local sum = Vector3.zero
		for i, s in stands do
			sum += s.Position
			local base = s.CFrame * CFrame.new(0, -s.Size.Y / 2, 0)
			place("EggPedestal_" .. ((i - 1) % 4 + 1), facing(base.Position, ground.Position), f, true)
			hide(s)
			hide((s.Parent :: Instance):FindFirstChild("Sign"))
		end
		if #stands > 0 then
			local c = sum / #stands
			local away = (Vector3.new(c.X, 0, c.Z) - Vector3.new(ground.Position.X, 0, ground.Position.Z)).Unit
			local pos = Vector3.new(c.X, a.Position.Y, c.Z) + away * 9
			place("EggShop", facing(pos, ground.Position), f, true)
		end
	end
end

local function buildPlot(plot: Model)
	local ground = plot:FindFirstChild("Ground") :: BasePart?
	if not ground then
		return
	end
	local f = artFolder(plot)
	ground.Color = Color3.fromHex(ISLAND_TOP.Meadow)
	ground.Material = Enum.Material.SmoothPlastic
	local centre = ground.Position
	place("PlotIslandBody", top(ground), f, true)

	local pen = plot:FindFirstChild("Pen") :: BasePart?
	if pen then
		-- walk-through fence: its corner sits on the spawn-to-bridge walk and snagged players (Test 1 re-test)
		place("PenFence", facing(pen.Position - Vector3.new(0, pen.Size.Y / 2, 0), centre), f, false)
	end
	local bridge = plot:FindFirstChild("Bridge") :: BasePart?
	if bridge then
		local cf = top(bridge)
		-- the prop runs along its Z; align it with the part's longest horizontal axis
		if bridge.Size.X > bridge.Size.Z then
			cf *= CFrame.Angles(0, math.rad(90), 0)
		end
		-- planks stay solid, rails and posts are walk-through so nobody sticks on a post; the grey-box deck still holds you
		place("Bridge", cf, f, function(b)
			return b.size[2] <= 1.2
		end)
	end
	local stands = plot:FindFirstChild("Stands")
	if stands then
		local i = 0
		for _, s in stands:GetChildren() do
			local base = s:FindFirstChild("Base") :: BasePart?
			local sign = s:FindFirstChild("Sign") :: BasePart?
			if base then
				i += 1
				local pos = base.Position - Vector3.new(0, base.Size.Y / 2, 0)
				-- stand prop has its sign frame on +Z: point -Z away from the grey-box sign
				local away = if sign then pos + (pos - sign.Position) else centre
				place("UpgradeStand_" .. ((i - 1) % 4 + 1), facing(pos, away), f, true)
				hide(base)
				hide(sign)
			end
		end
	end
	for _, spec in { { "DailyGift", "GiftChest" }, { "Rebirth", "RebirthShrine" }, { "Index", "IndexBoard" } } do
		local m = plot:FindFirstChild(spec[1])
		local base = m and m:FindFirstChild("Base") :: BasePart?
		if base then
			local pos = base.Position - Vector3.new(0, base.Size.Y / 2, 0)
			local cf = facing(pos, centre)
			if spec[2] == "IndexBoard" then
				cf *= CFrame.Angles(0, math.pi, 0) -- the board's painted face is its +Z side (Test 2 early run)
			end
			place(spec[2], cf, f, true)
			hide(base)
			hide(m:FindFirstChild("Sign"))
		end
	end
	local ladder = plot:FindFirstChild("SkyLadder")
	local pad = ladder and ladder:FindFirstChild("Pad") :: BasePart?
	if pad then
		place("SkyLadder", facing(pad.Position - Vector3.new(0, pad.Size.Y / 2, 0), centre), f, true)
	end
end

local function buildClouds()
	local old = workspace:FindFirstChild("SkyArt")
	if old then
		old:Destroy()
	end
	local f = Instance.new("Folder")
	f.Name = "SkyArt"
	f.Parent = workspace
	local rng = Random.new(23122026)
	for i = 1, 22 do
		local angle = rng:NextNumber(0, math.pi * 2)
		local r = rng:NextNumber(260, 420)
		local y = rng:NextNumber(-40, 240)
		local cf = CFrame.new(math.cos(angle) * r, y, math.sin(angle) * r) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
		place("Cloud" .. ((i - 1) % 6 + 1), cf, f, false)
	end
end

function Build.run(): string
	assert(not RunService:IsRunning(), "BuildWorld runs in Edit mode only")
	counts.parts = 0
	for _, isl in workspace.Islands:GetChildren() do
		if isl:IsA("Model") then
			buildIsland(isl)
		end
	end
	for _, plot in workspace.Plots:GetChildren() do
		if plot:IsA("Model") then
			buildPlot(plot)
		end
	end
	buildClouds()
	return "BuildWorld: " .. counts.parts .. " parts"
end

-- Incremental: (re)place only the island floor scatter and the Daily Gift chests, leaving the rest of the Art alone.
function Build.floorsAndChests(): string
	assert(not RunService:IsRunning(), "BuildWorld runs in Edit mode only")
	counts.parts = 0
	for _, isl in workspace.Islands:GetChildren() do
		local ground = isl:FindFirstChild("Ground") :: BasePart?
		local f = isl:FindFirstChild("Art")
		if ground and f then
			local old = f:FindFirstChild(isl.Name .. "Floor")
			if old then
				old:Destroy()
			end
			if art(isl.Name .. "Floor") then
				place(isl.Name .. "Floor", top(ground), f, false)
			end
		end
	end
	for _, plot in workspace.Plots:GetChildren() do
		local f = plot:FindFirstChild("Art")
		local ground = plot:FindFirstChild("Ground") :: BasePart?
		local gift = plot:FindFirstChild("DailyGift")
		local base = gift and gift:FindFirstChild("Base") :: BasePart?
		if f and ground and base then
			local old = f:FindFirstChild("GiftChest")
			if old then
				old:Destroy()
			end
			place("GiftChest", facing(base.Position - Vector3.new(0, base.Size.Y / 2, 0), ground.Position), f, true)
		end
	end
	return "floors and chests: " .. counts.parts .. " parts"
end

-- Incremental: spawn pads, pen floors and gate rune pads (the last grey-box leftovers), plus a fresh island floor pass.
function Build.leftovers(): string
	assert(not RunService:IsRunning(), "BuildWorld runs in Edit mode only")
	counts.parts = 0
	local function replace(f: Instance, name: string)
		for _, c in f:GetChildren() do
			if c.Name == name then
				c:Destroy()
			end
		end
	end
	for _, plot in workspace.Plots:GetChildren() do
		local f = plot:FindFirstChild("Art")
		local ground = plot:FindFirstChild("Ground") :: BasePart?
		if f and ground then
			local spawn = plot:FindFirstChild("Spawn") :: BasePart?
			if spawn then
				replace(f, "SpawnPad")
				place("SpawnPad", facing(top(spawn).Position, ground.Position), f, false)
			end
			local pen = plot:FindFirstChild("Pen") :: BasePart?
			if pen then
				replace(f, "PenFloor")
				place("PenFloor", facing(top(pen).Position, ground.Position), f, false)
			end
		end
	end
	for _, isl in workspace.Islands:GetChildren() do
		local f = isl:FindFirstChild("Art")
		local ground = isl:FindFirstChild("Ground") :: BasePart?
		if f and ground then
			replace(f, "GatePad_" .. isl.Name)
			for _, gname in { "Gate", "ReturnGate" } do
				local g = isl:FindFirstChild(gname) :: BasePart?
				if g then
					place("GatePad_" .. isl.Name, facing(top(g).Position, ground.Position), f, false)
				end
			end
			replace(f, isl.Name .. "Floor")
			if art(isl.Name .. "Floor") then
				place(isl.Name .. "Floor", top(ground), f, false)
			end
		end
	end
	return "leftovers: " .. counts.parts .. " parts"
end

function Build.clear(): string
	assert(not RunService:IsRunning(), "BuildWorld runs in Edit mode only")
	local n = 0
	for _, root in { workspace.Islands, workspace.Plots } do
		for _, m in root:GetChildren() do
			local a = m:FindFirstChild("Art")
			if a then
				a:Destroy()
				n += 1
			end
		end
	end
	local s = workspace:FindFirstChild("SkyArt")
	if s then
		s:Destroy()
	end
	for _, d in workspace:GetDescendants() do
		if d:IsA("BasePart") and d:GetAttribute("GreyBoxHidden") then
			d.Transparency = 0
			d:SetAttribute("GreyBoxHidden", nil)
		end
	end
	return "cleared " .. n .. " Art folders"
end

return Build
