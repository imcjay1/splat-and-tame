--!strict
-- Orchestrator Studio tool (Edit mode only): lays the skyways, the moving roads from the hub to Sugar Shelf,
-- Glassreach and Thunderhead (path and rules: Shared/Logic/Skyways), into Workspace.Skyways.<Island>, and opens the
-- fall barriers at both ends. Also hangs the balloons in Workspace.Skylife. Safe to run again.
--   require(game.ServerStorage.WorldTools.Skyways).build("Candy") / .buildAll() / .balloons()

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Roads = {}

local LOOK = {
	Candy = { name = "Sugar Shelf", out = 0xFF9CC8, back = 0xFFF1D6, rail = 0xFFFFFF, post = 0xE8427C, keel = 0xD9A47A, glow = 0x8FF0D0, bar = 0xFF6FB5, sign = 0xC83FB5, icon = "island_candy" },
	Crystal = { name = "Glassreach", out = 0x9AD8FF, back = 0xE8F4FC, rail = 0xFFFFFF, post = 0xB59CF2, keel = 0x7FA6D9, glow = 0xC9F6FF, bar = 0x5FC4E6, sign = 0x1E90E8, icon = "island_crystal" },
	Storm = { name = "Thunderhead", out = 0x55618A, back = 0x7D8BA6, rail = 0x343C50, post = 0xF2C84A, keel = 0x2A3143, glow = 0x3FE0D0, bar = 0x6A5BE0, sign = 0x6A4FE0, icon = "island_storm" },
}

local function rgb(hex: number): Color3
	return Color3.fromRGB(bit32.rshift(hex, 16) % 256, bit32.rshift(hex, 8) % 256, hex % 256)
end

local function part(parent: Instance, name: string, size: Vector3, cf: CFrame, hex: number, solid: boolean): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored, p.CanTouch = true, false
	p.CanCollide, p.CanQuery = solid, solid
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	p.Color = rgb(hex)
	p.CastShadow = false
	p.Size, p.CFrame = size, cf
	p.Parent = parent
	return p
end

local function merge(parent: Instance, name: string, list: { BasePart }, neon: boolean?): BasePart?
	if #list == 0 then
		return nil
	end
	local first = table.remove(list, 1) :: BasePart
	local u: BasePart = first
	if #list > 0 then
		local ok, res = pcall(function()
			return (first :: any):UnionAsync(list, Enum.CollisionFidelity.Box, Enum.RenderFidelity.Precise)
		end)
		if not ok then
			warn("Skyways: merge failed for " .. name .. ": " .. tostring(res))
			return nil
		end
		u = res
		u.UsePartColor = false
		first:Destroy()
		for _, p in list do
			p:Destroy()
		end
	end
	u.Name = name
	u.Anchored, u.CanCollide, u.CanQuery, u.CanTouch, u.CastShadow = true, false, false, false, false
	u.Material = if neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
	u.Parent = parent
	return u
end

