--!strict
-- The low paint plinth a big reveal stands on: a stepped, voxel-round slab in the tier's colour with paint running over
-- its edge. It lifts the animal's feet clear of grass, fence rails and stand props. Rises as the animal comes in and
-- sinks when it leaves. Roblox runtime; a dozen anchored parts, no per-frame work (Motion tweens them).

local Workspace = game:GetService("Workspace")

local Motion = require(script.Parent.Motion)
local Ui: any = require(script.Parent.UiKit)

local CinematicPlinth = {}
CinematicPlinth.FOLDER = "RevealStage"

-- Studs its top stands above the floor for a body this tall.
function CinematicPlinth.height(h: number): number
	return math.clamp(h * 0.09, 0.45, 1.6)
end

local function host(): Instance
	local have = Workspace:FindFirstChild(CinematicPlinth.FOLDER)
	if have then
		return have
	end
	local f = Instance.new("Folder")
	f.Name = CinematicPlinth.FOLDER
	f.Parent = Workspace
	return f
end

-- floor: the ground point it stands on. radius, height in studs. row: a Theme7.rarity entry. Returns its remover.
function CinematicPlinth.build(floor: CFrame, radius: number, height: number, row: any, drips: boolean): () -> ()
	local model = Instance.new("Model")
	model.Name = "Plinth"
	local parts: { { part: BasePart, at: CFrame } } = {}
	local function block(size: Vector3, at: Vector3, hex: number)
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
		p.Material = Enum.Material.SmoothPlastic
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Color = Ui.rgb(hex)
		p.Size = size
		local cf = floor * CFrame.new(at)
		p.CFrame = cf - Vector3.new(0, height * 1.4, 0)
		p.Parent = model
		table.insert(parts, { part = p, at = cf })
	end
	-- three crossed slabs per layer make a stepped round, the way the island kit builds its rounds
	local function layer(r: number, h: number, y: number, hex: number)
		for _, s in { { 1, 0.42 }, { 0.42, 1 }, { 0.76, 0.76 } } do
			block(Vector3.new(r * 2 * s[1], h, r * 2 * s[2]), Vector3.new(0, y, 0), hex)
		end
	end
	local top = height * 0.45
	layer(radius * 1.08, height - top, (height - top) / 2, row.edge)
	layer(radius, top, height - top / 2, row.bottom)
	if drips then
		for i = 1, 6 do
			local a = i / 6 * math.pi * 2 + 0.4
			local w = radius * 0.16
			local long = height * (0.45 + 0.4 * ((i * 0.618) % 1))
			-- on the flat of the outer layer's four sides, so none of them floats
			local x = math.clamp(math.sin(a) * 1.5, -1, 1)
			local z = if math.abs(x) < 1 then (if math.cos(a) > 0 then 1 else -1) else math.clamp(math.cos(a), -0.36, 0.36)
			if math.abs(x) < 1 then
				x = math.clamp(x, -0.36, 0.36)
			end
			block(Vector3.new(w, long, w), Vector3.new(x * radius * 1.08, height - long / 2, z * radius * 1.08), row.top)
		end
	end
	model.Parent = host()
	for _, p in parts do
		Motion.tween(p.part, 0.32, "back", { CFrame = p.at })
	end
	local gone = false
	return function()
		if gone then
			return
		end
		gone = true
		for _, p in parts do
			Motion.tween(p.part, 0.28, "exit", { CFrame = p.at - Vector3.new(0, height * 1.5, 0) })
		end
		task.delay(0.34, function()
			model:Destroy()
		end)
	end
end

return CinematicPlinth
