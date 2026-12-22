--!strict
-- Orchestrator Studio tool (Edit mode only): ring12, 22 Dec. Owner: "Disperse the maps properly around the main island
-- rather than clumping them together, align them all properly too and build bridges over to them with portals central".
-- Moves the live place from the old block of four islands north of the hub to a ring: one island off each arm of the hub's
-- cross, clockwise in travel order (Config.Islands: origin, turn, bridge), each arm with a landing, the island's portal in
-- the middle of it and a straight bridge from there to the island's first gate.
--   local R = loadstring(game.ServerStorage.WorldTools.MapRing.Source)()
--   print(R.run())     islands, hub furniture, landings, portals, bridges, sky. Refuses to run twice.
--   print(R.check())   what stands where; every line should end in "ok"
-- There is no undo: save the place first and use its version history. Rebuilding one island afterwards with BuildStages
-- lands in the right place (frameOf); rebuilding the hub from hub.json (buildHub) puts the OLD hub back.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local R = {}

-- where each island stood before: the north-west corner of its square, never turned
local OLD = {
	Meadow = Vector3.new(-320, 0, -880), Candy = Vector3.new(480, 40, -1360),
	Crystal = Vector3.new(-1120, 80, -1360), Storm = Vector3.new(-320, 140, -1840),
}
local HALF = Vector3.new(320, 0, 320)
-- arms: the frame looks out along the arm (its -Z), its zero on the hub's edge line 136 studs from the middle
local ARMS = {
	Meadow = CFrame.new(0, 0, -136), Candy = CFrame.new(136, 0, 22) * CFrame.Angles(0, -math.pi / 2, 0),
	Crystal = CFrame.new(0, 0, 136) * CFrame.Angles(0, math.pi, 0), Storm = CFrame.new(-136, 0, 22) * CFrame.Angles(0, math.pi / 2, 0),
}
local ORDER = { "Meadow", "Candy", "Crystal", "Storm" }
local LAND = 72 -- the landing: studs out from the arm's zero, and 72 wide
local WIDE = 36
local SPANS = 6 -- of 32 studs: 208 to 400 from the middle

local function yaw(deg: number): CFrame
	return CFrame.Angles(0, math.rad(deg), 0)
end

local function islands(): { [string]: any }
	local out = {}
	for _, i in (require :: any)((ReplicatedStorage :: any).Shared.Config.Islands:Clone()) do
		out[i.id] = i
	end
	return out
end

-- old world -> new world for one island
function R.transform(id: string, isl: any): CFrame
	local to = CFrame.new(Vector3.new(isl.origin.x, isl.origin.y, isl.origin.z) + HALF) * yaw(-90 * (isl.turn or 0))
	return to * CFrame.new(OLD[id] + HALF):Inverse()
end

local function shift(inst: Instance, T: CFrame)
	if inst:IsA("Model") then
		inst:PivotTo(T * inst:GetPivot())
	elseif inst:IsA("BasePart") then
		inst.CFrame = T * inst.CFrame
	else
		for _, c in inst:GetChildren() do
			shift(c, T)
		end
	end
end

local function inside(p: Vector3, lo: Vector3, hi: Vector3): boolean
	return p.X >= lo.X and p.X <= hi.X and p.Z >= lo.Z and p.Z <= hi.Z
end

local function hub(): any
	return (Workspace :: any).Hub
end

local function kitChild(root: Instance, kit: string, near: Vector3?, reach: number?): Instance?
	for _, d in root:GetDescendants() do
		if d:IsA("Model") and d:GetAttribute("KitId") == kit and (near == nil or (d:GetPivot().Position - near).Magnitude < (reach or 4)) then
			return d
		end
	end
	return nil
end

