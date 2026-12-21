--!strict
-- The blaster's screen layer (pass 4): crosshair, lock ring, hit markers and the touch fire button.
-- Built from plain Frames (no image assets needed) in its own ScreenGui with IgnoreGuiInset, so its
-- coordinates are the same as UserInputService:GetMouseLocation and Camera:ViewportPointToRay.
-- BlasterController drives it every frame; menus hide it through BlasterController.setEnabled.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Icons7 = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Ui"):WaitForChild("Icons7")) :: any
local Combat = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Combat")) :: any
local FeelMath = require(script.Parent.FeelMath)
local HeldGuard = require(script.Parent.HeldGuard)
local PointerMode = require(script.Parent.PointerMode)

local Reticle = {}

local FB = Combat.feedback
local WHITE = Color3.new(1, 1, 1)
local INK = Color3.fromRGB(25, 22, 40)
local CRIT = Color3.fromRGB(255, 196, 40)
local TICK_GAP = 7
local PAINT = Color3.fromRGB(255, 79, 163) -- the paint button: the brightest thing on the touch screen
local MIN_FIRE = 80
local PAINT_HELD = Color3.fromRGB(214, 45, 128)

local gui: ScreenGui
local root: Frame
local ticks: { Frame } = {}
local dot: Frame
local lockRing: Frame
local lockStroke: UIStroke
local marker: Frame
local markerBars: { Frame } = {}
local fireButton: Frame
local fireInner: Frame
local fireStroke: UIStroke
local fireIcon: ImageLabel
local teachArrow: ImageLabel
local teachRing: Frame
local teachStroke: UIStroke
local teach = false -- a new player: rings and an arrow say "hold this"
local fireInput: InputObject? = nil
local fireLastEvent = 0
local markerAt = -1
local markerLife = 0.16
local markerKind = "Hit"
local visible = true
local touchMode = false
local started = false
local lockPulse = 0

local function corner(parent: Instance, r: UDim)
	local c = Instance.new("UICorner")
	c.CornerRadius = r
	c.Parent = parent
end

local function stroke(parent: Instance, colour: Color3, thickness: number, transparency: number): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = colour
	s.Thickness = thickness
	s.Transparency = transparency
	s.Parent = parent
	return s
end

local function bar(parent: Instance, w: number, h: number): Frame
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Size = UDim2.fromOffset(w, h)
	f.BackgroundColor3 = WHITE
	f.BorderSizePixel = 0
	corner(f, UDim.new(1, 0))
	stroke(f, INK, 1.5, 0.35)
	f.Parent = parent
	return f
