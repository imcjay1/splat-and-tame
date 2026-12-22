--!strict
-- Points at a HUD button (or a button inside an open panel): a ring that breathes around it, a ping ring that
-- grows and fades, and a bouncing arrow beside it pointing in. Roblox runtime; all motion through Motion.
-- The rect is read again ten times a second, so the pointer follows layout changes and hides while the button does.

local UI = script.Parent.Parent:WaitForChild("UI")
local Motion = require(UI:WaitForChild("Motion"))
local Theme7 = require(UI:WaitForChild("Theme7"))

local Layers = require(script.Parent.Layers)
local Paint = require(script.Parent.Paint)
local Targets = require(script.Parent.Targets)
local CueArbiter = require(UI:WaitForChild("CueArbiter"))
-- clean11: the HUD pointer is the top guidance cue; while it shows, no world arrow draws (CueArbiter)
local cue = CueArbiter.cue("hud:pointer", "hud", nil)

local HudPointer = {}

local T = Theme7
local PAD = 6
local ARROW = 46

type View = { ring: Frame, ping: Frame, pingStroke: UIStroke, arrowHolder: Frame, bob: Frame, side: string?, loops: { any } }

local view: View? = nil
-- While a centre moment owns the screen (a gate card, a level-up, a reveal) the HUD hides, and so does the pointer
-- (QA ui7c M3); it comes back with the HUD.
local centreBusy = false
do
	local mod = UI:FindFirstChild("Present")
	if mod and mod:IsA("ModuleScript") then
		local ok, Present = pcall(require, mod)
		if ok and type(Present) == "table" then
			if type((Present :: any).isBusy) == "function" then
				local okB, b = pcall((Present :: any).isBusy)
				centreBusy = okB and b == true
			end
			if type((Present :: any).onBusyChanged) == "function" then
				(Present :: any).onBusyChanged(function(busy: boolean)
					centreBusy = busy
				end)
			end
		end
	end
end
-- ui8 plan #3: while a panel is open the pointer never sits on the hidden HUD or the scrim beside the window. It only
-- shows for a target inside the open window (a step that points at a button in the panel).
local panelsMod: any = nil
local function panelsApi(): any
	if panelsMod == nil then
		local mod = UI:FindFirstChild("Panels")
		local ok, P = false, nil
		if mod then
			ok, P = pcall(require, mod :: any)
		end
		panelsMod = if ok and type(P) == "table" then P else false
	end
	return if panelsMod then panelsMod else nil
end

-- The rect to point at, or nil when a panel is open and the rect is not inside its window.
local function allowed(r: Targets.Rect?): Targets.Rect?
	if not r then
		return nil
	end
	local P = panelsApi()
	if not P or type(P.isOpen) ~= "function" then
		return r
	end
	local okO, open = pcall(P.isOpen)
	if not okO or not open then
		return r
	end
	local okW, win = pcall(function()
		return if type(P.window) == "function" then P.window() else nil
	end)
	if not okW or typeof(win) ~= "Instance" or not (win :: Instance):IsA("GuiObject") then
		return nil
	end
	local w = win :: GuiObject
	local p, s = w.AbsolutePosition, w.AbsoluteSize
	local cx, cy = r.x + r.w / 2, r.y + r.h / 2
	if cx >= p.X and cx <= p.X + s.X and cy >= p.Y and cy <= p.Y + s.Y then
		return r
	end
	return nil
end

local getRect: (() -> Targets.Rect?)? = nil
local token = 0

-- The brand pointer (ui7_mock_locked_*): a white ring with an ink outline round the button, a white ping that grows
-- and fades, and a bouncing gold voxel arrow beside it pointing in.
local function build(): View
	local root = Layers.pointer()
	local ring = Paint.make("Frame", { Name = "Ring", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Active = false, Visible = false }, root) :: Frame
	Paint.corner(ring, T.radius.card + PAD)
	-- ink outside, white inside: two strokes on two frames (one stroke per element)
	Paint.stroke(ring, T.outline.thick + 4, T.colours.ink)
	local inner = Paint.make("Frame", { Name = "White", BackgroundTransparency = 1, Size = UDim2.new(1, -4, 1, -4), Position = UDim2.fromOffset(2, 2), Active = false }, ring)
	Paint.corner(inner, T.radius.card + PAD - 2)
	Paint.stroke(inner, T.outline.thick, T.colours.white)
	local ping = Paint.make("Frame", { Name = "Ping", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), Active = false }, ring) :: Frame
	Paint.corner(ping, T.radius.card + PAD + 2)
	local pingStroke = Paint.stroke(ping, T.outline.normal, T.colours.white, 0.2)
	local arrowHolder = Paint.make("Frame", { Name = "Pointer", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(ARROW, ARROW), Active = false, Visible = false }, root) :: Frame
	local bob = Paint.make("Frame", { Name = "Bob", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Active = false }, arrowHolder) :: Frame
	Paint.arrow(bob, ARROW, 3)
	return { ring = ring, ping = ping, pingStroke = pingStroke, arrowHolder = arrowHolder, bob = bob, side = nil, loops = {} }