-- An arch over the road, in the island's own style. Built once at the origin and copied along the road.
local function arch(id: string, look: any): Model
	local m = Instance.new("Model")
	m.Name = "Arch"
	local solid: { BasePart }, glow: { BasePart } = {}, {}
	local function box(x: number, y: number, z: number, sx: number, sy: number, sz: number, hex: number, lit: boolean?)
		table.insert(if lit then glow else solid, part(Workspace, "b", Vector3.new(sx, sy, sz), CFrame.new(x, y, z), hex, false))
	end
	for _, s in { -1, 1 } do
		if id == "Candy" then
			for k = 0, 6 do
				box(s * 13, 1.5 + k * 3, 0, 3.4, 3, 3.4, if k % 2 == 0 then look.post else 0xFFFFFF)
			end
		elseif id == "Crystal" then
			box(s * 13, 6, 0, 5, 12, 5, 0xB59CF2)
			box(s * 13, 14, 0, 3.6, 8, 3.6, 0xD9C8FF)
			box(s * 13, 20, 0, 2, 5, 2, 0xFFFFFF)
			box(s * 15.5, 4, 1.5, 3, 8, 3, 0x7FD6EE)
		else
			box(s * 13, 5, 0, 5, 10, 5, 0x343C50)
			box(s * 13, 15, 0, 3, 11, 3, 0x55618A)
			box(s * 13, 10, 0, 5.6, 1.4, 5.6, look.post)
		end
		box(s * 13, 22, 0, 4, 4, 4, look.glow, true)
	end
	for k = -4, 4 do -- the span, stepped like a voxel arch
		local rise = 25 - (k * k) * 0.28
		if id == "Candy" then
			box(k * 3, rise, 0, 3, 3.4, 3.4, if k % 2 == 0 then look.post else 0xFFFFFF)
		elseif id == "Crystal" then
			box(k * 3, rise, 0, 3, 2.6, 2.6, if k % 2 == 0 then 0xE8F4FC else 0xA5E6F7)
		else
			box(k * 3, rise, 0, 3, 2.4, 3, if k % 2 == 0 then 0x343C50 else look.post)
		end
	end
	if id == "Candy" then
		box(0, 30, 0, 8, 8, 2.4, look.post)
		box(0, 30, 0, 4, 4, 3.2, 0xFFFFFF)
	elseif id == "Crystal" then
		box(0, 31, 0, 3, 11, 3, 0x9AD8FF)
		box(0, 30, 0, 5.4, 5, 5.4, 0xD4F4FC)
	else
		box(1.5, 32, 0, 3, 6, 1.6, look.post)
		box(0, 28.6, 0, 6, 2, 1.6, look.post)
		box(-1.5, 25.6, 0, 3, 5, 1.6, look.post)
	end
	merge(m, "Stone", solid)
	merge(m, "Glow", glow, true)
	m.WorldPivot = CFrame.identity -- no PrimaryPart: it would drag the pivot up to the middle of the stone
	return m
end

-- Cuts a doorway of `width` studs in every fall barrier crossing this point.
function Roads.openBarrier(at: Vector3, width: number): number
	local n = 0
	for _, p in Workspace:GetPartBoundsInBox(CFrame.new(at + Vector3.new(0, 4, 0)), Vector3.new(6, 6, 6)) do
		if p.Name == "FallBarrier" and p:IsA("Part") then
			local alongX = p.Size.X > p.Size.Z
			local centre, half = if alongX then p.Position.X else p.Position.Z, (if alongX then p.Size.X else p.Size.Z) / 2
			local c = if alongX then at.X else at.Z
			for _, side in { { centre - half, c - width / 2 }, { c + width / 2, centre + half } } do
				local len = side[2] - side[1]
				if len > 0.5 then
					local q = p:Clone()
					local mid = (side[1] + side[2]) / 2
					q.Size = if alongX then Vector3.new(len, p.Size.Y, p.Size.Z) else Vector3.new(p.Size.X, p.Size.Y, len)
					q.CFrame = CFrame.new(if alongX then mid else p.Position.X, p.Position.Y, if alongX then p.Position.Z else mid)
					q.Parent = p.Parent
				end
			end
			p:Destroy()
			n += 1
		end
	end
	return n
end

