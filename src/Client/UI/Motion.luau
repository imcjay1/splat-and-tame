--!strict
-- Every piece of UI motion goes through here (spec 2.4). Roblox runtime; the maths is in MotionCurves (Lune-tested).
--
-- Rules this module keeps:
--  * every function returns at once and never yields; callers use Handle.finished, :onDone or callbacks;
--  * motions on the same instance and property replace each other (the newer wins, the older stops without snapping);
--  * exactly one RenderStepped connection drives springs, countTo, flyTo, confetti and float text;
--  * concurrent motions are capped per device (48 phone, 64 tablet, 96 desktop): at the cap a one-shot snaps to its end
--    values and cosmetic loops (breathe, shine, badge idle) are skipped;
--  * loops pause while their target or any ancestor is hidden (checked every 0.5 s, never per frame);
--  * reduced motion (setting or GuiService.ReducedMotionEnabled): no overshoot, no breathe, no shine, no badge wobble,
--    no shake movement, flyTo is 3 straight icons, confetti is 0. countTo still runs because it carries information.
--
-- Pass 4 (the bouncy pass): springs take a preset name or { stiffness, damping }; press squashes and stretches;
-- popIn, entrance, swap, flyFrom and flyFromWorld join the standard set. Low effects (Curves.effects) drops blur,
-- halves particles and skips shine sweeps; reduced motion drops overshoot, squash, hover lift and travel.
-- The API is documented for other builders in docs/ui_motion_api.md.
--
-- Scale effects (pop, punch, breathe, stagger) pivot on the element's AnchorPoint: give animated elements (0.5, 0.5).
-- For a button or surface built by UiKit the effect lands on the holder (the face has attribute UiFace).

local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Assets = require(script.Parent.Assets)
local Audio = require(script.Parent.Audio)
local Curves = require(script.Parent.MotionCurves)
local Format = require(script.Parent.Format)
local PanelNav = require(script.Parent.PanelNav)
local Theme = require(script.Parent.Theme)

local Motion = {}

export type Ease = "snap" | "standard" | "decel" | "exit" | "back" | "backIn" | "elastic" | "sine" | "linear"
export type Handle = {
	cancel: (self: Handle, snapToEnd: boolean?) -> (),
	done: boolean,
	finished: RBXScriptSignal,
	onDone: (self: Handle, fn: () -> ()) -> (),
}

Motion.dur = Curves.dur
Motion.ease = {
	snap = "snap", standard = "standard", decel = "decel", exit = "exit", back = "back",
	backIn = "backIn", elastic = "elastic", sine = "sine", linear = "linear",
}

------------------------------------------------------------------------ lazy UiKit (UiKit requires Motion)
local uiKit: any = nil
local function Ui(): any
	if not uiKit then
		uiKit = require(script.Parent.UiKit)
	end
	return uiKit
end

local function rgb(hex: number): Color3
	local r, g, b = Theme.toRgb(hex)
	return Color3.fromRGB(r, g, b)
end

------------------------------------------------------------------------ settings
local settings = { reduced = false, low = false }
local fxLayer: GuiObject? = nil
local hudFxLayer: GuiObject? = nil -- HUD floats live here: above the HUD, under open panels, toasts and cinematics
local getLayout: (() -> any)? = nil

function Motion.init(opts: { fxLayer: GuiObject, hudFxLayer: GuiObject?, getLayout: () -> any })
	fxLayer = opts.fxLayer
	hudFxLayer = opts.hudFxLayer
	getLayout = opts.getLayout
end

function Motion.setReduced(on: boolean)
	settings.reduced = on
end

function Motion.setLowEffects(on: boolean)
	settings.low = on
end

function Motion.isReduced(): boolean
	if settings.reduced then
		return true
	end
	local ok, v = pcall(function()
		return (GuiService :: any).ReducedMotionEnabled
	end)
	return ok and v == true
end

function Motion.isLowEffects(): boolean
	return settings.low
end

-- What the two settings allow right now (Curves.effects): blur, dim, overshoot, squash, hover, travel, particles,
-- loops, shine. Builders read this instead of testing the settings themselves.
function Motion.effects(): Curves.Effects
	return Curves.effects(settings.low, Motion.isReduced())
end

local function curForm(): string
	local gl = getLayout
	if gl then
		local info = gl()
		if info and info.form then
			return info.form
		end
	end
	return "phone"
end

local function setProp(inst: any, prop: string, v: any)
	inst[prop] = v
end

------------------------------------------------------------------------ handles
local HandleImpl: any = {}
HandleImpl.__index = HandleImpl

local live: { [any]: boolean } = {}
local loops: { [any]: { anchor: Instance, tweens: { Tween }, paused: boolean } } = {}
local activeN = 0

local claims: { [Instance]: { [string]: any } } = setmetatable({}, { __mode = "k" }) :: any

local function releaseClaims(h: any)
	local list = h._claims
	if not list then
		return
	end
	for _, entry in list do
		local c = claims[entry.inst]
		if c then
			for p in entry.props do
				if c[p] == h then
					c[p] = nil
				end
			end
		end
	end
end

local function finishHandle(h: any)
	if h.done then
		return
	end
	h.done = true
	live[h] = nil
	loops[h] = nil
	if h._counted then
		activeN -= 1
	end
	releaseClaims(h)
	h._evt:Fire()
	local cbs = h._cbs
	h._cbs = {}
	for _, cb in cbs do
		cb()
	end
end

local function newHandle(anchor: Instance?, counted: boolean): any
	local evt = Instance.new("BindableEvent")
	local h = setmetatable({
		done = false, finished = evt.Event, _evt = evt, _cbs = {}, _counted = counted,
		_anchor = anchor, _born = os.clock(), _claims = nil, _stop = nil, _cancelled = false,
	}, HandleImpl)
	live[h] = true
	if counted then
		activeN += 1
	end
	return h
end

function HandleImpl.cancel(self: any, snapToEnd: boolean?)
	if self.done then
		return
	end
	self._cancelled = true
	local stop = self._stop
	if stop then
		stop(snapToEnd == true)
	end
	finishHandle(self)
end

-- Runs fn when the handle finishes (or now, if it already has). Not called through task.spawn: keep fn cheap.
function HandleImpl.onDone(self: any, fn: () -> ())
	if self.done then
		fn()
	else
		table.insert(self._cbs, fn)
	end
end

local function doneHandle(): any
	local h = newHandle(nil, false)
	finishHandle(h)
	return h
end

-- Claim (instance, props) for a handle: any older handle that owned one of those props loses it, and stops once it
-- owns nothing at all (without snapping).
local function claim(h: any, inst: Instance, props: { string })
	local list = h._claims
	if not list then
		list = {}
		h._claims = list
	end
	local set: { [string]: boolean } = {}
	table.insert(list, { inst = inst, props = set })
	local c = claims[inst]
	if not c then
		c = {}
		claims[inst] = c
	end
	for _, p in props do
		local old = c[p]
		if old and old ~= h then
			for _, entry in old._claims or {} do
				if entry.inst == inst then
					entry.props[p] = nil
				end
			end
			local owns = false
			for _, entry in old._claims or {} do
				if next(entry.props) ~= nil then
					owns = true
				end
			end
			c[p] = h
			set[p] = true
			if not owns then
				old:cancel(false)
			end
		else
			c[p] = h
			set[p] = true
		end
	end
end

local function atCap(): boolean
	return activeN >= Curves.tweenCap(curForm())
end

function Motion.activeCount(): number
	return activeN
end

-- Cancels every motion on inst and its descendants (call before Kit.clear).
local openRest: { [GuiObject]: { base: UDim2, at: number, handle: any } } = setmetatable({}, { __mode = "k" }) :: any

function Motion.cancelAll(inst: Instance)
	openRest[inst :: any] = nil -- an open cut short here has no rest to remember
	for h in live do
		local a = (h :: any)._anchor
		if a and (a == inst or a:IsDescendantOf(inst)) then
			(h :: any):cancel(false)
		end
	end
end

------------------------------------------------------------------------ drivers (the single RenderStepped loop)
local drivers: { [any]: (number) -> boolean } = {}
local pendingAdd: { [any]: (number) -> boolean } = {}
local stepping = false
local sweepAcc = 0
local conn: RBXScriptConnection? = nil

local function addDriver(h: any, fn: (number) -> boolean)
	if stepping then
		pendingAdd[h] = fn
	else
		drivers[h] = fn
	end