------------------------------------------------------------------------ the islands
local function moveIslands(out: { string })
	local cfg = islands()
	for _, id in ORDER do
		local T = R.transform(id, cfg[id])
		local m = (Workspace :: any).Islands[id] :: Model
		-- one piece at a time so Studio stays awake
		for _, c in m:GetChildren() do
			if c.Name == "Stages" then
				for _, st in c:GetChildren() do
					shift(st, T)
					task.wait()
				end
			else
				shift(c, T)
				task.wait()
			end
		end
		m.WorldPivot = T * m.WorldPivot
		for _, d in m:GetDescendants() do
			local v = d:GetAttribute("LaunchVelocity")
			if typeof(v) == "Vector3" then
				d:SetAttribute("LaunchVelocity", T:VectorToWorldSpace(v))
			end
		end
		local cp = m:FindFirstChild("Centrepiece")
		if cp then
			cp:SetAttribute("Origin", T * (cp:GetAttribute("Origin") :: Vector3))
			cp:SetAttribute("Yaw", -90 * (cfg[id].turn or 0))
		end
		local lods = ReplicatedStorage:FindFirstChild("WorldLod")
		local lod = lods and lods:FindFirstChild(id)
		if lod then
			shift(lod, T)
		end
		table.insert(out, string.format("%s at (%d, %d)", id, cfg[id].origin.x, cfg[id].origin.z))
	end
	-- the lollipop looked at the hub from the old place
	local cp = (Workspace :: any).Islands.Candy:FindFirstChild("Centrepiece")
	if cp then
		local base = CFrame.new(cp:GetAttribute("Origin") :: Vector3) * yaw(cp:GetAttribute("Yaw") :: number)
		local pivot = base * CFrame.new(0, 190, 0)
		local fix = pivot * CFrame.Angles(0, -math.atan2(-800, 1168), 0) * pivot:Inverse()
		for _, c in cp:GetChildren() do
			if c:IsA("BasePart") and c:GetAttribute("Piece") == "Lollipop" then
				c.CFrame = fix * c.CFrame
			end
		end
	end
	-- the guide markers on Puffmeadow live with the hub
	local T = R.transform("Meadow", cfg.Meadow)
	for _, g in hub().Functional.Markers:GetChildren() do
		if string.find(g.Name, "^Guide_Gate_Meadow") then
			shift(g, T)
		elseif g.Name == "Guide_Bridge" then
			g.CFrame = CFrame.new(0, 3, -400)
		end
	end
end

------------------------------------------------------------------------ the hub's furniture
-- Everything named, plus the invisible blocks standing in its box, turned about `from` and set down at `to`.
local function furniture(things: { Instance? }, lo: Vector3, hi: Vector3, from: Vector3, to: Vector3, turn: number)
	local T = CFrame.new(to) * yaw(turn) * CFrame.new(from):Inverse()
	for _, c in hub().Collision:GetChildren() do
		if c:IsA("BasePart") and c.Name == "Prop" and inside(c.Position, lo, hi) then
			c.CFrame = T * c.CFrame
		end
	end
	for _, t in things do
		if t then
			shift(t, T)
		end
	end
end

local function sign(icon: string, text: string?): Instance?
	for _, s in hub().BigSigns:GetChildren() do
		if s:GetAttribute("Icon") == icon and (text == nil or s:GetAttribute("Text") == text) then
			return s
		end
	end
	return nil
end

local V = Vector3.new
local PORTAL_WORDS = { Meadow = "PUFFMEADOW", Candy = "SUGAR SHELF", Crystal = "GLASSREACH", Storm = "THUNDERHEAD" }
local PORTAL_OLD = { Meadow = 16, Candy = -20, Crystal = -56, Storm = -92 }