function Roads.build(id: string): string
	assert(RunService:IsEdit(), "Skyways: Edit mode only")
	local Logic = (loadstring :: any)((ReplicatedStorage :: any).Shared.Logic.Skyways.Source)()
	local look = (LOOK :: any)[id]
	local folder = Workspace:FindFirstChild("Skyways") or Instance.new("Folder")
	folder.Name = "Skyways"
	folder.Parent = Workspace
	local old = folder:FindFirstChild(id)
	if old then
		old:Destroy()
	end
	local m = Instance.new("Model")
	m.Name = id
	m.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	m.Parent = folder
	local pts = Logic.path(id)
	local n = #pts - 1
	local HW, WALL = Logic.HALF_WIDTH, Logic.WALL
	local rails: { BasePart }, lamps: { BasePart } = {}, {}
	local trims, archTemplate = 0, arch(id, look)
	for i = 1, n do
		local a, b = pts[i], pts[i + 1]
		local va, vb = Vector3.new(a.x, a.y, a.z), Vector3.new(b.x, b.y, b.z)
		local len = (vb - va).Magnitude
		-- the deck's top is the path; neighbours differ by a hair so their overlap never flickers
		local cf = CFrame.lookAt(va:Lerp(vb, 0.5), vb) * CFrame.new(0, -1.2 + (i % 2) * 0.03, 0)
		local dir = (vb - va).Unit
		local speed = Logic.laneSpeed(i, n)
		local over = len + 1.6
		local lane = HW - 0.6
		local shade = if i % 2 == 0 then 1 else 0.94
		local function tone(hex: number): Color3
			local c = rgb(hex)
			return Color3.new(c.R * shade, c.G * shade, c.B * shade)
		end
		-- right-hand lane goes out, left-hand lane comes home
		local out = part(m, "LaneOut", Vector3.new(lane, 2.4, over), cf * CFrame.new(lane / 2, 0, 0), look.out, true)
		local back = part(m, "LaneBack", Vector3.new(lane, 2.4, over), cf * CFrame.new(-lane / 2, 0, 0), look.back, true)
		out.Color, back.Color = tone(look.out), tone(look.back)
		out.AssemblyLinearVelocity = dir * speed
		back.AssemblyLinearVelocity = -dir * speed
		for _, d in { out, back } do
			pcall(function()
				d.CollisionGroup = "WorldGround"
			end)
		end
		for _, s in { -1, 1 } do
			table.insert(rails, part(Workspace, "r", Vector3.new(1.2, 3.4, over), cf * CFrame.new(s * HW, 1.6, 0), look.rail, false))
			local w = part(m, "Wall", Vector3.new(1, WALL, over), cf * CFrame.new(s * (HW + 0.1), WALL / 2, 0), 0, true)
			w.Transparency, w.CanQuery = 1, false
			if i % 5 == 0 then
				table.insert(rails, part(Workspace, "p", Vector3.new(2.2, 5.4, 2.2), cf * CFrame.new(s * HW, 2.2, 0), look.post, false))
				table.insert(lamps, part(Workspace, "l", Vector3.new(1.8, 1.4, 1.8), cf * CFrame.new(s * HW, 5.6, 0), look.glow, false))
			end
		end
		if speed > 0 then -- a low kerb keeps the two directions apart; the landings are open
			table.insert(rails, part(Workspace, "k", Vector3.new(0.9, 1.7, over), cf * CFrame.new(0, 1.6, 0), look.post, false))
			local w = part(m, "Kerb", Vector3.new(0.9, WALL, over), cf * CFrame.new(0, WALL / 2, 0), 0, true)
			w.Transparency, w.CanQuery = 1, false
			-- runners painted on the lanes; the lanes' own motion is what moves the player
			for _, s in { -1, 1 } do
				local z = 0
				for _, wing in { -1, 1 } do
					table.insert(lamps, part(Workspace, "c", Vector3.new(0.9, 0.3, 4.4), cf * CFrame.new(s * lane / 2 + wing * 1.35, 1.2, z) * CFrame.Angles(0, math.rad((if s > 0 then 45 else 135) * wing), 0), look.glow, false))
				end
			end
		end
		table.insert(rails, part(Workspace, "u", Vector3.new(HW * 1.1, 2.6, over), cf * CFrame.new(0, -2.4, 0), look.keel, false))
		table.insert(rails, part(Workspace, "u", Vector3.new(HW * 0.5, 2, over), cf * CFrame.new(0, -4.6, 0), look.keel, false))
		if i % 12 == 0 or i == n then
			trims += 1
			merge(m, "Trim" .. trims, rails)
			merge(m, "Lamps" .. trims, lamps, true)
			rails, lamps = {}, {}
			task.wait()
		end
		if i % 11 == 7 and i < n - 3 then
			local c = archTemplate:Clone()
			c:PivotTo(CFrame.lookAt(va, Vector3.new(vb.X, va.Y, vb.Z)))
			c.Parent = m
		end
	end
	-- the hub gate: an arch with the island's name and a wall of paint until the island is unlocked
	local p1, p2 = Vector3.new(pts[1].x, pts[1].y, pts[1].z), Vector3.new(pts[2].x, pts[2].y, pts[2].z)
	local door = CFrame.lookAt(p1, Vector3.new(p2.X, p1.Y, p2.Z)) * CFrame.new(0, 0, -6)
	local gate = archTemplate
	gate.Name = "Gate"
	gate:PivotTo(door)
	gate.Parent = m
	local bar = part(gate, "Barrier", Vector3.new(HW * 2, WALL + 2, 1), door * CFrame.new(0, (WALL + 2) / 2, 0), look.bar, true)
	bar.CanQuery = false
	bar.Transparency = 0.35
	bar:SetAttribute("StageId", id .. "_01")
	local sign = part(gate, "Sign", Vector3.new(25, 5, 1.2), door * CFrame.new(0, 40, 0), look.sign, false)
	sign:SetAttribute("Text", look.name)
	sign:SetAttribute("Icon", look.icon)
	sign:SetAttribute("Colour", rgb(look.sign))
	sign:AddTag("BigSign")
	local last, prev = pts[#pts], pts[#pts - 1]
	local opened = 0
	for _, e in { { pts[1], pts[2] }, { prev, last } } do
		local a, b = Vector3.new(e[1].x, e[1].y, e[1].z), Vector3.new(e[2].x, e[2].y, e[2].z)
		local d = (b - a).Unit
		for k = -30, 30, 4 do
			opened += Roads.openBarrier((if e[1] == pts[1] then a else b) + d * k, HW * 2 + 1)
		end
	end
	local count = 0
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			count += 1
		end
	end
	return string.format("%s: %d studs, %d segments, %d parts, %d barriers opened", id, Logic.length(id), n, count, opened)
end

function Roads.buildAll(): string
	local out = {}
	for _, id in { "Candy", "Crystal", "Storm" } do
		table.insert(out, Roads.build(id))
	end
	return table.concat(out, "\n")
end

-- Four voxel hot-air balloons, one in each island's colours.
function Roads.balloons(): number
	local sky = Workspace:FindFirstChild("Skylife")
	if sky then
		sky:Destroy()
	end
	local m = Instance.new("Model")
	m.Name = "Skylife"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	m.Parent = Workspace
	local C = (loadstring :: any)((script and script.Parent or game.ServerStorage.WorldTools).Centrepieces.Source)()
	local cols = { { 0x7CCB5E, 0xFFF1A0, 0xFF9DC4 }, { 0xFF6FA8, 0xFFFFFF, 0x8FF0D0 }, { 0x7FD6EE, 0xFFFFFF, 0xB59CF2 }, { 0x55618A, 0xF2C84A, 0x3FE0D0 } }
	for i, c in cols do
		local list: { BasePart } = {}
		for _, b in C.voxels(Vector3.new(-18, -28, -18), Vector3.new(18, 24, 18), 3, function(x, y, z)
			local r, th = math.sqrt(x * x + z * z), math.atan2(z, x) + math.pi
			if y < -20 then
				return if math.abs(x) < 5 and math.abs(z) < 5 then (if y > -23 then 0xC98A5A else 0x8A5A44) else nil
			elseif y < -13 then
				return if math.abs(math.abs(x) - 4) < 1.6 and math.abs(math.abs(z) - 4) < 1.6 then 0xE8D9B0 else nil
			end
			local R = if y > 4 then math.sqrt(math.max(0, 17 * 17 - (y - 4) ^ 2)) else 17 - (4 - y) * 0.62
			if r > R then
				return nil
			end
			if y > 3 and y < 9 then
				return c[3]
			end
			return if math.floor(th / (math.pi / 4)) % 2 == 0 then c[1] else c[2]
		end, 4) do
			table.insert(list, part(Workspace, "b", b.s, CFrame.new(b.p + Vector3.new(0, 1500, 0)), b.c, false))
		end
		local u = merge(m, "Balloon" .. i, list)
		if u then
			u:SetAttribute("Index", i)
			u.CFrame = CFrame.new(({ 270, 520, -510, 420 })[i], ({ 150, 210, 230, 330 })[i], ({ -80, -620, -620, -1080 })[i])
		end
	end
	return #m:GetChildren()
end

-- The hub's two corner trees stood where the gates are now.
function Roads.clearGates(): number
	local n = 0
	for _, d in Workspace.Hub:GetDescendants() do
		local at = if d:IsA("Model") and d:GetAttribute("KitId") then d:GetPivot().Position elseif d:IsA("Part") and d.Name == "Prop" then d.Position else nil
		if at and math.abs(math.abs(at.X) - 130) < 2 and math.abs(at.Z + 122) < 2 then
			local by = Vector3.new(4 * math.sign(at.X), 0, -13)
			if d:IsA("Model") then
				d:PivotTo(d:GetPivot() + by)
			else
				(d :: Part).Position += by
			end
			n += 1
		end
	end
	return n
end

return Roads