end

local function isShown(inst: Instance): boolean
	local cur: Instance? = inst
	while cur do
		if cur:IsA("GuiObject") then
			if not (cur :: any).Visible then
				return false
			end
		elseif cur:IsA("LayerCollector") then
			return (cur :: any).Enabled ~= false
		end
		cur = cur.Parent
	end
	return false
end
Motion.isShown = isShown

local function sweep()
	for h, lp in loops do
		local shown = isShown(lp.anchor)
		if shown == lp.paused then
			lp.paused = not shown
			setProp(h, "_paused", lp.paused)
			for _, tw in lp.tweens do
				if lp.paused then
					tw:Pause()
				else
					tw:Play()
				end
			end
		end
	end
	-- motions whose instance was destroyed never complete: reap them after a grace period
	local now = os.clock()
	for h in live do
		local a = (h :: any)._anchor
		if a and now - (h :: any)._born > 2 and not a:IsDescendantOf(game) then
			(h :: any):cancel(false)
		end
	end
end

local function step(dt: number)
	dt = math.min(dt, 0.1)
	stepping = true
	for h, fn in drivers do
		if (h :: any).done then
			drivers[h] = nil
		else
			local ok, finished = pcall(fn, dt)
			if not ok then
				warn("Motion driver error: " .. tostring(finished))
				finished = true
			end
			if finished then
				drivers[h] = nil
				finishHandle(h)
			end
		end
	end
	stepping = false
	for h, fn in pendingAdd do
		drivers[h] = fn
		pendingAdd[h] = nil
	end
	sweepAcc += dt
	if sweepAcc >= 0.5 then
		sweepAcc = 0
		sweep()
	end
end

local function ensureLoop()
	if not conn then
		conn = RunService.RenderStepped:Connect(step)
	end
end

------------------------------------------------------------------------ tween primitives
local STYLE: { [string]: { Enum.EasingStyle | Enum.EasingDirection } } = {
	snap = { Enum.EasingStyle.Quad, Enum.EasingDirection.Out },
	standard = { Enum.EasingStyle.Quad, Enum.EasingDirection.Out },
	decel = { Enum.EasingStyle.Quint, Enum.EasingDirection.Out },
	exit = { Enum.EasingStyle.Quad, Enum.EasingDirection.In },
	back = { Enum.EasingStyle.Back, Enum.EasingDirection.Out },
	backIn = { Enum.EasingStyle.Back, Enum.EasingDirection.In },
	elastic = { Enum.EasingStyle.Elastic, Enum.EasingDirection.Out },
	sine = { Enum.EasingStyle.Sine, Enum.EasingDirection.InOut },
	linear = { Enum.EasingStyle.Linear, Enum.EasingDirection.InOut },
}

local function tweenInfo(dur: number, ease: string, repeatCount: number?, reverses: boolean?, delay: number?): TweenInfo
	local name = if Motion.isReduced() then Curves.reducedEase(ease) else ease
	local s = STYLE[name] or STYLE.standard
	return TweenInfo.new(dur, s[1] :: Enum.EasingStyle, s[2] :: Enum.EasingDirection, repeatCount or 0, reverses or false, delay or 0)
end

local function applyGoal(inst: any, goal: { [string]: any })
	for k, v in goal do
		pcall(function()
			inst[k] = v
		end)
	end
end

function Motion.tween(inst: Instance, dur: number, ease: Ease, goal: { [string]: any }, delay: number?): Handle
	if activeN >= Curves.tweenCap(curForm()) or (dur <= 0 and (delay or 0) <= 0) then
		applyGoal(inst, goal)
		return doneHandle()
	end
	local ok, tween = pcall(function()
		return TweenService:Create(inst, tweenInfo(dur, ease, 0, false, delay), goal)
	end)
	if not ok then
		warn("Motion.tween: " .. tostring(tween))
		applyGoal(inst, goal)
		return doneHandle()
	end
	local tw: Tween = tween :: any
	local h = newHandle(inst, true)
	local props: { string } = {}
	for k in goal do
		table.insert(props, k)
	end
	claim(h, inst, props)
	h._stop = function(snap: boolean)
		tw:Cancel()
		if snap then
			applyGoal(inst, goal)
		end
	end
	tw.Completed:Once(function()
		finishHandle(h)
	end)
	tw:Play()
	return h
end

-- Several steps one after another on one instance (or each step on its own `inst`). One handle for the lot.
local function sequence(anchor: Instance, steps: { { dur: number, ease: Ease, goal: { [string]: any }, inst: Instance?, delay: number? } }): any
	local h = newHandle(anchor, false)
	local idx = 0
	local cur: any = nil
	local function nextStep()
		idx += 1
		local s = steps[idx]
		if not s then
			finishHandle(h)
			return
		end
		cur = Motion.tween(s.inst or anchor, s.dur, s.ease, s.goal, s.delay)
		cur:onDone(function()
			if h.done then
				return
			end
			if cur._cancelled then
				finishHandle(h) -- replaced by a newer motion: stop, do not fight it
			else
				nextStep()
			end
		end)
	end
	h._stop = function(snap: boolean)
		if cur and not cur.done then
			cur:cancel(snap)
		end
	end
	nextStep()
	return h
end

-- Finishes when every handle in the list has. Cancelling it cancels them all.
local function group(anchor: Instance?, handles: { any }): any
	local h = newHandle(anchor, false)
	local pending = #handles
	if pending == 0 then
		finishHandle(h)
		return h
	end
	h._stop = function(snap: boolean)
		for _, hh in handles do
			hh:cancel(snap)
		end
	end
	for _, hh in handles do
		hh:onDone(function()
			pending -= 1
			if pending == 0 then
				finishHandle(h)
			end
		end)
	end
	return h
end

-- Repeating tweens (loops). Skipped in reduced motion and at the cap. Each spec: inst, dur, ease, goal, reverses.
local function loopMany(anchor: Instance, specs: { { inst: Instance, dur: number, ease: Ease, goal: { [string]: any }, reverses: boolean? } }, cleanup: (() -> ())?): any
	if Motion.isReduced() or atCap() then
		if cleanup then
			cleanup()
		end
		return doneHandle()
	end
	local h = newHandle(anchor, true)
	local tweens: { Tween } = {}
	local restore: { { inst: any, values: { [string]: any } } } = {}
	for _, s in specs do
		local info = tweenInfo(s.dur, s.ease, -1, s.reverses, 0)
		local tw = TweenService:Create(s.inst, info, s.goal)
		table.insert(tweens, tw)
		local values: { [string]: any } = {}
		local props: { string } = {}
		for k in s.goal do
			values[k] = (s.inst :: any)[k]
			table.insert(props, k)
		end
		table.insert(restore, { inst = s.inst, values = values })
		claim(h, s.inst, props)
	end
	h._stop = function(_snap: boolean)
		for _, tw in tweens do
			tw:Cancel()
		end
		for _, r in restore do
			applyGoal(r.inst, r.values)
		end
		if cleanup then
			cleanup()
		end
	end
	loops[h] = { anchor = anchor, tweens = tweens, paused = false }
	for _, tw in tweens do
		tw:Play()
	end
	ensureLoop() -- the visibility sweep lives in the RenderStepped step
	return h
end

-- Public: loop one instance's property (gradient spin, aurora sweep, stripe scroll).
function Motion.loop(inst: Instance, dur: number, ease: Ease, goal: { [string]: any }, reverses: boolean?): Handle
	return loopMany(inst, { { inst = inst, dur = dur, ease = ease, goal = goal, reverses = reverses } })
end

------------------------------------------------------------------------ scale helpers
local function scaleHost(inst: Instance): GuiObject
	if inst:GetAttribute("UiFace") == true and inst.Parent and inst.Parent:IsA("GuiObject") then
		return inst.Parent :: GuiObject
	end
	return inst :: GuiObject
end

local function uiScaleOf(host: Instance): UIScale
	local s = host:FindFirstChild("MotionScale")
	if s and s:IsA("UIScale") then
		return s
	end
	local n = Instance.new("UIScale")
	n.Name = "MotionScale"
	n.Parent = host
	return n
end

-- The UIScale that pop, punch and breathe drive for this element (created on first use).
function Motion.scaleOf(inst: Instance): UIScale
	return uiScaleOf(scaleHost(inst))
end

local function offsetPos(p: UDim2, dx: number, dy: number): UDim2
	return UDim2.new(p.X.Scale, p.X.Offset + dx, p.Y.Scale, p.Y.Offset + dy)
