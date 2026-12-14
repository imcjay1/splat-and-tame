--!strict
-- The 3D guide arrow at runtime (rules and measures in WorldArrowModel). Every world target the game points at uses
-- it: the onboarding guide (GuidePath), the goal guide over gates, stands and the nest (Guide), the goal stand (Stands)
-- and the chest hint (ChestHint). Client-only parts in Workspace.SplatArrows; one shared loop moves them all.
--   local a = WorldArrow.new("Goal")      a.setAt(topOfTarget)      a.setVisible(true)      a.destroy()
-- Roblox runtime.

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Motion = require(script.Parent.Motion)
local Theme7 = require(script.Parent.Theme7)
local M = require(script.Parent.WorldArrowModel)

local WorldArrow = {}

export type Arrow = {
	model: Model,
	setAt: (pos: Vector3) -> (),
	setVisible: (on: boolean) -> (),
	setLook: (scale: number, alpha: number) -> (),
	destroy: () -> (),
}

type Live = { model: Model, at: Vector3?, visible: boolean, scale: number, baseScale: number, phase: number, alpha: number }
local live: { [Model]: Live } = {}
local folder: Folder? = nil
local started = false

local function rgb(hex: number): Color3
	local r, g, b = Theme7.toRgb(hex)
	return Color3.fromRGB(r, g, b)
end

local function holder(): Folder
	if folder and folder.Parent then
		return folder
	end
	local f = Instance.new("Folder")
	f.Name = "SplatArrows"
	f.Parent = Workspace
	folder = f
	return f
end

local function part(className: string, name: string, size: Vector3, cf: CFrame, colour: Color3, parent: Instance): BasePart
	local p = Instance.new(className) :: BasePart
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.SmoothPlastic
	p.Color = colour
	p.Size = size
	p.CFrame = cf
	p.Parent = parent
	return p
end

-- Builds the arrow with its tip at the origin, pointing down.
local function build(name: string): Model
	local gold = Theme7.ramp("gold")
	local m = Instance.new("Model")
	m.Name = "Arrow_" .. name
	local W, H, D = M.HEAD_W, M.HEAD_H, M.HEAD_D
	local headCentre = CFrame.new(0, H / 2, 0)
	-- each half of a prism is a wedge turned upside down: its square corner at the top centre, its slope running from
	-- the top outer corner down to the tip (WorldArrowModel.headWedges)
	for i, w in M.headWedges() do
		local xAxis = Vector3.new(0, 0, w.side) -- extrusion
		local yAxis = Vector3.new(0, -1, 0) -- upside down
		local cf = headCentre * CFrame.Angles(0, math.rad(w.yaw), 0) * CFrame.fromMatrix(Vector3.new(w.side * W / 4, 0, 0), xAxis, yAxis)
		part("WedgePart", "Head" .. i, Vector3.new(D, H, W / 2), cf, rgb(if w.yaw == 0 then gold.base else gold.top), m)
	end
	local shaft = part("Part", "Shaft", Vector3.new(M.SHAFT_W, M.SHAFT_H, M.SHAFT_W), CFrame.new(0, H + M.SHAFT_H / 2 - 0.1, 0), rgb(gold.base), m)
	-- the soft glow: a warm light in the shaft, and the highlight's faint gold fill; the ink outline is the highlight's
	local light = Instance.new("PointLight")
	light.Color = rgb(gold.top)
	light.Range = 10
	light.Brightness = 1.2
	light.Shadows = false
	light.Parent = shaft
	local hl = Instance.new("Highlight")
	hl.Name = "Outline"
	hl.Adornee = m
	hl.OutlineColor = rgb(Theme7.colours.ink)
	hl.OutlineTransparency = 0
	hl.FillColor = rgb(gold.top)
	hl.FillTransparency = 0.75
	hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop -- like the billboards it replaces: seen through trees
	hl.Parent = m
	m.PrimaryPart = shaft
	m.WorldPivot = CFrame.new(0, 0, 0) -- the tip
	return m
end

local function step()
	local cam = Workspace.CurrentCamera
	local camPos = if cam then cam.CFrame.Position else Vector3.zero
	local t = os.clock()
	local reduced = Motion.isReduced()
	for m, l in live do
		if l.visible and l.at then
			local at = l.at :: Vector3
			local want = M.scaleFor((camPos - at).Magnitude) * l.baseScale
			if M.needsRescale(l.scale, want) then
				pcall(function()
					m:ScaleTo(want)
				end)
				l.scale = want
			end
			local lift, spin = M.motion(t + l.phase, reduced)
			m:PivotTo(CFrame.new(at + Vector3.new(0, (M.GAP + lift) * l.scale, 0)) * CFrame.Angles(0, math.rad(spin), 0))
		end
	end
end

local function start()
	if started then
		return
	end
	started = true
	RunService.Heartbeat:Connect(step)
end

function WorldArrow.new(name: string): Arrow
	start()
	local m = build(name)
	local l: Live = { model = m, at = nil, visible = false, scale = 1, baseScale = 1, phase = (#name % 7) * 0.37, alpha = 0 }
	live[m] = l
	local api = {} :: any
	api.model = m
	function api.setAt(pos: Vector3)
		l.at = pos
	end
	function api.setVisible(on: boolean)
		if l.visible == on then
			return
		end
		l.visible = on
		m.Parent = if on then holder() else nil
	end
	-- a dim guide (GuideModel styles): smaller and fainter
	function api.setLook(scale: number, alpha: number)
		l.baseScale = scale
		l.scale = 0 -- rescale on the next frame
		if l.alpha ~= alpha then
			l.alpha = alpha
			for _, d in m:GetDescendants() do
				if d:IsA("BasePart") then
					d.Transparency = alpha
				end
			end
			local hl = m:FindFirstChild("Outline")
			if hl and hl:IsA("Highlight") then
				hl.OutlineTransparency = alpha
				hl.FillTransparency = 0.75 + alpha * 0.25
			end
		end
	end
	function api.destroy()
		live[m] = nil
		m:Destroy()
	end
	return api :: Arrow
end

return WorldArrow
