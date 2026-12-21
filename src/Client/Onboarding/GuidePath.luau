--!strict
-- The onboarding guide in the world (Roblox runtime; the maths is GuideMath):
--   * a soft glowing strip on the ground from the player to the target, a white paper ribbon with gold chevrons (Paintbox), that hugs
--     the ground and fades out as the player arrives;
--   * chevrons flowing along it toward the target;
--   * a ring pulsing at the target's feet and a bouncing arrow over it (squash on landing);
--   * small bouncing arrows over extra targets (the nearest creatures);
--   * an arrow on the screen edge pointing at the target whenever it is off screen or behind the camera.
-- Client-only parts under Workspace.SplatOnboardingGuide, moved in one BulkMoveTo per frame. Positions follow the
-- target every frame (world tracking, like UI/Guide); every screen element's own motion goes through Motion.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local UI = script.Parent.Parent:WaitForChild("UI")
local Motion = require(UI:WaitForChild("Motion"))
local Ui: any = require(UI:WaitForChild("UiKit"))
local Theme7 = require(UI:WaitForChild("Theme7"))
local WorldArrow = require(UI:WaitForChild("WorldArrow"))
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")) :: any

local GuideMath = require(script.Parent.GuideMath)
local Coach = require(script.Parent.Coach)
local HudRects = require(script.Parent.HudRects)
local Paint = require(script.Parent.Paint)
local Route = require(script.Parent.Route)
local RouteMath = require(script.Parent.RouteMath)

local GuidePath = {}

local BEAM = Config.Onboarding.beam -- width, bobStuds, bobSeconds, arrowHeight, fadeDistance
local LOOK = GuideMath.look
-- Paintbox (pass 7): the guide is gold on white, the same voxel arrow as the HUD pointer, so "follow the gold" means
-- the same thing on the HUD and in the world. The strip is a white paper ribbon; chevrons and the ring are gold.
local GOLD = Theme7.ramp("gold").base
local STRIP = Theme7.colours.white

-- the marker is the world guide arrow (UI/WorldArrow: a billboard drawn over the world), the same one every world
-- target gets; GuidePath draws its own ring
type Marker = { target: Instance, arrow: WorldArrow.Arrow }

local folder: Folder? = nil
local edgeHolder: Frame? = nil
local EDGE_SIZE, EDGE_MIN = 56, 44 -- the edge arrow disc, pt (44: the touch-target floor)
local lastPlace = { at = -math.huge, shown = false, x = 0, y = 0, rot = 0, size = EDGE_SIZE }
local edgeShown = false
local chevrons: { { left: Part, right: Part } } = {}
local strip: { Part } = {}
local ring: Part? = nil
local main: Marker? = nil
local extras: { Marker } = {}
local target: Instance? = nil
local colour = GOLD
local hideWithin = BEAM.fadeDistance
local hiddenAll = false
local route = Route.new()
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true

local function make(className: string, props: { [string]: any }, parent: Instance?): any
	return Ui.make(className, props, parent)
end

local function neon(name: string, size: Vector3): Part
	local p = make("Part", {
		Name = name, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false,
		Material = Enum.Material.Neon, Size = size, Transparency = 1, Color = Ui.rgb(colour),
	}, folder)
	return p :: Part
end

-- Where the target stands and how tall it is.
local function footOf(inst: Instance): (Vector3?, number)
	if inst:IsA("Model") then
		local ok, cf, size = pcall(function()
			return inst:GetBoundingBox()
		end)
		if ok and cf then
			return (cf :: CFrame).Position - Vector3.new(0, (size :: Vector3).Y / 2, 0), (size :: Vector3).Y
		end
		return inst:GetPivot().Position, 4
	elseif inst:IsA("BasePart") then
		return inst.Position - Vector3.new(0, inst.Size.Y / 2, 0), inst.Size.Y
	end
	return nil, 0
end

local function rootPart(): BasePart?
	local char = Players.LocalPlayer.Character
	local root = if char then char:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root else nil
end

-- `small`: the extra markers over the next nearest creatures are a size down
local function makeMarker(t: Instance, small: boolean, kind: string?): Marker
	local arrow = WorldArrow.new(if small then "GuideExtra" else "Guide", { kind = kind })
	arrow.setLook(if small then 0.65 else 1, 0)
	return { target = t, arrow = arrow }