end

------------------------------------------------------------------------ spring
export type SpringSpec = string | { stiffness: number?, damping: number?, mass: number?, f: number?, z: number? }

-- Number properties only (UIScale.Scale, Rotation, GroupTransparency...). `spec` is a preset name (press, soft,
-- wobble, panel, bouncy, gentle) or { stiffness, damping, mass? } or { f, z }. `kick` is a starting velocity in
-- units per second (a release that should overshoot); without it the spring inherits the velocity of the motion it
-- replaces, so an interrupted bounce carries on smoothly.
function Motion.spring(inst: Instance, prop: string, target: number, spec: SpringSpec?, kick: number?): Handle
	local reduced = Motion.isReduced()
	local f, z = Curves.springConfig(spec, reduced)
	local cfg = { f = f }
	if atCap() then
		setProp(inst, prop, target)
		return doneHandle()
	end
	local v = if reduced then 0 else (kick or 0)
	local c = claims[inst]
	local old = if c then c[prop] else nil
	if old and old._velocity and kick == nil then
		v = old._velocity()
	end
	local x: number = (inst :: any)[prop]
	local h = newHandle(inst, true)
	h._velocity = function()
		return v
	end
	h._stop = function(snap: boolean)
		if snap then
			setProp(inst, prop, target)
		end
	end
	claim(h, inst, { prop })
	ensureLoop()
	addDriver(h, function(dt: number): boolean
		x, v = Curves.springAdvance(x, v, target, cfg.f, z, dt)
		setProp(inst, prop, x)
		if Curves.springSettled(x, v, target) then
			setProp(inst, prop, target)
			return true
		end
		return false
	end)
	return h
end

------------------------------------------------------------------------ fade, slide
local function strokesOf(inst: Instance): { UIStroke }
	local out: { UIStroke } = {}
	for _, c in inst:GetChildren() do
		if c:IsA("UIStroke") then
			table.insert(out, c)
		end
	end
	return out
end

-- The first time an element is faded we remember its resting transparency, so fading back in restores it.
local function restOf(inst: Instance, prop: string): number
	local key = "MotionRest_" .. prop
	local v = inst:GetAttribute(key)
	if type(v) == "number" then
		return v
	end
	local cur = (inst :: any)[prop]
	if type(cur) == "number" and cur < 1 then
		inst:SetAttribute(key, cur)
		return cur
	end
	return 1
end

-- `to` is the target transparency 0..1 relative to the resting look (0 = as built, 1 = gone).
function Motion.fade(inst: GuiObject, to: number, dur: number?): Handle
	local d = dur or Curves.dur.base
	local ease: Ease = if to >= 0.5 then "exit" else "standard"
	if inst:IsA("CanvasGroup") then
		return Motion.tween(inst, d, ease, { GroupTransparency = to })
	end
	local hs: { any } = {}
	local function target(prop: string): number
		local rest = restOf(inst, prop)
		return rest + (1 - rest) * to
	end
	local goal: { [string]: any } = {}
	if inst:IsA("TextLabel") or inst:IsA("TextButton") or inst:IsA("TextBox") then
		goal.TextTransparency = target("TextTransparency")
	end
	if inst:IsA("ImageLabel") or inst:IsA("ImageButton") then
		goal.ImageTransparency = target("ImageTransparency")
	end
	if (inst :: any).BackgroundTransparency ~= nil and ((inst :: any).BackgroundTransparency < 1 or inst:GetAttribute("MotionRest_BackgroundTransparency") ~= nil) then
		goal.BackgroundTransparency = target("BackgroundTransparency")
	end
	if next(goal) ~= nil then
		table.insert(hs, Motion.tween(inst, d, ease, goal))
	end
	for _, s in strokesOf(inst) do
		local rest = restOf(s, "Transparency")
		table.insert(hs, Motion.tween(s, d, ease, { Transparency = rest + (1 - rest) * to }))
	end
	return group(inst, hs)
end

local DIRS: { [string]: { number } } = { top = { 0, -1 }, bottom = { 0, 1 }, left = { -1, 0 }, right = { 1, 0 } }

function Motion.slideIn(inst: GuiObject, from: "top" | "bottom" | "left" | "right", opts: { distance: number?, dur: number? }?): Handle
	local o = opts or {}
	local dist = o.distance or 24
	local dur = o.dur or 0.24
	local d = DIRS[from] or DIRS.top
	local base = inst.Position
	local hs: { any } = {}
	local canvas = inst:IsA("CanvasGroup")
	if Motion.isReduced() then
		if canvas then
			(inst :: any).GroupTransparency = 1
			table.insert(hs, Motion.tween(inst, 0.15, "standard", { GroupTransparency = 0 }))
		end
		return group(inst, hs)
	end
	inst.Position = offsetPos(base, d[1] * dist, d[2] * dist)
	table.insert(hs, Motion.tween(inst, dur, "back", { Position = base }))
	if canvas then
		(inst :: any).GroupTransparency = 1
		table.insert(hs, Motion.tween(inst, dur * 0.7, "standard", { GroupTransparency = 0 }))
	end
	return group(inst, hs)
end

function Motion.slideOut(inst: GuiObject, to: "top" | "bottom" | "left" | "right", cb: (() -> ())?, opts: { distance: number?, dur: number? }?): Handle
	local o = opts or {}
	local dist = o.distance or 10
	local dur = o.dur or 0.18
	local d = DIRS[to] or DIRS.top
	local base = inst.Position
	local hs: { any } = {}
	local canvas = inst:IsA("CanvasGroup")
	if Motion.isReduced() then
		if canvas then
			table.insert(hs, Motion.tween(inst, 0.12, "exit", { GroupTransparency = 1 }))
		end
	else
		table.insert(hs, Motion.tween(inst, dur, "exit", { Position = offsetPos(base, d[1] * dist, d[2] * dist) }))
		if canvas then
			table.insert(hs, Motion.tween(inst, dur, "exit", { GroupTransparency = 1 }))
		end
	end
	local g = group(inst, hs)
	if cb then
		g:onDone(function()
			if not g._cancelled then
				task.defer(cb)
			end
		end)
	end
	return g
end

------------------------------------------------------------------------ pop, punch
function Motion.pop(inst: GuiObject, opts: { peak: number?, delay: number?, rotate: number? }?): Handle
	local o = opts or {}
	local host = scaleHost(inst)
	local sc = uiScaleOf(host)
	if Motion.isReduced() then
		sc.Scale = 1
		if host:IsA("CanvasGroup") then
			(host :: any).GroupTransparency = 1
			return Motion.tween(host, 0.15, "standard", { GroupTransparency = 0 }, o.delay)
		end
		return doneHandle()
	end
	sc.Scale = 0
	local hs: { any } = {}
	table.insert(hs, sequence(host, {
		{ dur = 0.12, ease = "snap", goal = { Scale = o.peak or 1.18 }, inst = sc, delay = o.delay },
		{ dur = 0.16, ease = "back", goal = { Scale = 1 }, inst = sc },
	}))
	if o.rotate then
		host.Rotation = o.rotate
		table.insert(hs, Motion.tween(host, 0.28, "back", { Rotation = 0 }, o.delay))
	end
	return group(host, hs)
end

-- 1 -> 1 + amount -> 1 (0.06 snap, then 0.14 back).
function Motion.punch(inst: GuiObject, amount: number?): Handle
	if Motion.isReduced() then
		return doneHandle() -- a punch is decoration: reduced motion skips it (pass 9)
	end
	local host = scaleHost(inst)
	local sc = uiScaleOf(host)
	return sequence(host, {
		{ dur = 0.06, ease = "snap", goal = { Scale = 1 + (amount or 0.12) }, inst = sc },
		{ dur = 0.14, ease = "back", goal = { Scale = 1 }, inst = sc },
	})
end

------------------------------------------------------------------------ blur and panels
local blurOwners: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local function blurEffect(): BlurEffect
	local e = Lighting:FindFirstChild("SplatUiBlur")
	if e and e:IsA("BlurEffect") then
		return e
	end
	local n = Instance.new("BlurEffect")
	n.Name = "SplatUiBlur"
	n.Size = 0
	n.Parent = Lighting
	return n
end

local function setBlur(owner: any, on: boolean, dur: number, ease: Ease): any
	blurOwners[owner] = if on then true else nil
	local want = if next(blurOwners) ~= nil then Curves.blurSize(curForm(), settings.low) else 0
	return Motion.tween(blurEffect(), dur, ease, { Size = want })
