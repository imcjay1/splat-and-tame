--!strict
-- Orchestrator Studio tool (Edit mode only), premium12: puts the signs in the world (docs/signs12.md).
--   local S = loadstring(game.ServerStorage.WorldTools.SignsBuild.Source)()
--   print(S.run())    -- places everything; run it again after any hub, stage, stand or portal rebuild, and last of all
--   print(S.check())  -- what stands, what is missing
--   print(S.undo())   -- takes it all away and puts the old flat boards back
-- Pieces come from the kit (KitLoader, Manifest), places from Shared/Boards/SignSpec and PropSpec. Every Model it makes
-- carries BuiltBy12 = "Signs", tag Sign12 and Kind; every piece in it Part and Joint, which is all the client needs
-- (Client/World/Signs). It retires only the flat BigSign parts, to ServerStorage.RetiredArt12.Signs; prompts, tags,
-- barriers and collision already in the place are not touched. Posts that stand on the ground get their own small
-- collision boxes.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Tool = {}

local TAG = "Sign12"
local MARK = "BuiltBy12"
local VIEW = CFrame.Angles(0, math.pi, 0) -- a sign's own CFrame looks along its front; its reader looks back at it

local function kit(): (any, any)
	local K = ServerStorage:FindFirstChild("Kit") :: any
	assert(K, "ServerStorage.Kit is missing (Rojo)")
	return require(K.KitLoader) :: any, require(K.Manifest) :: any
end

local function shared(name: string): any
	return (require :: any)((ReplicatedStorage :: any).Shared.Boards[name])
end

local function v3(t: { number }): Vector3
	return Vector3.new(t[1], t[2], t[3])
end

local missing: { [string]: number } = {}

-- One kit piece into `model`. joint: world CFrame of its joint, in the reader's frame; off: the piece's bottom centre
-- from there. The piece's art faces the reader.
local function piece(model: Model, name: string, kitId: string, joint: CFrame, off: CFrame, opts: { up: string?, hide: boolean?, shadow: boolean?, palette: string? }?): Model?
	local KitLoader, manifest = kit()
	local o: any = opts or {}
	local ok, m = pcall(function()
		return KitLoader.spawn(manifest, kitId, o.palette, joint * off * VIEW, model, { collision = false })
	end)
	if not ok then
		missing[kitId] = (missing[kitId] or 0) + 1
		local half = model:FindFirstChild(kitId)
		if half and half:GetAttribute("Part") == nil then
			half:Destroy()
		end
		return nil
	end
	m:SetAttribute("Part", name)
	m:SetAttribute("Joint", joint)
	if o.up then
		m:SetAttribute("Up", o.up)
	end
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			d.CastShadow = o.shadow == true
			if o.hide then
				d.Transparency = 1
			end
		end
	end
	if o.hide then
		m:SetAttribute("Hide", true)
	end
	return m
end

local function newSign(kind: string, name: string, frame: CFrame, parent: Instance, streaming: Enum.ModelStreamingMode?): Model
	local m = Instance.new("Model")
	m.Name = name
	m:SetAttribute(MARK, "Signs")
	m:SetAttribute("Kind", kind)
	m.WorldPivot = frame -- the reader's frame
	m.ModelStreamingMode = streaming or Enum.ModelStreamingMode.Default
	m.Parent = parent
	return m
end

local function box(model: Model, cf: CFrame, size: Vector3)
	local p = Instance.new("Part")
	p.Name = "PostCollision"
	p.Anchored, p.CanTouch, p.CanQuery, p.CastShadow = true, false, false, false
	p.Transparency = 1
	p.Size = size
	p.CFrame = cf
	pcall(function()
		p.CollisionGroup = "WorldProp"
	end)
	p.Parent = model
end

