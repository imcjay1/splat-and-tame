--!strict
-- Orchestrator Studio tool (Edit mode only): sculpts the four island centrepieces out of voxels and puts them in
-- Workspace.Islands.<Island>.Centrepiece (Persistent, so they show from spawn on every device). Each moving piece is
-- merged into ONE UnionOperation (its boxes keep their own colours), so a whole centrepiece is 20 to 40 draws and a
-- few thousand triangles, against about 30,000 for the frozen kit landmarks it replaces. Nothing is uploaded.
-- The show itself runs on each client: Client/World/Centrepieces.luau, timings in CentrepieceSpec.luau.
--   require(game.ServerStorage.WorldTools.Centrepieces).build("Meadow")   -- or Candy, Crystal, Storm
--   ... .retire("Meadow") -- moves the old kit landmark meshes to ServerStorage.RetiredLandmarks (collision stays)
-- Every piece carries attribute Joint (Vector3, its turning point, from the centrepiece origin). The model carries
-- Origin (Vector3, world floor point) and IslandId.

local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local C = {}

C.ORIGIN = {
	-- ring12: each on its island's summit, wherever Config.Islands puts the island
	Meadow = Vector3.new(-88, 125, -851),
	Candy = Vector3.new(848, 125, 22),
	Crystal = Vector3.new(0, 125, 848),
	Storm = Vector3.new(-848, 125, 22),
}
-- degrees about Y: the island's turn (Config.Islands.turn quarter turns clockwise). Pieces are drawn with the hub to the south.
C.YAW = { Meadow = 0, Candy = -90, Crystal = -180, Storm = -270 }
local function frame(islandId: string): CFrame
	return CFrame.new(C.ORIGIN[islandId]) * CFrame.Angles(0, math.rad(C.YAW[islandId]), 0)
end

type Field = (x: number, y: number, z: number) -> number?

local rng = Random.new(7)

local function hash(x: number, y: number, z: number): number
	local h = math.sin(x * 12.9898 + y * 78.233 + z * 37.719) * 43758.5453
	return h - math.floor(h)
end