end

-- opts.from: where the frame starts, as an offset in px from its resting place (a panel growing out of the button
-- that opened it); default 24 px below.
function Motion.open(frame: GuiObject, opts: { backdrop: GuiObject?, blur: boolean?, from: Vector2? }?): Handle
	local o = opts or {}
	local hs: { any } = {}
	local reduced = Motion.isReduced()
	local canvas = frame:IsA("CanvasGroup")
	if reduced then
		if canvas then
			(frame :: any).GroupTransparency = 1
			table.insert(hs, Motion.tween(frame, 0.15, "standard", { GroupTransparency = 0 }))
		end
	else
		local sc = uiScaleOf(frame)
		-- a second open mid-slide must not take the displaced position as its rest (the window crept off screen)
		local prev = openRest[frame]
		local base = PanelNav.openBase(if prev then prev.base else nil, if prev then os.clock() - prev.at else math.huge, frame.Position)
		if prev and prev.handle then
			pcall(function()
				prev.handle:cancel(false)
			end)
		end
		sc.Scale = 0.9
		local from = o.from or Vector2.new(0, 24)
		frame.Position = offsetPos(base, from.X, from.Y)
		-- nav10: one timing for every panel (PanelNav.OPEN_SECONDS, 0.2 s): scale, slide and fade finish together
		table.insert(hs, Motion.tween(sc, PanelNav.OPEN_SECONDS, "decel", { Scale = 1 }))
		local slide = Motion.tween(frame, PanelNav.OPEN_SECONDS, "decel", { Position = base })
		openRest[frame] = { base = base, at = os.clock(), handle = slide }
		table.insert(hs, slide)
		if canvas then
			(frame :: any).GroupTransparency = 1
			table.insert(hs, Motion.tween(frame, 0.15, "standard", { GroupTransparency = 0 }))
		end
	end
	local back = o.backdrop
	if back then
		(back :: any).BackgroundTransparency = 1
		table.insert(hs, Motion.tween(back, if reduced then 0.15 else 0.20, "standard", { BackgroundTransparency = Curves.effects(settings.low, reduced).dim }))
	end
	if o.blur ~= false then
		table.insert(hs, setBlur(frame, true, if reduced then 0.15 else 0.20, "standard"))
	end
	return group(frame, hs)
end

function Motion.close(frame: GuiObject, cb: (() -> ())?, opts: { backdrop: GuiObject?, blur: boolean? }?): Handle
	local o = opts or {}
	local hs: { any } = {}
	local reduced = Motion.isReduced()
	local canvas = frame:IsA("CanvasGroup")
	if reduced then
		if canvas then
			table.insert(hs, Motion.tween(frame, 0.15, "exit", { GroupTransparency = 1 }))
		end
	else
		table.insert(hs, Motion.tween(uiScaleOf(frame), PanelNav.CLOSE_SECONDS, "exit", { Scale = 0.9 }))
		if canvas then
			table.insert(hs, Motion.tween(frame, PanelNav.CLOSE_SECONDS, "exit", { GroupTransparency = 1 }))
		end
	end
	local back = o.backdrop
	if back then
		table.insert(hs, Motion.tween(back, if reduced then 0.15 else 0.16, "exit", { BackgroundTransparency = 1 }))
	end
	if o.blur ~= false then
		table.insert(hs, setBlur(frame, false, if reduced then 0.15 else 0.16, "exit"))
	end
	local g = group(frame, hs)
	if cb then
		g:onDone(function()
			if not g._cancelled then
				task.defer(cb)
			end
		end)
	end
	return g
end

-- Close with no animation (a cinematic starts and the panel must be gone on this frame). Same end state as close.
function Motion.closeInstant(frame: GuiObject, opts: { backdrop: GuiObject?, blur: boolean? }?)
	local o = opts or {}
	Motion.cancelAll(frame)
	if frame:IsA("CanvasGroup") then
		(frame :: any).GroupTransparency = 1
	end
	if o.backdrop then
		Motion.cancelAll(o.backdrop);
		(o.backdrop :: any).BackgroundTransparency = 1
	end
	if o.blur ~= false then
		blurOwners[frame] = nil
		local e = blurEffect()
		Motion.cancelAll(e)
		e.Size = if next(blurOwners) ~= nil then Curves.blurSize(curForm(), settings.low) else 0
	end
end

------------------------------------------------------------------------ countTo
function Motion.countTo(label: TextLabel, from: number, to: number, dur: number?, format: ((number) -> string)?): Handle
	local fmt: (number) -> string = format or (Format.coins :: any)
	local d = dur or Curves.countDuration(from, to)
	if from == to or d <= 0 or atCap() then
		label.Text = fmt(to)
		return doneHandle()
	end
	local h = newHandle(label, true)
	claim(h, label, { "Text" })
	local elapsed = 0
	local last = fmt(from)
	label.Text = last
	h._stop = function(snap: boolean)
		if snap then
			label.Text = fmt(to)
		end
	end
	ensureLoop()
	addDriver(h, function(dt: number): boolean
		elapsed += dt
		local t = elapsed / d
		if t >= 1 then
			label.Text = fmt(to)
			if to > from then
				Motion.punch(label, Curves.tickPunch(from, to))
			end
			return true
		end
		local s = fmt(math.floor(Curves.countValue(from, to, t) + 0.5))
		if s ~= last then
			last = s
			label.Text = s
		end
		return false
	end)
	return h
end

------------------------------------------------------------------------ pools in the fx layer
local function fxLocal(screenPos: Vector2): Vector2
	local fx = fxLayer
	if fx then
		return screenPos - fx.AbsolutePosition
	end
	return screenPos
end

local function centreOf(obj: GuiObject): Vector2
	return obj.AbsolutePosition + obj.AbsoluteSize / 2
end

local flyPool: { any } = {}
local FLY_POOL_MAX = 24

local function acquireFlyIcon(key: string, size: number): any?
	local fx = fxLayer
	if not fx then
		return nil
	end
	local f: any = table.remove(flyPool)
	if not f then
		f = Instance.new("Frame")
		f.BackgroundTransparency = 1
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Active = false
		f.ZIndex = 50
		local img = Instance.new("ImageLabel")
		img.Name = "Img"
		img.BackgroundTransparency = 1
		img.Size = UDim2.fromScale(1, 1)
		img.ScaleType = Enum.ScaleType.Fit
		img.Parent = f
		local dot = Instance.new("Frame")
		dot.Name = "Dot"
		dot.Size = UDim2.fromScale(1, 1)
		dot.BorderSizePixel = 0
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = dot
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 2
		stroke.Color = rgb(Theme.colours.ink)
		stroke.Parent = dot
		dot.Parent = f
	end
	f.Size = UDim2.fromOffset(size, size)
	local img: ImageLabel = f.Img
	local dot: Frame = f.Dot
	local entry = if string.sub(key, 1, 13) == "rbxassetid://" then { id = key } else Assets.get(key)
	if entry and Assets.isReal(entry.id) then
		img.Visible = true
		dot.Visible = false
		img.Image = entry.id
		local e: any = entry
		if e.rect and e.size then
			img.ImageRectOffset = Vector2.new(e.rect[1], e.rect[2])
			img.ImageRectSize = Vector2.new(e.size[1], e.size[2])
		else
			img.ImageRectOffset = Vector2.zero
			img.ImageRectSize = Vector2.zero
		end
	else
		img.Visible = false
		dot.Visible = true
		dot.BackgroundColor3 = rgb((Assets.fallbackTint :: any)[key] or Theme.colours.coin)
	end
	f.Parent = fx
	return f
end

local function releaseFlyIcon(f: any)
	f.Parent = nil
	if #flyPool < FLY_POOL_MAX then
		table.insert(flyPool, f)
	else
		f:Destroy()
	end
end

