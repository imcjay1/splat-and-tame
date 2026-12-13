--!strict
-- The coach line and the onboarding celebrations (Roblox runtime; motion through Motion, sounds through Audio).
--   Coach.set(text)        one short line in a pill above the bottom of the screen; springs in, swaps with a bounce
--   Coach.done(then)       the pill flashes green with a tick and "Nice!", confetti pops, then the next line comes
--   Coach.nudge()          the line asks again after a quiet spell (a hop and a shine)
--   Coach.ready()          the last moment: "You're ready!" with rays and confetti; never takes a tap
-- On phones the pill sits between the move stick and the paint button; it never takes taps either.

local UI = script.Parent.Parent:WaitForChild("UI")
local Audio = require(UI:WaitForChild("Audio"))
local Motion = require(UI:WaitForChild("Motion"))
local Theme = require(UI:WaitForChild("Theme"))
local Ui: any = require(UI:WaitForChild("UiKit"))

local Copy = require(script.Parent.OnboardingCopy)
local Layers = require(script.Parent.Layers)

local Coach = {}

local C = Theme.colours
local HEIGHT = 46

type Pill = { holder: GuiObject, face: GuiObject, label: TextLabel, icon: GuiObject, iconHolder: Frame }
local pill: Pill? = nil
local current: string? = nil
local hidden = false
local busy = 0 -- a done flash is playing: set() waits for it

local function build(): Pill
	local root = Layers.coach()
	local holder, face = Ui.surface({
		Name = "Coach", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0.8, 0), Size = UDim2.fromOffset(320, HEIGHT),
		radius = Theme.radius.large, elevation = 2, fill = "surface", canvas = true, ZIndex = 2,
	}, root)
	holder.Active = false
	face.Active = false
	local iconHolder = Ui.make("Frame", { Name = "IconHolder", BackgroundTransparency = 1, Size = UDim2.fromOffset(30, 30), Position = UDim2.fromOffset(10, (HEIGHT - 30) / 2), ZIndex = 3, Active = false }, face)
	local icon = Ui.icon("sparkle", 30, C.coin, iconHolder)
	local label = Ui.text({
		text = "", type = "body", colour = C.text, align = Enum.TextXAlignment.Left, scaled = true,
		Size = UDim2.new(1, -56, 1, -12), Position = UDim2.fromOffset(46, 6), ZIndex = 3,
	}, face)
	holder.Visible = false
	return { holder = holder, face = face, label = label, icon = icon, iconHolder = iconHolder }
end

local function ensure(): Pill
	local p = pill
	if p then
		return p
	end
	p = build()
	pill = p
	return p
end