end

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "BlasterReticle"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	-- feel11: the crosshair is the top layer (Cameron: "cursor still going underneath all the UI"); over clickable UI
	-- it hides and the arrow comes back (PointerMode)
	gui.DisplayOrder = PointerMode.DISPLAY_ORDER
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	root = Instance.new("Frame")
	root.Name = "Crosshair"
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.Size = UDim2.fromOffset(64, 64)
	root.BackgroundTransparency = 1
	root.Parent = gui

	for i = 1, 4 do
		local vertical = i <= 2
		ticks[i] = bar(root, if vertical then 3 else 9, if vertical then 9 else 3)
	end
	dot = bar(root, 4, 4)
	dot.Position = UDim2.fromScale(0.5, 0.5)

	lockRing = Instance.new("Frame")
	lockRing.AnchorPoint = Vector2.new(0.5, 0.5)
	lockRing.Position = UDim2.fromScale(0.5, 0.5)
	lockRing.Size = UDim2.fromOffset(30, 30)
	lockRing.BackgroundTransparency = 1
	corner(lockRing, UDim.new(1, 0))
	lockStroke = stroke(lockRing, WHITE, 2.5, 1)
	lockRing.Parent = root

	marker = Instance.new("Frame")
	marker.Name = "HitMarker"
	marker.AnchorPoint = Vector2.new(0.5, 0.5)
	marker.Position = UDim2.fromScale(0.5, 0.5)
	marker.Size = UDim2.fromOffset(40, 40)
	marker.BackgroundTransparency = 1
	marker.Visible = false
	marker.Parent = root
	for i = 1, 4 do
		local b = bar(marker, 3, 11)
		local deg = 45 + (i - 1) * 90
		local r = math.rad(deg)
		b.Rotation = deg
		b.Position = UDim2.new(0.5, math.sin(r) * 12, 0.5, -math.cos(r) * 12)
		markerBars[i] = b
	end

	-- touch fire button: a paint-drop target the thumb can hold (no text)
	fireButton = Instance.new("Frame")
	fireButton.Name = "FireButton"
	fireButton.AnchorPoint = Vector2.new(0.5, 0.5)
	fireButton.Size = UDim2.fromOffset(84, 84)
	fireButton.BackgroundColor3 = PAINT
	fireButton.BackgroundTransparency = 0
	fireButton.Active = true -- swallows the press so the camera does not also drag
	fireButton.Visible = false
	corner(fireButton, UDim.new(1, 0))
	fireStroke = stroke(fireButton, WHITE, 4, 0)
	-- a soft light on the upper half and the splat picture: it reads as "paint", not as an empty ring
	fireInner = Instance.new("Frame")
	fireInner.Name = "Gloss"
	fireInner.AnchorPoint = Vector2.new(0.5, 0)
	fireInner.Position = UDim2.fromScale(0.5, 0.06)
	fireInner.Size = UDim2.fromScale(0.78, 0.4)
	fireInner.BackgroundColor3 = WHITE
	fireInner.BackgroundTransparency = 0.78
	fireInner.BorderSizePixel = 0
	corner(fireInner, UDim.new(1, 0))
	fireInner.Parent = fireButton
	fireIcon = Instance.new("ImageLabel")
	fireIcon.Name = "Icon"
	fireIcon.BackgroundTransparency = 1
	fireIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	fireIcon.Position = UDim2.fromScale(0.5, 0.5)
	fireIcon.Size = UDim2.fromScale(0.66, 0.66)
	fireIcon.Image = Icons7.get("branch_blaster")
	fireIcon.ScaleType = Enum.ScaleType.Fit
	fireIcon.ZIndex = 2
	fireIcon.Parent = fireButton
	teachRing = Instance.new("Frame")
	teachRing.Name = "TeachRing"
	teachRing.BackgroundTransparency = 1
	teachRing.AnchorPoint = Vector2.new(0.5, 0.5)
	teachRing.Position = UDim2.fromScale(0.5, 0.5)
	teachRing.Size = UDim2.fromScale(1, 1)
	teachRing.Visible = false
	corner(teachRing, UDim.new(1, 0))
	teachStroke = stroke(teachRing, WHITE, 5, 0)
	teachRing.Parent = fireButton
	teachArrow = Instance.new("ImageLabel")
	teachArrow.Name = "TeachArrow"
	teachArrow.BackgroundTransparency = 1
	teachArrow.AnchorPoint = Vector2.new(0.5, 1)
	teachArrow.Size = UDim2.fromScale(0.72, 0.72)
	teachArrow.Image = Icons7.get("guide_arrow")
	teachArrow.ScaleType = Enum.ScaleType.Fit
	teachArrow.Visible = false
	teachArrow.ZIndex = 3
	teachArrow.Parent = fireButton
	fireButton.Parent = gui

	fireButton.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.Touch and not fireInput then
			fireInput = input
			fireLastEvent = os.clock()
		end
	end)
	fireButton.InputChanged:Connect(function(input: InputObject)
		if input == fireInput then
			fireLastEvent = os.clock()
		end
	end)
	fireButton.InputEnded:Connect(function(input: InputObject)
		if input == fireInput then
			fireInput = nil
		end
	end)

	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

-- Sits up and left of the jump button so both thumb targets are reachable; falls back to a fixed spot.
local function placeFireButton()
	local pg = Players.LocalPlayer:FindFirstChild("PlayerGui")
	local tg = pg and pg:FindFirstChild("TouchGui")
	local jump = tg and tg:FindFirstChild("JumpButton", true)
	local vp = gui.AbsoluteSize
	if jump and jump:IsA("GuiObject") and jump.AbsoluteSize.X > 0 then
		local js = jump.AbsoluteSize.X
		local size = math.clamp(math.floor(js * 1.25), MIN_FIRE, 118) -- the main verb is the biggest target (75 px or more for small hands)
		fireButton.Size = UDim2.fromOffset(size, size)
		local c = jump.AbsolutePosition + jump.AbsoluteSize * 0.5
		-- the jump button's ScreenGui may not ignore the inset; ours does
		local inset = if tg and tg:IsA("ScreenGui") and not tg.IgnoreGuiInset then 36 else 0
		fireButton.Position = UDim2.fromOffset(c.X - js * 1.3, c.Y + inset - js * 0.6)
	else
		local size = math.clamp(math.floor(math.min(vp.X, vp.Y) * 0.22), MIN_FIRE, 118)
		fireButton.Size = UDim2.fromOffset(size, size)
		fireButton.Position = UDim2.fromOffset(vp.X - size * 2.1, vp.Y - size * 1.9)
	end
end

function Reticle.setVisible(on: boolean)
	visible = on
	if gui then
		root.Visible = on
		fireButton.Visible = on and touchMode and Combat.aim.fireButton == true
	end
	if not on then
		fireInput = nil
	end
end

function Reticle.setTouchMode(on: boolean)
	if touchMode == on then
		return
	end
	touchMode = on
	Reticle.setVisible(visible)
end