------------------------------------------------------------------------ flyTo
function Motion.flyTo(fromScreenPos: Vector2, toGuiObject: GuiObject, icon: string, count: number, opts: { onArrive: ((number) -> ())?, onDone: (() -> ())?, size: number? }?): Handle
	local o = opts or {}
	local reduced = Motion.isReduced()
	local n = Curves.flyCount(count, curForm(), settings.low, reduced)
	local fx = fxLayer
	if n == 0 or not fx or atCap() then
		local h = doneHandle()
		if o.onDone then
			task.defer(o.onDone)
		end
		return h
	end
	local size = o.size or 32
	local h = newHandle(toGuiObject, true)
	local start = fxLocal(fromScreenPos)
	local items: { any } = {}
	for i = 1, n do
		local f = Curves.flightFor(i, math.random)
		if reduced then
			f.burstR, f.hold, f.offset = 0, 0, 0
		end
		table.insert(items, { f = f, t = 0, state = "wait", icon = nil :: any, bx = start.X, by = start.Y, cx = 0, cy = 0, i = i })
	end
	local remaining = n
	local lastTick = 0
	local function finishItem(it: any)
		it.state = "done"
		if it.icon then
			releaseFlyIcon(it.icon)
			it.icon = nil
		end
		remaining -= 1
	end
	h._stop = function(_snap: boolean)
		for _, it in items do
			if it.state ~= "done" then
				finishItem(it)
			end
		end
	end
	ensureLoop()
	addDriver(h, function(dt: number): boolean
		local tx, ty = 0, 0
		do
			local c = fxLocal(centreOf(toGuiObject))
			tx, ty = c.X, c.Y
		end
		for _, it in items do
			if it.state ~= "done" then
				it.t += dt
				local phase, p = Curves.flightPhase(it.f, it.t - it.f.launch)
				local ic = it.icon
				if phase ~= "wait" and not ic then
					ic = acquireFlyIcon(icon, size)
					it.icon = ic
					if not ic then
						finishItem(it)
						continue
					end
				end
				if phase == "burst" or phase == "hold" then
					local bp = if phase == "burst" then Curves.quadOut(p) else 1
					local r = it.f.burstR * bp
					local x = start.X + math.cos(it.f.angle) * r
					local y = start.Y + math.sin(it.f.angle) * r
					it.bx, it.by = x, y
					ic.Position = UDim2.fromOffset(x, y)
					local popT = math.min(1, (it.t - it.f.launch) / Curves.FLY_POP)
					local sc = Curves.backOut(popT)
					ic.Size = UDim2.fromOffset(size * math.max(sc, 0.01), size * math.max(sc, 0.01))
				elseif phase == "fly" then
					if it.cx == 0 and it.cy == 0 then
						it.cx, it.cy = Curves.controlPoint(it.bx, it.by, tx, ty, it.f.offset, it.f.side)
					end
					local e = Curves.quadIn(p)
					local x, y = Curves.bezier(it.bx, it.by, it.cx, it.cy, tx, ty, e)
					ic.Position = UDim2.fromOffset(x, y)
					local s = size * (1 - 0.45 * e)
					ic.Size = UDim2.fromOffset(s, s)
				elseif phase == "done" then
					finishItem(it)
					Motion.punch(toGuiObject, 0.15)
					local now = os.clock()
					if now - lastTick >= 0.05 then
						lastTick = now
						Audio.play("coinTick", 0.35, 0.05)
					end
					if o.onArrive then
						o.onArrive(it.i)
					end
				end
			end
		end
		if remaining <= 0 then
			if o.onDone then
				task.defer(o.onDone)
			end
			return true
		end
		return false
	end)
	return h
end

------------------------------------------------------------------------ float text
local floatPool: { TextLabel } = {}
local floatBusy = 0
local FLOAT_MAX = 8

-- opts.hud draws on the HUD float layer (under panels) instead of the top-most fx layer.
function Motion.floatText(at: Vector2, text: string, colour: number, opts: { size: number?, down: boolean?, hud: boolean? }?)
	local fx = if opts and opts.hud and hudFxLayer then hudFxLayer else fxLayer
	if not fx or floatBusy >= FLOAT_MAX then
		return
	end
	local o = opts or {}
	local label: any = table.remove(floatPool)
	if not label then
		label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.AnchorPoint = Vector2.new(0.5, 0.5)
		label.Size = UDim2.fromOffset(200, 40)
		label.ZIndex = 60
		label.Active = false
		label.FontFace = Ui().fontFace("display")
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 3
		stroke.Color = rgb(Theme.colours.ink)
		stroke.LineJoinMode = Enum.LineJoinMode.Round
		stroke.Parent = label
	end
	floatBusy += 1
	local size = o.size or 26
	label.TextSize = size
	label.Text = text
	label.TextColor3 = rgb(colour)
	label.TextTransparency = 0
	local stroke: UIStroke = label:FindFirstChildOfClass("UIStroke") :: UIStroke
	stroke.Transparency = 0
	local p = at - fx.AbsolutePosition
	label.Position = UDim2.fromOffset(p.X, p.Y)
	label.Parent = fx
	local h = newHandle(nil, true)
	local t = 0
	local function release()
		floatBusy -= 1
		label.Parent = nil
		table.insert(floatPool, label)
	end
	h._stop = function(_snap: boolean)
		release()
	end
	ensureLoop()
	addDriver(h, function(dt: number): boolean
		t += dt
		local dy, a = Curves.floatAt(t, o.down)
		label.Position = UDim2.fromOffset(p.X, p.Y + dy)
		label.TextTransparency = a
		stroke.Transparency = a
		if t >= 0.7 then
			release()
			return true
		end
		return false
	end)
end

------------------------------------------------------------------------ confetti
local confettiPool: { any } = {}
local confettiActive: { { p: Curves.Piece, inst: any } } = {}
local confettiHandle: any = nil

local function acquirePiece(): any
	local inst: any = table.remove(confettiPool)
	if not inst then
		inst = Instance.new("ImageLabel")
		inst.AnchorPoint = Vector2.new(0.5, 0.5)
		inst.BorderSizePixel = 0
		inst.Active = false
		inst.ZIndex = 55
	end
	return inst
end

