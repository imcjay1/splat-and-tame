--!strict
-- The coach bubble and the onboarding celebrations, in the Paintbox look (pass 7, docs/ui_brand.md sections 6 to 8).
-- Roblox runtime; motion through Motion, sounds through Audio, placement through PaintLayout (pure, tested).
--
--   Coach.set(text, icon?)  one short line in a white card bubble with an ink outline and a block edge, never the
--                           dark plate. It lives in the tip lane (bottom centre, above the XP bar, clear of the touch
--                           controls) unless it is pointing at something.
--   Coach.attach(rectFn?)   point at a HUD button: the bubble moves beside it with a tail toward it, kept out of
--                           Roblox's top bar row and the touch zones (ui7_mock_hud_zones_*, ui7_mock_locked_*).
--   Coach.done()            the bubble flashes green with the tick and "Nice!", confetti pops, then the next line
--   Coach.nudge()           a hop and a shine after a quiet spell
--   Coach.ready()           the last moment: "YOU'RE READY!" in the hero face, through Present so it never stacks
-- One bubble, one line, never the centre of the screen, never takes a tap.

local Players = game:GetService("Players")
local TextService = game:GetService("TextService")
local UserInputService = game:GetService("UserInputService")

local UI = script.Parent.Parent:WaitForChild("UI")
local Audio = require(UI:WaitForChild("Audio"))
local Motion = require(UI:WaitForChild("Motion"))
local Present = require(UI:WaitForChild("Present"))
local Theme7 = require(UI:WaitForChild("Theme7"))
local Ui: any = require(UI:WaitForChild("UiKit"))

local Copy = require(script.Parent.OnboardingCopy)
local HudRects = require(script.Parent.HudRects)
local Layers = require(script.Parent.Layers)
local Paint = require(script.Parent.Paint)
local PaintLayout = require(script.Parent.PaintLayout)

local Coach = {}

local T = Theme7
local C = T.colours

type Bubble = {
	holder: Frame, -- positioned frame; the block lives inside it
	block: Paint.Block,
	label: TextLabel,
	iconHolder: Frame,
	icon: GuiObject?,
	tail: Frame,
	tailStroke: UIStroke,
}
local bubble: Bubble? = nil
local current: string? = nil
local currentIcon = "star"
local hidden = false
local busy = 0 -- the done flash is playing: set() stores the line and shows it after
local pointFn: (() -> any)? = nil
local placeToken = 0

local function ensure(): Bubble
	local b = bubble
	if b then
		return b
	end
	local root = Layers.coach()
	local holder = Paint.make("Frame", { Name = "Coach", BackgroundTransparency = 1, Size = UDim2.fromOffset(320, 56), Active = false, Visible = false, ZIndex = 2 }, root) :: Frame
	-- the tail sits under the bubble; only its outer half (with its ink outline) shows
	local tail = Paint.make("Frame", { Name = "Tail", BackgroundColor3 = Paint.rgb(C.card), BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(PaintLayout.look.tail * 1.6, PaintLayout.look.tail * 1.6), Rotation = 45, Visible = false, ZIndex = 2, Active = false }, holder) :: Frame
	local tailStroke = Paint.stroke(tail, T.outline.normal)
	local block = Paint.block(holder, {
		name = "Bubble", ramp = "card", size = UDim2.new(1, 0, 1, -T.edge.card), radius = T.radius.card, outline = T.outline.normal,
		edge = T.edge.card, zindex = 3, bevel = false, flat = true,
	})
	local iconHolder = Paint.make("Frame", { Name = "IconHolder", BackgroundTransparency = 1, Size = UDim2.fromOffset(36, 36), AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 10, 0.5, 0), ZIndex = 5, Active = false }, block.face) :: Frame
	-- wrapped, never cut: the bubble grows to a second line instead (QA ui7b N6, "Tap Quests to see today's...")
	local label = Paint.text(block.face, {
		text = "", token = "bodyL", colour = C.ink, align = Enum.TextXAlignment.Left, wrapped = true,
		size = UDim2.new(1, -62, 1, -8), position = UDim2.fromOffset(52, 4), zindex = 5,
	})
	label.TextTruncate = Enum.TextTruncate.None
	b = { holder = holder, block = block, label = label, iconHolder = iconHolder, icon = nil, tail = tail, tailStroke = tailStroke }
	bubble = b
	return b :: Bubble