local function moveHub(out: { string })
	local h = hub()
	local F = h.Functional
	-- the shop looks down the terrace at the street now, the first thing on the way to Puffmeadow
	furniture({ F.EggShop, sign("egg") }, V(-98, 0, 3), V(-50, 0, 41), V(-84, 0, 22), V(-62, 0, -131), -90)
	furniture({ F.FusionForge, sign("fuse") }, V(50, 0, 12), V(63, 0, 32), V(56, 0, 22), V(-98, 0, -128), 90)
	furniture({ F.SkillShrine, sign("skills") }, V(84, 0, 12), V(97, 0, 32), V(90, 0, 22), V(-120, 0, -128), 90)
	furniture({ F.GroupBoard }, V(120, 0, 12), V(125, 0, 32), V(122, 0, 22), V(130, 0, -134), 90)
	furniture({ F.Leaderboard }, V(76, 0, -140), V(92, 0, -134), V(84, 0, -137), V(108, 0, -137), 0)
	local boards: { Instance? } = { sign("leaderboard") }
	for i, x in { -20, 0, 20 } do
		table.insert(boards, F.Markers:FindFirstChild("LeaderboardMount" .. i))
		table.insert(boards, kitChild(h.Art, "H_BoardMount_A", V(x, 0, 136)))
	end
	furniture(boards, V(-29, 0, 134.6), V(29, 0, 139), V(0, 0, 136), V(62, 0, -137), 180)
	for i = 1, 3 do
		local m = F.Markers:FindFirstChild("LeaderboardMount" .. i)
		if m then
			m:SetAttribute("FaceYaw", 180)
			m:SetAttribute("Note", "ring12: board faces +Z (south, over the terrace)")
		end
	end
	-- trees off the arms, out to the corners of the lawn
	for _, tr in { { "N_Tree_Puff_L_A", V(-126, 0, 22), V(-148, 0, -146) }, { "N_Tree_Puff_M_B", V(-130, 0, -122), V(-148, 0, 148) }, { "N_Tree_Puff_L_A", V(130, 0, -122), V(150, 0, -140) } } do
		local at, to = tr[2] :: Vector3, tr[3] :: Vector3
		furniture({ kitChild(h.Art, tr[1] :: string, at) }, at - V(2, 0, 2), at + V(2, 0, 2), at, to, 0)
	end
	-- portals: into the middle of each landing, looking back at the hub
	for _, id in ORDER do
		local x = PORTAL_OLD[id]
		local to = ARMS[id] * CFrame.new(0, 0, -LAND / 2)
		local _, y = to:ToOrientation()
		furniture({ F.Portals["Portal_" .. id], sign("island", PORTAL_WORDS[id]) }, V(x - 13, 0, -134), V(x + 13, 0, -126), V(x, 0, -130), to.Position, math.deg(y))
	end
	-- the old bridge's lane, lanterns, rails and deck go: the arms bring their own
	for _, c in h.Collision:GetChildren() do
		local p = c.Position
		if (c.Name == "Ground" and p.Z < -150) or (c.Name == "Prop" and p.X > 35 and p.X < 61 and p.Z < -144) then
			c:Destroy()
		end
	end
	for _, q in h.Art:GetChildren() do
		for _, c in q:GetChildren() do
			if c:IsA("Model") and c:GetPivot().Position.Z < -143 and (c:GetAttribute("Role") == "lantern" or c:GetAttribute("Role") == "bridge") then
				c.Parent = h -- kept as the pattern for the new ones, then removed in arms()
				c.Name = "Pattern_" .. (c:GetAttribute("KitId") :: string)
			end
		end
	end
	h.Paving.BridgeLane:Destroy()
	local row = h.Paving.TravelRow :: BasePart
	row.Size = V(276, row.Size.Y, 40)
	row.CFrame = CFrame.new(0, row.Position.Y, -121)
	local arrow = sign("arrow_right")
	if arrow and arrow:IsA("BasePart") then
		arrow.CFrame = CFrame.new(0, 17, -208)
	end
	table.insert(out, "hub furniture moved to the north terrace")
end

------------------------------------------------------------------------ the arms
local function clone(m: Instance?, cf: CFrame, parent: Instance, name: string): Model?
	if not m then
		return nil
	end
	local c = (m :: any):Clone() :: Model
	c.Name = name
	c.Parent = parent
	c:PivotTo(cf)
	return c
end

-- What a landing stands on: the hub's lawn piece at three quarters (72 studs) over a floating rock, the kit's sky rock
-- made large. Safe to run again on its own.
function R.bases(): string
	local h = hub()
	local lawn = kitChild(h.Art, "H_Lawn_A") :: Model
	local rock = kitChild(h.Underside, "K_SkyRock_M_A") :: Model
	assert(lawn and rock, "MapRing: no lawn or sky rock to copy")
	for _, id in ORDER do
		local A = ARMS[id]
		local m = h.Arms["Arm_" .. id]
		for _, n in { "Rock", "Lawn" } do
			local old = m:FindFirstChild(n)
			while old do
				old:Destroy()
				old = m:FindFirstChild(n)
			end
		end
		local top = clone(lawn, A, m, "Lawn") :: Model
		top:ScaleTo(top:GetScale() * LAND / 96)
		local cf, size = top:GetBoundingBox()
		top:PivotTo(CFrame.new((A * CFrame.new(0, -size.Y / 2 - 0.02, -LAND / 2 - 4)).Position - cf.Position) * top:GetPivot())
		local under = clone(rock, A, m, "Rock") :: Model
		for _, p in under:GetDescendants() do
			if p:IsA("BasePart") then
				p.Size = Vector3.new(p.Size.X * 2.9, p.Size.Y * 2.3, p.Size.Z * 2.9)
			end
		end
		local ucf, us = under:GetBoundingBox()
		under:PivotTo(CFrame.new((A * CFrame.new(0, -us.Y / 2 - size.Y * 0.6, -LAND / 2 - 4)).Position - ucf.Position) * under:GetPivot())
	end
	return "4 landings based"