local function stepConfetti(dt: number): boolean
	for i = #confettiActive, 1, -1 do
		local c = confettiActive[i]
		local alive = Curves.confettiStep(c.p, dt)
		if alive then
			local tr = Curves.confettiTransparency(c.p)
			c.inst.Position = UDim2.fromOffset(c.p.x, c.p.y)
			c.inst.Rotation = c.p.rot
			if c.inst.Image ~= "" then
				c.inst.ImageTransparency = tr
			else
				c.inst.BackgroundTransparency = tr
			end
		else
			c.inst.Parent = nil
			table.insert(confettiPool, c.inst)
			confettiActive[i] = confettiActive[#confettiActive]
			confettiActive[#confettiActive] = nil
		end
	end
	if #confettiActive == 0 then
		confettiHandle = nil
		return true
	end
	return false
end

function Motion.confetti(at: Vector2, count: number, palette: { number }, opts: { spread: number? }?)
	local fx = fxLayer
	if not fx or #palette == 0 then
		return
	end
	local form = curForm()
	local n = Curves.confettiCount(count, form, settings.low, Motion.isReduced())
	n = math.min(n, Curves.confettiPool(form) - #confettiActive)
	if n <= 0 then
		return
	end
	local p0 = fxLocal(at)
	local atlas = Assets.confetti
	local real = Assets.isReal(atlas.id)
	for _ = 1, n do
		local piece = Curves.confettiSpawn(p0.X, p0.Y, palette, math.random, if opts then opts.spread else nil)
		local inst = acquirePiece()
		inst.Size = UDim2.fromOffset(piece.size, if real then piece.size else piece.size * 0.55)
		if real then
			local cell = Assets.cell(atlas, piece.cell)
			inst.Image = atlas.id
			inst.ImageRectOffset = Vector2.new(cell[1], cell[2])
			inst.ImageRectSize = Vector2.new(cell[3], cell[4])
			inst.ImageColor3 = rgb(piece.colour)
			inst.BackgroundTransparency = 1
			inst.ImageTransparency = 0
		else
			inst.Image = ""
			inst.BackgroundColor3 = rgb(piece.colour)
			inst.BackgroundTransparency = 0
		end
		inst.Position = UDim2.fromOffset(p0.X, p0.Y)
		inst.Rotation = piece.rot
		inst.Parent = fx
		table.insert(confettiActive, { p = piece, inst = inst })
	end
	if not confettiHandle or confettiHandle.done then
		confettiHandle = newHandle(nil, true)
		confettiHandle._stop = function(_snap: boolean)
			for _, c in confettiActive do
				c.inst.Parent = nil
				table.insert(confettiPool, c.inst)
			end
			table.clear(confettiActive)
			confettiHandle = nil
		end
		ensureLoop()
		addDriver(confettiHandle, stepConfetti)
	end
end

------------------------------------------------------------------------ flash
function Motion.flash(colour: number, peak: number, dur: number)
	local fx = fxLayer
	if not fx then
		return
	end
	local f: any = fx:FindFirstChild("Flash")
	if not f then
		f = Instance.new("Frame")
		f.Name = "Flash"
		f.Size = UDim2.fromScale(1, 1)
		f.BackgroundTransparency = 1
		f.BorderSizePixel = 0
		f.Active = false
		f.ZIndex = 100
		f.Parent = fx
	end
	f.BackgroundColor3 = rgb(colour)
	local p = Curves.flashPeak(peak, Motion.isReduced())
	sequence(f, {
		{ dur = dur * 0.3, ease = "standard", goal = { BackgroundTransparency = 1 - p } },
		{ dur = dur * 0.7, ease = "exit", goal = { BackgroundTransparency = 1 } },
	})
end

------------------------------------------------------------------------ shine
function Motion.shine(frame: GuiObject, opts: { period: number?, angle: number?, once: boolean? }?): Handle
	local o = opts or {}
	if Motion.isReduced() then
		return doneHandle()
	end
	local layer: any = Ui().shineLayer(frame)
	if not layer then
		return doneHandle() -- no safe place for the overlay (face and parent both lay out children)
	end
	local grad: UIGradient = layer.Shine.ShineGradient
	grad.Rotation = o.angle or Theme.recipes.shine.rotation
	local from, to = Theme.recipes.shine.from, Theme.recipes.shine.to
	grad.Offset = Vector2.new(from, 0)
	local period = o.period or Theme.recipes.shine.period
	local h = newHandle(frame, false)
	loops[h] = { anchor = frame, tweens = {}, paused = false }
	local timer: thread? = nil
	local function cycle()
		timer = nil
		if h.done then
			return
		end
		if not h._paused and not atCap() and not Motion.isReduced() then
			grad.Offset = Vector2.new(from, 0)
			Motion.tween(grad, Theme.recipes.shine.seconds, "sine", { Offset = Vector2.new(to, 0) })
		end
		if o.once then
			timer = task.delay(Theme.recipes.shine.seconds, function()
				timer = nil
				finishHandle(h)
			end)
		else
			timer = task.delay(Theme.recipes.shine.seconds + period, cycle)
		end
	end
	-- random first delay so a grid of cards never shines in sync
	timer = task.delay(if o.once then 0 else math.random() * 1.2, cycle)
	h._stop = function(_snap: boolean)
		if timer then
			pcall(task.cancel, timer)
			timer = nil
		end
		layer:Destroy()
	end
	ensureLoop()
	return h
end

------------------------------------------------------------------------ breathe
function Motion.breathe(inst: GuiObject, opts: { peak: number?, period: number?, glow: number?, glowScale: number? }?): Handle
	local o = opts or {}
	if Motion.isReduced() or atCap() then
		return doneHandle()
	end
	local host = scaleHost(inst)
	local sc = uiScaleOf(host)
	sc.Scale = 1
	local period = o.period or 0.9
	local specs: { any } = { { inst = sc, dur = period, ease = "sine", goal = { Scale = o.peak or 1.06 }, reverses = true } }
	local ring: any = nil
	if o.glow then
		ring = Ui().glowRing(host, o.glow, o.glowScale or 1.4)
		local target, prop = Ui().ringTransparency(ring)
		setProp(target, prop, 0.65)
		table.insert(specs, { inst = target, dur = period, ease = "sine", goal = { [prop] = 0.35 }, reverses = true })
	end
	return loopMany(host, specs, function()
		if ring then
			ring:Destroy()
		end
	end)
end

------------------------------------------------------------------------ badge
local badges: { [any]: { count: number?, idle: any } } = setmetatable({}, { __mode = "k" }) :: any

local function startBadgeIdle(dot: GuiObject, st: any)
	if st.idle and not st.idle.done then
		return
	end
	local h = newHandle(dot, false)
	st.idle = h
	loops[h] = { anchor = dot, tweens = {}, paused = false }
	local timer: thread? = nil
	local function tick()
		timer = nil
		if h.done then
			return
		end
		if not h._paused and not Motion.isReduced() and not atCap() then
			sequence(dot, {
				{ dur = 0.09, ease = "sine", goal = { Rotation = 8 } },
				{ dur = 0.18, ease = "sine", goal = { Rotation = -8 } },
				{ dur = 0.09, ease = "sine", goal = { Rotation = 0 } },
			})
		end
		timer = task.delay(3.0, tick)
	end
	timer = task.delay(3.0, tick)
	h._stop = function(_snap: boolean)
		if timer then
			pcall(task.cancel, timer)
			timer = nil
		end
		dot.Rotation = 0
	end
	ensureLoop()
end

-- Appear, count change and idle wobble. count nil = plain dot.
function Motion.badge(dot: GuiObject, count: number?)
	local st = badges[dot]
	local label = dot:FindFirstChild("Count")
	if label and label:IsA("TextLabel") then
		label.Text = if count then tostring(count) else ""
		label.Visible = count ~= nil
	end
	if not st or not dot.Visible then
		st = st or { count = nil, idle = nil }
		badges[dot] = st
		st.count = count
		dot.Visible = true
		Motion.pop(dot, { peak = 1.25 })
		startBadgeIdle(dot, st)
	elseif st.count ~= count and count ~= nil then
		st.count = count
		if label and label:IsA("TextLabel") then
			local sc = uiScaleOf(label)
			sc.Scale = 1.3
			Motion.tween(sc, 0.4, "elastic", { Scale = 1 })
		end
	end
end

function Motion.badgeHide(dot: GuiObject)
	local st = badges[dot]
	if st and st.idle then
		st.idle:cancel(false)
	end
	badges[dot] = nil
	dot.Visible = false
end

------------------------------------------------------------------------ shake
local shakeRest: { [Instance]: UDim2 } = setmetatable({}, { __mode = "k" }) :: any

function Motion.shake(inst: GuiObject, opts: { amplitude: number?, flash: boolean? }?): Handle
	local o = opts or {}
	local hs: { any } = {}
	local reduced = Motion.isReduced()
	if not reduced then
		local rest: UDim2 = shakeRest[inst] or (inst:GetAttribute("RestPosition") :: UDim2?) or inst.Position
		shakeRest[inst] = rest
		local steps: { any } = {}
		for _, off in Curves.shakeOffsets(o.amplitude) do
			table.insert(steps, { dur = Curves.SHAKE_STEP, ease = "linear", goal = { Position = offsetPos(rest, off, 0) } })
		end
		local seq = sequence(inst, steps)
		seq:onDone(function()
			if shakeRest[inst] == rest then
				shakeRest[inst] = nil
				inst.Position = rest
			end
		end)
		table.insert(hs, seq)
	end
	if o.flash ~= false then
		local flash: any = inst:FindFirstChild("ShakeFlash")
		if not flash then
			flash = Instance.new("Frame")
			flash.Name = "ShakeFlash"
			flash.Size = UDim2.fromScale(1, 1)
			flash.BackgroundColor3 = rgb(Theme.grad.bad.top)
			flash.BackgroundTransparency = 1
			flash.BorderSizePixel = 0
			flash.Active = false
			flash.ZIndex = 4
			local corner = inst:FindFirstChildOfClass("UICorner")
			if corner then
				corner:Clone().Parent = flash
			end
			flash.Parent = inst
		end
		table.insert(hs, sequence(flash, {
			{ dur = 0.08, ease = "standard", goal = { BackgroundTransparency = 0.45 } },
			{ dur = 0.20, ease = "standard", goal = { BackgroundTransparency = 1 } },
		}))
	end
	return group(inst, hs)
end

------------------------------------------------------------------------ stagger
local function inLayout(child: Instance): boolean
	local p = child.Parent
	if not p then
		return false
	end
	for _, c in p:GetChildren() do
		if c:IsA("UIGridStyleLayout") then
			return true
		end
	end
	return false
end

-- Default entrance (first render only): canvas groups fade in; others scale 0.94 to 1 (and rise 12 px when the parent
-- has no layout object, which would overwrite Position).
function Motion.stagger(children: { GuiObject }, fn: ((GuiObject, number) -> ())?, opts: { step: number?, cap: number? }?): Handle
	local o = opts or {}
	local step = o.step or Curves.dur.stagger
	local cap = o.cap or 12
	local reduced = Motion.isReduced()
	local hs: { any } = {}
	for i, child in children do
		local d = Curves.staggerDelay(i, step, cap)
		if fn then
			local t = task.delay(d, function()
				if child.Parent then
					fn(child, i)
				end
			end)
			local ph = newHandle(child, false)
			ph._stop = function(_snap: boolean)
				pcall(task.cancel, t)
			end
			ph:onDone(function() end)
			table.insert(hs, ph)
			task.delay(d + 0.01, function()
				finishHandle(ph)
			end)
		else
			if child:IsA("CanvasGroup") then
				(child :: any).GroupTransparency = 1
				table.insert(hs, Motion.tween(child, 0.2, "decel", { GroupTransparency = 0 }, d))
			end
			if not reduced then
				-- pass 4: every item pops in with a small overshoot (0.88 to 1 on Back), not a flat ease
				local sc = uiScaleOf(scaleHost(child))
				sc.Scale = Curves.popIn.staggerFrom
				table.insert(hs, Motion.tween(sc, 0.3, "back", { Scale = 1 }, d))
				if not inLayout(child) and not child:IsA("CanvasGroup") then
					local base = child.Position
					child.Position = offsetPos(base, 0, Curves.popIn.rise)
					table.insert(hs, Motion.tween(child, 0.24, "decel", { Position = base }, d))
				end
			end
		end
	end
	return group(children[1], hs)
end

------------------------------------------------------------------------ rays
function Motion.rays(behind: GuiObject, colour: number): Handle
	-- reduced motion keeps the rays but they do not rotate (Motion.loop is skipped); lowEffects drops them
	if settings.low then
		return doneHandle()
	end
	local entry = Assets.get("rays_12")
	local real = entry ~= nil and Assets.isReal(entry.id)
	local holder: any
	local fadeInst: any
	local fadeProp: string
	if real then
		holder = Instance.new("Frame")
		local img = Instance.new("ImageLabel")
		img.BackgroundTransparency = 1
		img.Size = UDim2.fromScale(1, 1)
		img.Image = (entry :: any).id
		img.ImageColor3 = rgb(colour)
		img.ImageTransparency = 1
		img.Parent = holder
		fadeInst, fadeProp = img, "ImageTransparency"
	else
		-- fallback: six soft bars crossing at the centre make twelve rays
		holder = Instance.new("CanvasGroup")
		holder.GroupTransparency = 1
		for i = 0, 5 do
			local bar = Instance.new("Frame")
			bar.AnchorPoint = Vector2.new(0.5, 0.5)
			bar.Position = UDim2.fromScale(0.5, 0.5)
			bar.Size = UDim2.fromScale(1, 0.07)
			bar.Rotation = i * 30
			bar.BackgroundColor3 = rgb(colour)
			bar.BorderSizePixel = 0
			local g = Instance.new("UIGradient")
			g.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.45), NumberSequenceKeypoint.new(1, 1) })
			g.Parent = bar
			bar.Parent = holder
		end
		fadeInst, fadeProp = holder, "GroupTransparency"
	end
	holder.Name = "Rays"
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.5)
	holder.Size = UDim2.fromScale(2.2, 2.2)
	holder.BackgroundTransparency = 1
	holder.BorderSizePixel = 0
	holder.Active = false
	holder.ZIndex = behind.ZIndex - 1
	holder.Parent = behind
	local h = newHandle(behind, false)
	local spin = Motion.loop(holder, 360 / 24, "linear", { Rotation = 360 }, false)
	Motion.tween(fadeInst, 0.25, "standard", { [fadeProp] = 0.35 })
	h._stop = function(_snap: boolean)
		spin:cancel(false)
		local t = Motion.tween(fadeInst, 0.3, "exit", { [fadeProp] = 1 })
		t:onDone(function()
			holder:Destroy()
		end)
	end
	return h