end

local function dropMarker(m: Marker?)
	if m then
		m.arrow.destroy()
	end
end

local function setPartsVisible(alpha: number)
	local a = math.clamp(alpha, 0, 1)
	for _, s in strip do
		s.Transparency = 1 - a * 0.42
	end
	if ring then
		ring.Transparency = 1 - a * 0.5
	end
end

local function ensureParts()
	local f = folder
	if not f then
		return
	end
	local want = if Motion.isLowEffects() then math.floor(LOOK.maxChevrons / 2) else LOOK.maxChevrons
	while #chevrons < want do
		local arm = Vector3.new(0.34, 0.12, 1.5)
		table.insert(chevrons, { left = neon("ChevronL", arm), right = neon("ChevronR", arm) })
	end
	while #strip < LOOK.segments do
		local piece = neon("Strip", Vector3.new(BEAM.width, 0.06, 1))
		piece.Material = Enum.Material.SmoothPlastic -- paper, not light: the gold chevrons on it are what glow
		table.insert(strip, piece)
	end
	if not ring then
		local r = neon("Ring", Vector3.new(0.12, 6, 6))
		r.Shape = Enum.PartType.Cylinder
		ring = r
	end
end

local function recolour()
	local c = Ui.rgb(colour)
	for _, ch in chevrons do
		ch.left.Color = c
		ch.right.Color = c
	end
	for _, s in strip do
		s.Color = Ui.rgb(STRIP)
	end
	if ring then
		ring.Color = c
	end
end

-- Ground height under a point (cached for a moment; the path does not need per-frame rays).
local function groundAt(x: number, y: number, z: number): number
	local hit = Workspace:Raycast(Vector3.new(x, y + 12, z), Vector3.new(0, -40, 0), rayParams)
	return if hit then hit.Position.Y else y
end

local function hideAll()
	local parts, cfs = {}, {}
	local away = CFrame.new(0, -1e4, 0)
	for _, ch in chevrons do
		table.insert(parts, ch.left); table.insert(cfs, away)
		table.insert(parts, ch.right); table.insert(cfs, away)
	end
	for _, s in strip do
		table.insert(parts, s); table.insert(cfs, away)
	end
	if ring then
		table.insert(parts, ring); table.insert(cfs, away)
	end
	if #parts > 0 then
		Workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

