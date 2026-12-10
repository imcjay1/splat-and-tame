--!strict
-- Adapter between the panels and src/Client/UI/Motion.luau (Builder A, API in docs/ui_vfx_spec.md 2.4).
-- When the real Motion module exists, its functions win; any function it lacks falls back to the simple version
-- below, so panels are never blocked on A. Once A is merged this file shrinks to `return require(Motion)`.
-- Fallbacks only use TweenService and never yield. Roblox runtime.

local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")

local realModule = script.Parent.Parent:FindFirstChild("Motion")
local real: any = if realModule then require(realModule :: ModuleScript) else nil

local fallback: { [string]: any } = {}

local reduced, lowFx = false, false

fallback.dur = { instant = 0.06, xfast = 0.09, fast = 0.14, base = 0.20, medium = 0.28, slow = 0.40, slower = 0.60, stagger = 0.04 }

local EASE: { [string]: { any } } = {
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

local function ease(name: string): TweenInfo
	local e = EASE[name] or EASE.standard
	return TweenInfo.new(1, e[1], e[2])
end

local function signal(): any
	return {
		Connect = function(_: any, fn: () -> ()): any
			task.defer(fn)
			return { Disconnect = function() end }
		end,
		Once = function(_: any, fn: () -> ()): any
			task.defer(fn)
			return { Disconnect = function() end }
		end,
		Wait = function() end,
	}
end

local function doneHandle(): any
	return { done = true, finished = signal(), cancel = function() end }
end

local function scaleOf(inst: Instance, name: string): UIScale
	local s = inst:FindFirstChild(name)
	if s and s:IsA("UIScale") then
		return s
	end
	local n = Instance.new("UIScale")
	n.Name = name
	n.Parent = inst
	return n
end

function fallback.setReduced(on: boolean)
	reduced = on
end
function fallback.isReduced(): boolean
	return reduced
end
function fallback.setLowEffects(on: boolean)
	lowFx = on
end

function fallback.tween(inst: Instance, dur: number, easeName: string, goal: { [string]: any }, delay: number?): any
	local info = ease(easeName)
	local tw = TweenService:Create(inst, TweenInfo.new(dur, info.EasingStyle, info.EasingDirection, 0, false, delay or 0), goal)
	tw:Play()
	return {
		done = false,
		finished = tw.Completed,
		cancel = function(self: any, snap: boolean?)
			tw:Cancel()
			self.done = true
		end,
	}
end

function fallback.spring(inst: Instance, prop: string, target: number, _preset: string): any
	return fallback.tween(inst, 0.3, "back", { [prop] = target })
end

function fallback.cancelAll(_inst: Instance) end

-- UIScale on the face is the press feedback; the holder's shadow stays put so the face sinks into it.
function fallback.press(btn: GuiButton, opts: { face: GuiObject?, sound: string? }?)
	if btn:GetAttribute("MotionPress") then
		return
	end
	btn:SetAttribute("MotionPress", true)
	local face: GuiObject = (opts and opts.face) or btn
	local scale = scaleOf(btn, "PressScale")
	local base = face.Position
	btn.MouseButton1Down:Connect(function()
		fallback.tween(scale, 0.07, "snap", { Scale = 0.92 })
		fallback.tween(face, 0.07, "snap", { Position = base + UDim2.fromOffset(0, 3) })
	end)
	local function release()
		fallback.tween(scale, 0.09, "standard", { Scale = 1.04 })
		fallback.tween(scale, 0.12, "sine", { Scale = 1 }, 0.09)
		fallback.tween(face, 0.12, "back", { Position = base })
	end
	btn.MouseButton1Up:Connect(release)
	btn.MouseLeave:Connect(release)
end

local function blur(): BlurEffect
	local b = Lighting:FindFirstChild("SplatUiBlur")
	if b and b:IsA("BlurEffect") then
		return b
	end
	local n = Instance.new("BlurEffect")
	n.Name = "SplatUiBlur"
	n.Size = 0
	n.Parent = Lighting
	return n
end

function fallback.open(frame: GuiObject, opts: { backdrop: GuiObject?, blur: boolean? }?): any
	local scale = scaleOf(frame, "OpenScale")
	local base = frame.Position
	if opts and opts.backdrop then
		opts.backdrop.BackgroundTransparency = 1
		fallback.tween(opts.backdrop, 0.2, "standard", { BackgroundTransparency = 0.4 })
	end
	if opts and opts.blur ~= false and not lowFx and not reduced then
		fallback.tween(blur(), 0.2, "standard", { Size = 10 })
	end
	if frame:IsA("CanvasGroup") then
		frame.GroupTransparency = 1
		fallback.tween(frame, if reduced then 0.15 else 0.16, "standard", { GroupTransparency = 0 })
	end
	if reduced then
		scale.Scale = 1
		return doneHandle()
	end
	scale.Scale = 0.85
	frame.Position = base + UDim2.fromOffset(0, 24)
	fallback.tween(frame, 0.32, "decel", { Position = base })
	return fallback.tween(scale, 0.32, "back", { Scale = 1 })
end

function fallback.close(frame: GuiObject, cb: (() -> ())?, opts: { backdrop: GuiObject?, blur: boolean? }?): any
	local scale = scaleOf(frame, "OpenScale")
	if opts and opts.backdrop then
		fallback.tween(opts.backdrop, 0.16, "exit", { BackgroundTransparency = 1 })
	end
	fallback.tween(blur(), 0.16, "exit", { Size = 0 })
	if frame:IsA("CanvasGroup") then
		fallback.tween(frame, 0.14, "exit", { GroupTransparency = 1 })
	end
	if not reduced then
		fallback.tween(scale, 0.14, "exit", { Scale = 0.9 })
	end
	task.delay(0.16, function()
		if cb then
			cb()
		end
	end)
	return doneHandle()
end

function fallback.pop(inst: GuiObject, opts: { peak: number?, delay: number?, rotate: number? }?): any
	local scale = scaleOf(inst, "PopScale")
	local peak = (opts and opts.peak) or 1.18
	local delay = (opts and opts.delay) or 0
	if reduced then
		scale.Scale = 1
		return doneHandle()
	end
	scale.Scale = 0
	fallback.tween(scale, 0.12, "snap", { Scale = peak }, delay)
	return fallback.tween(scale, 0.16, "back", { Scale = 1 }, delay + 0.12)
end

function fallback.punch(inst: GuiObject, amount: number?): any
	local scale = scaleOf(inst, "PunchScale")
	if reduced then
		return doneHandle()
	end
	fallback.tween(scale, 0.06, "snap", { Scale = 1 + (amount or 0.12) })
	return fallback.tween(scale, 0.14, "back", { Scale = 1 }, 0.06)
end

function fallback.fade(inst: GuiObject, to: number, dur: number?): any
	local goal: { [string]: any }
	if inst:IsA("CanvasGroup") then
		goal = { GroupTransparency = to }
	elseif inst:IsA("TextLabel") or inst:IsA("TextButton") then
		goal = { TextTransparency = to }
	elseif inst:IsA("ImageLabel") or inst:IsA("ImageButton") then
		goal = { ImageTransparency = to }
	else
		goal = { BackgroundTransparency = to }
	end
	return fallback.tween(inst, dur or 0.2, "standard", goal)
end

function fallback.countTo(label: TextLabel, from: number, to: number, dur: number?, format: ((number) -> string)?): any
	local fmt = format or tostring
	local d = dur or math.clamp(0.35 + 0.12 * math.log10(math.abs(to - from) + 1), 0.35, 1.2)
	local holder = Instance.new("NumberValue")
	holder.Value = from
	local last = ""
	holder:GetPropertyChangedSignal("Value"):Connect(function()
		local s = fmt(holder.Value)
		if s ~= last then
			last = s
			label.Text = s
		end
	end)
	local tw = TweenService:Create(holder, TweenInfo.new(d, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Value = to })
	tw.Completed:Once(function()
		label.Text = fmt(to)
		holder:Destroy()
	end)
	tw:Play()
	return { done = false, finished = tw.Completed, cancel = function(self: any) tw:Cancel() self.done = true end }
end

-- Coins arrive at once in the fallback: callbacks still fire so the callers' logic runs.
function fallback.flyTo(_from: Vector2, _to: GuiObject, _icon: string, count: number, opts: { onArrive: ((number) -> ())?, onDone: (() -> ())? }?): any
	task.delay(0.5, function()
		if opts and opts.onArrive then
			for i = 1, math.min(count, 3) do
				opts.onArrive(i)
			end
		end
		if opts and opts.onDone then
			opts.onDone()
		end
	end)
	return doneHandle()
end

function fallback.shine(_frame: GuiObject, _opts: any?): any
	return doneHandle()
end

function fallback.shake(inst: GuiObject, opts: { amplitude: number?, flash: boolean? }?): any
	if reduced then
		return doneHandle()
	end
	local amp = (opts and opts.amplitude) or 10
	local base = inst.Position
	task.spawn(function()
		for _, k in { 1, -0.9, 0.7, -0.5, 0.3, 0 } do
			local tw = TweenService:Create(inst, TweenInfo.new(0.035, Enum.EasingStyle.Linear), { Position = base + UDim2.fromOffset(amp * k, 0) })
			tw:Play()
			tw.Completed:Wait()
		end
	end)
	return doneHandle()
end

function fallback.stagger(children: { GuiObject }, fn: ((GuiObject, number) -> ())?, opts: { step: number?, cap: number? }?): any
	local step = (opts and opts.step) or 0.04
	local cap = (opts and opts.cap) or 12
	for i, child in children do
		local delay = (math.min(i, cap) - 1) * step
		if fn then
			task.delay(delay, function()
				fn(child, i)
			end)
		elseif child:IsA("CanvasGroup") then
			child.GroupTransparency = 1
			fallback.tween(child, 0.22, "decel", { GroupTransparency = 0 }, delay)
		end
	end
	return doneHandle()
end

function fallback.breathe(inst: GuiObject, opts: { peak: number?, period: number?, glow: number? }?): any
	if reduced then
		return doneHandle()
	end
	local scale = scaleOf(inst, "BreatheScale")
	local info = TweenInfo.new(((opts and opts.period) or 0.9), Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
	local tw = TweenService:Create(scale, info, { Scale = (opts and opts.peak) or 1.06 })
	tw:Play()
	return { done = false, finished = tw.Completed, cancel = function(self: any) tw:Cancel() scale.Scale = 1 self.done = true end }
end

function fallback.badge(_dot: GuiObject, _count: number?) end
function fallback.floatText(_at: Vector2, _text: string, _colour: number, _opts: any?) end
function fallback.confetti(_at: Vector2, _count: number, _palette: { number }, _opts: any?) end
function fallback.rays(_behind: GuiObject, _colour: number): any
	return doneHandle()
end
function fallback.flash(_colour: number, _peak: number, _dur: number) end

-- Merge: every real function wins, the fallback fills the gaps.
local merged: { [string]: any } = {}
for k, v in fallback do
	merged[k] = v
end
if real then
	for k, v in real do
		merged[k] = v
	end
end
merged.isShim = real == nil

return merged