end

-- Ink text never has a stroke (brand 2.3): strip any outline left on the line.
local function clearStrokes(label: TextLabel)
	for _, c in label:GetChildren() do
		if c:IsA("UIStroke") then
			c:Destroy()
		end
	end
end

local function setIcon(b: Bubble, key: string)
	if b.icon then
		b.icon:Destroy()
	end
	local ic = Paint.icon(b.iconHolder, key, 36, 6)
	ic.AnchorPoint = Vector2.new(0.5, 0.5)
	ic.Position = UDim2.fromScale(0.5, 0.5)
	b.icon = ic
end

-- QA ui8 (phone coverage 16.7 %, centre 4.6 %): on a compact phone the tip pill never rises into the centre box. It
-- takes the HUD's tip lane (the XP bar's band, under the centre box) and the HUD puts the XP bar and the objective
-- away while it shows. The coach layer has the HUD's frame and scale, so the HUD's design px are ours.
local hudMod: any = nil
local function hudApi(): any
	if hudMod == nil then
		local mod = UI:FindFirstChild("Hud")
		local ok, H = false, nil
		if mod and mod:IsA("ModuleScript") then
			ok, H = pcall(require, mod :: any)
		end
		hudMod = if ok and type(H) == "table" then H else false
	end
	return if hudMod then hudMod else nil
end

local function compactLane(): any
	local H = hudApi()
	if not H or type(H.rects) ~= "function" then
		return nil
	end
	local ok, r = pcall(H.rects)
	if ok and type(r) == "table" and r.compact and r.tip and r.tip.w > 0 then
		return r.tip
	end
	return nil
end

local inLane = false
-- One line in the lane: the label shrinks to the lane's height instead of wrapping to a second line.
local laneCap: UITextSizeConstraint? = nil
local function setLaneText(b: Bubble, on: boolean)
	local label = b.label
	if on then
		label.TextWrapped = false
		label.TextScaled = true
		if not laneCap then
			local c = Instance.new("UITextSizeConstraint")
			c.MinTextSize = 10
			laneCap = c
		end
		local c = laneCap :: UITextSizeConstraint
		c.MaxTextSize = math.max(10, math.floor(Paint.size("bodyL")))
		c.Parent = label
	else
		label.TextScaled = false
		label.TextWrapped = true
		if laneCap then
			laneCap.Parent = nil
		end
	end
end

-- The coach layer's view in design px, with the XP bar's top when we can see it.
local function view(): PaintLayout.View
	local size = Layers.coachSize()
	local scale = Paint.scale()
	local xpTop: number? = nil
	local pg = Players.LocalPlayer:FindFirstChild("PlayerGui")
	local xp = pg and pg:FindFirstChild("XpBar", true)
	if xp and xp:IsA("GuiObject") and xp.Visible and xp.AbsoluteSize.Y > 2 then
		xpTop = xp.AbsolutePosition.Y / scale
	end
	local ok, Layout = pcall(require, UI:WaitForChild("Layout") :: ModuleScript)
	local topClear = if ok and type(Layout) == "table" and (Layout :: any).TOP_CLEAR then (Layout :: any).TOP_CLEAR else 14
	return {
		w = size.X, h = size.Y, form = Paint.form(), touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled,
		topClear = topClear, xpTop = xpTop,
	}
end