-- x, y: where to draw (screen px); locked: a creature is under the assist; colour: the paint colour;
-- spreadPx: extra tick gap in pixels (0 since recoil and bloom were removed, 14 Dec).
function Reticle.update(x: number, y: number, locked: boolean, colour: Color3, spreadPx: number)
	if not gui then
		return
	end
	root.Position = UDim2.fromOffset(x, y)
	local gap = TICK_GAP + spreadPx + (if locked then -1 else 2)
	ticks[1].Position = UDim2.new(0.5, 0, 0.5, -gap - 4)
	ticks[2].Position = UDim2.new(0.5, 0, 0.5, gap + 4)
	ticks[3].Position = UDim2.new(0.5, -gap - 4, 0.5, 0)
	ticks[4].Position = UDim2.new(0.5, gap + 4, 0.5, 0)
	local c = if locked then colour else WHITE
	for _, t in ticks do
		t.BackgroundColor3 = c
	end
	dot.BackgroundColor3 = c
	lockStroke.Color = colour
	lockPulse = if locked then math.min(1, lockPulse + 0.2) else math.max(0, lockPulse - 0.25)
	lockStroke.Transparency = 1 - lockPulse * 0.85
	local ringSize = 40 - lockPulse * 12
	lockRing.Size = UDim2.fromOffset(ringSize, ringSize)
	if touchMode then
		fireButton.BackgroundColor3 = if fireInput then PAINT_HELD else PAINT
		fireIcon.Size = if fireInput then UDim2.fromScale(0.56, 0.56) else UDim2.fromScale(0.66, 0.66)
	end
end

-- kind: "Hit" | "Crit" | "Tamed" | "Pet".
function Reticle.hit(kind: string)
	if not gui then
		return
	end
	markerKind = kind
	markerAt = os.clock()
	markerLife = if kind == "Crit" or kind == "Tamed" then FB.critMarkerSeconds else FB.hitMarkerSeconds
	local colour = if kind == "Crit" then CRIT elseif kind == "Tamed" then CRIT else WHITE
	for _, b in markerBars do
		b.BackgroundColor3 = colour
		b.Size = UDim2.fromOffset(if kind == "Pet" then 2 else 3, if kind == "Crit" or kind == "Tamed" then 15 else 11)
	end
	marker.Visible = true
end

-- feel11: is the pointer (x, y in full-screen px, as update() takes) over something clickable? Probed at
-- PointerMode.PROBE_HZ, not every frame; the crosshair's own gui is ignored.
local probeAt, probeX, probeY, probeHit = -1, -1, -1, false
function Reticle.overUi(x: number, y: number): boolean
	local now = os.clock()
	if now - probeAt < 1 / PointerMode.PROBE_HZ and math.abs(x - probeX) < 2 and math.abs(y - probeY) < 2 then
		return probeHit
	end
	probeAt, probeX, probeY = now, x, y
	local pg = Players.LocalPlayer and Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if not pg then
		probeHit = false
		return false
	end
	local inset = GuiService:GetGuiInset()
	local ok, objs = pcall(function()
		return pg:GetGuiObjectsAtPosition(x - inset.X, y - inset.Y)
	end)
	local hits: { PointerMode.Hit } = {}
	if ok and objs then
		for _, o in objs do
			table.insert(hits, { className = o.ClassName, active = o.Active, visible = o.Visible, own = gui ~= nil and o:IsDescendantOf(gui) })
		end
	end
	probeHit = PointerMode.overUi(hits)
	return probeHit
end

function Reticle.fireButtonHeld(): boolean
	local fi = fireInput
	if fi and HeldGuard.stateFinished(fi.UserInputState.Name) then
		fireInput = nil
	end
	-- a much longer idle stop than a world touch: holding a button still is normal
	if fireInput and HeldGuard.touchIdleExpired(true, fireLastEvent, os.clock(), 30) then
		fireInput = nil
	end
	return fireInput ~= nil and visible
end

-- A new player (nothing caught by hand yet): rings pulse out of the paint button and an arrow bounces over it until it
-- is held. No words.
function Reticle.setTeach(on: boolean)
	teach = on
end

local lastPlace = -10
local function step()
	local now = os.clock()
	if markerAt >= 0 then
		local t = now - markerAt
		if t >= markerLife then
			markerAt = -1
			marker.Visible = false
		else
			local scale, alpha = FeelMath.markerAt(t, markerLife)
			local base = if markerKind == "Crit" or markerKind == "Tamed" then 52 else 40
			marker.Size = UDim2.fromOffset(base * scale, base * scale)
			for _, b in markerBars do
				b.BackgroundTransparency = alpha
			end
		end
	end
	if teachRing then
		local show = teach and touchMode and fireInput == nil
		teachRing.Visible, teachArrow.Visible = show, show
		if show then
			local u = (now % 1.1) / 1.1
			teachRing.Size = UDim2.fromScale(1 + 0.7 * u, 1 + 0.7 * u)
			teachStroke.Transparency = u
			teachArrow.Position = UDim2.fromScale(0.5, -0.12 - 0.14 * math.abs(math.sin(now * 4)))
		end
	end
	if touchMode and now - lastPlace > 1 then
		lastPlace = now
		placeFireButton()
	end
end

function Reticle.start()
	if started then
		return
	end
	started = true
	build()
	Reticle.setTouchMode(UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled)
	RunService.RenderStepped:Connect(step)
end

return Reticle
