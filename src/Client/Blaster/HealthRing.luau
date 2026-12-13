--!strict
-- Paint ring over a creature (pass 4, replaces the flat paint bar): a ring of segments that fills
-- clockwise with the painter's colour as the creature takes paint. Shown on the aimed creature and on
-- any creature hit in the last Config.Combat.feedback.ringShowSeconds. Pooled, capped at maxRings.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World")) :: any
local Combat = require(Shared:WaitForChild("Config"):WaitForChild("Combat")) :: any
local FeelMath = require(script.Parent.FeelMath)
local MeterMath = require(script.Parent.MeterMath)

local HealthRing = {}

local A = World.CreatureAttributes
local FB = Combat.feedback
local N = FB.ringSegments
local EMPTY = Color3.fromRGB(25, 22, 40)

type Ring = {
	gui: BillboardGui,
	holder: Frame,
	segs: { Frame },
	model: Model?,
	shown: number, -- displayed fill, eases towards the real one
	diameter: number,
}

local rings: { [Model]: Ring } = {}
local pool: { Ring } = {}
local lastHit: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any
local geom: { [Model]: { off: number, diameter: number } } = setmetatable({}, { __mode = "k" }) :: any
local aimed: Model? = nil
local colourOf: (Model) -> Color3 = function()
	return Color3.new(1, 1, 1)
end
local started = false

local function make(): Ring
	local gui = Instance.new("BillboardGui")
	gui.Name = "PaintRing"
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.ResetOnSpawn = false
	gui.Size = UDim2.fromOffset(52, 52)
	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromScale(1, 1)
	holder.Parent = gui
	local segs = {}
	for i = 1, N do
		local deg, sx, sy = FeelMath.segmentPlace(i, N)
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.fromScale(0.5 + sx * 0.4, 0.5 + sy * 0.4)
		f.Size = UDim2.fromScale(0.09, 0.2)
		f.Rotation = deg
		f.BorderSizePixel = 0
		f.BackgroundColor3 = EMPTY
		f.BackgroundTransparency = 0.45
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(1, 0)
		c.Parent = f
		f.Parent = holder
		segs[i] = f
	end
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return { gui = gui, holder = holder, segs = segs, model = nil, shown = 0, diameter = 52 }
end

local function geometry(model: Model): { off: number, diameter: number }
	local g = geom[model]
	if g then
		return g
	end
	local root = model.PrimaryPart
	local ok, cf, size = pcall(function()
		local c, s = model:GetBoundingBox()
		return c, s
	end)
	if ok and root then
		local w = MeterMath.pixelSize(math.max(size.X, size.Y, size.Z))
		g = { off = MeterMath.worldOffsetY(cf.Position.Y, size.Y, root.Position.Y) + 0.4, diameter = math.clamp(math.floor(w * 0.55), 40, 72) }
	else
		g = { off = 5, diameter = 48 }
	end
	geom[model] = g
	return g
end

local function wanted(model: Model, now: number): boolean
	if not model.Parent or model:GetAttribute("Revealed") == true then
		return false
	end
	local paint = model:GetAttribute(A.Paint)
	if type(paint) == "number" and paint >= 1 then
		return false
	end
	if model == aimed then
		return true
	end
	local t = lastHit[model]
	return t ~= nil and now - t < FB.ringShowSeconds
end

local function attach(model: Model): Ring?
	local r = rings[model]
	if r then
		return r
	end
	local count = 0
	for _ in rings do
		count += 1
	end
	if count >= FB.maxRings then
		return nil
	end
	r = table.remove(pool) or make()
	local ring = r :: Ring
	ring.model = model
	local p = model:GetAttribute(A.Paint)
	ring.shown = if type(p) == "number" then p else 0
	local g = geometry(model)
	ring.diameter = g.diameter
	ring.gui.Size = UDim2.fromOffset(g.diameter, g.diameter)
	ring.gui.StudsOffsetWorldSpace = Vector3.new(0, g.off, 0)
	ring.gui.Adornee = model.PrimaryPart
	ring.gui.Enabled = true
	rings[model] = ring
	return ring
end

local function detach(model: Model)
	local r = rings[model]
	if not r then
		return
	end
	rings[model] = nil
	r.gui.Enabled = false
	r.gui.Adornee = nil
	r.model = nil
	table.insert(pool, r)
end

function HealthRing.setColourResolver(fn: (Model) -> Color3)
	colourOf = fn
end

function HealthRing.setAimed(model: Model?)
	aimed = model
end

-- A hit landed on this creature: keep its ring up for a while and give the ring a little pop.
function HealthRing.bump(model: Model)
	lastHit[model] = os.clock()
	local r = attach(model)
	if r then
		r.gui.Size = UDim2.fromOffset(r.diameter * 1.18, r.diameter * 1.18)
	end
end

local function step(dt: number)
	local now = os.clock()
	if aimed and wanted(aimed, now) then
		attach(aimed)
	end
	for model, r in rings do
		if not wanted(model, now) then
			detach(model)
		else
			local p = model:GetAttribute(A.Paint)
			local target = if type(p) == "number" then p else 0
			r.shown += (target - r.shown) * math.min(1, dt * 14)
			local colour = colourOf(model)
			for i, seg in r.segs do
				local f = FeelMath.segmentFill(i, r.shown, N)
				if f > 0 then
					seg.BackgroundColor3 = EMPTY:Lerp(colour, 0.35 + 0.65 * f)
					seg.BackgroundTransparency = 0.05 + (1 - f) * 0.4
				else
					seg.BackgroundColor3 = EMPTY
					seg.BackgroundTransparency = 0.45
				end
			end
			-- settle the hit pop
			local cur = r.gui.Size.X.Offset
			if math.abs(cur - r.diameter) > 0.5 then
				local s = cur + (r.diameter - cur) * math.min(1, dt * 12)
				r.gui.Size = UDim2.fromOffset(s, s)
			end
		end
	end
end

function HealthRing.start()
	if started then
		return
	end
	started = true
	RunService.RenderStepped:Connect(step)
end

return HealthRing