-- A prop from PropSpec at `base` (a reader's frame).
local function prop(model: Model, name: string, kitId: string, base: CFrame, spec: any, palette: string?): Model?
	local j = v3(spec.j or spec.p)
	local joint = base * CFrame.new(j)
	local off = CFrame.new(v3(spec.p) - j)
	return piece(model, name, kitId, joint, off, { palette = palette })
end

------------------------------------------------------------------------ the nine
local POSTS = { S_Pods_Post = { 2, 20 }, S_Fuse_Post = { 2.4, 18 }, S_Skills_Post = { 2.4, 36 }, S_Catch_Post = { 2.4, 31 } } :: { [string]: { number } }

local function hubSigns(): number
	local hub = Workspace:FindFirstChild("Hub")
	if not hub then
		return 0
	end
	local spec = shared("SignSpec")
	-- Persistent, like the flat boards were: a name is read from the far end of the street
	local holder = Instance.new("Model")
	holder.Name = "Signs12"
	holder:SetAttribute(MARK, "Signs")
	holder.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	holder.Parent = hub
	local n = 0
	for id, s in spec do
		local frame = CFrame.new(v3(s.pos)) * CFrame.Angles(0, math.rad(s.yaw), 0) * VIEW
		local m = newSign("Hub", "Sign_" .. id, frame, holder)
		m:SetAttribute("SignId", id)
		for _, p in s.parts do
			local r = p.r or { 0, 0, 0 }
			local joint = frame * CFrame.new(v3(p.j)) * CFrame.Angles(math.rad(r[1]), math.rad(r[2]), math.rad(r[3]))
			local made = piece(m, p.name, p.kit, joint, CFrame.new(v3(p.o)), { up = p.up, hide = p.hide, shadow = p.still })
			local post = POSTS[p.kit]
			if made and post then
				box(m, joint * CFrame.new(v3(p.o)) * CFrame.new(0, post[2] / 2, 0), Vector3.new(post[1], post[2], post[1]))
			end
		end
		CollectionService:AddTag(m, TAG)
		n += 1
	end
	return n
end

local function retire(): number
	local store = ServerStorage:FindFirstChild("RetiredArt12") or Instance.new("Folder")
	store.Name = "RetiredArt12"
	store.Parent = ServerStorage
	local mine = store:FindFirstChild("Signs") or Instance.new("Folder")
	mine.Name = "Signs"
	mine.Parent = store
	local n = 0
	for _, p in CollectionService:GetTagged("BigSign") do
		if p:IsDescendantOf(Workspace) then
			p:SetAttribute("RetiredFrom", if p.Parent then p.Parent.Name else "")
			p.Parent = mine
			n += 1
		end
	end
	return n
end

------------------------------------------------------------------------ gates
local function kitChild(root: Instance, prefix: string): Model?
	for _, d in root:GetDescendants() do
		if d:IsA("Model") then
			local id = d:GetAttribute("KitId")
			if type(id) == "string" and string.sub(id, 1, #prefix) == prefix then
				return d
			end
		end
	end
	return nil
end

local function stageCentre(stageId: string): Vector3?
	for _, z in CollectionService:GetTagged("StageZone") do
		if z:GetAttribute("StageId") == stageId and z:IsA("BasePart") then
			return z.Position
		end
	end
	return nil
end

local function stages(): { any }
	return ((require :: any)((ReplicatedStorage :: any).Shared.Config.Stages) :: any)
end

local function gateOf(): { [string]: { gate: Model, arch: Model } }
	local out = {}
	for _, g in CollectionService:GetTagged("StageGate") do
		local id = g:GetAttribute("StageId")
		if g:IsA("Model") and g:IsDescendantOf(Workspace) and type(id) == "string" then
			local arch = kitChild(g, "G_GateArch") or kitChild(g, "G_WelcomeArch")
			if arch then
				out[id] = { gate = g, arch = arch }
			end
		end
	end
	return out
end

local function gates(all: { [string]: { gate: Model, arch: Model } }): (number, { string })
	local P = shared("PropSpec").gate
	local n, left = 0, {}
	for _, st in stages() do
		local g = all[st.id]
		if #st.gate > 0 then
			local centre = stageCentre(st.id)
			if g and centre then
				-- the reader stands outside the stage, on the way in
				local at = g.arch:GetPivot()
				local out = at.Position - centre
				local look = at.LookVector
				local face = if look:Dot(Vector3.new(out.X, 0, out.Z)) >= 0 then at else at * VIEW
				local base = face * VIEW
				if g.arch:GetAttribute("KitId") ~= nil and string.find(g.arch:GetAttribute("KitId") :: string, "G_WelcomeArch", 1, true) then
					base = base * CFrame.new(0, -4, -1) -- a lower, thinner arch
				end
				local m = newSign("Gate", "GateBoard12", base, g.gate, Enum.ModelStreamingMode.Atomic)
				m:SetAttribute("StageId", st.id)
				for _, name in { "Bracket", "Board", "Lock", "Shackle" } do
					prop(m, name, "S_Gate_" .. name .. st.island, base, P[name])
				end
				CollectionService:AddTag(m, TAG)
				n += 1
			else
				table.insert(left, st.id)
			end
		end
	end
	return n, left
end

------------------------------------------------------------------------ waypoints
local function ground(p: Vector3, near: number): number?
	local ray = RaycastParams.new()
	ray.RespectCanCollide = true
	local hit = Workspace:Raycast(p + Vector3.new(0, 14, 0), Vector3.new(0, -30, 0), ray)
	return if hit and hit.Normal.Y > 0.95 and math.abs(hit.Position.Y - near) < 1.6 then hit.Position.Y else nil
end

-- the stake is one mesh in four islands' colours
local PALETTE = { Meadow = "meadow_a", Candy = "candy_a", Crystal = "crystal_a", Storm = "storm_a" }

local function stakes(all: { [string]: { gate: Model, arch: Model } }): (number, { string })
	local P = shared("PropSpec").stake
	local list = stages()
	local n, left = 0, {}
	local nextOf: { [string]: any } = {}
	local byId: { [string]: any } = {}
	for i, st in list do
		byId[st.id] = st
		nextOf[st.id] = list[i + 1]
	end
	for _, wp in CollectionService:GetTagged("Waypoint") do
		local id = wp:GetAttribute("StageId")
		local st = if type(id) == "string" then byId[id] else nil
		if st and wp:IsA("BasePart") and wp:IsDescendantOf(Workspace) then
			local pad = wp.Position
			local floor = pad.Y + wp.Size.Y / 2 - 1
			local nx = nextOf[st.id]
			local target = if nx and all[nx.id] and nx.island == st.island then all[nx.id].arch:GetPivot().Position else nil
			local to = if target then Vector3.new(target.X - pad.X, 0, target.Z - pad.Z).Unit else Vector3.new(0, 0, -1)
			-- behind the pad as you face the way on, else to one side of it: the first spot with level ground under it
			local spot: Vector3? = nil
			for _, dir in { -to, to:Cross(Vector3.yAxis), -to:Cross(Vector3.yAxis), (-to + to:Cross(Vector3.yAxis)).Unit, (-to - to:Cross(Vector3.yAxis)).Unit } do
				local q = pad + dir * P.offset
				local y = ground(Vector3.new(q.X, floor, q.Z), floor)
				if y then
					spot = Vector3.new(q.X, y, q.Z)
					break
				end
			end
			if spot then
				-- the plate looks across the pad at whoever lands on it
				local see = Vector3.new(pad.X - spot.X, 0, pad.Z - spot.Z).Unit
				local base = CFrame.lookAt(spot, spot + see) * VIEW
				local m = newSign("Stake", "Waypost12", base, wp.Parent :: Instance, Enum.ModelStreamingMode.Atomic)
				m:SetAttribute("Number", st.index)
				m:SetAttribute("Seed", (st.order or st.index) % 7)
				prop(m, "Stake", "S_Way_Stake", base, P.Stake, PALETTE[st.island])
				if target then
					-- the arrow's tip is on the reader's left (-x): turn the joint so -x looks at the gate
					local d = Vector3.new(target.X - spot.X, 0, target.Z - spot.Z).Unit
					local world = CFrame.fromMatrix(base * v3(P.Vane.j), -d, Vector3.yAxis, (-d):Cross(Vector3.yAxis))
					piece(m, "Vane", "S_Way_Vane" .. st.island, world, CFrame.new())
				end
				CollectionService:AddTag(m, TAG)
				n += 1
			else
				table.insert(left, st.id)
			end
		end
	end
	return n, left
end

------------------------------------------------------------------------ hub props
local function plots(): number
	local P = shared("PropSpec").plot
	local folder = Workspace:FindFirstChild("Plots")
	local n = 0
	for _, plot in if folder then folder:GetChildren() else {} do
		local pen, pad = plot:FindFirstChild("Pen"), plot:FindFirstChild("Spawn", true)
		if plot:IsA("Model") and pen and pen:IsA("BasePart") and pad and pad:IsA("BasePart") then
			-- World/PlotStage: +z of the stage frame looks at the street; the name plate is the first step's, at 25.3
			local d = pad.Position - pen.Position
			local dir = if math.abs(d.X) > math.abs(d.Z) then Vector3.new(math.sign(d.X), 0, 0) else Vector3.new(0, 0, math.sign(d.Z))
			local at = pen.Position + Vector3.new(0, pen.Size.Y / 2 + 2.15, 0) + dir * 25.5
			local base = CFrame.lookAt(at, at + dir) * VIEW
			local m = newSign("Plot", "PlotFrame12", base, plot, Enum.ModelStreamingMode.Atomic)
			m:SetAttribute("Seed", n * 0.7)
			prop(m, "Frame", "S_Plot_Frame", base, P.Frame)
			prop(m, "PawL", "S_Plot_Paw", base, P.PawL)
			prop(m, "PawR", "S_Plot_Paw", base, P.PawR)
			CollectionService:AddTag(m, TAG)
			n += 1
		end
	end
	return n
end

local function boards(holder: Instance): number
	local P = shared("PropSpec").board
	local n = 0
	for _, mount in CollectionService:GetTagged("LeaderboardMount") do
		local id = mount:GetAttribute("Board")
		if mount:IsA("BasePart") and mount:IsDescendantOf(Workspace) and type(id) == "string" then
			local yaw = mount:GetAttribute("FaceYaw")
			-- the frame's middle is 0.6 behind the score plate, its foot 6 below the plate's centre
			local base = CFrame.new(mount.Position - Vector3.new(0, 6, 0)) * CFrame.Angles(0, math.rad(if type(yaw) == "number" then yaw else 0), 0)
				* CFrame.new(0, 0, 0.6) * VIEW
			local m = newSign("Board", "BoardFrame12_" .. id, base, holder)
			m:SetAttribute("Seed", n * 1.1) -- one medal after the other
			prop(m, "Back", "S_Top_Back", base, P.Back)
			if P.medals[id] then
				prop(m, "Medal", P.medals[id], base, P.Medal)
			end
			CollectionService:AddTag(m, TAG)
			n += 1
		end
	end
	return n
end

local function group(holder: Instance): number
	local P = shared("PropSpec").group
	local n = 0
	for _, g in CollectionService:GetTagged("GroupBoard") do
		local art = if g:IsDescendantOf(Workspace) then kitChild(g, "H_GroupBoard") else nil
		if art then
			local base = art:GetPivot() * VIEW
			local m = newSign("Group", "GroupHands12", base, holder)
			prop(m, "HandL", "S_Plot_Hand", base, P.HandL)
			prop(m, "HandR", "S_Plot_Hand", base, P.HandR)
			CollectionService:AddTag(m, TAG)
			n += 1
		end
	end
	return n
end

local function posts(holder: Instance): number
	local S = shared("PropSpec")
	for i, plot in S.plots do
		local at = Vector3.new(plot.side * S.postAt.x, 0, plot.z + S.postAt.z)
		-- read from the pad: the post looks at its plot
		local base = CFrame.lookAt(at, at + Vector3.new(plot.side, 0, 0)) * VIEW
		local m = newSign("Post", "FingerPost12_" .. i, base, holder)
		m:SetAttribute("Seed", i * 0.45)
		prop(m, "Post", "S_Way_Post", base, S.post.Post)
		for name, goal in { ArmCatch = Vector3.new(0, 0, -1), ArmPods = Vector3.new(0, 0, -1) } do
			local spec = S.post[name]
			local world = CFrame.fromMatrix(base * v3(spec.j), -goal, Vector3.yAxis, (-goal):Cross(Vector3.yAxis))
			piece(m, name, "S_Way_" .. name, world, CFrame.new(v3(spec.p) - v3(spec.j)))
		end
		box(m, CFrame.new(at + Vector3.new(0, 9, 0)), Vector3.new(2, 18, 2))
		-- smaller, about its foot: the pieces, their collision and the joints the client turns them round
		m.WorldPivot = base
		m:ScaleTo(S.postScale)
		for _, c in m:GetChildren() do
			local j = c:GetAttribute("Joint")
			if typeof(j) == "CFrame" then
				c:SetAttribute("Joint", CFrame.new(at + (j.Position - at) * S.postScale) * j.Rotation)
			end
		end
		CollectionService:AddTag(m, TAG)
	end
	return #S.plots
end

local function trail(holder: Instance): number
	local S = shared("PropSpec")
	local m = newSign("Trail", "PawTrail12", CFrame.new(), holder)
	local n = 0
	for i, p in S.prints() do
		-- the print's toes are at its front (-Z), the way it walks
		local cf = CFrame.new(p.x, S.trail.y - 0.8, p.z) * CFrame.Angles(0, p.yaw, 0)
		local made = piece(m, "Print" .. i, "S_Way_Paw", cf * VIEW, CFrame.new())
		if made then
			made:SetAttribute("Along", p.along)
			n += 1
		end
	end
	CollectionService:AddTag(m, TAG)
	return n
end

------------------------------------------------------------------------ run, check, undo
local function clear(): number
	local n = 0
	local gone: { Instance } = {}
	for _, d in Workspace:GetDescendants() do
		if d:GetAttribute(MARK) == "Signs" then
			table.insert(gone, d)
		end
	end
	for _, d in gone do
		d:Destroy()
		n += 1
	end
	return n
end

local function edit()
	assert(not RunService:IsRunning(), "SignsBuild: Edit mode only")
end

function Tool.run(): string
	edit()
	table.clear(missing)
	clear()
	local hub = Workspace:FindFirstChild("Hub")
	assert(hub, "SignsBuild: Workspace.Hub is missing")
	local nine = hubSigns()
	local holder = hub:FindFirstChild("Signs12") :: Instance
	local old = 0
	-- the flat boards go only once the nine really stand
	if next(missing) == nil then
		old = retire()
	end
	local all = gateOf()
	local g, gLeft = gates(all)
	local s, sLeft = stakes(all)
	local p, b, h, f, t = plots(), boards(holder), group(holder), posts(holder), trail(holder)
	local lines = {
		string.format("signs: %d hub, %d gate boards, %d way posts, %d plot frames, %d leaderboards, %d group, %d finger posts, %d prints; %d flat boards retired",
			nine, g, s, p, b, h, f, t, old),
	}
	if #gLeft > 0 then
		table.insert(lines, "no arch or no stage zone for gates: " .. table.concat(gLeft, ", "))
	end
	if #sLeft > 0 then
		table.insert(lines, "no level ground beside the waypoint of: " .. table.concat(sLeft, ", "))
	end
	for id, n in missing do
		table.insert(lines, string.format("NOT UPLOADED: %s (%d places)", id, n))
	end
	return table.concat(lines, "\n")
end

function Tool.check(): string
	local kinds: { [string]: number } = {}
	local bad = {}
	for _, m in CollectionService:GetTagged(TAG) do
		if m:IsDescendantOf(Workspace) then
			local k = tostring(m:GetAttribute("Kind"))
			kinds[k] = (kinds[k] or 0) + 1
			for _, c in m:GetChildren() do
				if c:IsA("Model") and (c:GetAttribute("Placeholder") or c:GetAttribute("NeedsTexture") or typeof(c:GetAttribute("Joint")) ~= "CFrame") then
					table.insert(bad, m.Name .. "." .. c.Name)
				end
			end
		end
	end
	local want = { Hub = 9, Gate = 79, Board = 3, Group = 1, Plot = 8, Stake = 80, Post = 8, Trail = 1 }
	local out = {}
	for k, n in want do
		table.insert(out, string.format("%s %d of %d%s", k, kinds[k] or 0, n, if (kinds[k] or 0) == n then "" else "  <-- look"))
	end
	table.sort(out)
	local flat = 0
	for _, p in CollectionService:GetTagged("BigSign") do
		if p:IsDescendantOf(Workspace) then
			flat += 1
		end
	end
	table.insert(out, "flat boards still in the hub: " .. flat)
	table.insert(out, "pieces with a fault: " .. (if #bad > 0 then table.concat(bad, ", ") else "none"))
	return table.concat(out, "\n")
end

function Tool.undo(): string
	edit()
	local n = clear()
	local back = 0
	local store = ServerStorage:FindFirstChild("RetiredArt12")
	local mine = store and store:FindFirstChild("Signs")
	local hub = Workspace:FindFirstChild("Hub")
	if mine and hub then
		local home = hub:FindFirstChild("BigSigns") or hub
		for _, p in mine:GetChildren() do
			p.Parent = home
			back += 1
		end
	end
	return string.format("signs removed: %d models, %d flat boards back", n, back)
end

return Tool