end

local function arms(out: { string })
	local h = hub()
	local ground: BasePart, prop: BasePart, fall: BasePart
	for _, c in h.Collision:GetChildren() do
		if c.Name == "Ground" then
			ground = c
		elseif c.Name == "Prop" then
			prop = c
		elseif c.Name == "FallBarrier" then
			fall = c
		end
	end
	local span = h:FindFirstChild("Pattern_B_BridgeGrand_32_A")
	local lantern = h:FindFirstChild("Pattern_H_Lantern_A")
	local lip = kitChild(h.Underside, "T_Rock_Lip_8_C")
	local street = h.Paving.Street :: BasePart
	local line = h.Paving.StreetLine :: BasePart
	assert(span and lantern and lip and ground and prop and fall, "MapRing: a pattern piece is missing")
	local lipAt = ARMS.Meadow:ToObjectSpace((lip :: Model):GetPivot())
	local cfg = islands()

	-- the hub's edge walls: open on each arm
	for _, c in h.Collision:GetChildren() do
		if c.Name == "FallBarrier" and c ~= fall then
			c:Destroy()
		end
	end
	local folder = Instance.new("Folder")
	folder.Name = "Arms"
	folder.Parent = h
	local function box(pattern: BasePart, parent: Instance, cf: CFrame, size: Vector3)
		local b = pattern:Clone()
		b.Size, b.CFrame = size, cf
		b.Parent = parent
	end
	for _, id in ORDER do
		local A = ARMS[id]
		local side = if A.LookVector.X ~= 0 then 22 else 0 -- the east and west arms are 22 studs south of the middle
		-- wall pieces along the hub's edge, 144.5 from the middle, either side of the landing
		local edge = A * CFrame.new(0, 6, -8.5)
		for _, s in { -1, 1 } do
			-- how far the edge runs from the arm to the corner on this side
			local right = A.RightVector * s
			local reach = 144 - (if side ~= 0 then side * right.Z else 0)
			local len = reach - WIDE
			box(fall, h.Collision, edge * CFrame.new(s * (WIDE + len / 2), 0, 0), V(len, 12, 1))
		end

		local m = Instance.new("Model")
		m.Name = "Arm_" .. id
		m.ModelStreamingMode = Enum.ModelStreamingMode.Persistent -- a bridge must never have a hole in it
		m:SetAttribute("BuiltBy", "MapRing")
		m:SetAttribute("IslandId", id)
		m.Parent = folder
		local col = Instance.new("Folder")
		col.Name = "Collision"
		col.Parent = m

		-- the landing: lawn on a floating rock (bases), paved, walled at the sides, open to the hub and the bridge
		box(ground, col, A * CFrame.new(0, -2, -(LAND + 8) / 2), V(WIDE * 2, 4, LAND - 8))
		for _, s in { -1, 1 } do
			box(fall, col, A * CFrame.new(s * (WIDE + 0.5), 6, -(LAND + 8) / 2), V(1, 12, LAND - 8))
			box(fall, col, A * CFrame.new(s * (WIDE + 10) / 2, 6, -LAND - 0.5), V(WIDE - 10, 12, 1))
		end
		local pave = street:Clone()
		pave.Name = "Landing"
		pave.Size = V(56, street.Size.Y, LAND)
		pave.CFrame = A * CFrame.new(0, street.Position.Y + 0.02, -LAND / 2)
		pave.Parent = m
		local mid = line:Clone()
		mid.Name = "LandingLine"
		mid.Size = V(14, line.Size.Y, LAND)
		mid.CFrame = A * CFrame.new(0, line.Position.Y + 0.02, -LAND / 2)
		mid.Color = Color3.fromHex(string.format("%06x", cfg[id].palette[1])) -- the island's colour, from the hub to its door
		mid.Parent = m

		-- the bridge: straight, 20 studs between the rails
		for i = 1, SPANS do
			clone(span, A * CFrame.new(0, -10, -LAND - 32 * i + 16) * yaw(90), m, "Span" .. i)
		end
		local len = 32 * SPANS
		box(ground, col, A * CFrame.new(0, -1, -LAND - len / 2), V(20, 2, len))
		for _, s in { -1, 1 } do
			box(prop, col, A * CFrame.new(s * 11, 2.5, -LAND - len / 2), V(2, 5, len))
			for _, z in { -5, -LAND + 4, -LAND - len + 2 } do
				local x = if z == -5 then 26 elseif z == -LAND + 4 then 26 else 10
				clone(lantern, A * CFrame.new(s * x, 0, z), m, "Lantern")
				box(prop, col, A * CFrame.new(s * x, 5, z), V(3, 10, 3))
			end
		end
		task.wait()
	end
	fall:Destroy()
	R.bases()

	-- the hub's rim stones where the landings meet it, and anything loose standing on the arms
	local moved = 0
	for _, c in h.Underside:GetChildren() do
		if not c:IsA("Model") then
			continue
		end
		local kit = c:GetAttribute("KitId") or c.Name
		local cf, size = c:GetBoundingBox()
		for _, id in ORDER do
			local A = ARMS[id]
			local p = A:PointToObjectSpace(cf.Position)
			local along = if A.LookVector.X ~= 0 then size.Z else size.X
			local deep = if A.LookVector.X ~= 0 then size.X else size.Z
			local x0, x1 = p.X - along / 2, p.X + along / 2
			if string.find(kit, "^T_Rock_Lip") and math.abs(p.Z + 8) < 4 and x1 > -WIDE and x0 < WIDE then
				for x = math.floor(x0 / 8 + 0.5) * 8, x1 - 4, 8 do
					if math.abs(x + 4) > WIDE then
						clone(lip, A * CFrame.new(x + 4, lipAt.Y, lipAt.Z) * lipAt.Rotation, h.Underside, "RimFill")
					end
				end
				c:Destroy()
				moved += 1
				break
			elseif (string.find(kit, "^N_") or string.find(kit, "^T_Islet") or string.find(kit, "^K_")) and p.Z < 6 and p.Z > -LAND - 200
				and cf.Position.Y + size.Y / 2 > -14 then
				local half = if p.Z > -LAND - 6 then WIDE + 4 else 16
				local need = half + along / 2 - math.abs(p.X)
				if need > 0 and deep > 0 then
					c:PivotTo(CFrame.new(A.RightVector * (if p.X >= 0 then 1 else -1) * (need + 2)) * c:GetPivot())
					moved += 1
				end
			end
		end
	end
	for _, c in h:GetChildren() do
		if string.find(c.Name, "^Pattern_") then
			c:Destroy()
		end
	end
	-- each island's edge wall opens where the bridge lands
	local opened = 0
	for _, id in ORDER do
		local A = ARMS[id]
		local mouth = A * CFrame.new(0, 6, -LAND - 32 * SPANS)
		for _, c in (Workspace :: any).Islands[id].Stages[id .. "_01"].Collision:GetChildren() do
			if c:IsA("BasePart") and c.Name == "FallBarrier" then
				local rel = mouth:ToObjectSpace(c.CFrame)
				local along = math.abs(rel.RightVector.X) * c.Size.X + math.abs(rel.LookVector.X) * c.Size.Z
				if math.abs(rel.Position.Z) < 3 and math.abs(rel.Position.X) < along / 2 then
					local x0, x1 = rel.Position.X - along / 2, rel.Position.X + along / 2
					for _, r in { { x0, -10 }, { 10, x1 } } do
						if r[2] - r[1] > 0.5 then
							box(c, c.Parent :: Instance, mouth * CFrame.new((r[1] + r[2]) / 2, rel.Position.Y, rel.Position.Z), V(r[2] - r[1], c.Size.Y, 1))
						end
					end
					c:Destroy()
					opened += 1
				end
			end
		end
	end
	local marker = h.Functional:FindFirstChild("PuffBridge")
	if marker then
		marker.CFrame = CFrame.new(0, marker.Position.Y, -400)
		marker:SetAttribute("From", V(0, 0, -208))
	end
	table.insert(out, string.format("4 landings, %d bridge spans, %d loose pieces cleared, %d island walls opened", SPANS * 4, moved, opened))