------------------------------------------------------------------------ safe play area for the edge arrow
-- The edge arrow stays clear of the HUD: the side rail (HudSlots and the side button block), the top bar (the coin
-- pill's block) and the XP bar. Read once a second; the arrow is drawn in a full-screen (IgnoreGuiInset) layer, so
-- rects from inset-respecting HUD layers are shifted down by the top inset.
local insets: GuideMath.Insets = { left = 0, top = 0, right = 0, bottom = 0 }
local insetsAt = -math.huge
local xpBar: GuiObject? = nil
local xpLookedAt = -math.huge

local function screenRect(g: GuiObject): { x: number, y: number, w: number, h: number }
	local p, sz = g.AbsolutePosition, g.AbsoluteSize
	local sg = g:FindFirstAncestorWhichIsA("ScreenGui")
	local dy = 0
	if sg and not sg.IgnoreGuiInset then
		dy = GuiService:GetGuiInset().Y
	end
	return { x = p.X, y = p.Y + dy, w = sz.X, h = sz.Y }
end

local function isShown(g: Instance?): boolean
	return g ~= nil and g:IsA("GuiObject") and g.Visible and g.AbsoluteSize.X > 2
end

local function lazyUi(name: string): any
	local m = UI:FindFirstChild(name)
	if m and m:IsA("ModuleScript") then
		local ok, res = pcall(require, m)
		if ok and type(res) == "table" then
			return res
		end
	end
	return nil
end

local function refreshInsets(vw: number, vh: number)
	local rects = {}
	local slots = lazyUi("HudSlots")
	if slots and type(slots.list) == "function" then
		local ok, list = pcall(slots.list)
		if ok and type(list) == "table" then
			for _, e in list do
				local h = e.holder or e.button
				if typeof(h) == "Instance" and isShown(h) then
					table.insert(rects, screenRect(h))
				end
			end
		end
	end
	local hud = lazyUi("Hud")
	if hud then
		if type(hud.sideGroup) == "function" then
			local ok, g = pcall(hud.sideGroup)
			if ok and typeof(g) == "Instance" and isShown(g) then
				table.insert(rects, screenRect(g :: GuiObject))
			end
		end
		if type(hud.coinsTarget) == "function" then
			-- the top bar: the largest block around the coin icon that is still a bar, not the whole screen
			local ok, icon = pcall(hud.coinsTarget)
			local g: Instance? = if ok and typeof(icon) == "Instance" then icon else nil
			local best: GuiObject? = nil
			while g and g:IsA("GuiObject") do
				local sz = g.AbsoluteSize
				if sz.X < vw * 0.7 and sz.Y < vh * 0.3 then
					best = g
				else
					break
				end
				g = g.Parent
			end
			if best and isShown(best) then
				table.insert(rects, screenRect(best))
			end
		end
	end
	local now = os.clock()
	if (not xpBar or not xpBar.Parent) and now - xpLookedAt > 3 then
		xpLookedAt = now
		local pg = Players.LocalPlayer:FindFirstChild("PlayerGui")
		local found = pg and pg:FindFirstChild("XpBar", true)
		xpBar = if found and found:IsA("GuiObject") then found else nil
	end
	if xpBar and isShown(xpBar) then
		table.insert(rects, screenRect(xpBar))
	end
	insets = GuideMath.insetsFrom(rects, vw, vh)
end

local function updateEdge(pos: Vector3?)
	local holder = edgeHolder
	if not holder then
		return
	end
	local cam = Workspace.CurrentCamera
	local shown, x, y, rot, size = false, 0, 0, 0, EDGE_SIZE
	if pos and cam then
		local v = cam:WorldToViewportPoint(pos)
		local vp = cam.ViewportSize
		local now = os.clock()
		if now - insetsAt > 1 then
			insetsAt = now
			pcall(refreshInsets, vp.X, vp.Y)
		end
		-- clear of every HUD button, the coach bubble and the touch controls (HudRects: the stick, jump and fire zones,
		-- the fire button and Sprint), read live, and below Roblox's top bar (QA ui7b N7; QA pass 9, v144). HUD rects
		-- are in the inset space; this gui is not.
		local dy = GuiService:GetGuiInset().Y
		local avoid = {}
		for _, r in HudRects.list() do
			table.insert(avoid, { x = r.x, y = r.y + dy, w = r.w, h = r.h })
		end
		local okC, cr = pcall(Coach.rect)
		if okC and cr then
			table.insert(avoid, { x = cr.x, y = cr.y + dy, w = cr.w, h = cr.h })
		end
		-- v145: 56 pt, shrinking to 44 when nothing is free at 56 (GuideMath.placeEdge returns the size it fits at)
		-- the free-pocket search can be a few thousand checks on a crowded phone: re-place at most every 0.1 s
		if now - lastPlace.at >= 0.1 then
			shown, x, y, rot, size = GuideMath.placeEdge(v.X, v.Y, v.Z > 0, vp.X, vp.Y, {
				insets = insets, avoid = avoid, size = EDGE_SIZE, minSize = EDGE_MIN, topBar = dy,
			})
			lastPlace = { at = now, shown = shown, x = x, y = y, rot = rot, size = size }
		else
			shown, x, y, rot, size = lastPlace.shown, lastPlace.x, lastPlace.y, lastPlace.rot, lastPlace.size
		end
	end
	if shown then
		holder.Position = UDim2.fromOffset(x, y)
		holder.Rotation = rot
		if holder.Size.X.Offset ~= size then
			holder.Size = UDim2.fromOffset(size, size)
		end
	end
	if shown ~= edgeShown then
		edgeShown = shown
		Motion.cancelAll(holder)
		if shown then
			holder.Visible = true
			Motion.popIn(holder :: any, { from = 0.4, spring = "bouncy" })
		else
			holder.Visible = false
		end
	end
end

local function step()
	local t = os.clock()
	local reduced = Motion.isReduced()
	local tgt = target
	local root = rootPart()
	local foot: Vector3? = nil
	local tall = 0
	if tgt and tgt.Parent then
		foot, tall = footOf(tgt)
	elseif tgt then
		GuidePath.clear()
		return
	end
	-- the arrows stand over their targets (WorldArrow bobs and sizes them)
	if main and foot then
		main.arrow.setAt(foot + Vector3.new(0, tall, 0))
	end
	for _, m in extras do
		if m.target.Parent then
			local f, h = footOf(m.target)
			if f then
				m.arrow.setAt(f + Vector3.new(0, h, 0))
			end
		end
	end
	if not (foot and root) then
		updateEdge(if foot then foot + Vector3.new(0, tall * 0.5, 0) else nil)
		hideAll()
		return
	end
	local from = root.Position - Vector3.new(0, root.Size.Y / 2 + 2.6, 0) -- about the feet
	local flatToGoal = Vector3.new(foot.X - from.X, 0, foot.Z - from.Z).Magnitude
	-- clean11: one cue at a time (CueArbiter). The path, ring and edge arrow belong to the main arrow: they draw only
	-- while it is the granted cue, and the arrow steps aside once the player is at the target
	if main then
		main.arrow.setVisible(not hiddenAll and GuideMath.arrowShown(flatToGoal))
		if not main.arrow.granted() then
			updateEdge(nil)
			hideAll()
			return
		end
	end
	updateEdge(foot + Vector3.new(0, tall * 0.5, 0))
	local alpha = GuideMath.pathAlpha(flatToGoal, hideWithin)
	if alpha <= 0 or flatToGoal < 0.5 then
		hideAll()
		return
	end
	setPartsVisible(alpha)
	-- the walkable route (Route: pathfinding, cleaned and snapped to the ground and bridge decks), player first
	local line = route:update({ x = from.X, y = from.Y, z = from.Z }, { x = foot.X, y = foot.Y, z = foot.Z }, tgt)
	local cum = RouteMath.cumulative(line)
	local length = cum[#cum] or 0
	if length < 0.5 then
		hideAll()
		return
	end
	local drawn = GuideMath.drawnLength(length)
	local n = LOOK.segments
	local function pointAt(d: number): (Vector3, Vector3)
		local p, dir = RouteMath.at(line, cum, d)
		return Vector3.new(p.x, p.y, p.z), Vector3.new(dir.x, dir.y, dir.z)
	end
	local parts: { BasePart } = {}
	local cfs: { CFrame } = {}
	-- the strip: pieces laid end to end along the route, each on the surface between its two ends
	local seg = drawn / n
	for i, s in strip do
		local a = pointAt((i - 1) * seg)
		local b = pointAt(i * seg)
		local mid = (a + b) / 2
		local len = (b - a).Magnitude
		if math.abs(s.Size.Z - len) > 0.05 then
			s.Size = Vector3.new(BEAM.width, 0.06, math.max(len, 0.1))
		end
		table.insert(parts, s)
		table.insert(cfs, if len > 1e-3 then CFrame.lookAt(mid, b) else CFrame.new(mid))
	end
	-- chevrons flowing along the route toward the target; each is two arms in a V that turns with the path
	local list = GuideMath.chevrons(length, if reduced then 0 else t)
	for i, ch in chevrons do
		local d = list[i]
		if d then
			local p, dir = pointAt(d)
			local flatDir = Vector3.new(dir.X, 0, dir.Z)
			local fwd = if flatDir.Magnitude > 1e-3 then dir.Unit else Vector3.new(0, 0, 1)
			local base = CFrame.lookAt(p, p + fwd)
			local k = GuideMath.chevronAlpha(d, length) * alpha
			local spread = 0.55 * k
			ch.left.Transparency = 1 - k * 0.9
			ch.right.Transparency = ch.left.Transparency
			table.insert(parts, ch.left)
			table.insert(cfs, base * CFrame.new(-spread, 0.04, 0) * CFrame.Angles(0, math.rad(-40), 0))
			table.insert(parts, ch.right)
			table.insert(cfs, base * CFrame.new(spread, 0.04, 0) * CFrame.Angles(0, math.rad(40), 0))
		else
			table.insert(parts, ch.left); table.insert(cfs, CFrame.new(0, -1e4, 0))
			table.insert(parts, ch.right); table.insert(cfs, CFrame.new(0, -1e4, 0))
		end
	end
	-- the target ring breathes
	local r = ring
	if r then
		local pulse = if reduced then 1 else 1 + 0.12 * math.sin(t * 2 * math.pi / 1.1)
		local d = math.clamp(tall * 0.9, 4, 10) * pulse
		r.Size = Vector3.new(0.12, d, d)
		local g = groundAt(foot.X, foot.Y + 1, foot.Z)
		table.insert(parts, r)
		table.insert(cfs, CFrame.new(foot.X, g + 0.1, foot.Z) * CFrame.Angles(0, 0, math.rad(90)))
	end
	Workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
end

function GuidePath.init()
	if folder then
		return
	end
	local f = Instance.new("Folder")
	f.Name = "SplatOnboardingGuide"
	f.Parent = Workspace
	folder = f
	rayParams.FilterDescendantsInstances = { f }
	local gui = make("ScreenGui", {
		Name = "SplatOnboardingEdge", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 18,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, Players.LocalPlayer:WaitForChild("PlayerGui")) :: ScreenGui
	local holder = make("Frame", { Name = "EdgeArrow", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(56, 56), Visible = false, Active = false }, gui) :: Frame
	-- an ink HUD plate disc (the one dark surface: it sits on the moving world) with the gold voxel arrow
	local disc = Paint.block(holder, {
		name = "Disc", ramp = "plate", size = UDim2.fromScale(1, 1), radius = Theme7.radius.pill, outline = Theme7.outline.normal,
		edge = Theme7.edge.chip, zindex = 2, bevel = false,
	})
	local spin = make("Frame", { Name = "Spin", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Rotation = 180, Active = false, ZIndex = 4 }, disc.face)
	local ic = Paint.arrow(spin, 34, 4)
	ic.AnchorPoint = Vector2.new(0.5, 0.5)
	ic.Position = UDim2.fromScale(0.5, 0.5)
	edgeHolder = holder
	RunService.Heartbeat:Connect(function()
		if (target or #extras > 0) and not hiddenAll then
			local ok, err = pcall(step)
			if not ok then
				warn("GuidePath: " .. tostring(err))
			end
		end
	end)
end

-- Points the path, ring and arrow at `inst` (a Model or BasePart). Same target again keeps the live guide.
-- opts.kind: the CueArbiter kind (default "tutorial": the onboarding Director). Other callers name theirs (the pod
-- walk "podGuide", a goal-card tap "goal"), so during the tutorial only the Director's home targets can guide.
function GuidePath.point(inst: Instance, opts: { hideWithin: number?, kind: string? }?)
	if target == inst then
		return
	end
	GuidePath.clear()
	ensureParts()
	recolour()
	target = inst
	hideWithin = (opts and opts.hideWithin) or BEAM.fadeDistance
	main = makeMarker(inst, false, opts and opts.kind)
	main.arrow.setVisible(not hiddenAll)
end

-- Small bouncing arrows over extra targets (the next nearest creatures). Replaces the previous set.
function GuidePath.markers(list: { Instance })
	local keep: { [Instance]: Marker } = {}
	for _, m in extras do
		keep[m.target] = m
	end
	local nextList: { Marker } = {}
	for _, inst in list do
		local m = keep[inst]
		if m then
			keep[inst] = nil
		else
			m = makeMarker(inst, true)
			m.arrow.setVisible(not hiddenAll)
		end
		table.insert(nextList, m :: Marker)
	end
	for _, m in keep do
		dropMarker(m)
	end
	extras = nextList
end

-- Hides everything while a reveal or another big moment owns the screen; the guide comes back as it was.
function GuidePath.setHidden(on: boolean)
	if hiddenAll == on then
		return
	end
	hiddenAll = on
	if main then
		main.arrow.setVisible(not on)
	end
	for _, m in extras do
		m.arrow.setVisible(not on)
	end
	if on then
		hideAll()
		updateEdge(nil)
	end
end

function GuidePath.current(): Instance?
	return target
end

function GuidePath.clear()
	target = nil
	route:reset()
	dropMarker(main)
	main = nil
	hideAll()
	updateEdge(nil)
end

function GuidePath.clearAll()
	GuidePath.clear()
	GuidePath.markers({})
end

return GuidePath
