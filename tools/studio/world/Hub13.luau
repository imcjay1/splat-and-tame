--!strict
-- Orchestrator Studio tool (Edit mode only): hub13, 22 Dec. Lays the main island out by Config.HubLayout: clear plots
-- with nothing on them but a pen, one UPGRADES area, one PORTALS area, one SHOP, one MACHINES section, the leaderboards
-- on the south landing. It moves what is already there and makes the area signs, their ground and the ways home.
--   local H = loadstring(game.ServerStorage.WorldTools.Hub13.Source)()
--   print(H.run())    refuses to run twice
--   print(H.check())  every line should end in "ok"
-- What is taken away is kept in ServerStorage.RetiredHub13 with its tags off (attribute Tags has them). There is no
-- undo: save first and use the place's version history. After this, never run BuildStages.buildHub, MapRing, or the hub
-- parts of MachinesBuild and SignsBuild: they put things back where they were.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local H = {}
local L = (require :: any)((ReplicatedStorage :: any).Shared.Config.HubLayout:Clone())
local PetStage = (require :: any)((ReplicatedStorage :: any).Shared.Logic.PetStage:Clone())

local function hub(): any
	return (Workspace :: any).Hub
end
local function plot(i: number): any
	return (Workspace :: any).Plots["Plot" .. i]
end

local function facing(face: { number }): CFrame -- a CFrame whose +Z looks along face
	return CFrame.Angles(0, math.atan2(face[1], face[2]), 0)
end

local function retire(inst: Instance?)
	if not inst then
		return
	end
	local hold = ServerStorage:FindFirstChild("RetiredHub13")
	if not hold then
		hold = Instance.new("Folder")
		hold.Name = "RetiredHub13"
		hold.Parent = ServerStorage
	end
	local all = inst:GetDescendants()
	table.insert(all, inst)
	for _, d in all do
		local tags = CollectionService:GetTags(d)
		if #tags > 0 then
			d:SetAttribute("Tags", table.concat(tags, ","))
			for _, t in tags do
				CollectionService:RemoveTag(d, t)
			end
		end
	end
	inst:SetAttribute("From", inst:GetFullName())
	inst.Parent = hold
end