end

------------------------------------------------------------------------ the sky
local function sky(out: { string })
	-- clouds and balloons out of the islands' way: into the corners between them
	local n = 0
	local corners = { V(270, 0, -270), V(270, 0, 320), V(-270, 0, 320), V(-270, 0, -270) }
	for i, c in (Workspace :: any).SkyArt:GetChildren() do
		local p = c:GetPivot().Position
		local onArm = (math.abs(p.X) < 60 or math.abs(p.Z - 22) < 60) and p.Y < 60
		if math.abs(p.X) > 330 or math.abs(p.Z) > 330 or onArm then
			local k = corners[i % 4 + 1]
			c:PivotTo(CFrame.new(k + V((i * 37) % 90 - 45, math.max(p.Y, 70), (i * 53) % 90 - 45)) * c:GetPivot().Rotation)
			n += 1
		end
	end
	local sl = Workspace:FindFirstChild("Skylife")
	for i, p in { V(285, 150, -290), V(285, 195, 330), V(-285, 170, 330), V(-300, 215, -290) } do
		local b = sl and sl:FindFirstChild("Balloon" .. i)
		if b and b:IsA("BasePart") then
			b.CFrame = CFrame.new(p)
		end
	end
	-- one loose rock of Thunderhead's reached Puffmeadow's corner
	for _, d in (Workspace :: any).Islands.Storm.Shell.Underside:GetChildren() do
		if d:GetAttribute("KitId") == "T_Rock_Fragment_S_A" or d.Name == "T_Rock_Fragment_S_A" then
			local l = CFrame.new(-720, 0, 22):PointToObjectSpace(d:GetPivot().Position)
			if math.abs(l.X) > 380 and math.abs(l.Z) > 380 then
				d:PivotTo(CFrame.new(-l.X * 0.12, 0, -l.Z * 0.12) * d:GetPivot())
				n += 1
			end
		end
	end
	table.insert(out, n .. " sky pieces moved")