-- The line's real width in design px (TextService, cached), with an estimate until it answers.
local measured: { [string]: number } = {}
local function textWidth(text: string): number
	local px = Paint.size("bodyL")
	local key = text .. "|" .. px
	local w = measured[key]
	if w then
		return w
	end
	measured[key] = math.ceil(#text * px * 0.58) -- the estimate holds until the measure lands
	task.spawn(function()
		local ok, res = pcall(function()
			local params = Instance.new("GetTextBoundsParams")
			params.Text = text
			params.Font = Ui.fontFace("bodyBold")
			params.Size = px
			params.Width = 4000
			return TextService:GetTextBoundsAsync(params)
		end)
		if ok and typeof(res) == "Vector2" then
			measured[key] = math.ceil(res.X) + 4
		end
	end)
	return measured[key]
end

-- Bubble size for a line: one line if it fits in maxW, else two (or three) lines at maxW. Pads: 52 left (icon),
-- 12 right; 15 top and bottom.
local function sizeFor(text: string, maxW: number): (number, number)
	local px = Paint.size("bodyL")
	local need = textWidth(text) + 64
	local lineH = px + 6
	if need <= maxW then
		return need, math.max(52, lineH + 26)
	end
	local lines = math.min(3, math.ceil((need - 64) / math.max(80, maxW - 64)))
	return maxW, math.max(52, lines * lineH + 26)
end

-- Places the bubble: beside the pointed-at button (with the tail), else in the tip lane. Every HUD button is
-- avoided, read live (HudRects).
local function place(b: Bubble)
	inLane = false
	setLaneText(b, false)
	local text = b.label.Text
	local v = view()
	local scale = Paint.scale()
	local avoid = HudRects.design(scale)
	local target = if pointFn then pointFn() else nil
	if target then
		local r = { x = target.x / scale, y = target.y / scale, w = target.w / scale, h = target.h / scale }
		local w, h = sizeFor(text, PaintLayout.look.calloutW[if v.form == "tablet" then 2 elseif v.form == "desktop" then 3 else 1])
		local co = PaintLayout.callout(v, r, w, h, T.keepOut, scale, avoid)
		b.holder.Position = UDim2.fromOffset(co.rect.x, co.rect.y)
		b.holder.Size = UDim2.fromOffset(co.rect.w, co.rect.h)
		local half = PaintLayout.look.tail * 0.55
		local tx, ty = 0, 0
		if co.tail == "left" then
			tx, ty = -half, co.tailAt
		elseif co.tail == "right" then
			tx, ty = co.rect.w + half, co.tailAt
		elseif co.tail == "up" then
			tx, ty = co.tailAt, -half
		else
			tx, ty = co.tailAt, co.rect.h + half - T.edge.card
		end
		b.tail.Position = UDim2.fromOffset(tx, ty)
		b.tail.Visible = true
	else
		local lane = compactLane()
		if lane then
			-- the lane is in the HUD's design px: through the HUD's own position and scale into this layer (QA pass 9,
			-- v144: it ran 20 pt past the bottom of a 667x375 screen), then kept inside the view
			local sr = HudRects.fromHud(lane)
			if sr then
				lane = { x = sr.x / scale, y = sr.y / scale, w = sr.w / scale, h = sr.h / scale }
			end
			lane = PaintLayout.insideView(lane, v.w, v.h, 4)
		end
		if lane then
			-- QA ui8: a compact phone's tip has its own lane under the centre box (Layout.hudCompact tip), one line
			-- that shrinks to fit; the XP bar and the objective step aside while it shows (Hud.setTipShowing)
			local need = textWidth(text) + 64
			local w = math.min(lane.w, math.max(need, 160))
			b.holder.Position = UDim2.fromOffset(lane.x + (lane.w - w) / 2, lane.y)
			b.holder.Size = UDim2.fromOffset(w, lane.h)
			setLaneText(b, true)
			inLane = true
		else
			setLaneText(b, false)
			local maxW = PaintLayout.look.tipMax[if v.form == "tablet" then 2 elseif v.form == "desktop" then 3 else 1]
			local w, h = sizeFor(text, maxW)
			local r = PaintLayout.tip(v, w, h, T.keepOut, scale, avoid)
			b.holder.Position = UDim2.fromOffset(r.x, r.y)
			b.holder.Size = UDim2.fromOffset(r.w, r.h)
		end
		b.tail.Visible = false
	end
	-- clean11: no words (the done tick): a round badge the size of its icon, not a wide empty pill
	if text == "" then
		local sz = b.holder.Size
		local side = sz.Y.Offset
		b.holder.Position = UDim2.fromOffset(b.holder.Position.X.Offset + math.floor((sz.X.Offset - side) / 2), b.holder.Position.Y.Offset)
		b.holder.Size = UDim2.fromOffset(side, side)
		b.iconHolder.AnchorPoint = Vector2.new(0.5, 0.5)
		b.iconHolder.Position = UDim2.fromScale(0.5, 0.5)
	else
		b.iconHolder.AnchorPoint = Vector2.new(0, 0.5)
		b.iconHolder.Position = UDim2.new(0, 10, 0.5, 0)
	end
end

-- The bubble's screen rect while it shows (the edge arrow keeps clear of it), else nil.
function Coach.rect(): { x: number, y: number, w: number, h: number }?
	local b = bubble
	if not b or not b.holder.Visible then
		return nil
	end
	local p, s = b.holder.AbsolutePosition, b.holder.AbsoluteSize
	return { x = p.X, y = p.Y, w = s.X, h = s.Y }
end

-- Re-places the bubble a few times a second while it shows (the target or the XP bar can move with layout).
local function follow()
	placeToken += 1
	local my = placeToken
	task.spawn(function()
		while placeToken == my do
			local b = bubble
			if b and b.holder.Visible then
				pcall(place, b)
			end
			task.wait(if pointFn then 0.1 else 0.5)
		end
	end)
end

local function show(b: Bubble, gentle: boolean?)
	b.holder.Visible = not hidden
	if not hidden then
		place(b)
		Motion.popIn(b.holder, { from = if gentle then 0.75 else 0.55, spring = if gentle then "gentle" else "bouncy" })
		Motion.pop(b.iconHolder, { peak = 1.3, rotate = 12, delay = 0.08 })
	end
end

function Coach.set(text: string?, icon: string?)
	if icon then
		currentIcon = icon
	end
	-- clean11: a wordless step has no line: no bubble at all (an empty white pill with a tick sat over the XP bar);
	-- the world arrow or the HUD pointer is the one cue
	if text == "" then
		text = nil
	end
	if text == current then
		return
	end
	current = text
	if busy > 0 then
		return -- the done flash shows the new line when it ends
	end
	local b = ensure()
	Motion.cancelAll(b.holder)
	if text == nil then
		if b.holder.Visible then
			Motion.tween(b.holder, Motion.dur.fast, "backIn", { Position = b.holder.Position + UDim2.fromOffset(0, 16) }):onDone(function()
				if current == nil then
					b.holder.Visible = false
				end
			end)
		end
		return
	end
	b.label.Text = text
	b.label.TextColor3 = Paint.rgb(C.ink)
	clearStrokes(b.label)
	setIcon(b, currentIcon)
	show(b)
	follow()
end

-- Point the bubble at a HUD button (rect in screen px, as Targets.hud gives it), or back to the tip lane with nil.
function Coach.attach(rectFn: (() -> any)?)
	pointFn = rectFn
	local b = bubble
	if b and b.holder.Visible then
		pcall(place, b)
		follow()
	end
end

-- The quiet-spell nudge: a hop, a shine, a soft tick.
function Coach.nudge()
	local b = bubble
	if not b or not b.holder.Visible or current == nil or hidden then
		return
	end
	Motion.pop(b.holder, { peak = 1.08 })
	Motion.pop(b.iconHolder, { peak = 1.4, rotate = -14 })
	Audio.play("toast", 0.35)
end

-- Hidden while a centre moment or a panel owns the screen (one voice at a time); the line comes back as it was.
function Coach.setHidden(on: boolean)
	if hidden == on then
		return
	end
	hidden = on
	local b = bubble
	if not b then
		return
	end
	if on then
		Motion.cancelAll(b.holder)
		b.holder.Visible = false
	elseif current ~= nil and busy == 0 then
		show(b, true)
	end
end

-- A step was completed: the bubble turns green with the tick and "Nice!", confetti pops from it, then the next line.
function Coach.done()
	Audio.play("goalDone", 0.8)
	if hidden then
		return
	end
	local b = ensure()
	busy += 1
	Motion.cancelAll(b.holder)
	b.label.Text = Copy.stepDone
	b.label.TextColor3 = Paint.rgb(C.white)
	-- white "Nice!" on green carries the ink stroke; ONE stroke, reused, and always removed when the line goes back to
	-- ink (QA ui7c B1: a second done during the flash left the stroke on the ink line, which read as a solid blob)
	local st = b.label:FindFirstChild("DoneStroke") or Paint.make("UIStroke", { Thickness = T.strokeFor(Paint.size("bodyL")), Color = Paint.rgb(C.ink), ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual, Name = "DoneStroke" }, b.label)
	Paint.recolour(b.block, "green")
	setIcon(b, "check")
	b.holder.Visible = true
	place(b)
	Motion.popIn(b.holder, { from = 0.8, spring = "bouncy" })
	Motion.pop(b.iconHolder, { peak = 1.5, rotate = 18 })
	local at = b.holder.AbsolutePosition + Vector2.new(b.holder.AbsoluteSize.X / 2, 0)
	Motion.confetti(at, 18, { T.ramp("green").base, T.ramp("gold").base, C.white, T.ramp("pink").base })
	task.delay(0.85, function()
		busy -= 1
		if busy > 0 then
			return
		end
		local _ = st
		clearStrokes(b.label)
		b.label.TextColor3 = Paint.rgb(C.ink)
		Paint.recolour(b.block, "card")
		local nextText = current
		current = "\0" -- differs from any real line, so set() redraws
		if hidden then
			current = nextText
			b.holder.Visible = false
		else
			Coach.set(nextText)
		end
	end)
end

-- The end of the flow, a centre moment through Present: "YOU'RE READY!" in the hero face with the gold gradient and
-- the ink stroke, rays, a flash and confetti. Never takes a tap and never waits for one.
function Coach.ready()
	Present.enqueue({
		id = "onboard_ready",
		priority = Present.priority.normal,
		-- pass 11 summary11: the crown on the one unlock summary (the YOU'RE READY moment is the fallback)
		summary = { { key = "ready", kind = "achievement", icon = "crown" } },
		show = function(done: () -> ())
			local root = Layers.coach()
			local size = Layers.coachSize()
			local holder = Paint.make("CanvasGroup", {
				Name = "Ready", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.45),
				Size = UDim2.fromOffset(math.max(280, math.min(640, size.X - 24)), 200), Active = false, ZIndex = 10,
			}, root) :: CanvasGroup
			local rayHost = Paint.make("Frame", { Name = "RayHost", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.42), Size = UDim2.fromOffset(160, 160), Active = false }, holder)
			local title = Paint.text(holder, { text = Copy.ready.title, token = "mega", onColour = true, size = UDim2.new(1, 0, 0, Paint.size("mega") + 16), position = UDim2.fromScale(0, 0.08), zindex = 12 })
			Ui.textGradient(title, "coin")
			local sub = Paint.text(holder, { text = Copy.ready.sub, token = "heading", onColour = true, size = UDim2.new(1, 0, 0, Paint.size("heading") + 8), position = UDim2.fromScale(0, 0.66), zindex = 12 })
			Audio.play("gateFanfare", 0.8)
			Motion.flash(C.white, 0.22, 0.35)
			local rays = Motion.rays(rayHost, T.ramp("gold").top)
			Motion.popIn(title, { from = 0.3, spring = "bouncy" })
			Motion.popIn(sub, { from = 0.6, spring = "bouncy", delay = 0.14 })
			task.delay(0.1, function()
				if holder.Parent then
					local c = holder.AbsolutePosition + holder.AbsoluteSize / 2
					Motion.confetti(c, 60, { T.ramp("gold").base, T.ramp("green").base, T.ramp("pink").base, T.ramp("blue").base, C.white }, { spread = 1.4 })
				end
			end)
			task.delay(math.max(2.6, Present.minRead), function()
				if not holder.Parent then
					done()
					return
				end
				Motion.tween(holder, 0.35, "exit", { GroupTransparency = 1 }):onDone(function()
					rays:cancel()
					Motion.cancelAll(holder)
					holder:Destroy()
					done()
				end)
			end)
		end,
		hide = function()
			local r = Layers.coach():FindFirstChild("Ready")
			if r then
				r:Destroy()
			end
		end,
	})
end

-- Tell the HUD whether the tip holds its lane (it puts the XP bar and the objective away meanwhile, QA ui8).
task.spawn(function()
	while true do
		task.wait(0.25)
		local b = bubble
		local on = b ~= nil and b.holder.Visible and inLane and not hidden
		local H = hudApi()
		if H and type(H.setTipShowing) == "function" then
			pcall(H.setTipShowing, on)
		end
	end
end)

return Coach