-- Moves a model or part and everything the client reads about where it was built: T is old world to new world. scale
-- shrinks it about the point `about` (old world) first.
local function move(inst: Instance, T: CFrame, scale: number?, about: CFrame?)
	local s = scale or 1
	local function through(cf: CFrame): CFrame
		if s ~= 1 and about then
			local r = about:ToObjectSpace(cf)
			cf = about * CFrame.new(r.Position * s) * r.Rotation
		end
		return T * cf
	end
	if inst:IsA("Model") then
		local pivot = inst:GetPivot()
		if s ~= 1 then
			inst:ScaleTo(inst:GetScale() * s)
		end
		inst:PivotTo(through(pivot))
	elseif inst:IsA("BasePart") then
		-- a part with a model under it (the Luck stand's prompt box)
		for _, c in inst:GetChildren() do
			if c:IsA("Model") then
				c:PivotTo(T * c:GetPivot())
			end
		end
		inst.CFrame = T * inst.CFrame
	end
	local all = inst:GetDescendants()
	table.insert(all, inst)
	for _, d in all do
		for _, a in { "Base", "Joint" } do
			local cf = d:GetAttribute(a)
			if typeof(cf) == "CFrame" then
				d:SetAttribute(a, through(cf))
				if s ~= 1 and a == "Base" then
					d:SetAttribute("Scale", s)
				end
			end
		end
	end
	if s ~= 1 and CollectionService:HasTag(inst, "Sign12") then
		inst:SetAttribute("Scale", s)
	end
end

local function baseOf(inst: Instance): CFrame
	if typeof(inst:GetAttribute("Base")) == "CFrame" then
		return inst:GetAttribute("Base") :: CFrame
	end
	for _, d in inst:GetDescendants() do
		local b = d:GetAttribute("Base")
		if typeof(b) == "CFrame" then
			return b
		end
	end
	error("no Base under " .. inst:GetFullName())
end

local function find(list: { any }, id: string): any
	for _, s in list do
		if s.id == id then
			return s
		end
	end
	error("HubLayout has no " .. id)
end

-- Puts a machine down on a spot, by the frame it was built on. front: which way its art looks in that frame.
local function put(inst: Instance, spot: any, front: "+Z" | "-Z"): CFrame
	local to = CFrame.new(spot.x, 0, spot.z) * facing(spot.face) * (if front == "-Z" then CFrame.Angles(0, math.pi, 0) else CFrame.identity)
	move(inst, to * baseOf(inst):Inverse())
	return to
end

local function part(name: string, size: Vector3, cf: CFrame, hex: number, parent: Instance, solid: boolean): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, solid, solid, false
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Color = Color3.fromHex(string.format("%06x", hex))
	p.Size, p.CFrame = size, cf
	p.Parent = parent
	return p
end

local function wall(name: string, size: Vector3, cf: CFrame)
	local w = part(name, size, cf, 0xFFFFFF, hub().Collision, true)
	w.Transparency = 1
end

------------------------------------------------------------------------ the plots
-- Where the pad, the first animals, the pen and the path between them are. Safe to run again after a change.
function H.pens()
	for i, spec in L.plots do
		local p = plot(i)
		local frame = CFrame.new(spec.side * L.penX, 0, spec.z) * facing({ -spec.side, 0 }) -- on the front fence, +Z to the street
		-- the pad on the street, looking at the pen
		local pad = p.Art.Plot.P_SpawnPad_A
		local at = CFrame.new(spec.side * L.padX, 0, spec.z)
		move(pad, at * CFrame.new(-baseOf(pad).Position))
		p.Spawn.CFrame = CFrame.lookAt(at.Position, at.Position + Vector3.new(spec.side, 0, 0))
		p.StartSpawnZone.Size = Vector3.new(L.zoneSize[1], 6, L.zoneSize[2])
		p.StartSpawnZone.CFrame = CFrame.new(spec.side * L.zoneX, 3, spec.z + spec.side * L.zoneSide) -- the player's right
		-- the pen part: the biggest the pen can be, its top on the ground
		p.Pen.Size = Vector3.new(PetStage.DEPTH, 1, PetStage.WIDTH)
		p.Pen.CFrame = CFrame.new(spec.side * (L.penX + PetStage.DEPTH / 2), -0.5, spec.z)
		p.Markers.Guide_Pen.CFrame = frame * CFrame.new(0, 3, 0)
		-- the path from the pad to the gate
		local path = hub().Paving:FindFirstChild("Plot" .. i .. "Path")
		path.Size = Vector3.new(L.penX - L.street.x, path.Size.Y, PetStage.GATE)
		path.CFrame = CFrame.new(spec.side * (L.penX + L.street.x) / 2, path.Position.Y, spec.z)
	end
end

local function plots(out: { string })
	for i in L.plots do
		local p = plot(i)
		if i ~= 1 then -- plot 1's machines are the ones the areas are made of
			for _, n in { "Stands", "Rebirth", "DailyGift", "LuckStand", "Index" } do
				retire(p:FindFirstChild(n))
			end
			retire(p.Markers:FindFirstChild("Guide_StandFireRate"))
			retire(p.Markers:FindFirstChild("NestSpot"))
			retire(p.Art.Plot:FindFirstChild("P_NestPedestal_A"))
		end
		retire(p:FindFirstChild("Machines12"))
		retire(p:FindFirstChild("PlotFrame12"))
		retire(p.Markers:FindFirstChild("ShowcaseSpot"))
		local pv = hub().Paving
		for _, n in { "Plot" .. i .. "Mat", "Plot" .. i .. "Border", "Plot" .. i .. "Border" } do
			retire(pv:FindFirstChild(n))
		end
	end
	H.pens()
	table.insert(out, "plots cleared: 8")
end

------------------------------------------------------------------------ the areas
local function areas(out: { string })
	local h = hub()
	local p1 = plot(1)
	local home = Instance.new("Folder")
	home.Name = "Areas13"
	home.Parent = h
	local function folder(name: string): Folder
		local f = Instance.new("Folder")
		f.Name = name
		f.Parent = home
		return f
	end

	-- UPGRADES: plot 1's six stands and its luck stand, now everyone's
	local up = folder("Upgrades")
	for _, s in L.upgrades do
		local inst = if s.id == "Luck" then p1.LuckStand else p1.Stands[s.id .. "Stand"]
		put(inst, s, "+Z")
		inst:SetAttribute("PlotIndex", nil)
		inst.Parent = up
		wall("Hub13_" .. s.id, Vector3.new(7, 11, 4.8), CFrame.new(s.x, 5.5, s.z))
	end
	local guide = p1.Markers.Guide_StandFireRate
	local fr = find(L.upgrades, "FireRate")
	guide:SetAttribute("PlotIndex", nil)
	guide.CFrame = CFrame.new(fr.x, 3, fr.z)
	guide.Parent = h.Functional.Markers

	-- MACHINES
	local mc = folder("Machines")
	for _, s in L.machines do
		local inst, front = nil, "+Z"
		if s.id == "Index" then
			inst = p1.Index
		elseif s.id == "Rebirth" then
			inst = p1.Rebirth
		else
			inst, front = if s.id == "Forge" then h.Functional.FusionForge else h.Functional.SkillShrine, "-Z"
		end
		put(inst, s, front :: any)
		inst.Parent = mc
		wall("Hub13_" .. s.id, Vector3.new(9, 14, 6), CFrame.new(s.x, 7, s.z - 0.5))
	end

	-- SHOP: the pod shop stays where it is; the nest, the gift and the store podiums come to it
	local sh = folder("Shop")
	local nest, spot = p1.Art.Plot.P_NestPedestal_A, p1.Markers.NestSpot
	local was = baseOf(nest)
	local ns = put(nest, find(L.shop, "Nest"), "+Z")
	spot.CFrame = ns * was:Inverse() * spot.CFrame
	spot:SetAttribute("PlotIndex", nil)
	nest:SetAttribute("PlotIndex", nil)
	CollectionService:RemoveTag(spot, "PlotNestSpot")
	nest.Parent, spot.Parent = sh, sh
	wall("Hub13_Nest", Vector3.new(3.4, 3, 3.4), ns * CFrame.new(0, 1.5, 0))
	local gift = p1.DailyGift
	local gs = put(gift, find(L.shop, "Gift"), "+Z")
	gift.Parent = sh
	wall("Hub13_Gift", Vector3.new(5, 8, 5), gs * CFrame.new(0, 4, 0))
	-- the three podiums keep their places to each other, turned square to the terrace
	local st = find(L.shop, "Store")
	local m12 = h.Machines12
	local a = baseOf(m12.M_Podium_Store_A)
	local to = CFrame.new(st.x, 0, st.z) * CFrame.Angles(0, math.pi, 0)
	for _, n in { "M_Podium_Store_B1", "M_Podium_Store_B2", "M_Podium_Store_A" } do
		move(m12[n], to * a:Inverse())
	end

	-- TOP PLAYERS: the south landing's west side, the podium and the group board across from it
	local s12 = h.Signs12
	local mk = h.Functional.Markers
	local b = L.top.boards
	local T = CFrame.new(b.x, 0, b.z) * facing(b.face) * CFrame.new(-62, 0, 136)
	for _, inst in { mk.LeaderboardMount1, mk.LeaderboardMount2, mk.LeaderboardMount3, s12.Sign_Top, s12.BoardFrame12_TopIncome, s12.BoardFrame12_TotalTames, s12.BoardFrame12_Rebirths } do
		move(inst, T)
	end
	for _, g in h.Art:GetChildren() do
		for _, d in g:GetChildren() do
			if d.Name == "H_BoardMount_A" then
				move(d, T)
			elseif d.Name == "H_Lantern_A" and math.abs(d:GetPivot().Position.X - 38) < 2 then
				d:PivotTo(CFrame.new(-8, 0, 1) * d:GetPivot())
			end
		end
	end
	wall("Hub13_Boards", Vector3.new(4, 16, 58), CFrame.new(b.x - 1, 8, b.z))
	local pd = L.top.podium
	put(m12.Podium123, pd, "-Z")
	wall("Hub13_Podium", Vector3.new(7, 5, 28), CFrame.new(pd.x, 2.5, pd.z))
	local gb = L.top.group
	local G = CFrame.new(gb.x, 0, gb.z) * facing(gb.face) * CFrame.new(-130, 0, 134)
	move(h.Functional.GroupBoard, G)
	move(s12.GroupHands12, G)
	wall("Hub13_Group", Vector3.new(2, 14, 11), CFrame.new(gb.x, 7, gb.z))
	retire(h.Functional.Leaderboard) -- highest stage: the same names are on the podium

	H.portals(out)

	-- signs that go: one an area is enough
	for _, n in { "Sign_Pods", "Sign_Fuse", "Sign_Skills", "PawTrail12" } do
		retire(s12:FindFirstChild(n))
	end
	for i = 1, 8 do
		retire(s12:FindFirstChild("FingerPost12_" .. i))
	end
	table.insert(out, "areas: upgrades, machines, shop, top players, portals")
end

------------------------------------------------------------------------ the portals
-- Safe to run again after changing HubLayout.portals: it works from where each one stands now and how big
-- it is (attribute Scale; none is full size).
local function scaleNow(inst: Instance): number
	local k = inst:GetAttribute("Scale")
	if type(k) == "number" then
		return k
	end
	for _, d in inst:GetDescendants() do
		local v = d:GetAttribute("Scale")
		if type(v) == "number" then
			return v
		end
	end
	return 1
end

function H.portals(out: { string }?)
	local h = hub()
	local col = h.Collision
	for _, w in col:GetChildren() do
		if w.Name == "Hub13_Portal" then
			w:Destroy()
		end
	end
	for _, s in L.portals do
		local portal, sign = h.Functional.Portals["Portal_" .. s.id], h.Signs12["Sign_" .. s.id]
		local old = baseOf(portal)
		local flat = CFrame.new(old.Position) * old.Rotation -- its +Z is its front
		local target = CFrame.new(s.x, 0, s.z) * facing(s.face)
		local M = target * flat:Inverse()
		for _, inst in { portal, sign } do
			move(inst, M, s.scale / scaleNow(inst), flat)
			local all = inst:GetDescendants()
			table.insert(all, inst)
			for _, d in all do
				-- move writes the step it made; what the client wants is the size against how the piece was drawn
				if d:GetAttribute("Scale") ~= nil then
					d:SetAttribute("Scale", s.scale)
				end
			end
		end
		for _, sx in { -1, 1 } do
			wall("Hub13_Portal", Vector3.new(4.3, 20, 4.8) * s.scale, target * CFrame.new(sx * 10 * s.scale, 10 * s.scale, 0))
		end
		if s.id == "Meadow" then
			h.Functional.Markers.Guide_Bridge.CFrame = CFrame.new(s.x, 5, s.z)
		end
	end
	if out then
		table.insert(out, "portals: " .. #L.portals)
	end
end

------------------------------------------------------------------------ the area signs and their ground
local function pale(hex: number, k: number): number
	local r, g, bl = bit32.extract(hex, 16, 8), bit32.extract(hex, 8, 8), bit32.extract(hex, 0, 8)
	local function mix(c: number): number
		return math.floor(c + (255 - c) * k)
	end
	return mix(r) * 65536 + mix(g) * 256 + mix(bl)
end

function H.signs(out: { string }?)
	local home = hub().Areas13
	local old = home:FindFirstChild("Signs")
	if old then
		old:Destroy()
	end
	local f = Instance.new("Folder")
	f.Name = "Signs"
	f.Parent = home
	for _, s in L.signs do
		local m = Instance.new("Model")
		m.Name = "Sign_" .. s.id
		local at = CFrame.new(s.x, 0, s.z) * facing(s.face)
		local tall = 5.6
		local mid = s.y + tall / 2
		for _, sx in { -1, 1 } do
			part("Post", Vector3.new(2, s.y + tall, 2), at * CFrame.new(sx * (s.wide / 2 - 0.4), (s.y + tall) / 2, -0.6), 0xFFFFFF, m, true)
			part("Foot", Vector3.new(3.2, 1.2, 3.2), at * CFrame.new(sx * (s.wide / 2 - 0.4), 0.6, -0.6), s.colour, m, false)
		end
		part("Rim", Vector3.new(s.wide + 2, tall + 1.4, 1.2), at * CFrame.new(0, mid, 0), 0xFFFFFF, m, false)
		local board = part("Board", Vector3.new(s.wide + 0.6, tall, 2), at * CFrame.new(0, mid, 0), s.colour, m, false)
		board:SetAttribute("Text", s.text)
		board:SetAttribute("Icon", s.icon)
		CollectionService:AddTag(board, "BigSign")
		m.PrimaryPart = board
		m.Parent = f
		for _, fl in { L.floors[s.id], L.paths[s.id] } do
			local g = part("Ground_" .. s.id, Vector3.new(fl[3] - fl[1], 0.1, fl[4] - fl[2]), CFrame.new((fl[1] + fl[3]) / 2, 0.25, (fl[2] + fl[4]) / 2), pale(s.colour, 0.62), f, false)
			g.CastShadow = false
		end
	end
	if out then
		table.insert(out, "signs: " .. #L.signs)
	end
end

------------------------------------------------------------------------ the ways home
-- The portal art has a socket for the island's name; the signs over the portals say it already.
local function noPlate(m: Instance)
	m:SetAttribute("NoPlate", true)
	local plate = m:FindFirstChild("NamePlate")
	if plate then
		plate:Destroy()
	end
end

function H.homes(out: { string }?)
	local h = hub()
	for _, s in L.portals do
		noPlate(h.Functional.Portals["Portal_" .. s.id])
		local old = (Workspace :: any).Islands[s.id]:FindFirstChild("HomePortal")
		if old then
			old:Destroy()
		end
		local pad: BasePart? = nil
		for _, w in CollectionService:GetTagged("Waypoint") do
			if w:GetAttribute("StageId") == s.id .. "_01" and w:IsDescendantOf(Workspace) then
				pad = w :: BasePart
			end
		end
		-- the first stage's number post stood between the pad and the camera of everyone who arrived; the gate has its own sign
		local stage = (Workspace :: any).Islands[s.id].Stages:FindFirstChild(s.id .. "_01")
		retire(stage and stage:FindFirstChild("Waypost12", true))
		if pad then
			local m = h.Functional.Portals["Portal_" .. s.id]:Clone()
			m.Name = "HomePortal"
			local from = CFrame.new(s.x, 0, s.z) * facing(s.face)
			local hx, hz = L.homeAt(s.id)
			local ground = pad.CFrame * CFrame.new(hx, -pad.Size.Y / 2, hz)
			-- its front (+Z) to the pad
			local look = pad.Position - ground.Position
			local to = CFrame.new(ground.Position) * facing({ look.X, look.Z })
			for _, d in m:GetDescendants() do
				if d:GetAttribute("Scale") then
					d:SetAttribute("Scale", nil)
				end
			end
			m.Parent = (Workspace :: any).Islands[s.id]
			move(m, to * from:Inverse(), L.home.scale / s.scale, from)
			for _, d in m:GetDescendants() do
				if d:GetAttribute("Scale") then
					d:SetAttribute("Scale", L.home.scale)
				end
			end
			m.Pad:SetAttribute("IslandId", "Home")
			noPlate(m)
			local b = part("HomeSign", Vector3.new(11, 3.4, 0.8), to * CFrame.new(0, 18, 0), 0xFF8A1F, m, false)
			b:SetAttribute("Text", "HOME")
			b:SetAttribute("Icon", "pen")
			CollectionService:AddTag(b, "BigSign")
		end
	end
	if out then
		table.insert(out, "ways home: " .. #L.portals)
	end
end

------------------------------------------------------------------------ run and check
-- The old walls of everything that moved: all of them but the fountain's, the lanterns' and the trees'.
local function walls(out: { string })
	local n = 0
	for _, w in hub().Collision:GetChildren() do
		if w.Name == "Prop" then
			local p, s = w.Position, w.Size
			local fountain = math.abs(p.X) < 1 and math.abs(p.Z - 22) < 1
			local lamp = s.X < 1.5 and s.Z < 1.5 and p.X < 37
			local tree = s.X == 3 and s.Z == 3
			if not (fountain or lamp or tree) then
				w:Destroy()
				n += 1
			end
		end
	end
	for _, c in hub().Machines12:GetChildren() do
		if c.Name == "Collision" then
			c:Destroy()
			n += 1
		end
	end
	wall("Hub13_Lamp", Vector3.new(1.2, 10, 1.2), CFrame.new(30, 5, 40))
	wall("Hub13_PodShop", Vector3.new(24, 16, 14), CFrame.new(-62, 8, -134))
	for _, x in { -48, -57, -67, -76 } do
		wall("Hub13_Pod", Vector3.new(4.8, 7.5, 4.8), CFrame.new(x, 3.75, -105))
	end
	table.insert(out, "old walls removed: " .. n)
end

function H.run(): string
	assert(RunService:IsEdit(), "Edit mode only")
	assert(hub():FindFirstChild("Areas13") == nil, "hub13 has run already")
	local out: { string } = {}
	walls(out)
	plots(out)
	areas(out)
	H.signs(out)
	H.homes(out)
	return table.concat(out, "\n")
end

function H.check(): string
	local out: { string } = {}
	local function say(name: string, good: boolean, note: string?)
		table.insert(out, name .. (if note then " " .. note else "") .. (if good then " ok" else " BAD"))
	end
	local stands = 0
	for _, s in CollectionService:GetTagged("UpgradeStand") do
		if s:IsDescendantOf(hub()) then
			stands += 1
		end
	end
	say("shared stands", stands == 6, tostring(stands))
	for i = 1, 8 do
		local p = plot(i)
		local kinds = {}
		for _, d in p:GetDescendants() do
			if CollectionService:HasTag(d, "UpgradeStand") or CollectionService:HasTag(d, "RebirthStand") or CollectionService:HasTag(d, "LuckStand") or CollectionService:HasTag(d, "Sign12") then
				table.insert(kinds, d.Name)
			end
		end
		say("plot " .. i, #kinds == 0 and p.Pen.Size.X == PetStage.DEPTH, table.concat(kinds, ","))
	end
	for _, t in { "RebirthStand", "LuckStand", "IndexBoard", "DailyGiftChest", "FusionForge", "SkillShrine", "PaintNest" } do
		local n = 0
		for _, d in CollectionService:GetTagged(t) do
			if d:IsDescendantOf(Workspace) then
				n += 1
			end
		end
		say(t, n == 1, tostring(n))
	end
	local gates, homes = 0, 0
	for _, g in CollectionService:GetTagged("IslandGate") do
		if g:IsDescendantOf(Workspace) then
			if g:GetAttribute("IslandId") == "Home" then
				homes += 1
			else
				gates += 1
			end
		end
	end
	for _, g in CollectionService:GetTagged("IslandGate") do -- a way home inside the way back to another island goes to the wrong place
		if g:IsDescendantOf(Workspace) and g:GetAttribute("IslandId") == "Home" then
			for _, p in CollectionService:GetTagged("IslandPortal") do
				if p:IsDescendantOf(Workspace) and (p.Position - g.Position).Magnitude < 20 then
					say("way home", false, g:GetFullName() .. " stands in " .. p:GetFullName())
				end
			end
		end
	end
	say("portals", gates == 4 and homes == 4, gates .. " out, " .. homes .. " home")
	return table.concat(out, "\n")
end

return H