end

local function stopLoops(v: View)
	for _, h in v.loops do
		h:cancel()
	end
	v.loops = {}
end

-- Which side of the button the arrow sits on: toward the middle of the screen.
local function sideFor(r: Targets.Rect, vw: number, vh: number): string
	local cx, cy = r.x + r.w / 2, r.y + r.h / 2
	if cy < vh * 0.22 then
		return "below"
	end
	if cx > vw * 0.62 then
		return "left"
	elseif cx < vw * 0.38 then
		return "right"
	end
	return "above"
end

local ROT = { above = 0, below = 180, left = -90, right = 90 } :: { [string]: number }
local AXIS = { above = Vector2.new(0, -1), below = Vector2.new(0, 1), left = Vector2.new(-1, 0), right = Vector2.new(1, 0) } :: { [string]: Vector2 }

local function place(v: View, r: Targets.Rect)
	local root = Layers.pointer()
	local vw, vh = root.AbsoluteSize.X, root.AbsoluteSize.Y
	local cx, cy = r.x + r.w / 2, r.y + r.h / 2
	v.ring.Position = UDim2.fromOffset(cx, cy)
	v.ring.Size = UDim2.fromOffset(r.w + PAD * 2, r.h + PAD * 2)
	local side = r.side or sideFor(r, vw, vh)
	local axis = AXIS[side]
	local gap = (if axis.X ~= 0 then r.w / 2 else r.h / 2) + PAD + ARROW / 2 + 6
	v.arrowHolder.Position = UDim2.fromOffset(cx + axis.X * gap, cy + axis.Y * gap)
	v.arrowHolder.Rotation = ROT[side]
	if side ~= v.side then
		v.side = side
		stopLoops(v)
		v.bob.Position = UDim2.fromOffset(0, 0)
		-- the arrow bounces toward the button (in its own rotated frame "down" is always toward it)
		table.insert(v.loops, Motion.loop(v.bob, 0.42, "sine", { Position = UDim2.fromOffset(0, 10) }, true))
		table.insert(v.loops, Motion.breathe(v.ring, { peak = 1.06, period = 1.1 }))
		v.ping.Size = UDim2.fromScale(1, 1)
		v.pingStroke.Transparency = 0.2
		table.insert(v.loops, Motion.loop(v.ping, 1.2, "decel", { Size = UDim2.new(1, 26, 1, 26) }, false))
		table.insert(v.loops, Motion.loop(v.pingStroke, 1.2, "decel", { Transparency = 1 }, false))
	end
end

function HudPointer.show(rectFn: () -> Targets.Rect?)
	HudPointer.hide()
	token += 1
	local my = token
	getRect = rectFn
	local v = view or build()
	view = v
	v.side = nil
	local shown = false
	task.spawn(function()
		while token == my do
			local r = if centreBusy then nil elseif getRect then allowed(getRect()) else nil
			cue.want(r ~= nil)
			if r then
				place(v, r)
				v.ring.Visible = not r.bare
				if not shown then
					shown = true
					v.arrowHolder.Visible = true
					Motion.popIn(v.ring, { from = 0.5, spring = "bouncy" })
					Motion.popIn(v.arrowHolder, { from = 0.2, spring = "bouncy", delay = 0.08 })
				end
			elseif shown then
				shown = false
				v.ring.Visible = false
				v.arrowHolder.Visible = false
				v.side = nil
				stopLoops(v)
			end
			task.wait(0.1)
		end
	end)
end

function HudPointer.hide()
	token += 1
	getRect = nil
	cue.want(false)
	local v = view
	if v then
		stopLoops(v)
		Motion.cancelAll(v.ring)
		Motion.cancelAll(v.arrowHolder)
		v.ring.Visible = false
		v.arrowHolder.Visible = false
		v.side = nil
	end
end

return HudPointer