-- Width fits the text (one line on a phone; the label scales down for long copy).
local function fit(p: Pill, text: string)
	local size = Layers.coachSize()
	local maxW = math.max(200, math.min(460, size.X - 40))
	local w = math.clamp(62 + #text * 8.6, 200, maxW)
	p.holder.Size = UDim2.fromOffset(w, HEIGHT)
	-- above the bottom controls, a little higher on short (landscape phone) screens
	p.holder.Position = UDim2.new(0.5, 0, if size.Y < 420 then 0.74 else 0.8, 0)
end

local function setIcon(p: Pill, key: string, tint: number)
	p.icon:Destroy()
	p.icon = Ui.icon(key, 30, tint, p.iconHolder)
end

function Coach.set(text: string?)
	if text == current then
		return
	end
	current = text
	if busy > 0 then
		return -- the done flash shows the new line when it ends
	end
	local p = ensure()
	Motion.cancelAll(p.holder)
	if text == nil then
		if p.holder.Visible then
			Motion.slideOut(p.holder, "bottom", function()
				if current == nil then
					p.holder.Visible = false
				end
			end, { distance = 30 })
		end
		return
	end
	p.label.Text = text
	setIcon(p, "sparkle", C.coin)
	fit(p, text)
	p.holder.Visible = not hidden
	if not hidden then
		Motion.popIn(p.holder, { from = 0.55, spring = "bouncy" })
		Motion.pop(p.iconHolder, { peak = 1.3, rotate = 12, delay = 0.08 })
	end
end

-- The quiet-spell nudge: a hop, a shine, a soft tick.
function Coach.nudge()
	local p = pill
	if not p or not p.holder.Visible or current == nil or hidden then
		return
	end
	Motion.pop(p.holder, { peak = 1.08 })
	Motion.shine(p.face, { once = true })
	Motion.pop(p.iconHolder, { peak = 1.4, rotate = -14 })
	Audio.play("toast", 0.35)
end

-- Hidden while a reveal or a panel owns the screen; the line comes back as it was.
function Coach.setHidden(on: boolean)
	if hidden == on then
		return
	end
	hidden = on
	local p = pill
	if not p then
		return
	end
	if on then
		Motion.cancelAll(p.holder)
		p.holder.Visible = false
	elseif current ~= nil and busy == 0 then
		p.holder.Visible = true
		Motion.popIn(p.holder, { from = 0.7, spring = "gentle" })
	end
end

-- A step was completed: green tick, "Nice!", a puff of confetti from the pill, the goal sound, then the next line.
function Coach.done()
	Audio.play("goalDone", 0.8)
	local p = ensure()
	if hidden then
		return
	end
	busy += 1
	Motion.cancelAll(p.holder)
	p.holder.Visible = true
	p.label.Text = Copy.stepDone
	fit(p, Copy.stepDone)
	setIcon(p, "check", C.good)
	Ui.setVariant(p.face, "good", 0.12)
	Motion.popIn(p.holder, { from = 0.8, spring = "bouncy" })
	Motion.pop(p.iconHolder, { peak = 1.5, rotate = 18 })
	local at = p.holder.AbsolutePosition + Vector2.new(p.holder.AbsoluteSize.X / 2, 0)
	Motion.confetti(at, 18, { C.good, C.coin, C.white, C.pink })
	task.delay(0.85, function()
		busy -= 1
		if busy > 0 then
			return
		end
		Ui.setVariant(p.face, "surface", 0.15)
		-- show whatever line arrived during the flash (or slide away if there is none)
		local nextText = current
		current = "\0" -- differs from any real line, so set() redraws
		if hidden then
			current = nextText
			p.holder.Visible = false
		else
			Coach.set(nextText)
		end
	end)
end

-- The end of the flow: a centred "You're ready!" with rays, a flash and a burst of confetti, gone after 2.6 s.
-- Never takes a tap and never waits for one.
function Coach.ready()
	local root = Layers.coach()
	local size = Layers.coachSize()
	local holder = Ui.make("CanvasGroup", {
		Name = "Ready", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.4),
		Size = UDim2.fromOffset(math.max(260, math.min(520, size.X - 24)), 170), Active = false, ZIndex = 10,
	}, root)
	local rayHost = Ui.make("Frame", { Name = "RayHost", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.42), Size = UDim2.fromOffset(120, 120), Active = false }, holder)
	local title = Ui.text({ text = Copy.ready.title, type = "display", colour = C.white, Size = UDim2.new(1, 0, 0, 72), Position = UDim2.fromScale(0, 0.12), ZIndex = 12 }, holder)
	Ui.textGradient(title, "coin")
	local sub = Ui.text({ text = Copy.ready.sub, type = "heading", colour = C.white, Size = UDim2.new(1, 0, 0, 34), Position = UDim2.fromScale(0, 0.62), ZIndex = 12 }, holder)
	Audio.play("gateFanfare", 0.8)
	Motion.flash(C.white, 0.22, 0.35)
	local rays = Motion.rays(rayHost, C.coin)
	Motion.popIn(title, { from = 0.3, spring = "bouncy" })
	Motion.popIn(sub, { from = 0.6, spring = "bouncy", delay = 0.14 })
	task.delay(0.1, function()
		if holder.Parent then
			local c = holder.AbsolutePosition + holder.AbsoluteSize / 2
			Motion.confetti(c, 60, { C.coin, C.good, C.pink, C.button, C.white }, { spread = 1.4 })
		end
	end)
	task.delay(2.6, function()
		if not holder.Parent then
			return
		end
		Motion.tween(holder, 0.35, "exit", { GroupTransparency = 1 }):onDone(function()
			rays:cancel()
			Motion.cancelAll(holder)
			holder:Destroy()
		end)
	end)
end

return Coach