end

------------------------------------------------------------------------ squash and stretch
-- A UiKit face is centred in its holder with Size (1, 1) scale, so its Size can squash about the centre without
-- moving anything around it. UiKit's "face.Size moves the holder" shim asks isSquashing and stands aside.
local squashing: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any

function Motion.isSquashing(inst: Instance): boolean
	return squashing[inst] == true
end

local function canSquash(inst: Instance): boolean
	return inst:GetAttribute("UiFace") == true and inst:IsA("GuiObject")
end

local squashGen: { [Instance]: number } = setmetatable({}, { __mode = "k" }) :: any

local function squashTo(face: GuiObject, amount: number, dur: number, ease: Ease): any
	squashing[face] = true
	local gen = (squashGen[face] or 0) + 1
	squashGen[face] = gen
	local sx, sy = Curves.squash(amount)
	local h: any = Motion.tween(face, dur, ease, { Size = UDim2.fromScale(sx, sy) })
	h:onDone(function()
		-- back at rest, or cancelled from outside (cancelAll on a hidden HUD block) with no newer squash to take
		-- over: never leave a face stuck part-squashed
		local orphaned = h._cancelled and squashGen[face] == gen
		if (amount == 0 and not h._cancelled) or orphaned then
			face.Size = UDim2.fromScale(1, 1)
			squashing[face] = nil
		end
	end)
	return h
end

-- One squash-and-recover on a UiKit surface or button face (a landing, a tap on something locked). amount > 0 is
-- wider and flatter, < 0 taller and thinner. Does nothing in reduced motion or on a plain instance.
function Motion.squash(inst: GuiObject, amount: number?): Handle
	if Motion.isReduced() or not canSquash(inst) then
		return doneHandle()
	end
	local h = newHandle(inst, false)
	local first = squashTo(inst, amount or 0.08, 0.07, "snap")
	local cur: any = first
	h._stop = function(_snap: boolean)
		if cur and not cur.done then
			cur:cancel(false)
		end
		inst.Size = UDim2.fromScale(1, 1)
		squashing[inst] = nil
	end
	first:onDone(function()
		if h.done then
			return
		end
		cur = squashTo(inst, 0, 0.22, "back")
		cur:onDone(function()
			finishHandle(h)
		end)
	end)
	return h
end

