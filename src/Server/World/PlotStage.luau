--!strict
-- isle5: builds and grows the pet stage on each plot (Logic/PetStage has the shape and the colours). World.PlotDecor
-- calls update(plot, rows, tier) every couple of seconds; nothing happens unless one of them changed. A new step rises
-- out of the ground, and the next one the owner can earn stands behind as a faint ghost, so what Pen Space buys is
-- always in view. Server-side so every player sees the same plots and stands on the same steps.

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
	p.CanQuery = solid -- the camera and the blaster stop at a step, not at its trim
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Color = colour(c)
	p.Size = size
	p.CFrame = cf
	p.Parent = parent
	return p
end

-- The stage frame: the pen part's top centre, local +z toward the plot's spawn pad (the street).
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

local function step(folder: Folder, frame: CFrame, row: number, rows: number, theme: PetStage.Theme, plotColour: number): Model
	local m = Instance.new("Model")
	m.Name = "Step" .. row
	local W, D = PetStage.WIDTH, PetStage.ROW_DEPTH
	local top, z = PetStage.rowTop(row), PetStage.rowZ(row)
	-- each step is one block down to the lawn: riser colour below, the walking top, a bright lip along the front
	part("Riser", Vector3.new(W, top - 0.5, D), frame * CFrame.new(0, (top - 0.5) / 2, z), theme.face, m, true)
	part("Top", Vector3.new(W, 0.5, D), frame * CFrame.new(0, top - 0.25, z), theme.top, m, true)
	local lip = part("Lip", Vector3.new(W + 0.6, 0.7, 0.7), frame * CFrame.new(0, top - 0.3, z + D / 2 + 0.1), theme.trim, m, false)
	if theme.glow then
		lip.Material = Enum.Material.Neon
	end
	if row == 1 then
		-- the name plate: Client/World/PlotSigns writes the owner and their coins a second on it
		local plate = part("NamePlate", Vector3.new(34, 3.6, 0.4), frame * CFrame.new(0, 2.15, z + D / 2 + 0.3), plotColour, m, false)
		plate:SetAttribute("Plate", true)
	end
	if row == rows then
		-- the giant's plinth, in the plot's colour
		local plinth = part("Plinth", Vector3.new(0.6, 15, 9.2), frame * CFrame.new(0, top + 0.05, z) * CFrame.Angles(0, 0, math.rad(90)), plotColour, m, false)
		plinth.Material = Enum.Material.Neon
		plinth.Size = Vector3.new(0.3, 16, 9)
		-- two tall banners behind, so a plot is found by its colour from the far end of the street
		for _, sx in { -1, 1 } do
			local h = top + 15
			part("Pole", Vector3.new(0.9, h, 0.9), frame * CFrame.new(sx * (W / 2 - 0.8), h / 2, z - D / 2 + 0.8), 0xFFFFFF, m, false)
			part("Banner", Vector3.new(6, 9, 0.35), frame * CFrame.new(sx * (W / 2 - 4.4), h - 5.4, z - D / 2 + 0.8), plotColour, m, false)
		end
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
		local r = rows + 1
		local top = PetStage.rowTop(r)
		local ghost = part("Ghost", Vector3.new(PetStage.WIDTH, top, PetStage.ROW_DEPTH - 0.4), frame * CFrame.new(0, top / 2, PetStage.rowZ(r) - 0.2), 0xFFFFFF, folder, false)
		ghost.Transparency = 0.8
		ghost.CastShadow = false
		ghost:SetAttribute("NeedCapacity", PetStage.nextCapacity(rows))
	end
	folder.Parent = plot
	states[plot] = { rows = rows, tier = tier, folder = folder }
	if not first and rows > before then
		for r = before + 1, rows do
			rise(built[r], PetStage.rowTop(r) + 2)
		end
	end
end

return PlotStage
