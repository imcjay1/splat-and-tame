--!strict
-- The guide arrow over world targets, at runtime (rules and measures in WorldArrowModel, Lune-tested). Every world
-- target the game points at uses it: the onboarding guide (GuidePath), the goal guide over gates, stands and the nest
-- (Guide), the goal stand (Stands) and the chest hint (ChestHint).
-- A camera-facing BillboardGui drawn over world geometry (AlwaysOnTop) showing Paint.arrow: the ui7 "guide_arrow"
-- image, the same arrow as the HUD pointer and the screen-edge arrow. Pixel-sized with a floor and a ceiling, a bob
-- in pixels (none with reduce motion), and, if asked for, a soft gold ring on the ground under the target.
--   local a = WorldArrow.new("Goal", { ring = true })   a.setAt(topOfTarget)   a.setVisible(true)   a.destroy()
-- Roblox runtime.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Motion = require(script.Parent.Motion)
local Theme7 = require(script.Parent.Theme7)
local M = require(script.Parent.WorldArrowModel)
local CueArbiter = require(script.Parent.CueArbiter)
local Paint = require(script.Parent.Parent:WaitForChild("Onboarding"):WaitForChild("Paint"))

local WorldArrow = {}

export type Arrow = {
	gui: BillboardGui,
	setAt: (pos: Vector3) -> (),
	setVisible: (on: boolean) -> (),
	granted: () -> boolean,
	setLook: (scale: number, alpha: number) -> (),
	-- a frame above the arrow, `px` square, that bobs with it (the chest hint's chest disc)
	badge: (px: number) -> Frame,
	destroy: () -> (),
}

-- kind: the CueArbiter priority kind (default from the name: Guide, GuideExtra, Stand, Chest, Guide_*)
export type Opts = { ring: boolean?, kind: string? }

type Live = {
	gui: BillboardGui, anchor: Attachment, bob: Frame, art: Frame, badge: Frame?, ring: CylinderHandleAdornment?,
	at: Vector3?, groundFor: Vector3?, visible: boolean, px: number, scale: number, alpha: number, badgePx: number, phase: number,
}
local live: { [BillboardGui]: Live } = {}
local serial = 0
local worldFolder: Folder? = nil
local started = false
local sizeClock = 0
local SIZE_EVERY = 0.1 -- re-measure the distance size at 10 Hz; the bob runs every frame

local function rgb(hex: number): Color3
	local r, g, b = Theme7.toRgb(hex)
	return Color3.fromRGB(r, g, b)
end

-- straight under PlayerGui (a billboard there with an Adornee draws in the world)
local function guis(): Instance
	return Players.LocalPlayer:WaitForChild("PlayerGui")
end

local function world(): Folder
	if worldFolder and worldFolder.Parent then
		return worldFolder
	end
	local f = Instance.new("Folder")
	f.Name = "SplatArrowRings"
	f.Parent = Workspace
	worldFolder = f
	return f
end

-- Lays the billboard out for the arrow at `px` (WorldArrowModel.layout): the bob frame sits on the bottom edge (the
-- target), the arrow at its bottom, the badge above it.
local function relayout(l: Live, px: number)
	l.px = px
	local lay = M.layout(px, l.badgePx)
	l.gui.Size = UDim2.fromOffset(lay.w, lay.h)
	l.bob.Size = UDim2.fromOffset(lay.w, lay.arrow + lay.badge)
	l.art.Size = UDim2.fromOffset(lay.arrow, lay.arrow)
	if l.badge then
		l.badge.Size = UDim2.fromOffset(lay.badge, lay.badge)
	end
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true

-- The soft ring sits on the ground under the target: one ray down when the target moves, not every frame.
local function placeRing(l: Live)
	local ring = l.ring
	local at = l.at
	if not ring or not at then
		return
	end
	if l.groundFor and (l.groundFor - at).Magnitude < 0.5 then
		return
	end
	l.groundFor = at
	local char = Players.LocalPlayer.Character
	rayParams.FilterDescendantsInstances = if char then { char, world() } else { world() }
	local hit = Workspace:Raycast(at + Vector3.new(0, 1, 0), Vector3.new(0, -M.RING_DROP, 0), rayParams)
	if hit then
		ring.CFrame = CFrame.new(hit.Position + Vector3.new(0, 0.08, 0)) * CFrame.Angles(math.rad(90), 0, 0)
		ring.Visible = l.visible
	else
		ring.Visible = false
	end
end

local function step(dt: number)
	local t = os.clock()
	local reduced = Motion.isReduced()
	sizeClock += dt
	local measure = sizeClock >= SIZE_EVERY
	if measure then
		sizeClock = 0
	end
	local cam = Workspace.CurrentCamera
	for _, l in live do
		if l.visible and l.at then
			if measure and cam then
				local want = M.px((cam.CFrame.Position - (l.at :: Vector3)).Magnitude, cam.FieldOfView, cam.ViewportSize.Y, l.scale)
				if M.needsResize(l.px, want) then
					relayout(l, want)
				end
			end
			local room = M.layout(l.px, l.badgePx).room
			l.bob.Position = UDim2.new(0.5, 0, 1, -math.floor(room * M.bob(t + l.phase, reduced) + 0.5))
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

function WorldArrow.new(name: string, opts: Opts?): Arrow
	start()
	local anchor = Instance.new("Attachment")
	anchor.Name = "Arrow_" .. name
	anchor.Parent = Workspace.Terrain
	local gui = Instance.new("BillboardGui")
	gui.Name = "Arrow_" .. name
	gui.Adornee = anchor
	gui.AlwaysOnTop = true -- never hidden behind a beam or a tree (owner, v140: it clipped behind the bridge beam)
	gui.LightInfluence = 0
	gui.MaxDistance = 1000
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.SizeOffset = Vector2.new(0, 0.5) -- the bottom edge, not the middle, sits on the anchor: the tip points at it
	gui.StudsOffsetWorldSpace = Vector3.new(0, M.GAP, 0)
	gui.Enabled = false
	local bob = Instance.new("Frame")
	bob.Name = "Bob"
	bob.BackgroundTransparency = 1
	bob.AnchorPoint = Vector2.new(0.5, 1)
	bob.Position = UDim2.fromScale(0.5, 1)
	bob.Parent = gui
	local art = Paint.arrow(bob, M.MIN_PX, 2)
	art.AnchorPoint = Vector2.new(0.5, 1)
	art.Position = UDim2.fromScale(0.5, 1)
	local ring: CylinderHandleAdornment? = nil
	if opts and opts.ring then
		local r = Instance.new("CylinderHandleAdornment")
		r.Name = "Ring_" .. name
		r.Adornee = Workspace.Terrain
		r.Radius = M.RING_RADIUS
		r.InnerRadius = M.RING_RADIUS - M.RING_WIDTH
		r.Height = 0.08
		r.Color3 = rgb(Theme7.ramp("gold").top)
		r.Transparency = M.RING_ALPHA
		r.AlwaysOnTop = false -- on the ground, under things, so it reads as a spot on the floor
		r.ZIndex = 0
		r.Visible = false
		r.Parent = world()
		ring = r
	end
	local l: Live = {
		gui = gui, anchor = anchor, bob = bob, art = art, badge = nil, ring = ring, at = nil, groundFor = nil, visible = false,
		px = 0, scale = 1, alpha = 0, badgePx = 0, phase = (#name % 7) * 0.37,
	}
	relayout(l, M.px(40, 70, 600, 1))
	gui.Parent = guis()
	live[gui] = l
	local api = {} :: any
	api.gui = gui
	function api.setAt(pos: Vector3)
		l.at = pos
		anchor.WorldPosition = pos
		if l.visible then
			placeRing(l)
		end
	end
	-- clean11: the arrow only draws while CueArbiter grants it (one guidance cue on screen at a time)
	local function draw(on: boolean)
		if l.visible == on then
			return
		end
		l.visible = on
		gui.Enabled = on
		if l.ring then
			if on then
				l.groundFor = nil
				placeRing(l)
			else
				l.ring.Visible = false
			end
		end
	end
	serial += 1
	local cue = CueArbiter.cue("arrow:" .. name .. ":" .. serial, (opts and opts.kind) or CueArbiter.kindOfArrow(name), draw)
	function api.setVisible(on: boolean)
		cue.want(on)
	end
	-- is this arrow the one cue on screen?
	function api.granted(): boolean
		return cue.granted()
	end
	-- a dim guide (GuideModel styles): smaller and fainter
	function api.setLook(scale: number, alpha: number)
		l.scale = scale
		l.px = 0 -- re-measure on the next pass
		if l.alpha ~= alpha then
			l.alpha = alpha
			for _, d in art:GetDescendants() do
				if d:IsA("ImageLabel") then
					d.ImageTransparency = alpha
				elseif d:IsA("GuiObject") and d.BackgroundTransparency < 1 then
					d.BackgroundTransparency = alpha
				end
			end
			if l.ring then
				l.ring.Transparency = M.RING_ALPHA + (1 - M.RING_ALPHA) * alpha
			end
		end
	end
	function api.badge(px: number): Frame
		if l.badge then
			return l.badge :: Frame
		end
		local b = Instance.new("Frame")
		b.Name = "Badge"
		b.BackgroundTransparency = 1
		b.AnchorPoint = Vector2.new(0.5, 0)
		b.Position = UDim2.fromScale(0.5, 0)
		b.Parent = bob
		l.badge = b
		l.badgePx = px
		relayout(l, math.max(l.px, M.MIN_PX))
		return b
	end
	function api.destroy()
		cue.drop()
		live[gui] = nil
		gui:Destroy()
		anchor:Destroy()
		if l.ring then
			l.ring:Destroy()
		end
	end
	return api :: Arrow
end

return WorldArrow