------------------------------------------------------------------------ press (buttons)
-- Wires press, release and hover on a button once (idempotent). Numbers: Curves.press.
-- Down: scale 0.93, the face sinks 3 px and squashes (wider, flatter). Up: the scale springs back with a kick so it
-- overshoots, and the face stretches once before settling. Hover (mouse only) lifts 2 px and scales to 1.05.
-- Plays opts.sound (default "uiClick") on Activated; "" for none.
function Motion.press(btn: GuiButton, opts: { face: GuiObject?, sound: string? }?)
	if btn:GetAttribute("MotionPress") then
		return
	end
	btn:SetAttribute("MotionPress", true)
	local o = opts or {}
	local face: GuiObject = o.face or btn
	local sound = if o.sound == nil then "uiClick" else o.sound
	local P = Curves.press
	local squashy = canSquash(face)
	local baseY: number? = nil
	local held, hovering = false, false
	-- hover is for a mouse only: on touch a MouseEnter fires on tap and would leave the button lifted
	local mouseOnly = UserInputService.MouseEnabled and not UserInputService.TouchEnabled
	local function restScale(): number
		return if hovering and mouseOnly and not Motion.isReduced() then P.hoverScale else 1
	end
	local function sink(on: boolean)
		if baseY == nil then
			baseY = face.Position.Y.Offset
		end
		local p = face.Position
		-- per-size depth (A4): the face's own PressDepth (edge less 2), so 2 px of edge always shows
		local own = face:GetAttribute("PressDepth")
		local depth = if type(own) == "number" and own > 0 then own else P.sink
		local lift = if on then depth elseif hovering and mouseOnly and not Motion.isReduced() then -P.hoverLift else 0
		local y = (baseY :: number) + lift
		if Motion.isReduced() then
			face.Position = UDim2.new(p.X.Scale, p.X.Offset, p.Y.Scale, y)
		else
			Motion.tween(face, if on then 0.07 else 0.14, if on then "snap" else "back",
				{ Position = UDim2.new(p.X.Scale, p.X.Offset, p.Y.Scale, y) })
		end
	end
	local function scaleTo(v: number, d: number, e: Ease)
		local sc = Motion.scaleOf(btn)
		if Motion.isReduced() then
			sc.Scale = 1
			return
		end
		Motion.tween(sc, d, e, { Scale = v })
	end
	local function release()
		if not held then
			return
		end
		held = false
		sink(false)
		local sc = Motion.scaleOf(btn)
		if Motion.isReduced() then
			sc.Scale = 1
			return
		end
		Motion.spring(sc, "Scale", restScale(), "press", P.releaseKick)
		if squashy then
			squashTo(face, P.releaseStretch, 0.08, "standard"):onDone(function()
				if not held then
					squashTo(face, 0, 0.2, "back")
				end
			end)
		end
	end
	-- Hover (A4): the top stop of the face's gradient 8 percent lighter. The lightened sequence is remembered, and
	-- on leave the original goes back only if nobody re-coloured the face meanwhile (Ui.setVariant, a lock).
	local hoverOrig: ColorSequence? = nil
	local hoverLit: ColorSequence? = nil
	local function lightenTop(on: boolean)
		local grad = face:FindFirstChild("FaceGradient")
		if not (grad and grad:IsA("UIGradient")) then
			return
		end
		if on then
			if hoverOrig or btn.Active == false then
				return
			end
			local keys = grad.Color.Keypoints
			local c = keys[1].Value
			local r, g, b = Curves.lighten(c.R, c.G, c.B, P.hoverLighten)
			local lit = table.clone(keys)
			lit[1] = ColorSequenceKeypoint.new(keys[1].Time, Color3.new(r, g, b))
			hoverOrig, hoverLit = grad.Color, ColorSequence.new(lit)
			grad.Color = hoverLit :: ColorSequence
		elseif hoverOrig then
			if grad.Color == hoverLit then
				grad.Color = hoverOrig
			end
			hoverOrig, hoverLit = nil, nil
		end
	end
	btn.InputBegan:Connect(function(input: InputObject)
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
			if btn.Active == false then
				return
			end
			held = true
			sink(true)
			scaleTo(P.downScale, 0.07, "snap")
			if squashy and not Motion.isReduced() then
				squashTo(face, P.downSquash, 0.07, "snap")
			end
		end
	end)
	btn.InputEnded:Connect(function(input: InputObject)
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
			release()
		end
	end)
	btn.MouseEnter:Connect(function()
		if not mouseOnly then
			return
		end
		hovering = true
		lightenTop(true)
		if not held then
			scaleTo(P.hoverScale, 0.12, "standard")
			sink(false)
			-- one shine sweep per hover entry (A4); Motion.shine skips it under reduced motion
			if btn.Active ~= false and Motion.effects().loops ~= false then
				pcall(Motion.shine, face, { once = true })
			end
		end
	end)
	btn.MouseLeave:Connect(function()
		if not mouseOnly then
			return
		end
		hovering = false
		lightenTop(false)
		if held then
			release()
		else
			scaleTo(1, 0.14, "standard")
			sink(false)
		end
	end)
	if sound ~= "" then
		btn.Activated:Connect(function()
			Audio.play(sound :: string, 0.7)
		end)
	end
end

------------------------------------------------------------------------ pop-in and staggered entrances
-- Runs `start` after `delay` seconds and finishes when the motion it returns does. Cancelling before the delay is up
-- stops it from ever starting.
local function after(anchor: Instance, delay: number, start: () -> any): any
	if delay <= 0 then
		return start()
	end
	local h = newHandle(anchor, false)
	local inner: any = nil
	local timer = task.delay(delay, function()
		if h.done then
			return
		end
		inner = start()
		inner:onDone(function()
			finishHandle(h)
		end)
	end)
	h._stop = function(snap: boolean)
		pcall(task.cancel, timer)
		if inner and not inner.done then
			inner:cancel(snap)
		end
	end
	return h
end

-- Pop-in with an overshoot bounce: the element springs from `from` (default 0.6) to full size and fades in when it is
-- a CanvasGroup. The element is put in its start state at once, so it never flashes at full size before its delay.
function Motion.popIn(inst: GuiObject, opts: { from: number?, delay: number?, spring: SpringSpec? }?): Handle
	local o = opts or {}
	local host = scaleHost(inst)
	local sc = uiScaleOf(host)
	local canvas = host:IsA("CanvasGroup")
	local reduced = Motion.isReduced()
	if canvas then
		(host :: any).GroupTransparency = 1
	end
	sc.Scale = if reduced then 1 else (o.from or Curves.popIn.from)
	return after(host, o.delay or 0, function(): any
		local hs: { any } = {}
		if canvas then
			table.insert(hs, Motion.tween(host, if reduced then 0.15 else Curves.popIn.fade, "standard", { GroupTransparency = 0 }))
		end
		if not reduced then
			table.insert(hs, Motion.spring(sc, "Scale", 1, o.spring or "bouncy"))
		end
		return group(host, hs)
	end)
end

-- Staggered pop-in for a row or grid of things (HUD buttons, reward tiles, onboarding steps). Stronger than the list
-- stagger: each item springs in from 0.6 scale, 40 ms apart, capped at the 12th item's delay.
function Motion.entrance(children: { GuiObject }, opts: { step: number?, cap: number?, from: number?, spring: SpringSpec?, delay: number? }?): Handle
	local o = opts or {}
	local hs: { any } = {}
	for i, child in children do
		local d = (o.delay or 0) + Curves.staggerDelay(i, o.step or Curves.dur.stagger, o.cap or 12)
		table.insert(hs, Motion.popIn(child, { from = o.from, delay = d, spring = o.spring }))
	end
	return group(children[1], hs)
end

------------------------------------------------------------------------ connected swap (tab to tab)
local swapRest: { [Instance]: UDim2 } = setmetatable({}, { __mode = "k" }) :: any

-- The content leaves towards `dir` (-1 left, 1 right; 0 fades in place), `render` rebuilds it, and it arrives from the
-- other side. `group` should be a CanvasGroup. Cancelling leaves it at rest and visible.
function Motion.swap(grp: GuiObject, dir: number, render: () -> ()): Handle
	local rest = swapRest[grp] or grp.Position
	swapRest[grp] = rest
	local canvas = grp:IsA("CanvasGroup")
	local outDx, inDx = Curves.swapOffsets(dir, Motion.isReduced())
	local h = newHandle(grp, false)
	local cur: { any } = {}
	h._stop = function(_snap: boolean)
		for _, c in cur do
			c:cancel(false)
		end
		grp.Position = rest
		if canvas then
			(grp :: any).GroupTransparency = 0
		end
		swapRest[grp] = nil
	end
	local out = Motion.tween(grp, 0.09, "exit", if canvas then { GroupTransparency = 1, Position = offsetPos(rest, outDx, 0) } else { Position = offsetPos(rest, outDx, 0) })
	cur = { out }
	out:onDone(function()
		if h.done then
			return
		end
		grp.Position = offsetPos(rest, inDx, 0)
		local ok, err = pcall(render)
		if not ok then
			warn("Motion.swap render: " .. tostring(err))
		end
		local back = Motion.tween(grp, 0.26, "decel", { Position = rest })
		cur = { back }
		if canvas then
			table.insert(cur, Motion.tween(grp, 0.14, "standard", { GroupTransparency = 0 }))
		end
		back:onDone(function()
			if not h.done then
				swapRest[grp] = nil
				finishHandle(h)
			end
		end)
	end)
	return h
end

------------------------------------------------------------------------ shared-element fly-to
-- From one GuiObject to another (a reward tile to its counter, a pet card to the equip slot).
function Motion.flyFrom(from: GuiObject, to: GuiObject, icon: string, count: number, opts: { onArrive: ((number) -> ())?, onDone: (() -> ())?, size: number? }?): Handle
	return Motion.flyTo(centreOf(from), to, icon, count, opts)
end

-- From a point in the world (a coin drop, a tamed creature) to a HUD element. A point behind the camera or off
-- screen launches from the nearest screen edge, so the reward still visibly lands in its counter.
function Motion.flyFromWorld(worldPos: Vector3, to: GuiObject, icon: string, count: number, opts: { onArrive: ((number) -> ())?, onDone: (() -> ())?, size: number? }?): Handle
	local cam = Workspace.CurrentCamera
	local fx = fxLayer
	if not cam or not fx then
		return Motion.flyTo(centreOf(to), to, icon, count, opts)
	end
	local v = cam:WorldToViewportPoint(worldPos)
	local view = cam.ViewportSize
	local x, y = Curves.clampToView(v.X, v.Y, v.Z, view.X, view.Y, 24)
	return Motion.flyTo(Vector2.new(x, y) + fx.AbsolutePosition, to, icon, count, opts)
end

return Motion