end

function R.run(): string
	assert(not RunService:IsRunning(), "MapRing: Edit mode only")
	assert((Workspace :: any).Islands:GetAttribute("Ring12") ~= true, "MapRing: already done")
	local out = {}
	;(Workspace :: any).Islands:SetAttribute("Ring12", true)
	moveIslands(out)
	moveHub(out)
	arms(out)
	sky(out)
	return table.concat(out, "\n")
end

------------------------------------------------------------------------ check
function R.check(): string
	local out = {}
	local cfg = islands()
	local ray = RaycastParams.new()
	ray.RespectCanCollide = true
	for _, id in ORDER do
		local isl = cfg[id]
		local lo, hi = V(isl.origin.x, 0, isl.origin.z), V(isl.origin.x + 640, 0, isl.origin.z + 640)
		local bad, n = 0, 0
		for _, z in CollectionService:GetTagged("StageZone") do
			if z:IsA("BasePart") and z:IsDescendantOf((Workspace :: any).Islands[id]) then
				n += 1
				if not inside(z.Position, lo, hi) then
					bad += 1
				end
			end
		end
		-- walk the middle line, then a lane either side of the portal, from the hub to the first gate
		local holes, walls = 0, 0
		local A = ARMS[id]
		for _, x in { -8, 0, 8 } do
			for s = -10, LAND + 32 * SPANS + 10, 4 do
				local lane = if x ~= 0 and s < LAND - 12 then x * 2.6 else x
				local p = (A * CFrame.new(lane, 6, -s)).Position
				local hit = Workspace:Raycast(p, V(0, -12, 0), ray)
				if not hit or math.abs(hit.Position.Y) > 0.6 then
					holes += 1
				end
				if s < LAND + 32 * SPANS then
					local w = Workspace:Raycast(p + V(0, -3, 0), A.LookVector * 4, ray)
					if w and not (x == 0 and math.abs(s - LAND / 2) < 12) then
						walls += 1
					end
				end
			end
		end
		table.insert(out, string.format("%s: %d stage zones, %d outside its square; %d holes and %d walls on the way over: %s", id, n, bad, holes, walls,
			if n == 20 and bad + holes + walls == 0 then "ok" else "LOOK"))
	end
	return table.concat(out, "\n")
end

return R
