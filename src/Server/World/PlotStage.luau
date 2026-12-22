--!strict
-- hub13: builds and grows the pen on each plot (Logic/PetStage has the shape and the colours). World.PlotDecor calls
-- update(plot, rows, tier) every couple of seconds; nothing happens unless one of them changed. A pen is a mown lawn in
-- a fence with one gate and the owner's name over it. A new row rises at the back, and the next one the owner can earn
-- lies behind as a pale patch, so what Pen Space buys is always in view. Server-side so every player sees the same pens.
-- The rails are only drawn: each run of fence has one plain wall, low enough to jump, that shots pass through.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PetStage = require(Shared:WaitForChild("Logic"):WaitForChild("PetStage"))
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World")) :: any

local PlotStage = {}

PlotStage.FOLDER = "PetStage"
local RISE = TweenInfo.new(0.9, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

type State = { rows: number, tier: number, folder: Folder }
local states: { [Model]: State } = {}

local function colour(hex: number): Color3
	return Color3.fromHex(string.format("%06x", hex))
end

local function part(name: string, size: Vector3, cf: CFrame, c: number, parent: Instance, solid: boolean): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = solid
	p.CanTouch = false
	p.CanQuery = solid -- the camera and the blaster stop at the lawn and the gate, not at the rails
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Color = colour(c)
	p.Size = size
	p.CFrame = cf
	p.Parent = parent
	return p
end

-- The pen frame: the pen part's top centre, local +z toward the plot's spawn pad (the street).
function PlotStage.frame(plot: Model): CFrame?
	local pen = plot:FindFirstChild(World.PlotParts.Pen)
	local pad = plot:FindFirstChild(World.PlotParts.SpawnLocation, true)
	if not (pen and pen:IsA("BasePart") and pad and pad:IsA("BasePart")) then
		return nil
	end
	local d = pad.Position - pen.Position
	local dir = if math.abs(d.X) > math.abs(d.Z) then Vector3.new(math.sign(d.X), 0, 0) else Vector3.new(0, 0, math.sign(d.Z))
	local at = pen.Position + Vector3.new(0, pen.Size.Y / 2, 0)
	return CFrame.lookAt(at, at - dir) -- look = away from the street, so +z faces it
end

local POST = 1.4
local FENCE_H = 4
local GATE_H = 8

-- One run of fence from (x0, z0) to (x1, z1), along x or along z: posts about 6 studs apart, two rails, one wall. ends:
-- which of its own ends get a post (a corner's post belongs to one run only).
local function fence(m: Model, frame: CFrame, x0: number, z0: number, x1: number, z1: number, theme: PetStage.Theme, first: boolean, last: boolean)
	local dx, dz = x1 - x0, z1 - z0
	local len = math.abs(dx) + math.abs(dz)
	local along = Vector3.new(if dx ~= 0 then len else 0.5, 0, if dz ~= 0 then len else 0.5)
	local mx, mz = (x0 + x1) / 2, (z0 + z1) / 2
	for _, y in { 1.7, 3.1 } do
		local r = part("Rail", along + Vector3.new(0, 0.7, 0), frame * CFrame.new(mx, y, mz), theme.rail, m, false)
		r.CastShadow = false
	end
	local n = math.max(1, math.round(len / 6))
	for i = if first then 0 else 1, if last then n else n - 1 do
		local k = i / n
		local at = frame * CFrame.new(x0 + dx * k, 0, z0 + dz * k)
		part("Post", Vector3.new(POST, FENCE_H, POST), at * CFrame.new(0, FENCE_H / 2, 0), theme.post, m, false).CastShadow = false -- 200 of them
	end
	local wall = part("Wall", along + Vector3.new(0, FENCE_H, 0), frame * CFrame.new(mx, FENCE_H / 2, mz), theme.rail, m, true)
	wall.Transparency = 1
	wall.CanQuery = false
	wall.CastShadow = false
end

local function step(folder: Folder, frame: CFrame, row: number, rows: number, theme: PetStage.Theme, plotColour: number): Model
	local m = Instance.new("Model")
	m.Name = "Step" .. row
	local W, D = PetStage.WIDTH, PetStage.ROW_DEPTH
	local z = PetStage.rowZ(row)
	local front, back = z + D / 2, z - D / 2
	-- two mown stripes a row
	for i = 1, 2 do
		part("Lawn", Vector3.new(W, 0.5, D / 2), frame * CFrame.new(0, PetStage.FLOOR - 0.25, front - D / 4 * (2 * i - 1)), theme.lawn[i], m, true)
	end
	for _, sx in { -1, 1 } do
		fence(m, frame, sx * W / 2, front, sx * W / 2, back, theme, false, true)
	end
	if row == 1 then
		local g = PetStage.GATE / 2
		for _, sx in { -1, 1 } do
			fence(m, frame, sx * W / 2, front, sx * (g + 0.9), front, theme, true, false)
			part("GatePost", Vector3.new(1.8, GATE_H, 1.8), frame * CFrame.new(sx * (g + 0.9), GATE_H / 2, front), theme.post, m, true)
			local cap = part("GateCap", Vector3.new(2.6, 0.9, 2.6), frame * CFrame.new(sx * (g + 0.9), GATE_H + 4.3, front), theme.rail, m, false)
			if theme.glow then
				cap.Material = Enum.Material.Neon
			end
			part("GateArm", Vector3.new(1.8, 4.4, 1.8), frame * CFrame.new(sx * (g + 0.9), GATE_H + 1.9, front - 0.1), theme.post, m, false)
		end
		-- the name board over the gate, in the plot's colour: Client/World/PlotSigns writes the owner and their coins a
		-- second on it. It is the only sign on a plot.
		part("NameBack", Vector3.new(27.4, 4.8, 0.8), frame * CFrame.new(0, GATE_H + 1.4, front + 0.7), theme.rail, m, false)
		local plate = part("NamePlate", Vector3.new(26.4, 3.9, 0.4), frame * CFrame.new(0, GATE_H + 1.4, front + 1.2), plotColour, m, false)
		plate:SetAttribute("Plate", true)
	end
	if row == rows then
		fence(m, frame, -W / 2, back, W / 2, back, theme, false, false)
		-- where the giant stands, in the plot's colour
		local plinth = part("Plinth", Vector3.new(0.3, 13, 11), frame * CFrame.new(0, PetStage.FLOOR + 0.03, z) * CFrame.Angles(0, 0, math.rad(90)), plotColour, m, false)
		plinth.Shape = Enum.PartType.Cylinder
		plinth.Size = Vector3.new(0.3, 11, 11)
	end
	m.Parent = folder
	return m
end

local function rise(m: Model, from: number)
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			local home = d.CFrame
			d.CFrame = home - Vector3.new(0, from, 0)
			TweenService:Create(d, RISE, { CFrame = home }):Play()
		end
	end
end

function PlotStage.update(plot: Model, rows: number, tier: number)
	local st = states[plot]
	if st and st.rows == rows and st.tier == tier and st.folder.Parent == plot then
		return
	end
	local frame = PlotStage.frame(plot)
	if not frame then
		return
	end
	local first = st == nil or st.folder.Parent ~= plot
	local before = if st then st.rows else 0
	if st then
		st.folder:Destroy()
	end
	local stray = plot:FindFirstChild(PlotStage.FOLDER)
	if stray then
		stray:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = PlotStage.FOLDER
	local index = plot:GetAttribute("PlotIndex")
	local plotColour = PetStage.plotColour(if type(index) == "number" then index else 1)
	local theme = PetStage.theme(tier)
	local built: { Model } = {}
	for r = 1, rows do
		built[r] = step(folder, frame, r, rows, theme, plotColour)
	end
	if rows < PetStage.MAX_ROWS then
		-- the next row: a pale patch behind the fence (PlotSigns shows it to its owner only, with the pen picture on it)
		local ghost = part("Ghost", Vector3.new(PetStage.WIDTH, 0.3, PetStage.ROW_DEPTH - 1.6), frame * CFrame.new(0, 0.15, PetStage.rowZ(rows + 1) - 0.4), 0xFFFFFF, folder, false)
		ghost.Transparency = 0.55
		ghost.CastShadow = false
		ghost:SetAttribute("NeedCapacity", PetStage.nextCapacity(rows))
	end
	folder.Parent = plot
	states[plot] = { rows = rows, tier = tier, folder = folder }
	if not first and rows > before then
		for r = before + 1, rows do
			rise(built[r], FENCE_H + 2)
		end
	end
end

return PlotStage