local function pick(list: { number }, h: number): number
	return list[math.min(#list, math.floor(h * #list) + 1)]
end

local function rgb(hex: number): Color3
	return Color3.fromRGB(bit32.rshift(hex, 16) % 256, bit32.rshift(hex, 8) % 256, hex % 256)
end

local function jitter(c: Color3, amount: number): Color3
	local k = 1 + (rng:NextNumber() - 0.5) * 2 * amount
	return Color3.new(math.clamp(c.R * k, 0, 1), math.clamp(c.G * k, 0, 1), math.clamp(c.B * k, 0, 1))
end

export type Box = { p: Vector3, s: Vector3, c: number, r: CFrame? }

-- Samples `field` on a grid of `v`-stud voxels between lo and hi and merges same-coloured cells into boxes.
function C.voxels(lo: Vector3, hi: Vector3, v: number, field: Field, maxRun: number?): { Box }
	local nx, ny, nz = math.ceil((hi.X - lo.X) / v), math.ceil((hi.Y - lo.Y) / v), math.ceil((hi.Z - lo.Z) / v)
	local run = maxRun or 5
	local col: { [number]: number } = {}
	local function id(i: number, j: number, k: number): number
		return (j * nz + k) * nx + i
	end
	for j = 0, ny - 1 do
		for k = 0, nz - 1 do
			for i = 0, nx - 1 do
				local c = field(lo.X + (i + 0.5) * v, lo.Y + (j + 0.5) * v, lo.Z + (k + 0.5) * v)
				if c then
					col[id(i, j, k)] = c
				end
			end
		end
	end
	local function has(i: number, j: number, k: number): boolean
		return i >= 0 and j >= 0 and k >= 0 and i < nx and j < ny and k < nz and col[id(i, j, k)] ~= nil
	end
	-- cells nobody can see take any colour, so the boxes can run through them
	local inside: { [number]: boolean } = {}
	for j = 1, ny - 2 do
		for k = 1, nz - 2 do
			for i = 1, nx - 2 do
				if has(i, j, k) and has(i - 1, j, k) and has(i + 1, j, k) and has(i, j - 1, k) and has(i, j + 1, k) and has(i, j, k - 1) and has(i, j, k + 1) then
					inside[id(i, j, k)] = true
				end
			end
		end
	end
	local used: { [number]: boolean } = {}
	local out: { Box } = {}
	for j = 0, ny - 1 do
		for k = 0, nz - 1 do
			for i = 0, nx - 1 do
				local n = id(i, j, k)
				local c = col[n]
				if c and not used[n] and not inside[n] then
					local function ok(a: number, b: number, d: number): boolean
						if a >= nx or b >= ny or d >= nz then
							return false
						end
						local m = id(a, b, d)
						return not used[m] and (col[m] == c or inside[m] == true)
					end
					local wx, wy, wz = 1, 1, 1
					while wx < run and ok(i + wx, j, k) do
						wx += 1
					end
					local grow = true
					while grow and wz < run do
						for a = 0, wx - 1 do
							if not ok(i + a, j, k + wz) then
								grow = false
								break
							end
						end
						if grow then
							wz += 1
						end
					end
					grow = true
					while grow and wy < run do
						for a = 0, wx - 1 do
							for d = 0, wz - 1 do
								if not ok(i + a, j + wy, k + d) then
									grow = false
									break
								end
							end
							if not grow then
								break
							end
						end
						if grow then
							wy += 1
						end
					end
					for a = 0, wx - 1 do
						for b = 0, wy - 1 do
							for d = 0, wz - 1 do
								used[id(i + a, j + b, k + d)] = true
							end
						end
					end
					table.insert(out, {
						p = lo + Vector3.new((i + wx / 2) * v, (j + wy / 2) * v, (k + wz / 2) * v),
						s = Vector3.new(wx * v, wy * v, wz * v), c = c,
					})
				end
			end
		end
	end
	return out
end

local function append(a: { Box }, b: { Box }): { Box }
	return table.move(b, 1, #b, #a + 1, a)
end

-- One piece: the boxes merged into a single part, placed at origin * at.
function C.piece(model: Model, name: string, boxes: { Box }, opts: { joint: Vector3?, at: CFrame?, neon: boolean?, jitter: number?, glass: number?, shadow: boolean? }?): BasePart?
	local o: any = opts or {}
	local base = frame(model:GetAttribute("IslandId") :: string) * (o.at or CFrame.identity)
	local parts: { BasePart } = {}
	for _, b in boxes do
		local p = Instance.new("Part")
		p.Anchored = true
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Material = if o.neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
		p.Color = jitter(rgb(b.c), if o.neon then 0 else (o.jitter or 0.045))
		p.Size = b.s
		p.CFrame = base * CFrame.new(b.p) * (b.r or CFrame.identity)
		p.Parent = Workspace
		table.insert(parts, p)
	end
	-- merge in batches, then the batches: one huge merge can fail where small ones do not
	local function merge(list: { BasePart }): { BasePart }
		local res: { BasePart } = {}
		local size = 150
		for i = 1, #list, size do
			local first = list[i]
			local rest = table.move(list, i + 1, math.min(i + size - 1, #list), 1, {})
			local made: BasePart = first
			if #rest > 0 then
				local ok, u = pcall(function()
					return (first :: any):UnionAsync(rest, Enum.CollisionFidelity.Box, Enum.RenderFidelity.Precise)
				end)
				if ok and u then
					u.UsePartColor = false
					u.Parent = Workspace
					first:Destroy()
					for _, r in rest do
						r:Destroy()
					end
					made = u
				else
					warn("Centrepieces: merge failed for " .. name .. ": " .. tostring(u))
					for _, r in rest do
						table.insert(res, r)
					end
				end
			end
			table.insert(res, made)
			task.wait()
		end
		return res
	end
	local made = merge(parts)
	if #made > 1 and #made <= 30 then
		made = merge(made)
	end
	local main: BasePart? = nil
	for i, m in made do
		m.Name = if #made == 1 then name else name .. "_" .. i
		m.Anchored = true
		m.CanCollide, m.CanTouch, m.CanQuery = false, false, false
		m.CastShadow = o.shadow == true
		m.Material = if o.neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
		if o.glass then
			m.Transparency = o.glass
		end
		m:SetAttribute("Joint", o.joint or Vector3.zero)
		m:SetAttribute("Piece", name)
		m.Parent = model
		main = main or m
	end
	return main
end

-- A pet from the game, scaled up, as part of the scene. Tiny details are left out: nobody sees them from there.
function C.guardian(model: Model, name: string, creatureId: string, scale: number, at: CFrame, drop: { string }): Model?
	local src = ReplicatedStorage.CreatureModels:FindFirstChild(creatureId)
	if not src then
		warn("Centrepieces: no creature " .. creatureId)
		return nil
	end
	local g = src:Clone() :: Model
	for _, d in g:GetDescendants() do
		if d:IsA("BasePart") then
			local cut = false
			for _, pat in drop do
				if string.find(d.Name, pat) then
					cut = true
				end
			end
			if cut then
				d:Destroy()
			end
		end
	end
	for _, d in g:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored, d.CanCollide, d.CanTouch, d.CanQuery, d.CastShadow = true, false, false, false, false
		elseif not d:IsA("Folder") and not d:IsA("Model") and not d:IsA("SurfaceAppearance") then
			d:Destroy() -- joints, emitters, scripts: the show moves the whole animal itself
		end
	end
	for _, tagName in g:GetTags() do
		g:RemoveTag(tagName)
	end
	for k in g:GetAttributes() do
		g:SetAttribute(k, nil)
	end
	g.Name = name
	g:ScaleTo(scale)
	g:PivotTo(frame(model:GetAttribute("IslandId") :: string) * at)
	g:SetAttribute("Piece", name)
	g.Parent = model
	return g
end

------------------------------------------------------------------------ Puffmeadow: the Great Bloom

local builders: { [string]: (Model) -> () } = {}

function builders.Meadow(m: Model)
	local BARK, BARK2 = { 0x8A5A3A, 0x9A6844, 0x7A4E33 }, { 0xB07C50, 0xA06F47 }
	-- trunk: a slow twist with flutes, over a hollow the chest sits in
	local boxes = C.voxels(Vector3.new(-30, 0, -30), Vector3.new(30, 105, 30), 3, function(x, y, z)
		local cx, cz = 4 * math.sin(y / 34), 3 * math.cos(y / 28) - 3
		local dx, dz = x - cx, z - cz
		local r, th = math.sqrt(dx * dx + dz * dz), math.atan2(dz, dx)
		local R = 10.5 + 10 * math.exp(-y / 15) + 1.8 * math.sin(3 * th + y * 0.09)
		if r > R then
			return nil
		end
		if math.abs(x) < 9 and z > -5 and y < 20 - (x / 9) ^ 2 * 6 then
			return nil
		end
		return if math.sin(3 * th + y * 0.09) > 0.45 then pick(BARK2, hash(math.floor(y / 9), math.floor(th * 3), 1)) else pick(BARK, hash(math.floor(y / 9), math.floor(th * 3), 2))
	end)
	-- roots, along the old root collision
	for i, r in { { 50, 29, 78 }, { 52, -23, 78 }, { -1, -30, 38 }, { -30, -17, 40 }, { -28, 4, 36 }, { -29, 27, 44 } } do
		local len = r[3]
		local d = Vector3.new(r[1], 0, r[2]).Unit
		append(boxes, C.voxels(Vector3.new(math.min(0, d.X * len) - 9, 0, math.min(0, d.Z * len) - 9), Vector3.new(math.max(0, d.X * len) + 9, 18, math.max(0, d.Z * len) + 9), 3, function(x, y, z)
			local along = x * d.X + z * d.Z
			local side = math.abs(x * d.Z - z * d.X + 4 * math.sin(along / 11 + i))
			if along < 13 or along > len then
				return nil
			end
			local k = 1 - (along - 13) / (len - 13)
			if side > 2 + 4.5 * k or y > 1.5 + 14 * k ^ 1.4 - side * 0.5 then
				return nil
			end
			return if y > 12 * k ^ 1.4 - 2 and hash(math.floor(along / 9), i, 3) > 0.55 then 0x7FC05A else pick(BARK, hash(math.floor(along / 6), i, 5))
		end))
	end
	C.piece(m, "Trunk", boxes, { shadow = true })

	local clusters = { { 0, 116, -3, 42, 25 } }
	for i = 0, 5 do
		local a = math.rad(i * 60 + 20)
		table.insert(clusters, { math.cos(a) * 47, if i % 2 == 0 then 92 else 106, math.sin(a) * 47 - 3, 28, 17 })
	end
	local arms: { Box } = {}
	for i = 2, #clusters do
		local c = clusters[i]
		local from, to = Vector3.new(0, 62 + i * 3, -3), Vector3.new(c[1], c[2] - 6, c[3])
		for s = 0, 7 do
			local at = from:Lerp(to, s / 7) + Vector3.new(0, -7 * math.sin(math.pi * s / 7), 0)
			local w = 9 - s * 0.6
			table.insert(arms, { p = at, s = Vector3.new(w, w, w), c = pick(BARK, hash(i, s, 0)) })
		end
	end
	C.piece(m, "Branches", arms)
	for i, c in clusters do
		local R, H = c[4], c[5]
		C.piece(m, "Canopy" .. i, C.voxels(Vector3.new(-R - 5, -H - 5, -R - 5), Vector3.new(R + 5, H + 5, R + 5), 4, function(x, y, z)
			local wob = 1 + 0.17 * math.sin(x / 6 + i) * math.cos(z / 5 - i) + 0.1 * math.sin(y / 3 + x / 9)
			local yy = if y < 0 then y / 0.6 else y
			local d = (x * x + z * z) / (R * R) + (yy * yy) / (H * H)
			if d > wob then
				return nil
			end
			local h = hash(math.floor(x / 4), math.floor(y / 4), math.floor(z / 4) + i)
			if d > wob * 0.72 and y > -H * 0.2 and h > 0.9 then
				return if h > 0.96 then 0xFFE4EC else 0xFF9DC4
			end
			local t = (y + H * 0.6) / (1.6 * H) + 0.16 * (hash(math.floor(x / 8), math.floor(y / 4), math.floor(z / 8)) - 0.5)
			return if t > 0.72 then 0x7CCB5E elseif t > 0.42 then 0x5BB452 elseif t > 0.2 then 0x47A04A else 0x368743
		end, 3), { jitter = 0.07, at = CFrame.new(c[1], c[2], c[3]), joint = Vector3.new(c[1], c[2] - H * 0.6, c[3]), shadow = i == 1 })
	end

	-- the crown flower: two rings of eight petals round a glowing heart
	local top = Vector3.new(0, 142, -3)
	local function petal(len: number, wide: number, cols: { number }): { Box }
		return C.voxels(Vector3.new(-wide - 4, -4, 0), Vector3.new(wide + 4, 18, len), 3.5, function(x, y, z)
			local t = z / len
			local w = wide * math.sin(math.pi * math.min(1, 0.12 + t * 0.86)) ^ 0.55
			if math.abs(x) > w then
				return nil
			end
			local rise = 9 * t * t + 2.5 * (x / wide) ^ 2 * 2
			if y < rise - 2.6 or y > rise + 1.8 then
				return nil
			end
			if math.abs(x) < 2 and t < 0.75 then
				return cols[4]
			end
			return if t < 0.3 then cols[1] elseif t < 0.72 then cols[2] else cols[3]
		end)
	end
	local outer = petal(50, 14, { 0xF0559B, 0xFF7DB4, 0xFFC4DC, 0xE8428C })
	local inner = petal(34, 10.5, { 0xFF86BC, 0xFFB3D3, 0xFFF0F6, 0xFF6FAE })
	for i = 0, 7 do
		C.piece(m, "PetalOuter" .. i + 1, outer, { at = CFrame.new(top) * CFrame.Angles(0, math.rad(i * 45), 0), joint = top })
		C.piece(m, "PetalInner" .. i + 1, inner, { at = CFrame.new(top + Vector3.new(0, 3, 0)) * CFrame.Angles(0, math.rad(i * 45 + 22.5), 0), joint = top + Vector3.new(0, 3, 0) })
	end
	C.piece(m, "Heart", C.voxels(Vector3.new(-12, -12, -12), Vector3.new(12, 12, 12), 3, function(x, y, z)
		local d = x * x + y * y + z * z
		return if d < 121 then (if hash(x, y, z) > 0.6 then 0xFFF3B0 else 0xFFD13A) else nil
	end), { at = CFrame.new(top + Vector3.new(0, 11, 0)), joint = top + Vector3.new(0, 11, 0), neon = true })

	local lamps: { Box } = {}
	for i = 0, 11 do
		local a = math.rad(i * 30)
		local r, y = 60 + 10 * (i % 2), 66 + 9 * (i % 3)
		table.insert(lamps, { p = Vector3.new(math.cos(a) * r, y, math.sin(a) * r - 3), s = Vector3.new(4, 5, 4), c = if i % 3 == 0 then 0xFFD166 elseif i % 3 == 1 then 0xFFF1A0 else 0xFF9DC4 })
	end
	C.piece(m, "Lanterns", lamps, { neon = true, joint = Vector3.new(0, 70, -3) })

	for i = 1, 3 do
		local a = math.rad(i * 120)
		local at = Vector3.new(math.cos(a) * 98, 62 + i * 16, math.sin(a) * 98 - 3)
		C.piece(m, "Islet" .. i, C.voxels(Vector3.new(-15, -21, -15), Vector3.new(15, 18, 15), 3, function(x, y, z)
			local r = math.sqrt(x * x + z * z)
			if y < 0 then
				if r > 13 * (1 + y / 22) + 1.5 * math.sin(x + z * 2) then
					return nil
				end
				return if y > -3 then 0x69B157 elseif y > -7 then 0xA06A44 else pick({ 0xC4A98C, 0xB39A80, 0xD6C7AE }, hash(x, y, z))
			end
			local tx, tz = x - 3, z + 2
			if math.abs(tx) < 1.6 and math.abs(tz) < 1.6 and y < 7 then
				return 0x8A5A3A
			end
			if tx * tx + tz * tz + (y - 11) ^ 2 * 1.3 < 44 then
				return if hash(x, y, z + i) > 0.7 then 0xFFE4EC else 0xFF9DC4
			end
			return nil
		end), { at = CFrame.new(at), joint = Vector3.new(0, 0, -3) })
	end
	C.guardian(m, "Guardian", "Moonmoth", 4.6, CFrame.new(74, 128, -3), { "Dab" })
end

------------------------------------------------------------------------ Sugar Shelf: the Grand Carousel

function builders.Candy(m: Model)
	local SPRINKLE = { 0xFF5FA2, 0x9AD8FF, 0xFFD36E, 0x8FF0D0, 0xB98CFF }
	local function cake(y0: number, y1: number, R: number, body: { number }, icing: number, seed: number): Field
		return function(x, y, z)
			local r, th = math.sqrt(x * x + z * z), math.atan2(z, x)
			if y < y0 or y > y1 or r > R + (if y > y1 - 5 then 1.8 else 0) then
				return nil
			end
			local drip = 5 + 5 * math.abs(math.sin(th * 3 + seed)) + 3 * math.sin(th * 7 + seed * 2)
			if y > y1 - drip then
				return if hash(math.floor(x / 3), math.floor(y / 3), math.floor(z / 3) + seed) > 0.9 then pick(SPRINKLE, hash(x, y, z)) else icing
			end
			local band = math.floor((y - y0) / 6)
			return body[band % #body + 1]
		end
	end
	local base = cake(0, 32, 28.5, { 0xF48BB8, 0xFFB3D1, 0xF48BB8, 0xE8709F }, 0xFFF6EC, 1)
	local boxes = C.voxels(Vector3.new(-33, 0, -33), Vector3.new(33, 33, 33), 3, function(x, y, z)
		if y < 21 and (math.abs(x) < 8.2 or math.abs(z) < 8.2) then
			return nil -- four doors through the cake: the chest is inside
		end
		return base(x, y, z)
	end)
	-- the still middle: a mirrored drum, then two more tiers over the roof
	local t2 = cake(92, 113, 22, { 0x8FF0D0, 0xB6F7E2 }, 0xFFFFFF, 3)
	local t3 = cake(113, 131, 14, { 0xFFE38A, 0xFFF1A8 }, 0xFF9CC8, 5)
	append(boxes, C.voxels(Vector3.new(-26, 32, -26), Vector3.new(26, 132, 26), 3, function(x, y, z)
		local r, th = math.sqrt(x * x + z * z), math.atan2(z, x)
		if y < 92 then
			if r > 13 then
				return nil
			end
			return if math.floor((th + math.pi) / (math.pi / 6)) % 2 == 0 then 0x9AD8FF else 0xFFF6EC
		end
		return t2(x, y, z) or t3(x, y, z)
	end))
	for i = 0, 3 do -- candy canes at the corners
		local a = math.rad(45 + i * 90)
		local cx, cz = math.cos(a) * 44, math.sin(a) * 44
		append(boxes, C.voxels(Vector3.new(cx - 14, 0, cz - 4), Vector3.new(cx + 14, 54, cz + 4), 3, function(x, y, z)
			local dx, dz = x - cx, z - cz
			if math.abs(dz) > 3 then
				return nil
			end
			local dir = if cx > 0 then -1 else 1
			local onStem = y < 40 and math.abs(dx) <= 3
			local rr = math.sqrt((dx - dir * 7) ^ 2 + (y - 40) ^ 2)
			local onHook = y >= 40 and rr > 4 and rr < 10.2
			if not (onStem or onHook) then
				return nil
			end
			return if math.floor((y + dx) / 6) % 2 == 0 then 0xE8427C else 0xFFFFFF
		end))
	end
	C.piece(m, "Cake", boxes, { shadow = true })

	local ride: { Box } = {}
	append(ride, C.voxels(Vector3.new(-45, 32, -45), Vector3.new(45, 93, 45), 3, function(x, y, z)
		local r, th = math.sqrt(x * x + z * z), math.atan2(z, x) + math.pi
		local sector = math.floor(th / (math.pi / 8)) % 2
		if y < 35 then
			return if r < 38 and r > 13 then (if r > 34 then 0xFFD36E elseif sector == 0 then 0xFFF1D6 else 0xF2C58A) else nil
		end
		if y >= 68 then -- striped roof, a stepped cone with a scalloped edge
			local R = 42 * (1 - ((y - 71) / 27)) ^ 0.85
			if y < 71 then
				return if r < 43 and r > 36 and math.sin(th * 16) > -0.2 then (if sector == 0 then 0xFF6FA8 else 0xFFFFFF) else nil
			end
			return if r < R and r > R - 9 then (if r > 40 then 0xFFD36E elseif sector == 0 then 0xFF6FA8 else 0xFFF6FA) else nil
		end
		return nil
	end))
	for i = 0, 7 do
		local a = math.rad(i * 45 + 22.5)
		for s = 0, 5 do
			table.insert(ride, { p = Vector3.new(math.cos(a) * 34, 38 + s * 6, math.sin(a) * 34), s = Vector3.new(2.6, 6, 2.6), c = if s % 2 == 0 then 0xFFD36E else 0xFFFFFF })
		end
	end
	C.piece(m, "Carousel", ride, { joint = Vector3.new(0, 35, 0), shadow = true })
	local bulbs: { Box } = {}
	for i = 0, 15 do
		local a = math.rad(i * 22.5)
		table.insert(bulbs, { p = Vector3.new(math.cos(a) * 43, 72, math.sin(a) * 43), s = Vector3.new(3, 3, 3), c = if i % 2 == 0 then 0xFFF3B0 else 0x9CF5EC })
	end
	C.piece(m, "Bulbs", bulbs, { neon = true, joint = Vector3.new(0, 35, 0) })
	for i = 1, 6 do
		local a = math.rad(i * 60)
		C.guardian(m, "Pony" .. i, "Macarousel", 3.8, CFrame.new(math.cos(a) * 25, 48, math.sin(a) * 25) * CFrame.Angles(0, -a, 0), { "Dab" })
	end

	-- the giant lollipop, its face to spawn
	local face = CFrame.new(0, 190, 0) * CFrame.identity -- its face to the hub
	C.piece(m, "Stick", { { p = Vector3.new(0, 146, 0), s = Vector3.new(6, 32, 6), c = 0xFFF6EC }, { p = Vector3.new(0, 158, 0), s = Vector3.new(26, 7, 9), c = 0xFF5FA2 }, { p = Vector3.new(0, 158, 0), s = Vector3.new(8, 9, 11), c = 0xE8427C } })
	C.piece(m, "Lollipop", C.voxels(Vector3.new(-37, -37, -5), Vector3.new(37, 37, 5), 3.36, function(x, y, z)
		local r, th = math.sqrt(x * x + y * y), math.atan2(y, x)
		if r > 35 or (r > 31 and math.abs(z) > 3.4) then
			return nil
		end
		if r < 5 then
			return 0xFFFFFF
		end
		local k = (th / (2 * math.pi) * 6 + r / 17) % 2
		if r > 31.5 then
			return 0xFFF6FA
		end
		return if k < 0.7 then 0xFF4F97 elseif k < 1 then 0xFF9CC8 elseif k < 1.7 then 0xFFFFFF else 0x8FF0D0
	end, 4), { at = face, joint = Vector3.new(0, 190, 0), jitter = 0.02 })
	for i = 1, 5 do
		local a = math.rad(i * 72)
		local col = SPRINKLE[i]
		C.piece(m, "Gumball" .. i, C.voxels(Vector3.new(-9, -9, -9), Vector3.new(9, 9, 9), 3, function(x, y, z)
			if x * x + y * y + z * z > 74 then
				return nil
			end
			return if x < -1 and y > 3 and z > 1 then 0xFFFFFF else col
		end), { at = CFrame.new(math.cos(a) * 62, 112 + 10 * (i % 2), math.sin(a) * 62), joint = Vector3.new(0, 112, 0) })
	end
	for i = 1, 10 do
		local col = SPRINKLE[i % 5 + 1]
		C.piece(m, "Rocket" .. i, { { p = Vector3.zero, s = Vector3.new(9, 3, 3), c = col }, { p = Vector3.zero, s = Vector3.new(3, 9, 3), c = col }, { p = Vector3.zero, s = Vector3.new(3, 3, 9), c = 0xFFFFFF } },
			{ at = CFrame.new(0, 128, 0), joint = Vector3.new(0, 128, 0), neon = true })
	end
end

------------------------------------------------------------------------ Glassreach: the Aurora Heart

function builders.Crystal(m: Model)
	local ICE = { 0x7FD6EE, 0xA5E6F7, 0x5FC4E6 }
	local boxes = C.voxels(Vector3.new(-30, 0, -30), Vector3.new(30, 42, 30), 3, function(x, y, z)
		local ax, az = math.abs(x), math.abs(z)
		local r = math.sqrt(x * x + z * z)
		if y > 26 then -- the circlet
			if r > 29 or r < 15 then
				return nil
			end
			if y > 38 then
				return if math.sin(math.atan2(z, x) * 8) > 0.2 and r > 20 then 0xFFFFFF else nil
			end
			return if y > 29 and y < 33 then 0xF2D58A elseif hash(math.floor(x / 6), y, math.floor(z / 6)) > 0.5 then 0xE8F4FC else 0xD3E6F6
		end
		local w = 7.5 - y * 0.05 + (if y < 6 then 1.6 else 0)
		if math.abs(ax - 14) + math.abs(az - 14) * 0.6 < w + 2 and math.abs(ax - 14) < w and math.abs(az - 14) < w then
			return if y < 6 then 0xE8F4FC else pick(ICE, hash(math.floor(x / 5), math.floor(y / 8), math.floor(z / 5)))
		end
		return nil
	end)
	C.piece(m, "Circlet", boxes, { shadow = true })

	local function spike(W: number, H: number, cols: { number }, v: number?): { Box }
		return C.voxels(Vector3.new(-W - 3, 0, -W - 3), Vector3.new(W + 3, H, W + 3), v or 3, function(x, y, z)
			local w = W * math.min(1, (H - y) / (0.42 * H)) * (0.8 + 0.2 * math.min(1, y / 12))
			if math.abs(x) + math.abs(z) > w then
				return nil
			end
			if y > H * 0.86 then
				return 0xFFFFFF
			end
			return if x > 0 and z > 0 then cols[1] elseif x > 0 then cols[2] elseif z > 0 then cols[3] else cols[4]
		end, 7)
	end
	for i = 1, 8 do
		local a = math.rad(i * 45)
		local tall = i % 2 == 0
		local cols = if tall then { 0xA5E6F7, 0x6FCDEB, 0xD4F4FC, 0x4FB2DD } else { 0xD9C8FF, 0xB59CF2, 0xEDE4FF, 0x9A7FE6 }
		local at = Vector3.new(math.cos(a) * 24, 36, math.sin(a) * 24)
		C.piece(m, "Spike" .. i, spike(if tall then 11 else 8, if tall then 66 else 42, cols), {
			at = CFrame.new(at) * CFrame.Angles(0, -a, 0) * CFrame.Angles(0, 0, math.rad(-17)), joint = at,
		})
	end

	-- the heart: eight shards of one gem round a burning core
	local GEM = { { 0xFF9CE0, 0xC78BFF }, { 0x9AD8FF, 0x7FA8FF }, { 0xE4B8FF, 0x9A7FE6 }, { 0xB8F4FF, 0x5FC4E6 } }
	local mid = Vector3.new(0, 142, 0)
	local n = 0
	for _, sy in { 1, -1 } do
		for q, s in { { 1, 1 }, { -1, 1 }, { -1, -1 }, { 1, -1 } } do
			n += 1
			local cols = GEM[(q + (if sy > 0 then 0 else 1)) % 4 + 1]
			C.piece(m, "Shard" .. n, C.voxels(Vector3.new(if s[1] > 0 then 0 else -33, if sy > 0 then 0 else -57, if s[2] > 0 then 0 else -33), Vector3.new(if s[1] > 0 then 33 else 0, if sy > 0 then 57 else 0, if s[2] > 0 then 33 else 0), 3, function(x, y, z)
				local d = math.abs(x) / 31 + math.abs(y) / 57 + math.abs(z) / 31
				if d > 1 or d < 0.62 then
					return nil
				end
				if math.abs(x) < 3 or math.abs(z) < 3 then
					return 0xFFFFFF
				end
				return if hash(math.floor(x / 6), math.floor(y / 9), math.floor(z / 6)) > 0.45 then cols[1] else cols[2]
			end), { at = CFrame.new(mid), joint = mid })
		end
	end
	C.piece(m, "Core", C.voxels(Vector3.new(-18, -33, -18), Vector3.new(18, 33, 18), 3, function(x, y, z)
		local d = math.abs(x) / 17 + math.abs(y) / 33 + math.abs(z) / 17
		return if d < 1 then (if d < 0.6 or hash(x, y, z) > 0.5 then 0xFFF0FA else 0xFF8FD8) else nil
	end), { at = CFrame.new(mid), joint = mid, neon = true })

	for i, r in { 50, 62, 74 } do
		local ring: { Box } = {}
		local count = 24 + i * 4
		local seg = 2 * math.pi * r / count
		for k = 0, count - 1 do
			local a = 2 * math.pi * k / count
			local big = k % 4 == 0
			table.insert(ring, {
				p = Vector3.new(math.cos(a) * r, 0, math.sin(a) * r), s = Vector3.new(if big then 7 else 4, if big then 7 else 4, seg + 0.6), r = CFrame.Angles(0, -a, 0),
				c = if big then 0xF2D58A elseif k % 2 == 0 then 0xFFFFFF else ({ 0x9AD8FF, 0xC9B6FF, 0xFFB3E6 })[i],
			})
		end
		C.piece(m, "Ring" .. i, ring, { at = CFrame.new(mid), joint = mid, jitter = 0.02 })
	end
	for i = 1, 8 do
		local a = math.rad(i * 45 + 10)
		C.piece(m, "Floe" .. i, spike(6, 20 + 6 * (i % 3), if i % 2 == 0 then { 0xA5E6F7, 0x6FCDEB, 0xD4F4FC, 0x4FB2DD } else { 0xFFC4EC, 0xE88FD0, 0xFFE4F6, 0xC96FB8 }, 1.8), {
			at = CFrame.new(math.cos(a) * 94, 78 + 18 * (i % 3), math.sin(a) * 94), joint = Vector3.new(0, 90, 0),
		})
	end
	C.guardian(m, "Guardian", "AuroraRay", 4.4, CFrame.new(116, 150, 0), { "Dab", "StarFlecks" })
end

------------------------------------------------------------------------ Thunderhead: the Storm Forge

function builders.Storm(m: Model)
	local ROCK, STEEL = { 0x343C50, 0x3F4860, 0x2A3143 }, { 0x7D8BA6, 0x93A1BA, 0x6A7792 }
	local boxes = C.voxels(Vector3.new(-24, 0, -27), Vector3.new(24, 39, 21), 3, function(x, y, z)
		local zz = z + 3
		local half = if y < 14 then 21 else 18
		local ax, az = math.abs(x), math.abs(zz)
		local col = hash(math.floor(x / 6), 0, math.floor(z / 6))
		if ax > half or az > half or y > 34 + col * 5 then
			return nil
		end
		if ax < 7 and z > 8 and y < 13 then
			return nil -- the forge mouth
		end
		return if y > 30 and col > 0.7 then 0x31AB92 else pick(ROCK, col)
	end, 4)
	-- the anvil: foot, waist, face and a long horn
	append(boxes, C.voxels(Vector3.new(-66, 39, -18), Vector3.new(45, 81, 18), 3, function(x, y, z)
		local az = math.abs(z)
		local band = hash(math.floor(x / 9), math.floor(y / 6), math.floor(z / 9))
		if y < 48 then
			return if math.abs(x) < 27 - (y - 39) * 0.5 and az < 16.5 then pick(STEEL, band * 0.6) else nil
		elseif y < 60 then
			return if math.abs(x) < 15 and az < 10.5 then 0x5A6680 else nil
		end
		if x >= -30 then
			return if x < 42 and az < 16.5 then (if y > 78 then 0xC4D0E2 else pick(STEEL, band)) else nil
		end
		local t = (-30 - x) / 34 -- the horn tapers away, its top level with the face
		return if t < 1 and az < 14 * (1 - t) ^ 0.7 and y > 60 + 15 * t then (if y > 78 then 0xC4D0E2 else pick(STEEL, band)) else nil
	end, 6))
	C.piece(m, "Anvil", boxes, { shadow = true })
	C.piece(m, "Forge", {
		{ p = Vector3.new(0, 5, 9), s = Vector3.new(12, 9, 2), c = 0xFF8A3A }, { p = Vector3.new(0, 4, 10), s = Vector3.new(8, 6, 2), c = 0xFFD36E },
		{ p = Vector3.new(6, 70, 16.8), s = Vector3.new(27, 2.5, 1.2), c = 0x3FE0D0 }, { p = Vector3.new(-6, 70, 16.8), s = Vector3.new(2.5, 9, 1.2), c = 0x3FE0D0 }, { p = Vector3.new(18, 70, 16.8), s = Vector3.new(2.5, 9, 1.2), c = 0x3FE0D0 },
		{ p = Vector3.new(6, 66, 16.8), s = Vector3.new(9, 2.5, 1.2), c = 0x9CF5EC },
	}, { neon = true })

	-- the hammer hangs head down, handle up, over the face of the anvil
	local strike = Vector3.new(6, 81, 0)
	local hammer = C.voxels(Vector3.new(-27, 0, -18), Vector3.new(27, 99, 18), 3, function(x, y, z)
		local ax, az = math.abs(x), math.abs(z)
		if y < 30 then
			if ax > 25.5 or az > 15 or ((ax > 22 or az > 12) and (y < 3 or y > 27)) then
				return nil
			end
			return if ax > 18 then (if ax > 21 then 0xF2C84A else 0xC99A2E) else pick({ 0x9FB0CC, 0xB4C3DB, 0x8A9BB8 }, hash(math.floor(x / 9), math.floor(y / 9), math.floor(z / 9)))
		end
		if y < 90 then
			return if ax < 4.6 and az < 4.6 then (if math.floor(y / 6) % 2 == 0 then 0x5A3E30 else 0x73503C) else nil
		end
		return if ax < 7.6 and az < 7.6 then 0xF2C84A else nil
	end, 6)
	C.piece(m, "Hammer", hammer, { at = CFrame.new(strike), joint = strike, shadow = true })
	local glyph: { Box } = {}
	for _, s in { 15.6, -15.6 } do
		append(glyph, { { p = Vector3.new(-3, 20, s), s = Vector3.new(3, 9, 1.2), c = 0xFFE14D }, { p = Vector3.new(0, 15, s), s = Vector3.new(9, 3, 1.2), c = 0xFFE14D }, { p = Vector3.new(3, 10, s), s = Vector3.new(3, 9, 1.2), c = 0xFFE14D } })
	end
	C.piece(m, "Rune", glyph, { at = CFrame.new(strike), joint = strike, neon = true })
	local shock: { Box } = {}
	for k = 0, 23 do
		local a = math.rad(k * 15)
		table.insert(shock, { p = Vector3.new(math.cos(a) * 30, 0, math.sin(a) * 30), s = Vector3.new(1, 1.6, 8.2), r = CFrame.Angles(0, -a, 0), c = if k % 2 == 0 then 0x9CF5EC else 0xFFF3B0 })
	end
	C.piece(m, "Shock", shock, { at = CFrame.new(strike), joint = strike, neon = true })

	-- the storm: five turning cloud wheels, wider as they climb, with an open eye the hammer rises into
	for i, w in { { 178, 32, 62, 6 }, { 226, 36, 88, 7 }, { 282, 42, 118, 8 }, { 344, 50, 150, 9 }, { 412, 30, 182, 10 } } do
		local y0, rIn, rOut, v = w[1], w[2], w[3], w[4]
		local arms = 2 + i % 2
		C.piece(m, "Cloud" .. i, C.voxels(Vector3.new(-rOut - v, -v * 2, -rOut - v), Vector3.new(rOut + v, v * 3, rOut + v), v, function(x, y, z)
			local r, th = math.sqrt(x * x + z * z), math.atan2(z, x)
			if r < rIn or r > rOut then
				return nil
			end
			local arm = math.sin(arms * th + r / (8 + i * 3.4))
			local edge = (r - rIn) / (rOut - rIn)
			if arm < -0.15 + 0.5 * edge then
				return nil
			end
			local puff = 0.6 + 0.9 * hash(math.floor(x / (v * 2)), i, math.floor(z / (v * 2)))
			if y > v * 1.7 * puff * (arm + 0.6) or y < -v * 1.2 * puff then
				return nil
			end
			return if y > v then 0xDDE2F6 elseif y > 0 then 0x9AA4CC elseif y > -v then 0x5E668F else 0x343A5A
		end, 4), { at = CFrame.new(0, y0, 0), joint = Vector3.new(0, y0, 0) })
	end
	for i = 1, 4 do
		local zig: { Box } = {}
		local a = math.rad(i * 90 + 35)
		local from, to = Vector3.new(math.cos(a) * 52, 184, math.sin(a) * 52), Vector3.new(math.cos(a) * 14 + 6, 84, math.sin(a) * 10)
		if i > 2 then -- two bolts miss, out over the island
			from, to = Vector3.new(math.cos(a) * 96, 280, math.sin(a) * 96), Vector3.new(math.cos(a) * 118, 120, math.sin(a) * 118)
		end
		local last = from
		for s = 1, 7 do
			local at = from:Lerp(to, s / 7)
			if s < 7 then
				at += Vector3.new((hash(i, s, 1) - 0.5) * 26, 0, (hash(i, s, 2) - 0.5) * 26)
			end
			local len = (at - last).Magnitude
			table.insert(zig, { p = last:Lerp(at, 0.5), s = Vector3.new(4.4 - s * 0.3, 4.4 - s * 0.3, len + 2), r = CFrame.lookAt(Vector3.zero, at - last), c = if s % 2 == 0 then 0xFFF7C2 else 0xFFE14D })
			last = at
		end
		C.piece(m, "Bolt" .. i, zig, { neon = true, joint = Vector3.new(0, 100, 0) })
	end
	C.guardian(m, "Guardian", "TempestWhale", 5.2, CFrame.new(130, 124, 0), { "Dab", "Veins", "EyeGlint", "CloudWake" })
end

------------------------------------------------------------------------ entry points

function C.build(islandId: string): (Model, string)
	assert(RunService:IsEdit(), "Centrepieces: Edit mode only")
	rng = Random.new(7) -- the same scene every time
	local isl = Workspace.Islands:FindFirstChild(islandId) :: Instance
	local old = isl:FindFirstChild("Centrepiece")
	if old then
		old:Destroy()
	end
	local m = Instance.new("Model")
	m.Name = "Centrepiece"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	m:SetAttribute("IslandId", islandId)
	m:SetAttribute("Origin", C.ORIGIN[islandId])
	m:SetAttribute("Yaw", C.YAW[islandId])
	m.Parent = isl
	builders[islandId](m)
	local parts, tris = 0, 0
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			parts += 1
			local ok, n = pcall(function()
				return (d :: any).TriangleCount
			end)
			tris += if ok and type(n) == "number" then n else 12
		end
	end
	return m, string.format("%s: %d parts, %d triangles (merged pieces)", islandId, parts, tris)
end

-- Four voxel hot-air balloons, one in each island's colours.
function C.balloons(): number
	local sky = Workspace:FindFirstChild("Skylife")
	if sky then
		sky:Destroy()
	end
	local m = Instance.new("Model")
	m.Name = "Skylife"
	m.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	m.Parent = Workspace
	local cols = { { 0x7CCB5E, 0xFFF1A0, 0xFF9DC4 }, { 0xFF6FA8, 0xFFFFFF, 0x8FF0D0 }, { 0x7FD6EE, 0xFFFFFF, 0xB59CF2 }, { 0x55618A, 0xF2C84A, 0x3FE0D0 } }
	for i, c in cols do
		m:SetAttribute("IslandId", "Meadow") -- piece() places from an island's origin; the balloon is moved after
		local u = C.piece(m, "Balloon" .. i, C.voxels(Vector3.new(-18, -28, -18), Vector3.new(18, 24, 18), 3, function(x, y, z)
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
		end, 4))
		if u then
			u:SetAttribute("Index", i)
			u.CFrame = CFrame.new(({ 285, 285, -285, -300 })[i], ({ 150, 195, 170, 215 })[i], ({ -290, 330, 330, -290 })[i])
		end
	end
	return #m:GetChildren()
end

-- The frozen kit landmark goes; its Col_ collision stays, except what stood where nobody can reach.
function C.retire(islandId: string): number
	local isl = Workspace.Islands:FindFirstChild(islandId) :: Instance
	local store = ServerStorage:FindFirstChild("RetiredLandmarks") or Instance.new("Folder")
	store.Name = "RetiredLandmarks"
	store.Parent = ServerStorage
	local n = 0
	for _, name in { "Landmark", "LandmarkFar" } do
		local lm = isl:FindFirstChild(name)
		if lm then
			for _, d in lm:GetChildren() do
				if d:IsA("MeshPart") then
					d.Parent = store
					n += 1
				end
			end
		end
	end
	return n
end

return C
